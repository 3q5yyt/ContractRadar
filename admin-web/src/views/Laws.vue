<script setup>
import { computed, onBeforeUnmount, onMounted, reactive, ref } from 'vue'
import { ElMessage, ElMessageBox } from 'element-plus'
import http from '../api/http'

const loading = ref(false)
const saving = ref(false)
const keyword = ref('')
const laws = ref([])
const dialogVisible = ref(false)
const isEdit = ref(false)
const form = reactive({
  id: null,
  lawName: '',
  articleNo: '',
  content: '',
  keywords: '',
  effectiveDate: '',
  sourceUrl: '',
  verified: 0,
  status: 1,
})

const aiDialogVisible = ref(false)
const aiSearching = ref(false)
const aiSearched = ref(false)
const aiCandidates = ref([])
const selectedCandidateKeys = ref([])
const selectedKeywords = ref([])
const extraKeywords = ref('')
const verifiedConfirmed = ref(false)
const importing = ref(false)
const aiProgress = ref(0)
const aiElapsed = ref(0)
const aiStatus = ref('idle')
const aiMessage = ref('')
let aiTimer = null

const KEYWORD_OPTIONS = [
  '押金', '租金', '违约金', '维修责任', '转租', '退租',
  '提前解约', '免责', '争议管辖', '噪音', '居住安宁',
  '水电费', '物业费', '房屋安全',
]

const keywordText = computed(() => {
  const parts = [...selectedKeywords.value]
  for (const item of extraKeywords.value.replace(/，/g, ',').split(',')) {
    const value = item.trim()
    if (value && !parts.includes(value)) parts.push(value)
  }
  return parts.join(',')
})

const allSelectableKeys = computed(() =>
  aiCandidates.value.filter(item => !item.duplicate).map(item => candidateKey(item)))

const selectAll = computed({
  get: () => allSelectableKeys.value.length > 0
    && selectedCandidateKeys.value.length === allSelectableKeys.value.length,
  set: (value) => {
    selectedCandidateKeys.value = value ? [...allSelectableKeys.value] : []
  },
})

const selectedCandidates = computed(() => aiCandidates.value.filter(item =>
  !item.duplicate && selectedCandidateKeys.value.includes(candidateKey(item))))

const progressStatus = computed(() => {
  if (aiStatus.value === 'done') return 'success'
  if (aiStatus.value === 'error') return 'exception'
  return undefined
})

function stopAiTimer() {
  if (aiTimer) {
    clearInterval(aiTimer)
    aiTimer = null
  }
}

function startAiProgress() {
  stopAiTimer()
  aiProgress.value = 6
  aiElapsed.value = 0
  aiStatus.value = 'searching'
  aiMessage.value = '正在提交检索关键词...'
  aiTimer = setInterval(() => {
    aiElapsed.value += 1
    const step = aiElapsed.value < 6 ? 9 : aiElapsed.value < 15 ? 5 : 2
    aiProgress.value = Math.min(92, aiProgress.value + step)
    if (aiElapsed.value <= 2) {
      aiMessage.value = '正在提交检索关键词...'
    } else if (aiElapsed.value <= 8) {
      aiMessage.value = 'AI 正在检索相关法律条文...'
    } else if (aiElapsed.value <= 20) {
      aiMessage.value = '正在校验法条名称、条号和原文...'
    } else {
      aiMessage.value = '检索时间较长，仍在等待 AI 返回...'
    }
  }, 1000)
}

function finishAiProgress(status, message) {
  stopAiTimer()
  aiStatus.value = status
  aiProgress.value = 100
  aiMessage.value = message
}

function candidateKey(item) {
  return `${item.lawName}|${item.articleNo}`
}

function confidenceLabel(value) {
  return { high: '高', medium: '中', low: '低' }[value] || value
}

function confidenceType(value) {
  if (value === 'high') return 'success'
  if (value === 'medium') return 'warning'
  return 'info'
}

function officialLinkLabel(url) {
  return url && url.includes('/detail?') ? '打开官方原文' : '打开官方数据库'
}

async function load() {
  loading.value = true
  try {
    laws.value = await http.get('/admin/laws', {
      params: { keyword: keyword.value || undefined },
    })
  } catch (error) {
    // 拦截器已提示
  } finally {
    loading.value = false
  }
}

function resetForm() {
  form.id = null
  form.lawName = ''
  form.articleNo = ''
  form.content = ''
  form.keywords = ''
  form.effectiveDate = ''
  form.sourceUrl = ''
  form.verified = 0
  form.status = 1
}

function openCreate() {
  isEdit.value = false
  resetForm()
  dialogVisible.value = true
}

function openEdit(row) {
  isEdit.value = true
  Object.assign(form, row)
  dialogVisible.value = true
}

function openAiSearch() {
  aiDialogVisible.value = true
  aiSearched.value = false
  aiCandidates.value = []
  selectedCandidateKeys.value = []
  selectedKeywords.value = []
  extraKeywords.value = ''
  verifiedConfirmed.value = false
  stopAiTimer()
  aiProgress.value = 0
  aiElapsed.value = 0
  aiStatus.value = 'idle'
  aiMessage.value = ''
}

async function runAiSearch() {
  if (!keywordText.value) {
    ElMessage.warning('请先选择或输入关键词')
    return
  }
  aiSearching.value = true
  aiSearched.value = false
  aiCandidates.value = []
  selectedCandidateKeys.value = []
  verifiedConfirmed.value = false
  startAiProgress()
  try {
    const data = await http.post('/admin/laws/ai-search', {
      keywords: keywordText.value,
      limit: 8,
    })
    aiCandidates.value = data.candidates || []
    aiSearched.value = true
    const total = aiCandidates.value.length
    const duplicates = aiCandidates.value.filter(item => item.duplicate).length
    const usable = total - duplicates
    if (total === 0) {
      finishAiProgress('done', '检索完成：没有找到候选条文，请换关键词重试')
    } else {
      finishAiProgress('done', `检索完成：共 ${total} 条候选，${usable} 条可导入，${duplicates} 条库中已存在`)
    }
  } catch (error) {
    aiSearched.value = true
    finishAiProgress('error', '检索失败，请稍后重试或更换关键词')
  } finally {
    aiSearching.value = false
  }
}

function toggleCandidate(item, checked) {
  const key = candidateKey(item)
  if (checked) {
    if (!selectedCandidateKeys.value.includes(key)) {
      selectedCandidateKeys.value.push(key)
    }
  } else {
    selectedCandidateKeys.value = selectedCandidateKeys.value.filter(value => value !== key)
  }
}

async function importSelected() {
  if (!verifiedConfirmed.value) {
    ElMessage.warning('请先在官方数据库核对所选条文，并勾选核对确认')
    return
  }
  if (!selectedCandidates.value.length) {
    ElMessage.warning('请至少选择一条法条')
    return
  }
  importing.value = true
  let success = 0
  try {
    for (const item of selectedCandidates.value) {
      await http.post('/admin/laws', {
        lawName: item.lawName,
        articleNo: item.articleNo,
        content: item.content,
        keywords: item.keywords,
        effectiveDate: item.effectiveDate,
        sourceUrl: item.sourceUrl,
        verified: 1,
        status: 1,
      })
      success += 1
    }
    ElMessage.success(`已导入 ${success} 条已核对法条`)
    aiDialogVisible.value = false
    await load()
  } catch (error) {
    ElMessage.error(`已成功导入 ${success} 条，后续导入失败`)
  } finally {
    importing.value = false
  }
}

async function save() {
  if (!form.lawName.trim() || !form.articleNo.trim()) {
    ElMessage.warning('请填写法律名称和条号')
    return
  }
  if (form.verified === 1 && !form.sourceUrl.trim()) {
    ElMessage.warning('标记为已核对的法条必须填写官方来源链接')
    return
  }
  if (!isEdit.value && (form.verified !== 1 || !form.sourceUrl.trim())) {
    ElMessage.warning('手工补录也必须核对官方原文，并填写官方来源链接')
    return
  }
  saving.value = true
  try {
    if (isEdit.value) {
      await http.put(`/admin/laws/${form.id}`, form)
      ElMessage.success('法条已更新')
    } else {
      await http.post('/admin/laws', form)
      ElMessage.success('法条已新增')
    }
    dialogVisible.value = false
    await load()
  } catch (error) {
    // 拦截器已提示
  } finally {
    saving.value = false
  }
}

async function remove(row) {
  try {
    await ElMessageBox.confirm(`确定删除「${row.lawName}${row.articleNo}」吗？`, '删除确认', {
      type: 'warning',
      confirmButtonText: '删除',
      cancelButtonText: '取消',
    })
    await http.delete(`/admin/laws/${row.id}`)
    ElMessage.success('已删除')
    await load()
  } catch (error) {
    // 取消或请求失败
  }
}

onMounted(load)
onBeforeUnmount(stopAiTimer)
</script>

<template>
  <div>
    <div class="page-header">
      <div>
        <h2 class="page-title">法条库</h2>
        <p class="page-subtitle">AI 检索候选条文，核对官方原文后入库，确保每条法条都有依据</p>
      </div>
      <div class="header-actions">
        <el-button type="primary" @click="openAiSearch">新增法条</el-button>
      </div>
    </div>

    <el-card shadow="never">
      <div class="toolbar">
        <el-input
          v-model="keyword"
          placeholder="搜索法律名称、条号、关键词或原文"
          clearable
          style="width: 360px"
          @keyup.enter="load"
        />
        <el-button @click="load">搜索</el-button>
      </div>

      <el-table v-loading="loading" :data="laws" stripe>
        <el-table-column prop="id" label="ID" width="70" />
        <el-table-column prop="lawName" label="法律名称" min-width="230" />
        <el-table-column prop="articleNo" label="条号" width="120" />
        <el-table-column prop="keywords" label="关键词" min-width="160" />
        <el-table-column prop="content" label="条文原文" min-width="300" show-overflow-tooltip />
        <el-table-column prop="effectiveDate" label="生效时间" width="110" />
        <el-table-column label="依据" width="100">
          <template #default="{ row }">
            <a v-if="row.sourceUrl" :href="row.sourceUrl" target="_blank" rel="noopener">官方来源</a>
            <span v-else class="muted">未填写</span>
          </template>
        </el-table-column>
        <el-table-column label="核对" width="90">
          <template #default="{ row }">
            <el-tag :type="row.verified === 1 ? 'success' : 'info'" size="small">
              {{ row.verified === 1 ? '已核对' : '待核对' }}
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column label="状态" width="80">
          <template #default="{ row }">
            <el-tag :type="row.status === 1 ? 'success' : 'info'" size="small">
              {{ row.status === 1 ? '启用' : '停用' }}
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column label="操作" width="150" fixed="right">
          <template #default="{ row }">
            <el-button type="primary" link @click="openEdit(row)">编辑</el-button>
            <el-button type="danger" link @click="remove(row)">删除</el-button>
          </template>
        </el-table-column>
      </el-table>
    </el-card>

    <el-dialog
      v-model="aiDialogVisible"
      title="新增法条"
      width="min(980px, 96vw)"
      destroy-on-close
      :close-on-click-modal="false"
    >
      <el-alert
        type="warning"
        :closable="false"
        title="AI 只负责定位条文，可能出错。必须先到国家法律法规数据库核对法律名称、条号和原文，再勾选确认导入。"
      >
        <p>官方链接会打开对应法律的详情页；官方页面用 OFD 阅读器展示全文，暂不支持按条号定位，请在页内查找条号。</p>
      </el-alert>

      <el-form label-width="90px" class="ai-form">
        <el-form-item label="关键词" required>
          <el-checkbox-group v-model="selectedKeywords" class="keyword-group">
            <el-checkbox-button v-for="item in KEYWORD_OPTIONS" :key="item" :label="item">
              {{ item }}
            </el-checkbox-button>
          </el-checkbox-group>
          <el-input
            v-model="extraKeywords"
            placeholder="补充关键词，多个用英文逗号分隔"
            style="margin-top: 10px"
          />
        </el-form-item>
      </el-form>

      <div class="ai-search-row">
        <el-button type="primary" :loading="aiSearching" @click="runAiSearch">开始 AI 检索</el-button>
        <span class="field-hint">当前关键词：{{ keywordText || '未选择' }}</span>
      </div>

      <div v-if="aiStatus !== 'idle'" class="ai-progress">
        <div class="ai-progress-head">
          <el-tag
            :type="aiStatus === 'done' ? 'success' : aiStatus === 'error' ? 'danger' : 'primary'"
            size="small"
          >
            {{ aiStatus === 'searching' ? '检索中' : aiStatus === 'done' ? '已完成' : '失败' }}
          </el-tag>
          <strong>{{ aiMessage }}</strong>
          <span v-if="aiStatus === 'searching'" class="field-hint">已用时 {{ aiElapsed }} 秒</span>
        </div>
        <el-progress
          :percentage="aiProgress"
          :status="progressStatus"
          :stroke-width="8"
          :show-text="false"
        />
        <div class="ai-progress-keywords">本次关键词：{{ keywordText || '未选择' }}</div>
      </div>

      <div v-if="aiSearching" class="ai-skeleton">
        <el-skeleton :rows="3" animated />
      </div>

      <div v-if="aiCandidates.length" class="candidate-toolbar">
        <el-checkbox v-model="selectAll">全选可用候选</el-checkbox>
        <span class="field-hint">共 {{ aiCandidates.length }} 条，已选 {{ selectedCandidates.length }} 条</span>
      </div>

      <div v-for="item in aiCandidates" :key="candidateKey(item)" class="candidate-card"
           :class="{ 'is-duplicate': item.duplicate }">
        <el-checkbox
          :model-value="selectedCandidateKeys.includes(candidateKey(item))"
          :disabled="item.duplicate"
          @change="value => toggleCandidate(item, value)"
        />
        <div class="candidate-body">
          <div class="candidate-title">
            <strong>{{ item.lawName }} {{ item.articleNo }}</strong>
            <el-tag size="small" :type="confidenceType(item.confidence)">
              置信度 {{ confidenceLabel(item.confidence) }}
            </el-tag>
            <el-tag v-if="item.duplicate" size="small" type="info">库中已存在</el-tag>
          </div>
          <div class="candidate-content">{{ item.content }}</div>
          <div class="candidate-meta">
            <span>生效：{{ item.effectiveDate || '待核对' }}</span>
            <span>关键词：{{ item.keywords }}</span>
            <span v-if="item.reason">AI 依据：{{ item.reason }}</span>
          </div>
          <div class="candidate-links">
            <a :href="item.sourceUrl" target="_blank" rel="noopener">{{ officialLinkLabel(item.sourceUrl) }}</a>
            <el-tooltip v-if="item.duplicate" :content="item.existingContent || '库中已有该法条'">
              <span class="dup-link">查看库中已有内容</span>
            </el-tooltip>
          </div>
        </div>
      </div>

      <el-empty
        v-if="aiSearched && !aiSearching && !aiCandidates.length && aiStatus !== 'error'"
        description="没有返回候选法条，请换关键词重试"
      />

      <div v-if="selectedCandidates.length" class="verify-row">
        <el-checkbox v-model="verifiedConfirmed">
          我已通过国家法律法规数据库核对所选条文的名称、条号和原文
        </el-checkbox>
      </div>

      <template #footer>
        <el-button @click="aiDialogVisible = false">取消</el-button>
        <el-button
          type="primary"
          :loading="importing"
          :disabled="!selectedCandidates.length || !verifiedConfirmed"
          @click="importSelected"
        >
          导入所选法条
        </el-button>
      </template>
    </el-dialog>

    <el-dialog
      v-model="dialogVisible"
      :title="isEdit ? '编辑法条' : '手工补录法条'"
      width="720px"
      destroy-on-close
    >
      <el-form label-width="100px">
        <el-form-item label="法律名称" required>
          <el-input v-model="form.lawName" placeholder="例如：《中华人民共和国民法典》" />
        </el-form-item>
        <el-form-item label="条号" required>
          <el-input v-model="form.articleNo" placeholder="例如：第五百八十五条" />
        </el-form-item>
        <el-form-item label="条文原文">
          <el-input v-model="form.content" type="textarea" :rows="6" />
        </el-form-item>
        <el-form-item label="关键词">
          <el-input v-model="form.keywords" placeholder="多个关键词用英文逗号分隔" />
        </el-form-item>
        <el-form-item label="生效时间">
          <el-input v-model="form.effectiveDate" placeholder="例如：2021-01-01" />
        </el-form-item>
        <el-form-item label="官方来源">
          <el-input v-model="form.sourceUrl" placeholder="例如：https://flk.npc.gov.cn/" />
          <div class="field-hint">必须填写政府或法院官方网站链接，便于核对原文。</div>
        </el-form-item>
        <el-form-item label="核对状态">
          <el-switch v-model="form.verified" :active-value="1" :inactive-value="0" active-text="已核对" inactive-text="待核对" />
        </el-form-item>
        <el-form-item label="状态">
          <el-switch v-model="form.status" :active-value="1" :inactive-value="0" />
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button @click="dialogVisible = false">取消</el-button>
        <el-button type="primary" :loading="saving" @click="save">保存</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<style scoped>
.header-actions { display: flex; flex-wrap: wrap; gap: 10px; }
.ai-form { margin-top: 16px; }
.keyword-group { display: flex; flex-wrap: wrap; gap: 6px; }
.keyword-group :deep(.el-checkbox-button) { margin-right: 0; }
.ai-search-row { display: flex; flex-wrap: wrap; align-items: center; gap: 12px; margin: 6px 0 14px; }
.ai-progress { margin: 4px 0 14px; padding: 12px 14px; border-radius: 10px; background: var(--el-fill-color-light); }
.ai-progress-head { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; margin-bottom: 10px; }
.ai-progress-keywords { margin-top: 8px; color: var(--el-text-color-secondary); font-size: 12px; }
.ai-skeleton { margin: 8px 0 14px; padding: 12px; border: 1px solid var(--el-border-color); border-radius: 8px; }
.field-hint { color: var(--el-text-color-secondary); font-size: 12px; line-height: 1.6; }
.candidate-toolbar { display: flex; flex-wrap: wrap; justify-content: space-between; align-items: center; gap: 10px; margin: 10px 0; }
.candidate-card { display: flex; gap: 12px; padding: 14px; margin-bottom: 12px; border: 1px solid var(--el-border-color); border-radius: 8px; }
.candidate-card.is-duplicate { background: var(--el-fill-color-light); }
.candidate-body { flex: 1; min-width: 0; }
.candidate-title { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; }
.candidate-content { margin: 8px 0; line-height: 1.75; color: var(--el-text-color-regular); white-space: pre-wrap; }
.candidate-meta { display: flex; flex-wrap: wrap; gap: 14px; color: var(--el-text-color-secondary); font-size: 12px; line-height: 1.7; }
.candidate-links { display: flex; flex-wrap: wrap; gap: 14px; margin-top: 8px; font-size: 12px; }
.candidate-links a { color: var(--el-color-primary); text-decoration: none; }
.dup-link { color: var(--el-text-color-secondary); cursor: help; }
.verify-row { margin-top: 8px; padding: 10px 12px; border-radius: 8px; background: var(--el-color-warning-light-9); }
.muted { color: var(--el-text-color-secondary); }
</style>

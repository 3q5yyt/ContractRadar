<script setup>
import { onMounted, reactive, ref } from 'vue'
import { ElMessage, ElMessageBox } from 'element-plus'
import http from '../api/http'

const loading = ref(false)
const saving = ref(false)
const keyword = ref('')
const templates = ref([])
const dialogVisible = ref(false)
const isEdit = ref(false)
const structuredMode = ref(false)
const sections = ref([])
const legacyRecord = ref(false)
const selectedTypeName = ref('')
const placeholders = ['{{contractName}}', '{{parties}}', '{{address}}', '{{signedDate}}']
const limits = { sections: 30, title: 120, keywords: 500, content: 5000, json: 100000, category: 64 }
const form = reactive({ id: null, name: '', category: '', content: '', status: 1, templateJson: null })

function placeholderError(text) {
  const tokens = text.match(/\{\{[^{}]*\}\}/g) || []
  if (tokens.some(token => !placeholders.includes(token))) return true
  const remainder = text.replace(/\{\{[^{}]*\}\}/g, '')
  return remainder.includes('{{') || remainder.includes('}}')
}

function validateSections(items) {
  if (!Array.isArray(items) || !items.length || items.length > limits.sections) {
    return `请配置 1–${limits.sections} 个章节`
  }
  for (const [index, section] of items.entries()) {
    const prefix = `第 ${index + 1} 个章节：`
    if (!section || typeof section.title !== 'string' || typeof section.keywords !== 'string' ||
        (section.content !== undefined && typeof section.content !== 'string')) return `${prefix}字段格式不正确`
    if (!section.title.trim() || !section.keywords.trim()) return `${prefix}标题和匹配关键词均为必填，不能保存空白章节`
    if (section.title.length > limits.title || section.keywords.length > limits.keywords ||
        (section.content || '').length > limits.content) return `${prefix}文字超出长度限制`
    if (section.keywords.split(/[,，]/).some(word => !word.trim())) return `${prefix}请用逗号分隔非空关键词，不要使用连续或首尾逗号`
    if ([section.title, section.keywords, section.content || ''].some(placeholderError)) {
      return `${prefix}仅支持列出的四种占位符，请检查拼写与双花括号`
    }
  }
  if (JSON.stringify({ sections: items }).length > limits.json) return '结构模板总长度不能超过 100,000 个字符'
  return ''
}

function parseStructure(value) {
  if (typeof value !== 'string' || !value.trim() || value.length > limits.json) return null
  try {
    const parsed = JSON.parse(value)
    if (!parsed || validateSections(parsed.sections)) return null
    return parsed.sections.map(section => ({ title: section.title, keywords: section.keywords, content: section.content || '' }))
  } catch {
    return null
  }
}

function formatTime(value) {
  return value ? String(value).replace('T', ' ').slice(0, 16) : '-'
}

async function load() {
  loading.value = true
  try {
    const rows = await http.get('/admin/templates', { params: { keyword: keyword.value || undefined } })
    templates.value = rows.map(row => ({ ...row, exportReady: !!parseStructure(row.templateJson) }))
  } catch (error) {
    // 拦截器已提示
  } finally {
    loading.value = false
  }
}

const BASE_SECTIONS = [
  { title: '租金与押金', keywords: '租金,押金,支付,费用' },
  { title: '违约金与赔偿', keywords: '违约金,违约,赔偿' },
  { title: '维修责任', keywords: '维修,损坏,设施' },
  { title: '转租与退租', keywords: '转租,退租,转借,返还' },
  { title: '提前解约', keywords: '解约,解除,提前' },
  { title: '免责与争议', keywords: '免责,争议,法院,管辖,仲裁' },
  { title: '居住安宁', keywords: '居住,安宁,噪音,扰民' },
]

const TEMPLATE_TYPES = [
  { label: '整租住宅', category: '住宅租赁', name: '整租住宅合同（结构模板）', extras: [] },
  {
    label: '合租住宅', category: '住宅租赁', name: '合租住宅合同（结构模板）',
    extras: [
      { title: '公共区域与费用分摊', keywords: '公共区域,水电,燃气,物业,分摊' },
      { title: '室友与居住规则', keywords: '室友,合租,卫生,噪音,访客' },
    ],
  },
  {
    label: '学区房/陪读房', category: '住宅租赁', name: '学区房租赁合同（结构模板）',
    extras: [{ title: '学位与户籍约定', keywords: '学位,户籍,学区,入学' }],
  },
  {
    label: '农村自建房', category: '住宅租赁', name: '农村自建房租赁合同（结构模板）',
    extras: [{ title: '房屋权属与安全', keywords: '宅基地,自建房,权属,安全' }],
  },
  {
    label: '员工宿舍/单位公房', category: '住宅租赁', name: '员工宿舍租赁合同（结构模板）',
    extras: [{ title: '宿舍管理制度', keywords: '宿舍,管理,作息,门禁' }],
  },
  {
    label: '长租公寓', category: '公寓租赁', name: '长租公寓合同（结构模板）',
    extras: [{ title: '服务费与家具清单', keywords: '服务费,管理费,家具,家电,清单' }],
  },
  {
    label: '短租/日租公寓', category: '公寓租赁', name: '短租公寓合同（结构模板）',
    extras: [{ title: '清洁费与入住退房', keywords: '清洁费,服务费,入住,退房,验收' }],
  },
  {
    label: '民宿/平台房源', category: '公寓租赁', name: '民宿短租合同（结构模板）',
    extras: [{ title: '平台规则与押金', keywords: '平台,民宿,押金,退订,清洁' }],
  },
  {
    label: '商住两用', category: '公寓租赁', name: '商住两用租赁合同（结构模板）',
    extras: [{ title: '居住与经营限制', keywords: '商住,经营,办公,居住,限制' }],
  },
  {
    label: '二房东转租', category: '转租', name: '二房东转租合同（结构模板）',
    extras: [{ title: '产权人同意与转租授权', keywords: '产权人,房东,同意,转租,授权' }],
  },
  {
    label: '车位/车库', category: '车位仓储', name: '车位租赁合同（结构模板）',
    extras: [{ title: '车位编号与管理费', keywords: '车位,车库,编号,管理费,通行' }],
  },
  {
    label: '储藏室/地下室', category: '车位仓储', name: '储藏室租赁合同（结构模板）',
    extras: [{ title: '物品保管与安全', keywords: '储藏室,地下室,保管,防火,防潮' }],
  },
  {
    label: '商铺/门面', category: '商业租赁', name: '商铺租赁合同（结构模板）',
    extras: [
      { title: '转让费与进场费', keywords: '转让费,进场费,押金,租金' },
      { title: '装修与免租期', keywords: '装修,免租期,改造,恢复原状' },
      { title: '经营用途', keywords: '经营,用途,营业,证照' },
    ],
  },
  {
    label: '写字楼/办公室', category: '商业租赁', name: '写字楼租赁合同（结构模板）',
    extras: [
      { title: '物业与空调费用', keywords: '物业,空调,水电,公共区域' },
      { title: '工位与办公用途', keywords: '工位,办公室,办公,用途' },
    ],
  },
  {
    label: '厂房/仓库', category: '商业租赁', name: '厂房仓库租赁合同（结构模板）',
    extras: [
      { title: '消防与安全生产', keywords: '消防,安全,生产,责任' },
      { title: '货物保管与装卸', keywords: '货物,保管,装卸,仓储' },
    ],
  },
]

function findTypeByName(name) {
  return TEMPLATE_TYPES.find(type => type.name === name) || null
}

function sectionsForType(type) {
  const extras = type && type.extras ? type.extras : []
  return [...BASE_SECTIONS, ...extras].map(section => ({
    title: section.title,
    keywords: section.keywords,
    content: '',
  }))
}

function recommendedSections() {
  return sectionsForType(findTypeByName(selectedTypeName.value))
}

function applyRecommendedSections() {
  const type = findTypeByName(selectedTypeName.value)
  if (!type) {
    ElMessage.warning('请先选择模板类型')
    return
  }
  const apply = () => {
    form.name = type.name
    form.category = type.category
    structuredMode.value = true
    sections.value = sectionsForType(type)
  }
  if (!sections.value.length) {
    apply()
    return
  }
  ElMessageBox.confirm('将用该类型的推荐结构替换当前章节，是否继续？', '使用推荐结构', {
    type: 'warning',
    confirmButtonText: '替换',
    cancelButtonText: '取消',
  }).then(apply).catch(() => {})
}

function onTypeChange(name) {
  const type = findTypeByName(name)
  if (!type) return
  const previousTypeName = findTypeByName(form.name)?.name || ''
  const apply = () => {
    form.name = type.name
    form.category = type.category
    form.content = ''
    structuredMode.value = true
    sections.value = sectionsForType(type)
  }
  if (sections.value.length && structuredMode.value) {
    ElMessageBox.confirm('切换类型会替换当前章节，是否继续？', '切换模板类型', {
      type: 'warning',
      confirmButtonText: '替换',
      cancelButtonText: '取消',
    }).then(apply).catch(() => {
      selectedTypeName.value = previousTypeName
    })
  } else {
    apply()
  }
}

function toggleStructure(enabled) {
  if (enabled && !sections.value.length) sections.value = recommendedSections()
}

function openCreate() {
  isEdit.value = false
  Object.assign(form, { id: null, name: '', category: '', content: '', status: 1, templateJson: null })
  selectedTypeName.value = ''
  legacyRecord.value = false
  structuredMode.value = false
  sections.value = []
  dialogVisible.value = true
}

function openEdit(row) {
  isEdit.value = true
  Object.assign(form, {
    id: row.id, name: row.name || '', category: row.category || '', content: row.content || '',
    status: row.status, templateJson: row.templateJson ?? null,
  })
  const matched = findTypeByName(row.name)
  selectedTypeName.value = matched ? matched.name : ''
  if (matched) {
    form.name = matched.name
    form.category = matched.category
  }
  const parsed = parseStructure(row.templateJson)
  legacyRecord.value = !parsed
  structuredMode.value = !!parsed
  sections.value = parsed || []
  dialogVisible.value = true
}

function addSection() {
  if (sections.value.length < limits.sections) sections.value.push({ title: '', keywords: '', content: '' })
}

function moveSection(index, direction) {
  const target = index + direction
  if (target < 0 || target >= sections.value.length) return
  const [section] = sections.value.splice(index, 1)
  sections.value.splice(target, 0, section)
}

async function save() {
  if (saving.value) return
  if (selectedTypeName.value) {
    const type = findTypeByName(selectedTypeName.value)
    if (type) {
      form.name = type.name
      form.category = type.category
    }
  } else if (!isEdit.value) {
    ElMessage.warning('请选择模板类型')
    return
  }
  if (!isEdit.value && !structuredMode.value) {
    ElMessage.warning('新模板请启用导出结构后再保存')
    return
  }
  const duplicate = templates.value.find(item => item.name === form.name && item.id !== form.id)
  if (duplicate) {
    ElMessage.warning('该类型已有模板，请直接编辑现有模板')
    return
  }
  if (!form.name.trim() || form.name.length > 100 || form.category.length > limits.category) {
    ElMessage.warning(`模板名称或分类不合法（名称最多 100 字，分类最多 ${limits.category} 字）`)
    return
  }
  let serialized = null
  if (structuredMode.value) {
    const error = validateSections(sections.value)
    if (error) {
      ElMessage.warning(error)
      return
    }
    serialized = JSON.stringify({ sections: sections.value.map(section => ({
      title: section.title.trim(),
      keywords: section.keywords.split(/[,，]/).map(word => word.trim()).join(','),
      ...(section.content.trim() ? { content: section.content.trim() } : {}),
    })) })
    if (serialized.length > limits.json) {
      ElMessage.warning('结构模板总长度不能超过 100,000 个字符')
      return
    }
  }
  saving.value = true
  try {
    if (!structuredMode.value && parseStructure(form.templateJson)) {
      await ElMessageBox.confirm('保存后将移除导出结构，该模板不再可供修订 PDF 导出选择；旧版正文不会改变。', '停用导出结构', {
        type: 'warning', confirmButtonText: '确认移除结构', cancelButtonText: '返回修改',
      })
    }
    form.templateJson = serialized
    const payload = { ...form }
    if (isEdit.value) await http.put(`/admin/templates/${form.id}`, payload)
    else await http.post('/admin/templates', payload)
    ElMessage.success(isEdit.value ? '模板已更新' : '模板已新增')
    dialogVisible.value = false
    await load()
  } catch (error) {
    // 取消确认或请求失败；请求错误由拦截器提示
  } finally {
    saving.value = false
  }
}

async function remove(row) {
  try {
    await ElMessageBox.confirm(`确定删除模板「${row.name}」吗？`, '删除确认', {
      type: 'warning', confirmButtonText: '删除', cancelButtonText: '取消',
    })
    await http.delete(`/admin/templates/${row.id}`)
    ElMessage.success('已删除')
    await load()
  } catch (error) {
    // 取消或请求失败
  }
}

onMounted(load)
</script>

<template>
  <div>
    <div class="page-header">
      <div>
        <h2 class="page-title">合同模板</h2>
        <p class="page-subtitle">维护条款分组与顺序，供用户导出修订 PDF 时选择；旧版正文独立保留</p>
      </div>
      <el-button type="primary" @click="openCreate">新增模板</el-button>
    </div>

    <el-card shadow="never">
      <div class="toolbar template-toolbar">
        <el-input v-model="keyword" placeholder="搜索模板名称或分类" clearable @keyup.enter="load" />
        <el-button @click="load">搜索</el-button>
      </div>
      <el-table v-loading="loading" :data="templates" stripe>
        <el-table-column prop="id" label="ID" width="70" />
        <el-table-column prop="name" label="模板名称" min-width="220" />
        <el-table-column prop="category" label="分类" width="120" />
        <el-table-column label="导出模板类型" min-width="235">
          <template #default="{ row }">
            <el-tag :type="row.exportReady ? 'success' : 'info'" size="small">
              {{ row.exportReady ? '结构模板' : '旧版 / 无有效结构' }}
            </el-tag>
            <div class="field-hint">{{ !row.exportReady ? '旧版不可选用于导出，需主动升级' : row.status === 1 ? '可供修订 PDF 导出选择' : '已停用，不可选用于导出' }}</div>
          </template>
        </el-table-column>
        <el-table-column label="状态" width="100">
          <template #default="{ row }">
            <el-tag :type="row.status === 1 ? 'success' : 'info'" size="small">{{ row.status === 1 ? '启用' : '停用' }}</el-tag>
          </template>
        </el-table-column>
        <el-table-column label="更新时间" width="170">
          <template #default="{ row }">{{ formatTime(row.updatedAt) }}</template>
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
      v-model="dialogVisible"
      :title="isEdit ? '编辑合同模板' : '新增合同模板'"
      width="min(920px, 96vw)"
      top="4vh"
      destroy-on-close
      :close-on-click-modal="false"
      :close-on-press-escape="!saving"
      :show-close="!saving"
    >
      <el-form label-position="top" :disabled="saving" class="template-form">
        <el-form-item label="模板类型" required>
          <el-select
            v-model="selectedTypeName"
            filterable
            placeholder="请选择租房合同类型"
            style="width: 100%"
            @change="onTypeChange"
          >
            <el-option
              v-for="type in TEMPLATE_TYPES"
              :key="type.name"
              :label="`${type.label}（${type.category}）`"
              :value="type.name"
            />
          </el-select>
          <div class="field-hint">选择后自动生成模板名称、分类和推荐章节；每个类型只允许一个模板。</div>
        </el-form-item>
        <el-form-item v-if="isEdit && !selectedTypeName" label="模板名称（历史/自定义模板）">
          <el-input :model-value="form.name" readonly />
          <div class="field-hint">该模板不在 15 类预设中，名称保持只读；可选择上方类型进行归类，或直接编辑下方章节。</div>
        </el-form-item>
        <div v-if="form.name" class="type-summary">
          <span>将保存为：<strong>{{ form.name }}</strong></span>
          <span>分类：{{ form.category || '未分类' }}</span>
        </div>
        <el-form-item label="导出结构（用于修订版合同 PDF）">
          <el-switch v-model="structuredMode" active-text="启用导出结构" @change="toggleStructure" />
          <div class="field-hint">选择类型后会自动启用并填入该类型的推荐章节；关闭则保存为旧版模板，客户端导出时不可选。</div>
        </el-form-item>
        <el-alert v-if="legacyRecord && !structuredMode" title="旧版记录：未加载有效章节结构，原正文保持不变。" type="info" :closable="false" />
        <div v-if="structuredMode" class="structure-editor">
          <div class="section-toolbar">
            <strong>章节（{{ sections.length }} / {{ limits.sections }}）</strong>
            <div class="section-actions">
              <el-button type="primary" plain :disabled="!selectedTypeName" @click="applyRecommendedSections">使用推荐结构</el-button>
              <el-button :disabled="sections.length >= limits.sections" @click="addSection">添加章节</el-button>
            </div>
          </div>
          <div v-if="!sections.length" class="field-hint">尚无章节，请添加至少一个章节后保存。</div>
          <div v-for="(section, index) in sections" :key="index" class="section-card">
            <div class="section-toolbar">
              <strong>章节 {{ index + 1 }}</strong>
              <div class="section-actions">
                <el-button size="small" :disabled="index === 0" :aria-label="`上移章节 ${index + 1}`" @click="moveSection(index, -1)">上移</el-button>
                <el-button size="small" :disabled="index === sections.length - 1" :aria-label="`下移章节 ${index + 1}`" @click="moveSection(index, 1)">下移</el-button>
                <el-button size="small" type="danger" plain :aria-label="`删除章节 ${index + 1}`" @click="sections.splice(index, 1)">删除</el-button>
              </div>
            </div>
            <el-form-item label="章节标题" required>
              <el-input v-model="section.title" :maxlength="limits.title" show-word-limit placeholder="例如：合同基本信息" />
            </el-form-item>
            <el-form-item label="匹配原条款标题的关键词（逗号分隔）" required>
              <el-input v-model="section.keywords" type="textarea" :rows="2" :maxlength="limits.keywords" show-word-limit placeholder="例如：合同信息,当事人" />
            </el-form-item>
          </div>
        </div>
        <el-form-item label="状态" class="status-field">
          <el-switch v-model="form.status" :active-value="1" :inactive-value="0" active-text="启用" inactive-text="停用" />
        </el-form-item>
      </el-form>
      <template #footer>
        <el-button :disabled="saving" @click="dialogVisible = false">取消</el-button>
        <el-button type="primary" :loading="saving" @click="save">保存</el-button>
      </template>
    </el-dialog>
  </div>
</template>

<style scoped>
.template-toolbar { flex-wrap: wrap; }
.template-toolbar .el-input { width: min(320px, 100%); }
.template-form { overflow-wrap: anywhere; }
.field-hint { width: 100%; color: var(--el-text-color-secondary); font-size: 12px; line-height: 1.6; margin-top: 6px; }
.type-summary { display: flex; flex-wrap: wrap; gap: 8px 18px; margin: 2px 0 18px; padding: 10px 12px; border-radius: 8px; background: var(--el-fill-color-light); font-size: 13px; color: var(--el-text-color-regular); }
.type-summary strong { color: var(--el-color-primary); }
.structure-editor { margin-top: 16px; }
.structure-editor p { margin: 6px 0; }
.section-toolbar { display: flex; align-items: center; justify-content: space-between; gap: 12px; flex-wrap: wrap; margin-bottom: 14px; }
.section-actions { display: flex; flex-wrap: wrap; gap: 6px; }
.section-actions .el-button { margin-left: 0; }
.section-card { padding: 16px; margin-bottom: 14px; border: 1px solid var(--el-border-color); border-radius: 8px; background: var(--el-fill-color-blank); }
.section-card .el-form-item:last-child { margin-bottom: 0; }
.status-field { margin-top: 20px; }
@media (max-width: 600px) {
  .section-card { padding: 12px; }
  .section-toolbar { align-items: flex-start; }
}
</style>

<script setup>
import { onMounted, reactive, ref } from 'vue'
import { ElMessage, ElMessageBox } from 'element-plus'
import http from '../api/http'

const loading = ref(false)
const saving = ref(false)
const keyword = ref('')
const levelFilter = ref('')
const rules = ref([])
const dialogVisible = ref(false)
const isEdit = ref(false)
const form = reactive({
  id: null,
  riskType: '',
  keywords: '',
  level: 'medium',
  explanation: '',
  suggestion: '',
  status: 1,
})
const selectedRiskType = ref('')

const RISK_PRESETS = [
  {
    riskType: '押金与租金',
    keywords: '押金,不退,折旧费,涨租',
    level: 'high',
    explanation: '押金应优先抵扣实际损失，不能一律没收；单方涨租也应双方协商。',
    suggestion: '改为押金在扣除实际损失后返还，租期内租金保持不变。',
  },
  {
    riskType: '违约金',
    keywords: '违约金,两个月租金,滞纳金',
    level: 'high',
    explanation: '押金不退再加两个月租金可能构成双重惩罚，违约金应与实际损失匹配。',
    suggestion: '违约金调整为一个月租金，滞纳金降到合理比例。',
  },
  {
    riskType: '维修责任',
    keywords: '维修,设施,水管,电路',
    level: 'high',
    explanation: '房屋主体结构和自然损耗通常由出租人维修，不能全部转嫁给承租人。',
    suggestion: '区分自然损耗与人为损坏，前者由房东承担。',
  },
  {
    riskType: '转租与退租',
    keywords: '转租,转借,押金不退',
    level: 'medium',
    explanation: '转租需经房东同意，但押金全部不退作为后果过重。',
    suggestion: '未经同意转租可解除合同，押金按实际损失结算。',
  },
  {
    riskType: '提前解约',
    keywords: '提前解约,无责解约,卖房',
    level: 'high',
    explanation: '房东可无责解约而承租人高额赔偿，权利义务不对等。',
    suggestion: '双方对等：提前 30 天通知，各承担一个月租金违约金。',
  },
  {
    riskType: '免责与争议',
    keywords: '免责,安全事故,管辖,法院',
    level: 'medium',
    explanation: '造成人身损害的免责条款可能无效；管辖约定应便于双方维权。',
    suggestion: '按过错划分安全责任，争议由房屋所在地法院管辖。',
  },
  {
    riskType: '居住安宁',
    keywords: '噪音,扰民,作息,居住安宁',
    level: 'low',
    explanation: '夜间噪音、作息限制等约定不清可能影响正常居住，建议明确安静时段和违约责任。',
    suggestion: '明确 22:00 至次日 7:00 的安静要求，约定合理提醒和整改期限。',
  },
]

const levelOptions = [
  { label: '高风险', value: 'high' },
  { label: '中风险', value: 'medium' },
  { label: '低风险', value: 'low' },
]

function levelLabel(level) {
  return levelOptions.find((item) => item.value === level)?.label || level
}

function levelTagType(level) {
  if (level === 'high') return 'danger'
  if (level === 'medium') return 'warning'
  return 'success'
}

function formatTime(value) {
  if (!value) return '-'
  return String(value).replace('T', ' ').slice(0, 16)
}

async function load() {
  loading.value = true
  try {
    rules.value = await http.get('/admin/risk-rules', {
      params: {
        keyword: keyword.value || undefined,
        level: levelFilter.value || undefined,
      },
    })
  } catch (error) {
    // 拦截器已提示
  } finally {
    loading.value = false
  }
}

function resetForm() {
  form.id = null
  form.riskType = ''
  form.keywords = ''
  form.level = 'medium'
  form.explanation = ''
  form.suggestion = ''
  form.status = 1
  selectedRiskType.value = ''
}

function openCreate() {
  isEdit.value = false
  resetForm()
  dialogVisible.value = true
}

function openEdit(row) {
  isEdit.value = true
  Object.assign(form, row)
  selectedRiskType.value = RISK_PRESETS.some(preset => preset.riskType === row.riskType)
    ? row.riskType
    : '__custom__'
  dialogVisible.value = true
}

function onRiskTypeChange(value) {
  if (value === '__custom__') {
    form.riskType = ''
    return
  }
  const preset = RISK_PRESETS.find(item => item.riskType === value)
  if (!preset) return
  form.riskType = preset.riskType
  form.keywords = preset.keywords
  form.level = preset.level
  form.explanation = preset.explanation
  form.suggestion = preset.suggestion
}

async function save() {
  if (selectedRiskType.value === '__custom__') {
    if (!form.riskType.trim()) {
      ElMessage.warning('请输入自定义风险类型')
      return
    }
  } else if (selectedRiskType.value) {
    form.riskType = selectedRiskType.value
  } else {
    ElMessage.warning('请选择风险类型')
    return
  }
  saving.value = true
  try {
    if (isEdit.value) {
      await http.put(`/admin/risk-rules/${form.id}`, form)
      ElMessage.success('风险规则已更新')
    } else {
      await http.post('/admin/risk-rules', form)
      ElMessage.success('风险规则已新增')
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
    await ElMessageBox.confirm(`确定删除风险规则「${row.riskType}」吗？`, '删除确认', {
      type: 'warning',
      confirmButtonText: '删除',
      cancelButtonText: '取消',
    })
    await http.delete(`/admin/risk-rules/${row.id}`)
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
        <h2 class="page-title">风险规则</h2>
        <p class="page-subtitle">配置风险类型、关键词、等级、解释和修改建议</p>
      </div>
      <el-button type="primary" @click="openCreate">新增规则</el-button>
    </div>

    <el-card shadow="never">
      <div class="toolbar">
        <el-input
          v-model="keyword"
          placeholder="搜索风险类型或关键词"
          clearable
          style="width: 300px"
          @keyup.enter="load"
        />
        <el-select v-model="levelFilter" placeholder="风险等级" clearable style="width: 140px">
          <el-option v-for="item in levelOptions" :key="item.value" :label="item.label" :value="item.value" />
        </el-select>
        <el-button @click="load">搜索</el-button>
      </div>

      <el-table v-loading="loading" :data="rules" stripe>
        <el-table-column prop="id" label="ID" width="70" />
        <el-table-column prop="riskType" label="风险类型" width="140" />
        <el-table-column prop="keywords" label="触发关键词" min-width="220" />
        <el-table-column label="等级" width="100">
          <template #default="{ row }">
            <el-tag :type="levelTagType(row.level)" size="small">
              {{ levelLabel(row.level) }}
            </el-tag>
          </template>
        </el-table-column>
        <el-table-column prop="suggestion" label="修改建议" min-width="260" show-overflow-tooltip />
        <el-table-column label="状态" width="90">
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
      v-model="dialogVisible"
      :title="isEdit ? '编辑风险规则' : '新增风险规则'"
      width="680px"
      destroy-on-close
    >
      <el-form label-width="90px">
        <el-form-item label="风险类型" required>
          <el-select
            v-model="selectedRiskType"
            placeholder="请选择风险类型"
            style="width: 100%"
            @change="onRiskTypeChange"
          >
            <el-option v-for="preset in RISK_PRESETS" :key="preset.riskType" :label="preset.riskType" :value="preset.riskType" />
            <el-option label="其他风险（自定义）" value="__custom__" />
          </el-select>
          <div class="field-hint">选择后自动填充关键词、等级、解释和修改建议，仍可继续修改。</div>
        </el-form-item>
        <el-form-item v-if="selectedRiskType === '__custom__'" label="自定义类型" required>
          <el-input v-model="form.riskType" placeholder="请输入自定义风险类型" />
        </el-form-item>
        <el-form-item label="关键词">
          <el-input v-model="form.keywords" placeholder="多个关键词用英文逗号分隔" />
        </el-form-item>
        <el-form-item label="风险等级">
          <el-select v-model="form.level" style="width: 160px">
            <el-option v-for="item in levelOptions" :key="item.value" :label="item.label" :value="item.value" />
          </el-select>
        </el-form-item>
        <el-form-item label="风险解释">
          <el-input v-model="form.explanation" type="textarea" :rows="4" />
        </el-form-item>
        <el-form-item label="修改建议">
          <el-input v-model="form.suggestion" type="textarea" :rows="4" />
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
.field-hint { width: 100%; color: var(--el-text-color-secondary); font-size: 12px; line-height: 1.6; margin-top: 4px; }
</style>
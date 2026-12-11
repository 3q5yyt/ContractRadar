<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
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
const placeholders = ['{{contractName}}', '{{parties}}', '{{address}}', '{{signedDate}}']
const limits = { sections: 30, title: 120, keywords: 500, content: 5000, json: 100000, category: 64 }
const form = reactive({ id: null, name: '', category: '', content: '', status: 1, templateJson: null })
const hasFallback = computed(() => sections.value.some(section => section.content.trim()))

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

function exampleSections() {
  return [
    { title: '合同基本信息', keywords: '合同信息,当事人', content: '' },
    { title: '权利与义务', keywords: '权利,义务', content: '' },
  ]
}

function toggleStructure(enabled) {
  if (enabled && !sections.value.length) sections.value = exampleSections()
}

function openCreate() {
  isEdit.value = false
  Object.assign(form, { id: null, name: '', category: '', content: '', status: 1, templateJson: null })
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
  if (!form.name.trim() || form.name.length > 100 || form.category.length > limits.category) {
    ElMessage.warning(`请输入模板名称（最多 100 字），分类最多 ${limits.category} 字`)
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
    if (structuredMode.value && hasFallback.value) {
      await ElMessageBox.confirm(
        '章节包含默认草稿：仅在未匹配到原合同条款时作为备用内容，导出前需由用户核对。它不能覆盖用户已接受的修订条款，也不代表已达成约定。确认保留这些草稿？',
        '默认草稿确认',
        { type: 'warning', confirmButtonText: '确认保留草稿', cancelButtonText: '返回修改' },
      )
    }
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
        <el-form-item label="模板名称" required>
          <el-input v-model="form.name" maxlength="100" show-word-limit placeholder="例如：通用条款整理模板" />
        </el-form-item>
        <el-form-item label="分类">
          <el-input v-model="form.category" maxlength="100" placeholder="例如：通用、服务、采购" />
        </el-form-item>
        <el-form-item label="旧版模板正文（独立保留）">
          <el-input v-model="form.content" type="textarea" :rows="4" placeholder="保留原有正文；不会自动转换为章节或覆盖修订条款" />
          <div class="field-hint">启用结构不会替换、清空或自动导入此正文；旧版正文不作为修订 PDF 的替换内容。</div>
        </el-form-item>
        <el-form-item label="导出模板结构">
          <el-switch v-model="structuredMode" active-text="启用导出结构" @change="toggleStructure" />
          <div class="field-hint">关闭时为旧版模板，用户不能在导出修订 PDF 时选择。已有旧版记录需主动开启并保存才升级。</div>
        </el-form-item>
        <el-alert v-if="legacyRecord && !structuredMode" title="旧版记录：未加载有效章节结构，原正文保持不变。" type="info" :closable="false" />
        <div v-if="structuredMode" class="structure-editor">
          <el-alert type="info" :closable="false" title="使用方式：按原条款标题匹配，只分组和调整顺序，不替换用户已接受的修订内容。">
            <p>用户导出修订 PDF 时选择已启用的结构模板。关键词以逗号分隔，用于匹配原合同条款标题；章节按下方顺序输出，未匹配条款仍须保留。请按实际条款调整示例关键词。</p>
            <p>默认草稿可留空，仅作为未匹配章节的备用内容，需用户核对；不得覆盖已接受条款。所有内容均为纯文本，不支持 HTML。</p>
          </el-alert>
          <div class="placeholder-help">
            仅支持占位符：<code v-for="token in placeholders" :key="token">{{ token }}</code>
            <div class="field-hint">分别表示合同名称、当事人、地址、签署日期；不得使用其他双花括号变量。</div>
          </div>
          <div class="section-toolbar">
            <strong>章节（{{ sections.length }} / {{ limits.sections }}）</strong>
            <el-button :disabled="sections.length >= limits.sections" @click="addSection">添加章节</el-button>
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
            <el-form-item label="默认草稿（可选，仅未匹配时备用）">
              <el-input v-model="section.content" type="textarea" :rows="4" :maxlength="limits.content" show-word-limit placeholder="通常留空，以保留原修订条款；如需默认草稿，请填写待用户核对的纯文本" />
            </el-form-item>
          </div>
          <el-alert v-if="hasFallback" title="包含默认草稿：保存前将再次确认，导出前仍需用户核对；不得覆盖已接受的修订条款。" type="warning" :closable="false" />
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
.structure-editor { margin-top: 16px; }
.structure-editor p { margin: 6px 0; }
.placeholder-help { margin: 14px 0; line-height: 1.8; }
.placeholder-help code { display: inline-block; margin: 2px 8px 2px 0; padding: 0 5px; background: var(--el-fill-color-light); border-radius: 4px; }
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

<script setup>
import { computed, onMounted, reactive, ref } from 'vue'
import { ElMessage } from 'element-plus'
import http from '../api/http'

const loading = ref(false)
const saving = ref(false)
const hasApiKey = ref(false)
const apiKeyMasked = ref('')
const keySource = ref('none')
const updatedAt = ref('')

const form = reactive({
  baseUrl: 'https://api.deepseek.com/v1',
  filesUrl: 'https://api.deepseek.com/files',
  model: 'deepseek-chat',
  visionModel: 'deepseek-flash',
  apiKey: '',
})

const sourceText = ref('未配置')
const sourceTag = ref('info')
const updatedText = computed(() => {
  if (!updatedAt.value) return ''
  return updatedAt.value.replace('T', ' ').slice(0, 19)
})

function applySource(source) {
  keySource.value = source || 'none'
  if (source === 'database') {
    sourceText.value = '数据库（已加密）'
    sourceTag.value = 'success'
  } else if (source === 'environment') {
    sourceText.value = '环境变量 DEEPSEEK_API_KEY'
    sourceTag.value = 'warning'
  } else {
    sourceText.value = '未配置'
    sourceTag.value = 'info'
  }
}

async function load() {
  loading.value = true
  try {
    const data = await http.get('/admin/ai-config')
    form.baseUrl = data.baseUrl || ''
    form.filesUrl = data.filesUrl || ''
    form.model = data.model || ''
    form.visionModel = data.visionModel || ''
    form.apiKey = ''
    hasApiKey.value = Boolean(data.hasApiKey)
    apiKeyMasked.value = data.apiKeyMasked || ''
    updatedAt.value = data.updatedAt || ''
    applySource(data.keySource)
  } finally {
    loading.value = false
  }
}

async function save() {
  if (!form.baseUrl.trim() || !form.filesUrl.trim() || !form.model.trim() || !form.visionModel.trim()) {
    ElMessage.warning('请填写完整的 API 地址和模型名称')
    return
  }
  saving.value = true
  try {
    const data = await http.put('/admin/ai-config', {
      baseUrl: form.baseUrl.trim(),
      filesUrl: form.filesUrl.trim(),
      model: form.model.trim(),
      visionModel: form.visionModel.trim(),
      apiKey: form.apiKey.trim(),
    })
    form.apiKey = ''
    hasApiKey.value = Boolean(data.hasApiKey)
    apiKeyMasked.value = data.apiKeyMasked || ''
    updatedAt.value = data.updatedAt || ''
    applySource(data.keySource)
    ElMessage.success('AI 设置已保存')
  } finally {
    saving.value = false
  }
}

onMounted(load)
</script>

<template>
  <div class="ai-settings">
    <el-card shadow="never" class="intro-card">
      <div class="intro-title">AI 服务设置</div>
      <div class="intro-desc">
        API Key 保存在后端数据库，使用服务端密钥加密；网页端只显示掩码，不会回传完整 Key。
        客户端不再保存 Key，所有文本、图片和 PDF 分析都经过后端代理。
      </div>
      <div class="status-row">
        <el-tag :type="hasApiKey ? 'success' : 'info'" effect="dark" class="status-tag">
          {{ hasApiKey ? '已配置 API Key' : '未配置 API Key' }}
        </el-tag>
        <el-tag :type="sourceTag" effect="dark" class="status-tag">{{ sourceText }}</el-tag>
        <span v-if="hasApiKey && apiKeyMasked" class="masked-key">{{ apiKeyMasked }}</span>
        <span v-if="updatedText" class="updated-at">更新时间：{{ updatedText }}</span>
      </div>
    </el-card>

    <el-card shadow="never" class="form-card">
      <el-form label-position="top" :disabled="loading">
        <div class="section-title">服务地址</div>
        <el-row :gutter="16">
          <el-col :span="12">
            <el-form-item label="OpenAI 兼容 API 地址">
              <el-input v-model="form.baseUrl" placeholder="https://api.deepseek.com/v1" />
            </el-form-item>
          </el-col>
          <el-col :span="12">
            <el-form-item label="文件解析地址（Files API）">
              <el-input v-model="form.filesUrl" placeholder="https://api.deepseek.com/files" />
            </el-form-item>
          </el-col>
        </el-row>

        <div class="section-title">模型配置</div>
        <el-row :gutter="16">
          <el-col :span="12">
            <el-form-item label="文本模型">
              <el-input v-model="form.model" placeholder="deepseek-chat" />
            </el-form-item>
          </el-col>
          <el-col :span="12">
            <el-form-item label="视觉 / 文档模型">
              <el-input v-model="form.visionModel" placeholder="deepseek-flash" />
            </el-form-item>
          </el-col>
        </el-row>

        <div class="section-title">API Key</div>
        <el-form-item label="新的 API Key">
          <el-input
            v-model="form.apiKey"
            type="password"
            show-password
            autocomplete="new-password"
            :placeholder="hasApiKey ? '不填写则保留当前 Key' : '请输入 DeepSeek API Key'"
          />
          <div class="field-hint">
            保存后网页端只显示掩码。需要更换 Key 时重新填写并保存。
          </div>
        </el-form-item>

        <div class="actions">
          <el-button type="primary" :loading="saving" @click="save">保存设置</el-button>
          <el-button :disabled="saving" @click="load">重新加载</el-button>
        </div>
      </el-form>
    </el-card>

    <el-alert
      title="安全说明"
      type="info"
      :closable="false"
      show-icon
      description="生产环境请通过 JWT_SECRET 设置独立密钥，不要使用默认演示值。更换 JWT_SECRET 后，原数据库中的 Key 将无法解密，需要重新保存。管理员默认密码为 123456，不提供修改功能。"
    />
  </div>
</template>

<style scoped>
.ai-settings {
  display: flex;
  flex-direction: column;
  gap: 16px;
}

.intro-card,
.form-card {
  border: none;
  border-radius: 14px;
}

.intro-title {
  font-size: 20px;
  font-weight: 700;
  color: #0f172a;
}

.intro-desc {
  margin-top: 8px;
  max-width: 860px;
  font-size: 13px;
  line-height: 1.8;
  color: #64748b;
}

.status-row {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 10px;
  margin-top: 18px;
}

.status-tag {
  height: 28px;
  padding: 0 12px;
  font-size: 12px;
}

.masked-key {
  font-family: ui-monospace, SFMono-Regular, Menlo, monospace;
  font-size: 13px;
  color: #334155;
  background: #f1f5f9;
  border-radius: 6px;
  padding: 4px 8px;
}

.updated-at {
  font-size: 12px;
  color: #94a3b8;
}

.section-title {
  margin: 4px 0 14px;
  font-size: 14px;
  font-weight: 700;
  color: #334155;
}

.section-title:not(:first-child) {
  margin-top: 20px;
}

.field-hint {
  margin-top: 6px;
  font-size: 12px;
  color: #94a3b8;
  line-height: 1.6;
}

.actions {
  display: flex;
  gap: 10px;
  margin-top: 8px;
}

.actions .el-button {
  min-width: 108px;
  border-radius: 8px;
}
</style>

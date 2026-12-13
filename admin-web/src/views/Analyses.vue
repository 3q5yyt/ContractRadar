<script setup>
import { onMounted, ref } from 'vue'
import { ElMessage } from 'element-plus'
import http from '../api/http'

const activeTab = ref('analyses')
const loading = ref(false)
const analyses = ref([])
const feedbacks = ref([])
const detailVisible = ref(false)
const current = ref(null)
const laws = ref([])
const currentResult = ref(null)
const currentContract = ref(null)

function formatTime(value) {
  if (!value) return '-'
  return String(value).replace('T', ' ').slice(0, 16)
}

function scoreTagType(score) {
  if (score >= 70) return 'success'
  if (score >= 40) return 'warning'
  return 'danger'
}

function sourceText(source) {
  return source === 'api' ? 'AI 分析' : '本地分析'
}

function parseJson(value) {
  if (!value) return null
  if (typeof value === 'object') return value
  try {
    return JSON.parse(value)
  } catch (error) {
    return null
  }
}

function riskLevelLabel(level) {
  return { high: '高风险', medium: '中风险', low: '低风险' }[level] || level
}

function riskLevelType(level) {
  if (level === 'high') return 'danger'
  if (level === 'medium') return 'warning'
  return 'success'
}

function categoryColor(score) {
  if (score >= 70) return '#ef4444'
  if (score >= 40) return '#f59e0b'
  return '#10b981'
}

function lawLabel(id) {
  if (!id) return ''
  const key = String(id).replace(/^law/i, '')
  const law = laws.value.find(item => String(item.id) === key)
  return law ? `${law.lawName}${law.articleNo}` : String(id)
}

async function loadAnalyses() {
  analyses.value = await http.get('/admin/analyses')
}

async function loadFeedbacks() {
  feedbacks.value = await http.get('/admin/feedback')
}

async function loadLaws() {
  laws.value = await http.get('/admin/laws')
}

async function loadAll() {
  loading.value = true
  try {
    await Promise.all([loadAnalyses(), loadFeedbacks(), loadLaws()])
  } catch (error) {
    // 拦截器已提示
  } finally {
    loading.value = false
  }
}

function openDetail(row) {
  current.value = row
  currentResult.value = parseJson(row.resultJson)
  currentContract.value = parseJson(row.contractJson)
  detailVisible.value = true
}

async function toggleFeedback(row) {
  try {
    const nextStatus = row.status === 1 ? 0 : 1
    await http.put(`/admin/feedback/${row.id}/status`, { status: nextStatus })
    ElMessage.success(nextStatus === 1 ? '已标记为已处理' : '已标记为未处理')
    await loadFeedbacks()
  } catch (error) {
    // 拦截器已提示
  }
}

onMounted(loadAll)
</script>

<template>
  <div>
    <div class="page-header">
      <div>
        <h2 class="page-title">分析与反馈</h2>
        <p class="page-subtitle">查看用户合同分析记录，跟踪用户反馈和误判情况</p>
      </div>
      <el-button @click="loadAll">刷新</el-button>
    </div>

    <el-card shadow="never">
      <el-tabs v-model="activeTab">
        <el-tab-pane label="分析记录" name="analyses">
          <el-table v-loading="loading" :data="analyses" stripe>
            <el-table-column prop="id" label="ID" width="70" />
            <el-table-column prop="contractName" label="合同名称" min-width="220" />
            <el-table-column prop="userId" label="用户 ID" width="100" />
            <el-table-column label="安全分" width="100">
              <template #default="{ row }">
                <el-tag :type="scoreTagType(row.overallScore)" size="small">
                  {{ row.overallScore }}
                </el-tag>
              </template>
            </el-table-column>
            <el-table-column label="高/中/低" width="120">
              <template #default="{ row }">
                {{ row.highCount }} / {{ row.mediumCount }} / {{ row.lowCount }}
              </template>
            </el-table-column>
            <el-table-column label="来源" width="100">
              <template #default="{ row }">
                <el-tag :type="row.source === 'api' ? 'success' : 'info'" size="small">
                  {{ sourceText(row.source) }}
                </el-tag>
              </template>
            </el-table-column>
            <el-table-column label="分析时间" width="170">
              <template #default="{ row }">{{ formatTime(row.createdAt) }}</template>
            </el-table-column>
            <el-table-column label="操作" width="100" fixed="right">
              <template #default="{ row }">
                <el-button type="primary" link @click="openDetail(row)">查看</el-button>
              </template>
            </el-table-column>
          </el-table>
        </el-tab-pane>

        <el-tab-pane label="用户反馈" name="feedback">
          <el-table v-loading="loading" :data="feedbacks" stripe>
            <el-table-column prop="id" label="ID" width="70" />
            <el-table-column prop="analysisId" label="分析 ID" width="100" />
            <el-table-column prop="userId" label="用户 ID" width="100" />
            <el-table-column prop="content" label="反馈内容" min-width="360" show-overflow-tooltip />
            <el-table-column label="状态" width="100">
              <template #default="{ row }">
                <el-tag :type="row.status === 1 ? 'success' : 'warning'" size="small">
                  {{ row.status === 1 ? '已处理' : '未处理' }}
                </el-tag>
              </template>
            </el-table-column>
            <el-table-column label="提交时间" width="170">
              <template #default="{ row }">{{ formatTime(row.createdAt) }}</template>
            </el-table-column>
            <el-table-column label="操作" width="120" fixed="right">
              <template #default="{ row }">
                <el-button type="primary" link @click="toggleFeedback(row)">
                  {{ row.status === 1 ? '标记未处理' : '标记已处理' }}
                </el-button>
              </template>
            </el-table-column>
          </el-table>
        </el-tab-pane>
      </el-tabs>
    </el-card>

    <el-dialog v-model="detailVisible" title="分析记录详情" width="min(960px, 96vw)" top="4vh" destroy-on-close>
      <template v-if="current">
        <div class="detail-scroll">
          <el-descriptions :column="2" border>
            <el-descriptions-item label="合同名称">{{ current.contractName }}</el-descriptions-item>
            <el-descriptions-item label="用户 ID">{{ current.userId }}</el-descriptions-item>
            <el-descriptions-item label="安全分">{{ current.overallScore }}</el-descriptions-item>
            <el-descriptions-item label="来源">{{ sourceText(current.source) }}</el-descriptions-item>
            <el-descriptions-item label="高风险">{{ current.highCount }}</el-descriptions-item>
            <el-descriptions-item label="中风险">{{ current.mediumCount }}</el-descriptions-item>
            <el-descriptions-item label="低风险">{{ current.lowCount }}</el-descriptions-item>
            <el-descriptions-item label="分析时间">{{ formatTime(current.createdAt) }}</el-descriptions-item>
          </el-descriptions>

          <div class="detail-block">
            <div class="detail-label">总体结论</div>
            <div class="detail-summary">{{ current.summary || '暂无结论' }}</div>
          </div>

          <div class="detail-block">
            <div class="detail-label">合同原文</div>
            <template v-if="currentContract">
              <div class="contract-meta">
                <span><b>合同名称：</b>{{ currentContract.name || current.contractName }}</span>
                <span v-if="currentContract.parties"><b>当事人：</b>{{ currentContract.parties }}</span>
                <span v-if="currentContract.address"><b>地址：</b>{{ currentContract.address }}</span>
                <span v-if="currentContract.signedDate"><b>签订日期：</b>{{ currentContract.signedDate }}</span>
              </div>
              <div v-if="currentContract.clauses && currentContract.clauses.length" class="clause-list">
                <div v-for="clause in currentContract.clauses" :key="clause.id" class="clause-item">
                  <div class="clause-title">{{ clause.title }}</div>
                  <div class="clause-text">{{ clause.text }}</div>
                </div>
              </div>
              <el-empty v-else description="合同没有可展示的条款" :image-size="60" />
            </template>
            <el-alert v-else title="该记录未保存合同原文，可能是旧版本记录。" type="info" :closable="false" />
          </div>

          <div class="detail-block">
            <div class="detail-label">分析结果</div>
            <template v-if="currentResult">
              <div v-if="currentResult.categoryScores && currentResult.categoryScores.length" class="score-row">
                <div v-for="item in currentResult.categoryScores" :key="item.name" class="score-item">
                  <span class="score-name">{{ item.name }}</span>
                  <el-progress
                    :percentage="item.score"
                    :stroke-width="8"
                    :color="categoryColor(item.score)"
                    :show-text="false"
                  />
                  <span class="score-val">{{ item.score }}</span>
                </div>
              </div>

              <div v-if="currentResult.risks && currentResult.risks.length" class="risk-list">
                <div v-for="risk in currentResult.risks" :key="risk.id" class="risk-item">
                  <div class="risk-head">
                    <el-tag :type="riskLevelType(risk.level)" size="small">
                      {{ riskLevelLabel(risk.level) }}
                    </el-tag>
                    <strong>{{ risk.title || risk.riskType || '风险条款' }}</strong>
                    <span v-if="risk.scoreImpact" class="risk-impact">风险影响 {{ risk.scoreImpact }}</span>
                  </div>
                  <div class="risk-meta">
                    <span v-if="risk.riskType">类型：{{ risk.riskType }}</span>
                    <span v-if="risk.clauseTitle">条款：{{ risk.clauseTitle }}</span>
                  </div>
                  <div v-if="risk.clauseText" class="risk-text"><b>原条款：</b>{{ risk.clauseText }}</div>
                  <div v-if="risk.reason" class="risk-text"><b>风险原因：</b>{{ risk.reason }}</div>
                  <div v-if="risk.consequence" class="risk-text"><b>可能后果：</b>{{ risk.consequence }}</div>
                  <div v-if="risk.suggestion" class="risk-text"><b>修改建议：</b>{{ risk.suggestion }}</div>
                  <div v-if="risk.revisedClause" class="risk-text"><b>建议改为：</b>{{ risk.revisedClause }}</div>
                  <div v-if="risk.legalBasisIds && risk.legalBasisIds.length" class="risk-laws">
                    <b>法律依据：</b>
                    <el-tag v-for="lawId in risk.legalBasisIds" :key="lawId" size="small" type="info" class="law-tag">
                      {{ lawLabel(lawId) }}
                    </el-tag>
                  </div>
                  <div v-if="risk.negotiation && risk.negotiation.length" class="risk-negotiation">
                    <b>谈判话术：</b>
                    <span v-for="(item, index) in risk.negotiation" :key="index" class="negotiation-item">
                      [{{ item.tone }}] {{ item.text }}
                    </span>
                  </div>
                </div>
              </div>
              <el-empty v-else description="该合同未识别出风险条款" :image-size="60" />
            </template>
            <el-alert v-else title="该记录没有可解析的分析结果。" type="info" :closable="false" />
          </div>
        </div>
      </template>
    </el-dialog>
  </div>
</template>

<style scoped>
.detail-scroll {
  max-height: 70vh;
  overflow-y: auto;
  padding-right: 4px;
}

.detail-block {
  margin-top: 18px;
}

.detail-label {
  font-size: 13px;
  font-weight: 700;
  color: #0f172a;
  margin-bottom: 8px;
}

.detail-summary {
  font-size: 13px;
  color: #475569;
  line-height: 1.8;
  background: #f8fafc;
  border-radius: 10px;
  padding: 12px 14px;
}

.contract-meta {
  display: flex;
  flex-wrap: wrap;
  gap: 8px 18px;
  padding: 12px 14px;
  border-radius: 10px;
  background: #f8fafc;
  color: #475569;
  font-size: 13px;
  line-height: 1.7;
}

.clause-list {
  display: flex;
  flex-direction: column;
  gap: 10px;
  margin-top: 12px;
}

.clause-item {
  padding: 8px 12px;
  border-left: 3px solid #e2e8f0;
  background: #ffffff;
}

.clause-title {
  margin-bottom: 4px;
  color: #0f172a;
  font-weight: 700;
}

.clause-text {
  color: #475569;
  font-size: 13px;
  line-height: 1.8;
  white-space: pre-wrap;
}

.score-row {
  display: grid;
  grid-template-columns: repeat(2, minmax(260px, 1fr));
  gap: 8px 18px;
  margin-bottom: 14px;
}

.score-item {
  display: flex;
  align-items: center;
  gap: 8px;
}

.score-name {
  flex: none;
  width: 90px;
  color: #475569;
  font-size: 12px;
}

.score-item :deep(.el-progress) {
  flex: 1;
}

.score-val {
  width: 32px;
  text-align: right;
  color: #64748b;
  font-size: 12px;
}

.risk-list {
  display: flex;
  flex-direction: column;
  gap: 12px;
}

.risk-item {
  padding: 12px 14px;
  border: 1px solid #e2e8f0;
  border-radius: 10px;
}

.risk-head {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
  margin-bottom: 6px;
}

.risk-impact {
  margin-left: auto;
  color: #b45309;
  font-size: 12px;
}

.risk-meta {
  display: flex;
  flex-wrap: wrap;
  gap: 8px 16px;
  margin-bottom: 6px;
  color: #64748b;
  font-size: 12px;
}

.risk-text {
  margin-top: 4px;
  color: #475569;
  font-size: 13px;
  line-height: 1.75;
  white-space: pre-wrap;
}

.risk-laws {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 6px;
  margin-top: 8px;
  color: #475569;
  font-size: 13px;
}

.law-tag {
  margin-left: 4px;
}

.risk-negotiation {
  display: flex;
  flex-direction: column;
  gap: 4px;
  margin-top: 8px;
  color: #64748b;
  font-size: 12px;
}

.negotiation-item {
  line-height: 1.6;
}
</style>
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AiConfig } from '../config/AiConfig';
import { SAMPLE_ANALYSIS } from '../data/SampleData';
import { AnalysisResult, CategoryScore, Clause, Contract, NegotiationScript, RiskItem } from '../model/Models';
import { AnalysisContextService } from './AnalysisContextService';
import { AiAttachment, AiChatMessage, BackendService } from './BackendService';
import { UserService } from './UserService';

const LOG_TAG: string = 'CR_AI';

interface ApiNegotiation {
  tone: string;
  text: string;
}

interface ApiRisk {
  clauseId: string;
  clauseText?: string;
  riskType: string;
  level: string;
  title: string;
  reason: string;
  consequence: string;
  suggestion: string;
  revisedClause: string;
  legalBasis: string[];
  negotiation: ApiNegotiation[];
}

interface ApiAnalysis {
  overallScore: number;
  summary: string;
  risks: ApiRisk[];
}

interface ApiContractClause {
  title: string;
  text: string;
}

interface ApiContractExtraction {
  contractName: string;
  parties: string;
  address: string;
  clauses: ApiContractClause[];
}

function delay(ms: number): Promise<void> {
  return new Promise<void>((resolve: () => void) => {
    setTimeout(() => {
      resolve();
    }, ms);
  });
}

function nowText(): string {
  const date = new Date();
  const pad = (value: number): string => {
    if (value < 10) {
      return '0' + value.toString();
    }
    return value.toString();
  };
  return date.getFullYear().toString() + '-' + pad(date.getMonth() + 1) + '-' + pad(date.getDate()) +
    ' ' + pad(date.getHours()) + ':' + pad(date.getMinutes());
}

function extractJsonContent(content: string): string {
  let text: string = content.trim();
  if (text.startsWith('```')) {
    const firstNewline: number = text.indexOf('\n');
    if (firstNewline >= 0) {
      text = text.substring(firstNewline + 1);
    }
    const lastFence: number = text.lastIndexOf('```');
    if (lastFence >= 0) {
      text = text.substring(0, lastFence);
    }
  }
  const start: number = text.indexOf('{');
  const end: number = text.lastIndexOf('}');
  if (start >= 0 && end > start) {
    text = text.substring(start, end + 1);
  }
  return text.trim();
}

function normalizeRiskType(riskType: string, knownTypes: string[]): string {
  const text: string = riskType.trim();
  if (text.length > 0) {
    for (const type of knownTypes) {
      if (text === type || text.includes(type) || type.includes(text)) {
        return type;
      }
    }
  }
  if (text.includes('押金') || text.includes('租金')) {
    return '押金与租金';
  }
  if (text.includes('违约')) {
    return '违约金';
  }
  if (text.includes('维修')) {
    return '维修责任';
  }
  if (text.includes('转租') || text.includes('退租')) {
    return '转租与退租';
  }
  if (text.includes('解约') || text.includes('解除')) {
    return '提前解约';
  }
  if (text.includes('免责') || text.includes('安全') || text.includes('管辖') || text.includes('争议')) {
    return '免责与争议';
  }
  if (text.includes('居住') || text.includes('安宁') || text.includes('检查')) {
    return '居住安宁';
  }
  return '其他';
}

function findClause(contract: Contract, clauseId: string): Clause | undefined {
  for (const clause of contract.clauses) {
    if (clause.id === clauseId) {
      return clause;
    }
  }
  return undefined;
}

function normalizeLevel(level: string): string {
  if (level === 'high' || level === '高' || level === '高风险') {
    return 'high';
  }
  if (level === 'low' || level === '低' || level === '低风险') {
    return 'low';
  }
  if (level === 'medium' || level === '中' || level === '中风险') {
    return 'medium';
  }
  return 'medium';
}

function isNormalObligationRisk(risk: RiskItem): boolean {
  if (risk.level !== 'low' || risk.riskType !== '其他') {
    return false;
  }
  const text: string = risk.title + risk.clauseText + risk.reason;
  const normalObligation: boolean = text.includes('饲养宠物') || text.includes('改变房屋结构') ||
    text.includes('保持房屋整洁') || text.includes('按时支付租金');
  const concreteHarm: boolean = text.includes('押金') || text.includes('违约金') ||
    text.includes('解除') || text.includes('赔偿');
  return normalObligation && !concreteHarm;
}

function levelImpact(level: string): number {
  if (level === 'high') {
    return 10;
  }
  if (level === 'medium') {
    return 6;
  }
  return 3;
}

function legalBasisForRiskType(riskType: string): string[] {
  if (riskType === '押金与租金') {
    return ['law585', 'law497'];
  }
  if (riskType === '违约金') {
    return ['law585'];
  }
  if (riskType === '维修责任') {
    return ['law712', 'law713'];
  }
  if (riskType === '转租与退租') {
    return ['law716'];
  }
  if (riskType === '提前解约') {
    return ['law497', 'law577'];
  }
  if (riskType === '免责与争议') {
    return ['law506', 'law497'];
  }
  return ['law509'];
}

export class AiService {
  static async analyze(contract: Contract, context: common.UIAbilityContext): Promise<AnalysisResult> {
    hilog.info(0x0000, LOG_TAG, 'analyze start useMock=%{public}s', AiConfig.USE_MOCK.toString());
    if (AiConfig.USE_MOCK) {
      hilog.warn(0x0000, LOG_TAG, 'using mock analysis');
      await delay(900);
      return SAMPLE_ANALYSIS;
    }
    try {
      return await AiService.analyzeWithApi(contract, context, '', '', '');
    } catch (error) {
      hilog.error(0x0000, LOG_TAG, 'analyze failed, use local rules: %{public}s', String(error));
      await delay(300);
      return AiService.localAnalyze(contract);
    }
  }

  static async analyzeFile(contract: Contract, context: common.UIAbilityContext, attachmentBase64: string,
                           attachmentName: string, attachmentMime: string): Promise<AnalysisResult> {
    hilog.info(0x0000, LOG_TAG, 'analyze file name=%{public}s mime=%{public}s',
      attachmentName, attachmentMime);
    if (AiConfig.USE_MOCK) {
      await delay(900);
      return SAMPLE_ANALYSIS;
    }
    try {
      return await AiService.analyzeWithApi(contract, context, attachmentBase64, attachmentName, attachmentMime);
    } catch (error) {
      hilog.error(0x0000, LOG_TAG, 'analyze file failed: %{public}s', String(error));
      await delay(600);
      return SAMPLE_ANALYSIS;
    }
  }

  static async analyzeImageFiles(contract: Contract, context: common.UIAbilityContext,
                                  attachments: AiAttachment[]): Promise<AnalysisResult> {
    if (AiConfig.USE_MOCK) {
      await delay(900);
      return SAMPLE_ANALYSIS;
    }
    try {
      return await AiService.analyzeWithApi(contract, context, '', '', '', attachments);
    } catch (error) {
      hilog.error(0x0000, LOG_TAG, 'analyze images failed: %{public}s', String(error));
      throw new Error(String(error));
    }
  }

  /**
   * 后端不可用时的离线兜底：按管理端规则关键词做基础条款匹配。
   * 结果明确标记为 local，只用于保证演示可继续，不替代联网 AI 审查。
   */
  static localAnalyze(contract: Contract): AnalysisResult {
    const risks: RiskItem[] = [];
    const rules = AnalysisContextService.getRiskRules();
    for (const rule of rules) {
      if (AnalysisContextService.isRiskTypeDisabled(rule.riskType)) {
        continue;
      }
      let matchedClause: Clause | undefined = undefined;
      let bestScore: number = 0;
      const keywords: string[] = rule.keywords.split(',');
      for (const clause of contract.clauses) {
        let score: number = 0;
        for (const keyword of keywords) {
          const word: string = keyword.trim();
          if (word.length >= 2 && clause.text.includes(word)) {
            score++;
          }
        }
        if (score > bestScore) {
          bestScore = score;
          matchedClause = clause;
        }
      }
      if (matchedClause === undefined) {
        continue;
      }
      const level: string = normalizeLevel(rule.level);
      risks.push({
        id: 'local_' + rule.id.toString() + '_' + risks.length.toString(),
        clauseId: matchedClause.id,
        clauseTitle: matchedClause.title,
        clauseText: matchedClause.text,
        riskType: rule.riskType,
        level: level,
        title: rule.riskType + '条款需要重点核对',
        reason: rule.explanation,
        consequence: '可能增加承租人的履约负担或经济损失，建议签约前协商。',
        suggestion: rule.suggestion,
        revisedClause: matchedClause.text,
        legalBasisIds: legalBasisForRiskType(rule.riskType),
        negotiation: [{
          tone: '温和',
          text: '关于“' + rule.riskType + '”条款，能否按以下方式调整：' + rule.suggestion
        }],
        scoreImpact: levelImpact(level)
      });
    }

    let highCount: number = 0;
    let mediumCount: number = 0;
    let lowCount: number = 0;
    let overallScore: number = 100;
    for (const risk of risks) {
      if (risk.level === 'high') {
        highCount++;
      } else if (risk.level === 'medium') {
        mediumCount++;
      } else {
        lowCount++;
      }
      overallScore = overallScore - risk.scoreImpact;
    }
    if (overallScore < 0) {
      overallScore = 0;
    }

    const categoryNames: string[] = ['押金与租金', '违约金', '维修责任', '转租与退租', '提前解约', '免责与争议', '居住安宁'];
    const categoryScores: CategoryScore[] = [];
    for (const name of categoryNames) {
      let count: number = 0;
      let total: number = 0;
      for (const risk of risks) {
        if (risk.riskType === name) {
          count++;
          total = total + (risk.level === 'high' ? 90 : (risk.level === 'medium' ? 60 : 30));
        }
      }
      categoryScores.push({ name: name, score: count > 0 ? Math.round(total / count) : 15 });
    }

    return {
      contractId: contract.id,
      contractName: contract.name,
      analyzedAt: nowText(),
      source: 'local',
      overallScore: overallScore,
      highCount: highCount,
      mediumCount: mediumCount,
      lowCount: lowCount,
      summary: risks.length === 0
        ? '当前为离线规则检查，未匹配到需要提示的条款；联网后可获取更完整的 AI 分析。'
        : '当前为离线规则检查，按管理端启用的规则匹配到 ' + risks.length.toString() +
          ' 条需要核对的条款；联网后可获取更完整的 AI 分析。',
      categoryScores: categoryScores,
      risks: risks
    };
  }

  static async explainClause(contract: Contract, clause: Clause,
                             context: common.UIAbilityContext): Promise<string> {
    const token: string = await UserService.getToken(context);
    if (token.length === 0) {
      throw new Error('请先登录');
    }
    const systemPrompt: string =
      '你是租房合同解释助手。请用通俗中文解释给定条款，说明这条在讲什么、对承租人意味着什么、需要注意什么。' +
      '不要给出正式法律意见，不要输出 Markdown 标题，控制在 300 字以内。';
    const userPrompt: string =
      '合同名称：' + contract.name + '\n条款标题：' + clause.title + '\n条款正文：' + clause.text;
    const messages: AiChatMessage[] = [
      { role: 'system', content: systemPrompt },
      { role: 'user', content: userPrompt }
    ];
    hilog.info(0x0000, LOG_TAG, 'explain clause=%{public}s', clause.title);
    const content: string = await BackendService.aiChat(token, messages, '', '', '');
    const trimmed: string = content.trim();
    if (trimmed.length === 0) {
      throw new Error('解释内容为空');
    }
    return trimmed;
  }

  static async extractContractFromImages(contractName: string, context: common.UIAbilityContext,
                                         attachments: AiAttachment[]): Promise<Contract> {
    const token: string = await UserService.getToken(context);
    if (token.length === 0) {
      throw new Error('请先登录');
    }
    const systemPrompt: string =
      '你是租房合同结构化助手。请按附件图片的页面顺序阅读同一份租房合同，跨页条款要合并连续提取，不能重复或遗漏。' +
      '提取合同名称、甲乙双方、房屋地址和全部条款。不要总结或改写条款正文。只输出 JSON，不要输出 Markdown。JSON 结构：' +
      '{"contractName":"合同名称","parties":"甲方…… 乙方……","address":"房屋地址","clauses":[{"title":"第一条 房屋基本情况","text":"条款正文"}]}';
    const pageNames: string[] = attachments.map((item: AiAttachment, index: number) =>
      '第' + (index + 1).toString() + '页：' + item.name);
    const messages: AiChatMessage[] = [
      { role: 'system', content: systemPrompt },
      { role: 'user', content: '请按以下顺序完整识别这份租房合同并合并跨页条款：\n' +
        pageNames.join('\n') + '\n按要求只输出 JSON。' }
    ];
    const content: string = await BackendService.aiChat(token, messages, '', '', '', attachments);
    return AiService.parseExtractedContract(contractName, content);
  }

  static async extractContractFromFile(contractName: string, context: common.UIAbilityContext,
                                       attachmentBase64: string, attachmentName: string,
                                       attachmentMime: string): Promise<Contract> {
    const token: string = await UserService.getToken(context);
    if (token.length === 0) {
      throw new Error('请先登录');
    }
    const systemPrompt: string =
      '你是租房合同结构化助手。请完整阅读附件中的租房合同，提取合同名称、甲乙双方、房屋地址和全部条款。' +
      '不要遗漏条款，不要总结，不要改写条款正文。只输出 JSON，不要输出 Markdown，不要输出思考过程。JSON 结构：' +
      '{"contractName":"合同名称","parties":"甲方…… 乙方……","address":"房屋地址","clauses":[{"title":"第一条 房屋基本情况","text":"条款正文"}]}';
    const userPrompt: string =
      '请提取附件中的租房合同，文件名为：' + attachmentName + '。只输出上述 JSON 结构。';
    const messages: AiChatMessage[] = [
      { role: 'system', content: systemPrompt },
      { role: 'user', content: userPrompt }
    ];
    hilog.info(0x0000, LOG_TAG, 'extract contract from file=%{public}s', attachmentName);
    const content: string = await BackendService.aiChat(token, messages, attachmentBase64,
      attachmentName, attachmentMime);
    return AiService.parseExtractedContract(contractName, content);
  }

  private static parseExtractedContract(contractName: string, content: string): Contract {
    let parsed: ApiContractExtraction;
    try {
      parsed = JSON.parse(extractJsonContent(content)) as ApiContractExtraction;
    } catch (error) {
      throw new Error('合同条款解析失败');
    }
    if (parsed.clauses === undefined || parsed.clauses.length === 0) {
      throw new Error('未提取到合同条款');
    }
    const clauses: Clause[] = [];
    for (let i = 0; i < parsed.clauses.length && i < 40; i++) {
      const item: ApiContractClause = parsed.clauses[i];
      const title: string = item.title !== undefined && item.title.length > 0
        ? item.title : '条款 ' + (i + 1).toString();
      const text: string = item.text !== undefined ? item.text : '';
      if (text.length > 0) {
        clauses.push({
          id: 'c' + (i + 1).toString(),
          title: title,
          text: text,
          explanation: '导入条款，系统将结合合同上下文进行风险审查。'
        });
      }
    }
    if (clauses.length === 0) {
      throw new Error('未提取到有效条款');
    }
    return {
      id: 'extracted_' + Date.now().toString(),
      name: parsed.contractName !== undefined && parsed.contractName.length > 0
        ? parsed.contractName : (contractName.length > 0 ? contractName : '导入的合同'),
      parties: parsed.parties !== undefined && parsed.parties.length > 0 ? parsed.parties : '甲方 / 乙方',
      address: parsed.address !== undefined && parsed.address.length > 0 ? parsed.address : '地址未识别',
      signedDate: '',
      clauses: clauses
    };
  }

  private static async analyzeWithApi(contract: Contract, context: common.UIAbilityContext,
                                      attachmentBase64: string, attachmentName: string,
                                      attachmentMime: string, attachments: AiAttachment[] = []): Promise<AnalysisResult> {
    const token: string = await UserService.getToken(context);
    if (token.length === 0) {
      throw new Error('请先登录');
    }
    await AnalysisContextService.refresh(context);

    let contractText: string = '';
    for (const clause of contract.clauses) {
      contractText = contractText + clause.title + '\n' + clause.text + '\n\n';
    }

    const isFile: boolean = attachmentBase64.length > 0 || attachments.length > 0;
    const systemPrompt: string = isFile
      ? '你是租房合同风险审查助手。请阅读附件中的租房合同，从承租人角度识别押金、租金、违约金、维修责任、转租、提前解约、免责、争议管辖等风险。' +
        '只输出对承租人造成实质不利后果的条款，宁缺毋滥，最多 10 条；不要为了凑数量虚构风险。' +
        '不得把“不得饲养宠物”“不得改变房屋结构”“不得擅自转租”“按时交租”“保持整洁”等正常合同义务列为风险；' +
        '只有当这些义务同时附带押金全扣、高额违约金、单方解除等明显过重后果时，才指出该后果。' +
        '每条风险必须说明具体不利后果（金额、权利受限或责任扩大）；仅凭“可能被扩大解释”而没有明确不利约定的，不要输出。' +
        '法条必须与该风险直接相关；没有直接依据就返回空数组，不要用泛泛的全面履行条款凑数。' +
        '每条 reason、consequence、suggestion 不超过 80 字；每条风险最多 2 条谈判话术。' +
        '如果无法确定条款编号，clauseId 返回空字符串；clauseText 返回风险条款原文，不超过 200 字。' +
        'overallScore 是安全评分：100 表示未发现实质风险，分数越低风险越高；只按实质风险扣分，正常合同义务不扣分。' +
        '只输出 JSON，不要输出 Markdown，不要输出思考过程。JSON 结构：' +
        '{"overallScore":0-100,"summary":"一句话结论","risks":[{"clauseId":"","clauseText":"风险条款原文","riskType":"押金与租金","level":"high|medium|low","title":"风险标题","reason":"风险原因","consequence":"可能后果","suggestion":"修改建议","revisedClause":"修改后的条款","legalBasis":["law585"],"negotiation":[{"tone":"温和","text":"谈判话术"}]}]}'
      : '你是租房合同风险审查助手。请从承租人角度分析合同条款，识别押金、租金、违约金、维修责任、转租、提前解约、免责、争议管辖等风险。' +
        '只输出对承租人造成实质不利后果的条款，宁缺毋滥，最多 10 条；不要为了凑数量虚构风险。' +
        '不得把“不得饲养宠物”“不得改变房屋结构”“不得擅自转租”“按时交租”“保持整洁”等正常合同义务列为风险；' +
        '只有当这些义务同时附带押金全扣、高额违约金、单方解除等明显过重后果时，才指出该后果。' +
        '每条风险必须说明具体不利后果（金额、权利受限或责任扩大）；仅凭“可能被扩大解释”而没有明确不利约定的，不要输出。' +
        '法条必须与该风险直接相关；没有直接依据就返回空数组，不要用泛泛的全面履行条款凑数。' +
        '每条 reason、consequence、suggestion 不超过 80 字；每条风险最多 2 条谈判话术。' +
        'overallScore 是安全评分：100 表示未发现实质风险，分数越低风险越高；只按实质风险扣分，正常合同义务不扣分。' +
        'clauseText 返回风险条款原文，不超过 200 字。只输出 JSON，不要输出 Markdown，不要输出思考过程。JSON 结构：' +
        '{"overallScore":0-100,"summary":"一句话结论","risks":[{"clauseId":"c5","clauseText":"风险条款原文","riskType":"押金与租金","level":"high|medium|low","title":"风险标题","reason":"风险原因","consequence":"可能后果","suggestion":"修改建议","revisedClause":"修改后的条款","legalBasis":["law585"],"negotiation":[{"tone":"温和","text":"谈判话术"}]}]}';

    const contextPrompt: string = '\n' + AnalysisContextService.getPromptRules() + '\n' +
      AnalysisContextService.getPromptLaws();
    const userPrompt: string = isFile
      ? '请阅读附件中的租房合同，并严格按 JSON 输出分析结果。\n文件名：' + attachmentName +
        contextPrompt
      : '请分析以下租房合同，并严格按 JSON 输出。\n\n合同名称：' + contract.name + '\n\n' + contractText +
        contextPrompt;

    const messages: AiChatMessage[] = [
      { role: 'system', content: systemPrompt },
      { role: 'user', content: userPrompt }
    ];

    hilog.info(0x0000, LOG_TAG, 'request backend ai file=%{public}s', isFile.toString());
    const content: string = await BackendService.aiChat(token, messages, attachmentBase64,
      attachmentName, attachmentMime, attachments);
    return AiService.parseAnalysis(contract, content);
  }

  private static parseAnalysis(contract: Contract, content: string): AnalysisResult {
    let parsed: ApiAnalysis = { overallScore: 0, summary: '', risks: [] };
    try {
      parsed = JSON.parse(extractJsonContent(content)) as ApiAnalysis;
    } catch (parseError) {
      throw new Error('invalid JSON content: ' + content.substring(0, 300));
    }
    if (parsed.risks === undefined) {
      throw new Error('missing risks');
    }

    const fallbackClauseText: string = contract.clauses.length > 0 ? contract.clauses[0].text : '';
    const knownTypes: string[] = AnalysisContextService.getKnownRiskTypes();
    const risks: RiskItem[] = [];
    let removedImpact: number = 0;

    for (const apiRisk of parsed.risks) {
      const clauseId: string = apiRisk.clauseId !== undefined ? apiRisk.clauseId : '';
      const clause = findClause(contract, clauseId);
      const level: string = normalizeLevel(apiRisk.level);
      let riskType: string = normalizeRiskType(apiRisk.riskType !== undefined ? apiRisk.riskType : '其他',
        knownTypes);
      if (riskType === '其他') {
        const evidence: string = (apiRisk.title !== undefined ? apiRisk.title : '') +
          (apiRisk.reason !== undefined ? apiRisk.reason : '') +
          (apiRisk.clauseText !== undefined ? apiRisk.clauseText : '');
        const matchedType: string = AnalysisContextService.matchRuleType(evidence);
        if (matchedType.length > 0) {
          riskType = matchedType;
        }
      }

      const negotiation: NegotiationScript[] = [];
      if (apiRisk.negotiation !== undefined) {
        for (const item of apiRisk.negotiation) {
          negotiation.push({ tone: item.tone, text: item.text });
        }
      }

      const revised: string = apiRisk.revisedClause !== undefined ? apiRisk.revisedClause : '';
      const legalBasisIds: string[] = [];
      if (apiRisk.legalBasis !== undefined) {
        for (const basisId of apiRisk.legalBasis) {
          if (typeof basisId === 'string') {
            legalBasisIds.push(basisId);
          }
        }
      }

      const risk: RiskItem = {
        id: 'api_' + clauseId + '_' + risks.length.toString(),
        clauseId: clauseId,
        clauseTitle: clause !== undefined ? clause.title : '合同条款',
        clauseText: apiRisk.clauseText !== undefined && apiRisk.clauseText.length > 0
          ? apiRisk.clauseText
          : (clause !== undefined ? clause.text : fallbackClauseText),
        riskType: riskType,
        level: level,
        title: apiRisk.title !== undefined ? apiRisk.title : '合同风险',
        reason: apiRisk.reason !== undefined ? apiRisk.reason : '',
        consequence: apiRisk.consequence !== undefined ? apiRisk.consequence : '',
        suggestion: apiRisk.suggestion !== undefined ? apiRisk.suggestion : '',
        revisedClause: revised.length > 0 ? revised : (clause !== undefined ? clause.text : ''),
        legalBasisIds: legalBasisIds,
        negotiation: negotiation,
        scoreImpact: levelImpact(level)
      };

      if (isNormalObligationRisk(risk)) {
        removedImpact = removedImpact + risk.scoreImpact;
        continue;
      }
      if (AnalysisContextService.isRiskTypeDisabled(risk.riskType)) {
        hilog.info(0x0000, LOG_TAG, 'drop disabled risk type=%{public}s', risk.riskType);
        removedImpact = removedImpact + risk.scoreImpact;
        continue;
      }

      // 用管理端规则补充缺失的判定说明和修改建议，不强行新增风险。
      const rule = AnalysisContextService.findRule(risk.riskType);
      if (rule !== undefined) {
        if (risk.reason.length === 0) {
          risk.reason = rule.explanation;
        }
        if (risk.suggestion.length === 0) {
          risk.suggestion = rule.suggestion;
        }
      }
      risks.push(risk);
    }

    let highCount: number = 0;
    let mediumCount: number = 0;
    let lowCount: number = 0;
    for (const risk of risks) {
      if (risk.level === 'high') {
        highCount++;
      } else if (risk.level === 'medium') {
        mediumCount++;
      } else {
        lowCount++;
      }
    }

    let overallScore: number = parsed.overallScore;
    if (overallScore === undefined || overallScore < 0 || overallScore > 100) {
      overallScore = risks.length === 0 ? 100 : 70;
    } else {
      overallScore = overallScore + removedImpact;
      if (overallScore > 100) {
        overallScore = 100;
      }
    }

    const categoryNames: string[] = ['押金与租金', '违约金', '维修责任', '转租与退租', '提前解约', '免责与争议', '居住安宁'];
    const categoryScores: CategoryScore[] = [];
    for (const name of categoryNames) {
      let count: number = 0;
      let total: number = 0;
      for (const risk of risks) {
        if (risk.riskType === name) {
          count++;
          total = total + (risk.level === 'high' ? 90 : (risk.level === 'medium' ? 60 : 30));
        }
      }
      categoryScores.push({ name: name, score: count > 0 ? Math.round(total / count) : 15 });
    }

    let otherCount: number = 0;
    let otherTotal: number = 0;
    for (const risk of risks) {
      if (categoryNames.indexOf(risk.riskType) < 0) {
        otherCount++;
        otherTotal = otherTotal + (risk.level === 'high' ? 90 : (risk.level === 'medium' ? 60 : 30));
      }
    }
    if (otherCount > 0) {
      categoryScores.push({ name: '其他', score: Math.round(otherTotal / otherCount) });
    }

    hilog.info(0x0000, LOG_TAG, 'analyze success risks=%{public}d', risks.length);

    let summary: string = parsed.summary !== undefined && parsed.summary.length > 0
      ? parsed.summary
      : (risks.length === 0 ? '未发现需要重点协商的实质风险条款。' : '合同存在若干风险条款，建议逐条核对。');
    if (removedImpact > 0) {
      if (risks.length === 0) {
        summary = '按管理端当前启用的规则，未发现需要提示的风险条款。';
      } else {
        summary = '按管理端当前启用的规则，共发现 ' + risks.length.toString() + ' 个风险点，重点关注：';
        const topCount: number = risks.length > 3 ? 3 : risks.length;
        for (let i = 0; i < topCount; i++) {
          if (i > 0) {
            summary = summary + '、';
          }
          summary = summary + risks[i].title;
        }
        summary = summary + '。';
      }
    }

    return {
      contractId: contract.id,
      contractName: contract.name,
      analyzedAt: nowText(),
      source: 'api',
      overallScore: overallScore,
      highCount: highCount,
      mediumCount: mediumCount,
      lowCount: lowCount,
      summary: summary,
      categoryScores: categoryScores,
      risks: risks
    };
  }
}

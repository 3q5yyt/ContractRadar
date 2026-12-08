import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AiConfig } from '../config/AiConfig';
import { SAMPLE_ANALYSIS } from '../data/SampleData';
import { AnalysisResult, CategoryScore, Clause, Contract, NegotiationScript, RiskItem } from '../model/Models';
import { AiChatMessage, BackendService } from './BackendService';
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

function normalizeRiskType(riskType: string): string {
  const text: string = riskType.trim();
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
      hilog.error(0x0000, LOG_TAG, 'analyze failed: %{public}s', String(error));
      await delay(600);
      return SAMPLE_ANALYSIS;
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
                                      attachmentMime: string): Promise<AnalysisResult> {
    const token: string = await UserService.getToken(context);
    if (token.length === 0) {
      throw new Error('请先登录');
    }

    let contractText: string = '';
    for (const clause of contract.clauses) {
      contractText = contractText + clause.title + '\n' + clause.text + '\n\n';
    }

    const isFile: boolean = attachmentBase64.length > 0;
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

    const userPrompt: string = isFile
      ? '请阅读附件中的租房合同，并严格按 JSON 输出分析结果。\n文件名：' + attachmentName +
        '\n可选法条 id：law496、law497、law506、law509、law543、law577、law585、law710、law712、law713、law716、law733、law734、lawCPL35。'
      : '请分析以下租房合同，并严格按 JSON 输出。\n\n合同名称：' + contract.name + '\n\n' + contractText +
        '\n可选法条 id：law496、law497、law506、law509、law543、law577、law585、law710、law712、law713、law716、law733、law734、lawCPL35。';

    const messages: AiChatMessage[] = [
      { role: 'system', content: systemPrompt },
      { role: 'user', content: userPrompt }
    ];

    hilog.info(0x0000, LOG_TAG, 'request backend ai file=%{public}s', isFile.toString());
    const content: string = await BackendService.aiChat(token, messages, attachmentBase64,
      attachmentName, attachmentMime);
    return AiService.parseAnalysis(contract, content);
  }

  private static parseAnalysis(contract: Contract, content: string): AnalysisResult {
    let parsed: ApiAnalysis = { overallScore: 0, summary: '', risks: [] };
    try {
      parsed = JSON.parse(extractJsonContent(content)) as ApiAnalysis;
    } catch (parseError) {
      throw new Error('invalid JSON content: ' + content.substring(0, 300));
    }
    if (parsed.risks === undefined || parsed.risks.length === 0) {
      throw new Error('empty risks');
    }

    const fallbackClauseText: string = contract.clauses.length > 0 ? contract.clauses[0].text : '';
    const risks: RiskItem[] = [];
    let highCount: number = 0;
    let mediumCount: number = 0;
    let lowCount: number = 0;

    for (const apiRisk of parsed.risks) {
      const clauseId: string = apiRisk.clauseId !== undefined ? apiRisk.clauseId : '';
      const clause = findClause(contract, clauseId);
      const level: string = normalizeLevel(apiRisk.level);
      if (level === 'high') {
        highCount++;
      } else if (level === 'medium') {
        mediumCount++;
      } else {
        lowCount++;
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
        riskType: normalizeRiskType(apiRisk.riskType !== undefined ? apiRisk.riskType : '其他'),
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
          if (level === 'low') {
            lowCount--;
          }
          continue;
        }
        risks.push(risk);
      }

      if (risks.length === 0) {
      throw new Error('no valid risks');
    }

    let overallScore: number = parsed.overallScore;
    if (overallScore === undefined || overallScore < 0 || overallScore > 100) {
      overallScore = 70;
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

    return {
      contractId: contract.id,
      contractName: contract.name,
      analyzedAt: nowText(),
      source: 'api',
      overallScore: overallScore,
      highCount: highCount,
      mediumCount: mediumCount,
      lowCount: lowCount,
      summary: parsed.summary !== undefined && parsed.summary.length > 0 ? parsed.summary : '合同存在若干风险条款，建议逐条核对。',
      categoryScores: categoryScores,
      risks: risks
    };
  }
}

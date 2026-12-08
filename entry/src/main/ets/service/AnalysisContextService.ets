import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { LAW_LIBRARY, getLegalBasis } from '../data/SampleData';
import {
  AnalysisContextData,
  ContractTemplateInfo,
  LawInfo,
  LegalBasis,
  RiskRuleInfo
} from '../model/Models';
import { BackendService } from './BackendService';
import { UserService } from './UserService';

const LOG_TAG: string = 'CR_CONTEXT';

const FALLBACK_RULES: RiskRuleInfo[] = [
  {
    id: 1,
    riskType: '押金与租金',
    keywords: '押金,不退,折旧费,涨租',
    level: 'high',
    explanation: '押金应优先抵扣实际损失，不能一律没收；单方涨租也应双方协商。',
    suggestion: '改为押金在扣除实际损失后返还，租期内租金保持不变。',
    updatedAt: ''
  },
  {
    id: 2,
    riskType: '违约金',
    keywords: '违约金,两个月租金,滞纳金',
    level: 'high',
    explanation: '押金不退再加两个月租金可能构成双重惩罚，违约金应与实际损失匹配。',
    suggestion: '违约金调整为一个月租金，滞纳金降到合理比例。',
    updatedAt: ''
  },
  {
    id: 3,
    riskType: '维修责任',
    keywords: '维修,设施,水管,电路',
    level: 'high',
    explanation: '房屋主体结构和自然损耗通常由出租人维修，不能全部转嫁给承租人。',
    suggestion: '区分自然损耗与人为损坏，前者由房东承担。',
    updatedAt: ''
  },
  {
    id: 4,
    riskType: '转租与退租',
    keywords: '转租,转借,押金不退',
    level: 'medium',
    explanation: '转租需经房东同意，但押金全部不退作为后果过重。',
    suggestion: '未经同意转租可解除合同，押金按实际损失结算。',
    updatedAt: ''
  },
  {
    id: 5,
    riskType: '提前解约',
    keywords: '提前解约,无责解约,卖房',
    level: 'high',
    explanation: '房东可无责解约而承租人高额赔偿，权利义务不对等。',
    suggestion: '双方对等：提前 30 天通知，各承担一个月租金违约金。',
    updatedAt: ''
  },
  {
    id: 6,
    riskType: '免责与争议',
    keywords: '免责,安全事故,管辖,法院',
    level: 'medium',
    explanation: '造成人身损害的免责条款可能无效；管辖约定应便于双方维权。',
    suggestion: '按过错划分安全责任，争议由房屋所在地法院管辖。',
    updatedAt: ''
  }
];

const EMPTY_CONTEXT: AnalysisContextData = {
  templates: [],
  riskRules: [],
  laws: [],
  disabledRiskTypes: [],
  disabledRules: []
};

function truncate(text: string, limit: number): string {
  if (text.length <= limit) {
    return text;
  }
  return text.substring(0, limit) + '…';
}

// 兼容旧版本内置法条 id，把历史记录中的 id 映射到管理端法条。
function legacyArticleNo(id: string): string {
  if (id === 'law496') {
    return '第四百九十六条';
  }
  if (id === 'law497') {
    return '第四百九十七条';
  }
  if (id === 'law506') {
    return '第五百零六条';
  }
  if (id === 'law509') {
    return '第五百零九条';
  }
  if (id === 'law543') {
    return '第五百四十三条';
  }
  if (id === 'law577') {
    return '第五百七十七条';
  }
  if (id === 'law585') {
    return '第五百八十五条';
  }
  if (id === 'law710') {
    return '第七百一十条';
  }
  if (id === 'law712') {
    return '第七百一十二条';
  }
  if (id === 'law713') {
    return '第七百一十三条';
  }
  if (id === 'law716') {
    return '第七百一十六条';
  }
  if (id === 'law733') {
    return '第七百三十三条';
  }
  if (id === 'law734') {
    return '第七百三十四条';
  }
  if (id === 'lawCPL35') {
    return '第三十五条';
  }
  return '';
}

/**
 * 管理端启用的模板、风险规则和法条缓存。
 * 每次分析前刷新，管理端修改后无需重新登录即可生效；后端不可用时回退到内置数据。
 */
export class AnalysisContextService {
  private static cached: AnalysisContextData = EMPTY_CONTEXT;
  private static loaded: boolean = false;

  static async refresh(context: common.UIAbilityContext): Promise<AnalysisContextData | undefined> {
    const token: string = await UserService.getToken(context);
    if (token.length === 0) {
      return AnalysisContextService.loaded ? AnalysisContextService.cached : undefined;
    }
    try {
      const data: AnalysisContextData = await BackendService.getAnalysisContext(token);
      AnalysisContextService.cached = data;
      AnalysisContextService.loaded = true;
      hilog.info(0x0000, LOG_TAG, 'context loaded templates=%{public}d rules=%{public}d laws=%{public}d',
        data.templates.length, data.riskRules.length, data.laws.length);
      return data;
    } catch (error) {
      hilog.warn(0x0000, LOG_TAG, 'context load failed, use fallback: %{public}s', String(error));
      return AnalysisContextService.loaded ? AnalysisContextService.cached : undefined;
    }
  }

  static clear(): void {
    AnalysisContextService.cached = EMPTY_CONTEXT;
    AnalysisContextService.loaded = false;
  }

  static isLoaded(): boolean {
    return AnalysisContextService.loaded;
  }

  static getTemplates(): ContractTemplateInfo[] {
    return AnalysisContextService.cached.templates;
  }

  static getRiskRules(): RiskRuleInfo[] {
    if (AnalysisContextService.loaded) {
      return AnalysisContextService.cached.riskRules;
    }
    return FALLBACK_RULES;
  }

  static getKnownRiskTypes(): string[] {
    const types: string[] = [];
    for (const rule of AnalysisContextService.getRiskRules()) {
      if (types.indexOf(rule.riskType) < 0) {
        types.push(rule.riskType);
      }
    }
    if (AnalysisContextService.loaded) {
      for (const rule of AnalysisContextService.cached.disabledRules) {
        if (types.indexOf(rule.riskType) < 0) {
          types.push(rule.riskType);
        }
      }
    }
    return types;
  }

  static matchRuleType(text: string): string {
    const rules: RiskRuleInfo[] = AnalysisContextService.getRiskRules();
    const disabledRules: RiskRuleInfo[] = AnalysisContextService.loaded
      ? AnalysisContextService.cached.disabledRules : [];
    const all: RiskRuleInfo[] = rules.concat(disabledRules);
    for (const rule of all) {
      const keywords: string[] = rule.keywords.split(',');
      for (const keyword of keywords) {
        const word: string = keyword.trim();
        if (word.length >= 2 && text.includes(word)) {
          return rule.riskType;
        }
      }
    }
    return '';
  }

  static findRule(riskType: string): RiskRuleInfo | undefined {
    for (const rule of AnalysisContextService.getRiskRules()) {
      if (rule.riskType === riskType) {
        return rule;
      }
    }
    return undefined;
  }

  static isRiskTypeDisabled(riskType: string): boolean {
    return AnalysisContextService.loaded &&
      AnalysisContextService.cached.disabledRiskTypes.indexOf(riskType) >= 0;
  }

  static getPromptRules(): string {
    const rules: RiskRuleInfo[] = AnalysisContextService.getRiskRules();
    if (rules.length === 0) {
      return '管理端当前没有启用的风险规则，请按租房合同常见实质风险审查。';
    }
    let text: string = '以下是管理端启用的审查规则，riskType 必须优先使用其中的类别：\n';
    for (let i = 0; i < rules.length && i < 12; i++) {
      const rule: RiskRuleInfo = rules[i];
      text = text + '- ' + rule.riskType + '（' + rule.level + '）：关键词 ' + rule.keywords +
        '；判定说明 ' + truncate(rule.explanation, 120) +
        '；修改建议 ' + truncate(rule.suggestion, 120) + '\n';
    }
    return text;
  }

  static getPromptLaws(): string {
    if (!AnalysisContextService.loaded) {
      return '可选法条 id：law496、law497、law506、law509、law543、law577、law585、law710、law712、law713、law716、law733、law734、lawCPL35。';
    }
    const laws: LawInfo[] = AnalysisContextService.cached.laws;
    if (laws.length === 0) {
      return '管理端当前没有启用法条，legalBasis 必须返回空数组。';
    }
    let text: string = '以下是管理端启用的法条，legalBasis 只能填写对应 id，不得虚构：\n';
    for (let i = 0; i < laws.length && i < 20; i++) {
      const law: LawInfo = laws[i];
      text = text + '- law' + law.id.toString() + ' ' + law.lawName + law.articleNo + '：' +
        truncate(law.content, 180) + '\n';
    }
    return text;
  }

  static resolveLaw(id: string): LegalBasis | undefined {
    if (AnalysisContextService.loaded) {
      const prefix: string = 'law';
      if (id.startsWith(prefix)) {
        const numericId: number = Number(id.substring(prefix.length));
        for (const law of AnalysisContextService.cached.laws) {
          if (law.id === numericId) {
            return {
              id: id,
              law: law.lawName,
              article: law.articleNo,
              text: law.content
            };
          }
        }
      }
      const articleNo: string = legacyArticleNo(id);
      if (articleNo.length > 0) {
        for (const law of AnalysisContextService.cached.laws) {
          if (law.articleNo === articleNo) {
            return {
              id: id,
              law: law.lawName,
              article: law.articleNo,
              text: law.content
            };
          }
        }
      }
      return undefined;
    }
    for (const item of LAW_LIBRARY) {
      if (item.id === id) {
        return item;
      }
    }
    return getLegalBasis(id);
  }

  static resolveLegalBases(ids: string[]): LegalBasis[] {
    const result: LegalBasis[] = [];
    const seen: string[] = [];
    for (const id of ids) {
      if (seen.indexOf(id) >= 0) {
        continue;
      }
      const basis: LegalBasis | undefined = AnalysisContextService.resolveLaw(id);
      if (basis !== undefined) {
        seen.push(id);
        result.push(basis);
      }
    }
    return result;
  }
}

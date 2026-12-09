import { common } from '@kit.AbilityKit';
import { AnalysisResult, HistoryRecord } from '../model/Models';
import { BackendAnalysisPageData, BackendAnalysisRecord, BackendService } from './BackendService';
import { UserService } from './UserService';

function formatTime(value: string): string {
  if (value.length === 0) {
    return '';
  }
  const text: string = value.replace('T', ' ');
  if (text.length >= 16) {
    return text.substring(0, 16);
  }
  return text;
}

function parseAcceptedCount(value: string): number {
  if (value === undefined || value === null || value.length === 0) {
    return 0;
  }
  try {
    const ids: string[] = JSON.parse(value) as string[];
    return ids.length;
  } catch (error) {
    return 0;
  }
}

function toHistoryRecord(record: BackendAnalysisRecord): HistoryRecord {
  const acceptedRiskIds: string = record.acceptedRiskIds !== undefined && record.acceptedRiskIds !== null
    ? record.acceptedRiskIds : '';
  return {
    id: record.id.toString(),
    contractName: record.contractName,
    analyzedAt: formatTime(record.createdAt),
    score: record.overallScore,
    highCount: record.highCount,
    mediumCount: record.mediumCount,
    lowCount: record.lowCount,
    source: record.source,
    summary: record.summary,
    resultJson: record.resultJson,
    contractJson: record.contractJson !== undefined && record.contractJson !== null ? record.contractJson : '',
    revisedContractJson: record.revisedContractJson !== undefined && record.revisedContractJson !== null
      ? record.revisedContractJson : '',
    acceptedRiskIds: acceptedRiskIds,
    acceptedCount: parseAcceptedCount(acceptedRiskIds)
  };
}

export interface HistoryPage {
  records: HistoryRecord[];
  total: number;
  hasMore: boolean;
}

export class HistoryService {
  static async load(context: common.UIAbilityContext): Promise<HistoryRecord[]> {
    const page: HistoryPage = await HistoryService.loadPage(context, '', 0, 0, 50);
    return page.records;
  }

  static async loadPage(context: common.UIAbilityContext, keyword: string, days: number,
                        page: number, size: number): Promise<HistoryPage> {
    const token: string = await UserService.getToken(context);
    if (token.length === 0) {
      return { records: [], total: 0, hasMore: false };
    }
    const data: BackendAnalysisPageData = await BackendService.listAnalysesPage(token, keyword, days, page, size);
    const records: HistoryRecord[] = [];
    for (const record of data.records) {
      records.push(toHistoryRecord(record));
    }
    return {
      records: records,
      total: data.total,
      hasMore: data.hasMore
    };
  }

  static async save(context: common.UIAbilityContext, analysis: AnalysisResult,
                    contractJson: string, revisedContractJson: string,
                    acceptedRiskIds: string): Promise<HistoryRecord> {
    const token: string = await UserService.getToken(context);
    if (token.length === 0) {
      throw new Error('请先登录');
    }
    const record: BackendAnalysisRecord = await BackendService.saveAnalysis(token, analysis,
      contractJson, revisedContractJson, acceptedRiskIds);
    return toHistoryRecord(record);
  }

  static async updateProgress(context: common.UIAbilityContext, id: string,
                              acceptedRiskIds: string, revisedContractJson: string): Promise<void> {
    const token: string = await UserService.getToken(context);
    if (token.length === 0) {
      return;
    }
    await BackendService.updateAnalysisProgress(token, id, acceptedRiskIds, revisedContractJson);
  }

  static async delete(context: common.UIAbilityContext, id: string): Promise<void> {
    const token: string = await UserService.getToken(context);
    if (token.length === 0) {
      throw new Error('请先登录');
    }
    await BackendService.deleteAnalysis(token, id);
  }

  static async clear(context: common.UIAbilityContext): Promise<void> {
    const token: string = await UserService.getToken(context);
    if (token.length === 0) {
      return;
    }
    await BackendService.clearAnalyses(token);
  }
}

import { common } from '@kit.AbilityKit';
import { AnalysisResult, HistoryRecord } from '../model/Models';
import { BackendAnalysisRecord, BackendService } from './BackendService';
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

function toHistoryRecord(record: BackendAnalysisRecord): HistoryRecord {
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
    acceptedRiskIds: record.acceptedRiskIds !== undefined && record.acceptedRiskIds !== null
      ? record.acceptedRiskIds : ''
  };
}

export class HistoryService {
  static async load(context: common.UIAbilityContext): Promise<HistoryRecord[]> {
    const token: string = await UserService.getToken(context);
    if (token.length === 0) {
      return [];
    }
    const records: BackendAnalysisRecord[] = await BackendService.listAnalyses(token);
    const result: HistoryRecord[] = [];
    for (const record of records) {
      // 初始化数据和旧版模拟分析没有完整真实结果，不在客户端历史中展示。
      if (record.resultJson === undefined || record.resultJson === null ||
        record.resultJson.length === 0 || record.resultJson === '{}') {
        continue;
      }
      if (record.source === 'mock') {
        continue;
      }
      result.push(toHistoryRecord(record));
    }
    return result;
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

  static async clear(context: common.UIAbilityContext): Promise<void> {
    const token: string = await UserService.getToken(context);
    if (token.length === 0) {
      return;
    }
    await BackendService.clearAnalyses(token);
  }
}

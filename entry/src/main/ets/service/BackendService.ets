import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BackendConfig } from '../config/BackendConfig';
import { AnalysisContextData, AnalysisResult, ContractTemplateInfo, UserAccount } from '../model/Models';

const LOG_TAG: string = 'CR_API';

interface ApiEnvelope<T> {
  code: number;
  message: string;
  data: T;
}

export interface ClientSessionData {
  token: string;
  user: UserAccount;
}

export interface BackendAnalysisRecord {
  id: number;
  userId: number;
  contractName: string;
  overallScore: number;
  highCount: number;
  mediumCount: number;
  lowCount: number;
  summary: string;
  source: string;
  resultJson: string;
  contractJson: string;
  revisedContractJson: string;
  acceptedRiskIds: string;
  createdAt: string;
}

export interface BackendAnalysisPageData {
  records: BackendAnalysisRecord[];
  total: number;
  hasMore: boolean;
}

export interface AiAttachment {
  base64: string;
  name: string;
  mime: string;
}

export interface AiChatMessage {
  role: string;
  content: string;
}

interface AiChatResponse {
  content: string;
}

export class BackendService {
  static async login(username: string, password: string): Promise<ClientSessionData> {
    const body: string = JSON.stringify({ username: username, password: password });
    const text: string = await BackendService.request('/api/client/auth/login', http.RequestMethod.POST, '', body);
    const envelope: ApiEnvelope<ClientSessionData> = JSON.parse(text) as ApiEnvelope<ClientSessionData>;
    if (envelope.code !== 0) {
      throw new Error(envelope.message);
    }
    return envelope.data;
  }

  static async register(username: string, password: string, nickname: string,
                        phone: string): Promise<ClientSessionData> {
    const body: string = JSON.stringify({
      username: username,
      password: password,
      nickname: nickname,
      phone: phone
    });
    const text: string = await BackendService.request('/api/client/auth/register',
      http.RequestMethod.POST, '', body);
    const envelope: ApiEnvelope<ClientSessionData> = JSON.parse(text) as ApiEnvelope<ClientSessionData>;
    if (envelope.code !== 0) {
      throw new Error(envelope.message);
    }
    return envelope.data;
  }

  static async me(token: string): Promise<UserAccount> {
    const text: string = await BackendService.request('/api/client/auth/me', http.RequestMethod.GET, token, '');
    const envelope: ApiEnvelope<UserAccount> = JSON.parse(text) as ApiEnvelope<UserAccount>;
    if (envelope.code !== 0) {
      throw new Error(envelope.message);
    }
    return envelope.data;
  }

  static async updateProfile(token: string, nickname: string, phone: string,
                             avatar: string): Promise<UserAccount> {
    const body: string = JSON.stringify({ nickname: nickname, phone: phone, avatar: avatar });
    const text: string = await BackendService.request('/api/client/profile', http.RequestMethod.PUT, token, body);
    const envelope: ApiEnvelope<UserAccount> = JSON.parse(text) as ApiEnvelope<UserAccount>;
    if (envelope.code !== 0) {
      throw new Error(envelope.message);
    }
    return envelope.data;
  }

  static async changePassword(token: string, oldPassword: string, newPassword: string): Promise<void> {
    const body: string = JSON.stringify({ oldPassword: oldPassword, newPassword: newPassword });
    const text: string = await BackendService.request('/api/client/password',
      http.RequestMethod.PUT, token, body);
    const envelope: ApiEnvelope<string> = JSON.parse(text) as ApiEnvelope<string>;
    if (envelope.code !== 0) {
      throw new Error(envelope.message);
    }
  }

  static async deleteAccount(token: string, password: string): Promise<void> {
    const body: string = JSON.stringify({ password: password });
    const text: string = await BackendService.request('/api/client/account/delete',
      http.RequestMethod.POST, token, body);
    const envelope: ApiEnvelope<string> = JSON.parse(text) as ApiEnvelope<string>;
    if (envelope.code !== 0) {
      throw new Error(envelope.message);
    }
  }

  static async submitFeedback(token: string, analysisId: string, content: string): Promise<void> {
    const body: string = analysisId.length > 0
      ? JSON.stringify({ analysisId: Number(analysisId), content: content })
      : JSON.stringify({ content: content });
    const text: string = await BackendService.request('/api/client/feedback',
      http.RequestMethod.POST, token, body);
    const envelope: ApiEnvelope<string> = JSON.parse(text) as ApiEnvelope<string>;
    if (envelope.code !== 0) {
      throw new Error(envelope.message);
    }
  }

  static async listAnalyses(token: string): Promise<BackendAnalysisRecord[]> {
    const text: string = await BackendService.request('/api/client/analyses', http.RequestMethod.GET, token, '');
    const envelope: ApiEnvelope<BackendAnalysisRecord[]> =
      JSON.parse(text) as ApiEnvelope<BackendAnalysisRecord[]>;
    if (envelope.code !== 0) {
      throw new Error(envelope.message);
    }
    return envelope.data;
  }

  static async listAnalysesPage(token: string, keyword: string, days: number, page: number,
                                size: number): Promise<BackendAnalysisPageData> {
    const path: string = '/api/client/analyses/page?keyword=' + encodeURIComponent(keyword) +
      '&days=' + days.toString() + '&page=' + page.toString() + '&size=' + size.toString();
    const text: string = await BackendService.request(path, http.RequestMethod.GET, token, '');
    const envelope: ApiEnvelope<BackendAnalysisPageData> =
      JSON.parse(text) as ApiEnvelope<BackendAnalysisPageData>;
    if (envelope.code !== 0) {
      throw new Error(envelope.message);
    }
    return envelope.data;
  }

  static async deleteAnalysis(token: string, id: string): Promise<void> {
    const text: string = await BackendService.request('/api/client/analyses/' + id,
      http.RequestMethod.DELETE, token, '');
    const envelope: ApiEnvelope<string> = JSON.parse(text) as ApiEnvelope<string>;
    if (envelope.code !== 0) {
      throw new Error(envelope.message);
    }
  }

  static async listContractTemplates(token: string): Promise<ContractTemplateInfo[]> {
    const text: string = await BackendService.request('/api/client/templates', http.RequestMethod.GET, token, '');
    const envelope: ApiEnvelope<ContractTemplateInfo[]> = JSON.parse(text) as ApiEnvelope<ContractTemplateInfo[]>;
    if (envelope.code !== 0) {
      throw new Error(envelope.message);
    }
    return envelope.data;
  }

  static async getAnalysisContext(token: string): Promise<AnalysisContextData> {
    const text: string = await BackendService.request('/api/client/analysis-context',
      http.RequestMethod.GET, token, '');
    const envelope: ApiEnvelope<AnalysisContextData> =
      JSON.parse(text) as ApiEnvelope<AnalysisContextData>;
    if (envelope.code !== 0) {
      throw new Error(envelope.message);
    }
    return envelope.data;
  }

  static async saveAnalysis(token: string, analysis: AnalysisResult, contractJson: string,
                            revisedContractJson: string, acceptedRiskIds: string): Promise<BackendAnalysisRecord> {
    const body: string = JSON.stringify({
      contractName: analysis.contractName,
      overallScore: analysis.overallScore,
      highCount: analysis.highCount,
      mediumCount: analysis.mediumCount,
      lowCount: analysis.lowCount,
      summary: analysis.summary,
      source: analysis.source,
      resultJson: JSON.stringify(analysis),
      contractJson: contractJson,
      revisedContractJson: revisedContractJson,
      acceptedRiskIds: acceptedRiskIds
    });
    const text: string = await BackendService.request('/api/client/analyses',
      http.RequestMethod.POST, token, body);
    const envelope: ApiEnvelope<BackendAnalysisRecord> =
      JSON.parse(text) as ApiEnvelope<BackendAnalysisRecord>;
    if (envelope.code !== 0) {
      throw new Error(envelope.message);
    }
    return envelope.data;
  }

  static async updateAnalysisProgress(token: string, id: string, acceptedRiskIds: string,
                                      revisedContractJson: string): Promise<BackendAnalysisRecord> {
    const body: string = JSON.stringify({
      acceptedRiskIds: acceptedRiskIds,
      revisedContractJson: revisedContractJson
    });
    const text: string = await BackendService.request('/api/client/analyses/' + id + '/progress',
      http.RequestMethod.PUT, token, body);
    const envelope: ApiEnvelope<BackendAnalysisRecord> =
      JSON.parse(text) as ApiEnvelope<BackendAnalysisRecord>;
    if (envelope.code !== 0) {
      throw new Error(envelope.message);
    }
    return envelope.data;
  }

  static async clearAnalyses(token: string): Promise<void> {
    await BackendService.request('/api/client/analyses', http.RequestMethod.DELETE, token, '');
  }

  static async exportReportPdf(token: string, body: string): Promise<ArrayBuffer> {
    return BackendService.requestPdf('/api/client/reports/pdf', token, body);
  }

  static async exportRevisedContractPdf(token: string, body: string): Promise<ArrayBuffer> {
    return BackendService.requestPdf('/api/client/contracts/revised/pdf', token, body);
  }

  private static async requestPdf(path: string, token: string, body: string): Promise<ArrayBuffer> {
    const httpRequest = http.createHttp();
    try {
      const header: Record<string, string> = {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ' + token
      };
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.POST,
        header: header,
        extraData: body,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        connectTimeout: 15000,
        readTimeout: 60000
      };
      const url: string = BackendConfig.BASE_URL + path;
      const response = await httpRequest.request(url, options);
      if (response.responseCode !== 200) {
        throw new Error('PDF 生成失败（HTTP ' + response.responseCode.toString() + '）');
      }
      return response.result as ArrayBuffer;
    } finally {
      httpRequest.destroy();
    }
  }

  static async aiChat(token: string, messages: AiChatMessage[], attachmentBase64: string,
                      attachmentName: string, attachmentMime: string,
                      attachments: AiAttachment[] = []): Promise<string> {
    const body: string = JSON.stringify({
      messages: messages,
      temperature: 0.2,
      maxTokens: 6000,
      attachmentBase64: attachmentBase64,
      attachmentName: attachmentName,
      attachmentMime: attachmentMime,
      attachments: attachments
    });
    const text: string = await BackendService.request('/api/client/ai/chat',
      http.RequestMethod.POST, token, body, 180000);
    const envelope: ApiEnvelope<AiChatResponse> = JSON.parse(text) as ApiEnvelope<AiChatResponse>;
    if (envelope.code !== 0) {
      throw new Error(envelope.message);
    }
    return envelope.data.content;
  }

  private static async request(path: string, method: http.RequestMethod,
                               token: string, body: string, readTimeout: number = 15000): Promise<string> {
    const httpRequest = http.createHttp();
    try {
      const header: Record<string, string> = {
        'Content-Type': 'application/json'
      };
      if (token.length > 0) {
        header['Authorization'] = 'Bearer ' + token;
      }
      const options: http.HttpRequestOptions = {
        method: method,
        header: header,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 15000,
        readTimeout: readTimeout
      };
      if (body.length > 0) {
        options.extraData = body;
      }
      const url: string = BackendConfig.BASE_URL + path;
      hilog.info(0x0000, LOG_TAG, 'request %{public}s %{public}s', method.toString(), url);
      const response = await httpRequest.request(url, options);
      const text: string = response.result as string;
      if (response.responseCode !== 200) {
        throw new Error(BackendService.errorMessage(text, response.responseCode));
      }
      return text;
    } finally {
      httpRequest.destroy();
    }
  }

  private static errorMessage(text: string, status: number): string {
    try {
      const envelope: ApiEnvelope<string> = JSON.parse(text) as ApiEnvelope<string>;
      if (envelope.message !== undefined && envelope.message.length > 0) {
        return envelope.message;
      }
    } catch (error) {
      // 非 JSON 响应时返回 HTTP 状态。
    }
    return '请求失败（HTTP ' + status.toString() + '）';
  }
}

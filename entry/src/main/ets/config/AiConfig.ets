/**
 * 客户端演示开关。
 *
 * 真实 AI 请求统一由后端代理，客户端不再保存 DeepSeek API Key。
 * USE_MOCK = true 时使用内置示例分析，便于完全离线演示；
 * USE_MOCK = false 时由后端读取管理端保存的 Key 或 DEEPSEEK_API_KEY。
 */
export class AiConfig {
  static readonly USE_MOCK: boolean = false;
}

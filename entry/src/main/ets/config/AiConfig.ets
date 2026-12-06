/**
 * AI 接口配置。
 *
 * 使用 DeepSeek 官方 API：
 * 1. 在 API_KEY 填入你的 DeepSeek key；
 * 2. 保持 USE_MOCK = false；
 * 3. 如需使用内置示例分析，把 USE_MOCK 改成 true。
 *
 * BASE_URL 使用 DeepSeek OpenAI 兼容地址，模型使用 deepseek-chat。
 *
 * 注意：把 key 放在客户端只适合课程/毕设演示。
 * 如果后续要上架，应该改走自己的后端代理，客户端不保存 key。
 */
export class AiConfig {
  static readonly USE_MOCK: boolean = false;
  static readonly API_KEY: string = '';
  static readonly BASE_URL: string = 'https://api.deepseek.com/v1';
  static readonly MODEL: string = 'deepseek-chat';
}
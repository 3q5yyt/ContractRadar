/**
 * 后端地址配置。
 *
 * DevEco 模拟器访问宿主机服务使用 10.0.2.2。
 * 真机调试时改成电脑在局域网中的 IP，例如 http://192.168.1.10:8080。
 */
export class BackendConfig {
  static readonly BASE_URL: string = 'http://10.0.2.2:8080';
}

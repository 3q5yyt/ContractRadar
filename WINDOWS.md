# Windows 部署说明

项目包含三部分：HarmonyOS 客户端、Spring Boot 后端、Vue 3 管理端。Windows 上一键脚本主要解决后端和管理端的环境与依赖，DevEco Studio 和鸿蒙模拟器需要手动安装。

## 一、一键脚本

仓库根目录提供：

- `setup-windows.ps1`：主脚本
- `setup-windows.bat`：双击运行入口（自动用 Bypass 执行 PowerShell）

如果仓库还没拉到本地，先下载脚本：

```powershell
irm https://raw.githubusercontent.com/3q5yyt/ContractRadar/main/setup-windows.ps1 -OutFile setup-windows.ps1
irm https://raw.githubusercontent.com/3q5yyt/ContractRadar/main/setup-windows.bat -OutFile setup-windows.bat
```

然后运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup-windows.ps1
```

或者直接双击 `setup-windows.bat`。

### 脚本会自动完成

- 检查 Git、Java、Node.js/npm
- 缺少时通过 `winget` 安装：
  - Git
  - Eclipse Temurin JDK 21
  - Node.js LTS
- 设置 `JAVA_HOME` 和用户 PATH
- 设置 Git `core.longpaths` 和 `core.autocrlf`
- 克隆或更新 `https://github.com/3q5yyt/ContractRadar.git`
- 执行 `backend\mvnw.cmd -DskipTests package`
- 执行 `admin-web\npm ci`（失败时回退到 `npm install`）
- 生成：
  - `run-backend.bat`
  - `run-admin.bat`
  - `run-mysql.bat`
- 可选 `-StartServices` 自动打开后端和管理端窗口
- 可选 `-WithDocker` 启动 MySQL 容器

默认安装目录：`C:\ContractRadar`。  
**路径不要包含空格**，否则 DevEco Studio 可能拒绝打开工程。可以用 `-InstallRoot` 指定其他目录。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup-windows.ps1 -InstallRoot "D:\ContractRadar"
```

## 二、需要手动完成的配置

### 1. 安装 DevEco Studio 和鸿蒙 SDK

脚本不会自动安装 DevEco Studio，因为安装包较大，且华为账号、SDK、模拟器镜像需要手动确认。

- 下载地址：<https://developer.huawei.com/consumer/cn/deveco-studio/>
- 安装后打开 DevEco Studio：
  - 安装 HarmonyOS SDK
  - 在 Device Manager 中创建 Phone 模拟器
  - 打开 `C:\ContractRadar`（或你指定的安装目录）
  - `File > Project Structure > Signing Configs`
  - 勾选 `Automatically generate signature`
  - 按提示登录华为开发者账号

> 没有签名配置时，客户端只能编译出 unsigned HAP，不能安装到模拟器。

### 2. 配置 DeepSeek API Key（推荐在管理端）

AI 调用已经移到后端，客户端不保存 Key。

推荐流程：

1. 启动后端和管理端。
2. 浏览器打开 <http://localhost:5173>，用 `admin / 123456` 登录。
3. 进入“AI 设置”。
4. 填写 DeepSeek API Key，点击“保存设置”。

Key 会加密存入 `system_config`，网页端之后只显示掩码，不会回传完整 Key。

首次启动也可以先用环境变量兜底：

```cmd
setx DEEPSEEK_API_KEY "你的 DeepSeek key"
```

执行后重新打开终端。数据库中存在加密 Key 时优先使用数据库 Key，环境变量只作为兜底。

支持情况：

- TXT/粘贴/标准合同：文本模型 `deepseek-chat`
- 图片合同：视觉模型 `deepseek-flash`
- PDF/Word：上传 Files API 后引用 `file_id`
- 未配置 Key 或接口失败时，客户端回退到本地分析
- AI Key 加密密钥由 `JWT_SECRET` 派生；更换 `JWT_SECRET` 后，原数据库中的 Key 将无法解密，需要重新保存
- 管理员默认密码为 `123456`，不提供修改入口，仅用于毕业设计演示
- 如果只想固定演示本地分析，把 `entry\src\main\ets\config\AiConfig.ets` 中的 `USE_MOCK` 改为 `true`

### 3. 配置客户端后端地址

编辑：

```text
entry\src\main\ets\config\BackendConfig.ets
```

模拟器默认使用 `10.0.2.2` 访问 Windows 宿主机：

```ts
static readonly BASE_URL: string = 'http://10.0.2.2:8080';
```

真机调试时改成电脑局域网 IP，例如 `http://192.168.1.10:8080`，并确保 Windows 防火墙允许 8080 端口。

> 客户端登录、个人信息和历史记录都依赖后端，演示前需要先启动 `run-backend.bat`。客户端启动后必须先登录，未登录不能进入首页。

### 4. 启动后端和管理端

脚本生成后，可以直接双击：

```text
run-backend.bat
run-admin.bat
```

或手动执行：

```cmd
cd backend
mvnw.cmd spring-boot:run

cd admin-web
npm run dev
```

地址：

- 后端：<http://localhost:8080>
- 管理端：<http://localhost:5173>
- 默认管理员：`admin / 123456`
- H2 控制台：<http://localhost:8080/h2-console>
- H2 JDBC URL：`jdbc:h2:file:./data/contractradar`
- H2 用户名：`sa`，密码为空

### 5. MySQL（可选）

后端默认使用 H2，不需要安装 MySQL。  
如果论文/答辩要求 MySQL 8.0：

1. 安装 Docker Desktop（需要 WSL2），并确保 Docker 正在运行
2. 双击 `run-mysql.bat`，或执行：

```cmd
docker compose up -d
```

3. 使用 MySQL profile 启动后端：

```cmd
cd backend
mvnw.cmd spring-boot:run -Dspring-boot.run.profiles=mysql
```

MySQL 默认配置：

```text
地址：localhost:3306
数据库：contract_radar
用户名：root
密码：root
```

如果本机已经安装 MySQL 8.0，也可以直接改 `backend/src/main/resources/application.yml` 中 `mysql` profile 的连接信息。

如果 Docker Hub 拉取 `mysql:8.0` 超时，可使用 AWS 公共镜像源：

```cmd
docker pull public.ecr.aws/docker/library/mysql:8.0
docker tag public.ecr.aws/docker/library/mysql:8.0 mysql:8.0
docker compose up -d mysql
```

### 6. Windows 防火墙

第一次启动时 Windows 可能弹出防火墙提示：

- 允许 Java/Tomcat 使用 8080
- 允许 Node.js 使用 5173
- 如果只在本机访问，选择“专用网络”即可

## 三、当前缺少/未自动化的部分

| 项目 | 状态 | 说明 |
|---|---|---|
| Git | 脚本自动安装 | 通过 winget |
| JDK 21 | 脚本自动安装 | 通过 winget，设置 JAVA_HOME |
| Node.js LTS | 脚本自动安装 | 通过 winget |
| 后端依赖 | 脚本自动构建 | Maven Wrapper 自动下载 Maven |
| 管理端依赖 | 脚本自动安装 | `npm ci` / `npm install` |
| MySQL 8.0 | 可选 | 默认 H2；MySQL 需要 Docker 或本机安装 |
| Docker Desktop | 未自动安装 | 需要 WSL2，安装后可能要重启 |
| DevEco Studio | **手动** | 华为官网下载、登录、安装 SDK |
| HarmonyOS 模拟器 | **手动** | Device Manager 创建 Phone 模拟器 |
| 应用签名 | **手动** | DevEco 自动签名，需要华为账号 |
| DeepSeek Key | **手动** | 管理端“AI 设置”保存，数据库加密存储；环境变量仅兜底 |
| 客户端接入后端 | 已完成 | 登录、资料、历史记录走后端 JWT；AI 仍直连 DeepSeek |
| 客户端后端地址 | **按环境修改** | 模拟器用 `10.0.2.2:8080`，真机改成电脑局域网 IP |
| 客户端模板/法条 | 未接入 | 仍使用客户端内置数据 |

## 四、验证清单

1. 运行 `run-backend.bat`，浏览器打开 <http://localhost:8080/api/client/templates>，应返回 JSON。
2. 运行 `run-admin.bat`，打开 <http://localhost:5173>，用 `admin / 123456` 登录。
3. 管理端能看到数据看板、用户、模板、规则、法条、分析反馈，以及“AI 设置”。
4. 在 DevEco Studio 中打开工程，配置自动签名，启动 Phone 模拟器。
5. 客户端底部“我的”登录，默认账号 `student01 / 123456`，也可以注册新账号。
6. 回到首页点击“开始审查”，在导入页选择 TXT/PDF/Word/图片文件、粘贴合同正文，或直接使用标准合同；完成后记录自动写入后端。
7. 在风险报告页点击“导出 PDF 报告”，选择保存位置，确认 `租房合同风险报告.pdf` 已生成；在合同对比页可导出 `房屋租赁合同_修订版.pdf`。
8. 刷新管理端“分析与反馈”和“用户管理”，应能看到刚才的分析记录和新注册用户。

## 五、常见问题

### PowerShell 提示脚本被禁止

使用 `setup-windows.bat`，或执行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup-windows.ps1
```

### winget 不存在

安装 Microsoft Store 的“应用安装程序”（App Installer），或手动安装：

- Git：<https://git-scm.com/download/win>
- Temurin JDK 21：<https://adoptium.net/temurin/releases/?version=21>
- Node.js LTS：<https://nodejs.org/en/download>

### 后端启动报 JAVA_HOME 不正确

在 Windows 终端执行：

```cmd
echo %JAVA_HOME%
java -version
```

如果为空，重新打开终端，或手动设置：

```cmd
setx JAVA_HOME "C:\Program Files\Eclipse Adoptium\jdk-21.x.x-hotspot"
```

### DevEco 打不开项目

检查路径是否包含空格或中文。建议放在 `C:\ContractRadar` 这类纯英文、无空格路径下。

### 客户端一直显示“本地分析”

说明后端 AI 调用没有成功，常见原因：

- 管理端“AI 设置”没有保存 Key，且没有设置 `DEEPSEEK_API_KEY`
- Key 无效或额度不足
- DeepSeek 限流（HTTP 429）
- 后端无法访问 `api.deepseek.com`
- 图片/PDF 超过解析限制
- `USE_MOCK` 仍为 `true`

Logcat 过滤 `CR_AI` 可以看到客户端请求情况，后端日志会显示具体 AI 错误。
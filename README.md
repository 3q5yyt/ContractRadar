# 合同雷达（ContractRadar）

面向毕业租房场景的合同风险审查系统，包含三部分：

- **HarmonyOS 客户端**：注册登录、个人信息、头像样式、注销账号、合同导入、风险分析、条款解释、建议修订版、合同对比、谈判助手、报告导出、历史记录、意见反馈、使用说明。
- **Spring Boot 后端**：管理员登录、用户管理、合同模板、风险规则、法条库、分析记录与反馈、统计看板，以及客户端认证、资料、历史、分析上下文、模板和法条接口。
- **Vue 3 管理端**：登录、数据看板、五类管理页面和 AI 设置。

客户端导入页先选择文件、图片或粘贴合同正文，再进入对应的独立导入界面；文件支持 TXT/PDF/Word，图片支持多页排序、移除并重新识别。AI 分析由后端代理 DeepSeek，客户端不保存 API Key，适合在 DevEco Studio 模拟器上完成 5–7 分钟演示。分析前会加载管理端启用的合同模板、风险规则和法条，管理端停用规则或修改法条后无需重新登录即可生效；后端不可用时自动回退到内置规则的本地检查。

界面采用暖白、深墨绿和金色点缀的卡片式设计，参考贝壳找房、支付宝等应用的首页信息层级，首页插画、登录插画、合同缩略图、头像和底部导航图标均为项目原创资源。

客户端账号、个人资料和审查历史保存在后端数据库（默认 H2，可切换 MySQL），通过 JWT 鉴权。历史记录同时保存合同正文、已接受建议和修订版合同，重启应用后仍可继续查看条款解释、对比、复审和导出。默认账号：`student01 / 123456`，也可以直接注册新账号。客户端启动后必须先登录，未登录只能停留在登录页，不能进入首页。

后续待实现功能、优先级和验收标准见 [TODO.md](TODO.md)。

## 目录结构

```text
ContractRadar/
├── AppScope/                         鸿蒙应用级配置
├── entry/src/main/                   鸿蒙客户端
│   └── ets/
│       ├── common/Theme.ets          颜色、风险等级、评分色
│       ├── config/AiConfig.ets       本地分析降级开关
│       ├── config/BackendConfig.ets  后端地址配置
│       ├── data/SampleData.ets       标准合同、风险点、法条库
│       ├── model/Models.ets          数据模型
│       ├── pages/Index.ets           客户端页面与交互
│       ├── service/
│       │   ├── AiService.ets         AI 分析（DeepSeek + 本地降级）
│       │   ├── BackendService.ets    后端 HTTP 接口
│       │   ├── ClipboardService.ets  剪贴板
│       │   ├── DiffService.ets       文本差异对比
│       │   ├── HistoryService.ets    后端历史记录
│       │   ├── ReportService.ets     报告生成
│       │   └── UserService.ets       后端登录会话
│       └── entryability/EntryAbility.ets
├── backend/                          Spring Boot 后端
│   ├── src/main/java/com/contractradar/
│   │   ├── auth/                     JWT
│   │   ├── common/                   统一响应与异常处理
│   │   ├── config/                   CORS、拦截器、密码编码
│   │   ├── controller/               管理员接口与客户端接口
│   │   ├── entity/                   实体
│   │   ├── mapper/                   MyBatis-Plus Mapper
│   │   ├── service/AiProxyService    文本/视觉/文档 AI 代理
│   │   ├── service/ReportPdfService  A4 风险报告 PDF 生成
│   │   ├── service/ContractPdfService 修订版合同 PDF 生成
│   │   └── service/DataInitializer   种子数据
│   └── src/main/resources/
│       ├── application.yml           H2 默认，MySQL profile
│       ├── schema.sql                建表脚本
│       └── fonts/                    PDF 中文字体（Noto Sans SC，OFL）
├── admin-web/                        Vue 3 管理端
│   └── src/
│       ├── api/http.js               Axios 封装
│       ├── layouts/AdminLayout.vue   管理端布局
│       ├── router/index.js           路由与登录守卫
│       └── views/                    登录、看板、五类管理页面、AI 设置
├── docker-compose.yml                MySQL 8.0（可选）
├── setup-windows.ps1                 Windows 一键环境脚本
├── setup-windows.bat                 Windows 双击入口
├── WINDOWS.md                        Windows 部署与手动配置说明
└── README.md
```

## 快速启动

### 1. 启动后端（默认 H2，不需要安装 MySQL）

```bash
cd backend
export JAVA_HOME="/Applications/DevEco-Studio.app/Contents/jbr/Contents/Home"
export DEEPSEEK_API_KEY="你的 DeepSeek key"
./mvnw spring-boot:run
```

- 后端地址：`http://localhost:8080`
- H2 控制台：`http://localhost:8080/h2-console`
- JDBC URL：`jdbc:h2:file:./data/contractradar`
- 用户名：`sa`，密码为空
- H2 数据文件在 `backend/data/`，已被 gitignore

### 2. 启动管理端

```bash
cd admin-web
npm install
npm run dev
```

- 管理端地址：`http://localhost:5173`
- Vite 已配置 `/api` 代理到 `http://localhost:8080`
- 默认管理员：`admin / 123456`

### 3. 使用 MySQL 8.0（可选）

如果 Docker 守护进程已启动：

```bash
docker compose up -d
cd backend
export JAVA_HOME="/Applications/DevEco-Studio.app/Contents/jbr/Contents/Home"
./mvnw spring-boot:run -Dspring-boot.run.profiles=mysql
```

MySQL 配置：

- 地址：`localhost:3306`
- 数据库：`contract_radar`
- 用户名：`root`
- 密码：`root`

`spring.sql.init.mode=always` 会执行 `schema.sql` 建表，`DataInitializer` 会插入种子数据。

### 4. 运行鸿蒙客户端

客户端需要后端保持运行，模拟器通过 `10.0.2.2:8080` 访问宿主机后端。

1. 先启动后端（见本节第 1 步）。
2. 打开 DevEco Studio，`File > Open` 选择 `ContractRadar` 目录。
3. 等待同步完成。
4. `File > Project Structure > Signing Configs`，勾选 `Automatically generate signature`，登录华为开发者账号。
5. 选择 Phone 模拟器，点击 Run。
6. 在“我的”中登录，默认账号 `student01 / 123456`，然后回到首页点击“开始审查”。

后端地址在 `entry/src/main/ets/config/BackendConfig.ets`。真机调试时把 `10.0.2.2` 改成电脑局域网 IP。

命令行构建：

```bash
export DEVECO_SDK_HOME="/Applications/DevEco-Studio.app/Contents/sdk"
export NODE_HOME="/Applications/DevEco-Studio.app/Contents/tools/node"
export JAVA_HOME="/Applications/DevEco-Studio.app/Contents/jbr/Contents/Home"
export PATH="$NODE_HOME/bin:$JAVA_HOME/bin:/Applications/DevEco-Studio.app/Contents/tools/ohpm/bin:/Applications/DevEco-Studio.app/Contents/tools/hvigor/bin:$PATH"

hvigorw --mode module -p product=default -p buildMode=debug assembleHap --no-daemon
```

> 命令行产物是 unsigned HAP，不能直接安装到模拟器；模拟器运行需要 DevEco 自动签名。

### 5. Windows 一键部署

Windows 上可以用脚本自动安装 Git/JDK/Node、拉取仓库、编译后端并安装管理端依赖：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\setup-windows.ps1
```

详细的手动步骤、缺失项和常见问题见 [WINDOWS.md](WINDOWS.md)。

## 自动化测试

后端测试使用内存 H2 和 MockMvc，不会修改本地 `backend/data`，也不会调用 DeepSeek：

```bash
cd backend
./mvnw test
```

Windows：

```cmd
cd backend
mvnw.cmd test
```

当前覆盖 14 个用例：

- 客户端注册、登录、错误密码、注册格式校验
- JWT 未登录拦截
- 修改密码和旧密码校验
- 管理员 `admin / 123456` 登录
- 分析上下文接口
- 历史记录保存、查询、进度更新、清空
- 不同用户历史记录隔离
- 客户端反馈写入和管理端读取
- 风险报告 PDF、修订版合同 PDF 生成
- AI Key 加密存储、掩码和重新解密

构建检查：

```bash
cd admin-web && npm run build
cd .. && hvigorw --mode module -p product=default -p buildMode=debug assembleHap --no-daemon
```

## 管理端功能

| 模块 | 功能 |
|---|---|
| 数据看板 | 用户、模板、规则、法条、分析、反馈统计；风险分布；近 7 天分析次数 |
| 用户管理 | 搜索用户、启用/停用、删除 |
| 合同模板 | 新增、编辑、删除、启停，维护模板名称、分类和条款内容 |
| 风险规则 | 配置风险类型、关键词、等级、解释和修改建议 |
| 法条库 | 维护法律名称、条号、原文、关键词和生效时间 |
| 分析与反馈 | 查看分析记录、安全分和结构化结果；处理用户反馈 |
| AI 设置 | 维护 API 地址、文本/视觉模型和 API Key；Key 加密入库，网页只显示掩码 |

## 后端 API

管理员接口（除登录外都需要 `Authorization: Bearer <token>`）：

```text
POST   /api/admin/auth/login
GET    /api/admin/stats
GET    /api/admin/users
PUT    /api/admin/users/{id}/status
DELETE /api/admin/users/{id}
GET    /api/admin/templates
POST   /api/admin/templates
PUT    /api/admin/templates/{id}
DELETE /api/admin/templates/{id}
GET    /api/admin/risk-rules
POST   /api/admin/risk-rules
PUT    /api/admin/risk-rules/{id}
DELETE /api/admin/risk-rules/{id}
GET    /api/admin/laws
POST   /api/admin/laws
PUT    /api/admin/laws/{id}
DELETE /api/admin/laws/{id}
GET    /api/admin/analyses
GET    /api/admin/analyses/{id}
GET    /api/admin/feedback
PUT    /api/admin/feedback/{id}/status
GET    /api/admin/ai-config
PUT    /api/admin/ai-config
```

客户端接口：

```text
POST   /api/client/auth/register
POST   /api/client/auth/login
GET    /api/client/auth/me         需要客户端 token
PUT    /api/client/profile         需要客户端 token
PUT    /api/client/password        需要客户端 token，修改密码
GET    /api/client/templates       公开
GET    /api/client/laws?keyword=   公开
GET    /api/client/analyses        需要客户端 token，仅返回当前用户记录
GET    /api/client/analyses/page?keyword=&days=&page=&size=  需要客户端 token，分页/搜索/日期筛选
GET    /api/client/analyses/{id}   需要客户端 token，仅返回当前用户记录
POST   /api/client/analyses        需要客户端 token，保存分析记录
PUT    /api/client/analyses/{id}/progress  需要客户端 token，保存已接受建议和修订版
DELETE /api/client/analyses/{id}   需要客户端 token，删除单条记录
DELETE /api/client/analyses        需要客户端 token，清空当前用户记录
POST   /api/client/feedback        需要客户端 token
POST   /api/client/ai/chat          需要客户端 token，AI 文本/图片/文档代理
POST   /api/client/reports/pdf      需要客户端 token，生成 A4 PDF 风险报告
POST   /api/client/contracts/revised/pdf  需要客户端 token，导出修订版合同 PDF
```

客户端 token 通过 `Authorization: Bearer <token>` 传递，账号和历史记录按用户隔离。

## AI 配置

AI 调用统一由后端代理，客户端不保存 API Key。

推荐流程：

1. 启动后端并登录管理端。
2. 进入“AI 设置”。
3. 填写 DeepSeek API Key，保存。
4. Key 会使用服务端密钥加密后存入 `system_config`，网页端只显示掩码。

首次启动也可以用环境变量兜底：

```bash
export DEEPSEEK_API_KEY="你的 DeepSeek key"
cd backend
./mvnw spring-boot:run
```

后端模型配置在 `backend/src/main/resources/application.yml`，也可以在管理端修改：

```yaml
ai:
  base-url: https://api.deepseek.com/v1
  files-url: https://api.deepseek.com/files
  api-key: ${DEEPSEEK_API_KEY:}
  model: deepseek-chat
  vision-model: deepseek-flash
```

- 数据库中存在加密 Key 时优先使用数据库 Key；否则使用 `DEEPSEEK_API_KEY`。
- TXT/粘贴合同正文：文本模型 `deepseek-chat`。
- 图片合同：视觉模型 `deepseek-flash`，通过 `image_url` 发送；多页图片按客户端页面顺序组成同一条用户消息。最多 8 张，每张不超过 10 MB，多张合计不超过 20 MB。
- PDF/Word：先上传 Files API，再用 `file_id` 引用解析。
- `USE_MOCK = true` 时客户端直接使用内置分析结果，不调用后端 AI。
- 真实接口失败、超时或返回 JSON 不合法时自动回退到本地分析结果。
- AI Key 加密密钥由 `JWT_SECRET` 派生；更换 `JWT_SECRET` 后，原数据库中的 Key 将无法解密，需要重新保存。
- 管理员默认密码为 `123456`，不提供修改入口，仅用于毕业设计演示。
- **不要把真实 key 提交到 GitHub**。

## 5–7 分钟客户端演示

1. **0:00–0:40 登录并导入合同**：在“我的”登录 `student01 / 123456`，回到首页点击“开始审查”，先选择文件、图片或粘贴文本，再进入对应导入界面。
2. **0:30–2:00 合同分析**：安全分、风险分布、风险条款；点开“提前退租押金不退”。
3. **2:00–2:30 条款解释**：返回分析页，展开条款，点一条无风险条款展示解释。
4. **2:30–3:40 建议修订版 + 对比**：接受 3–4 条建议，生成对比，展示估算分变化；可导出修订版合同 PDF，也可直接复审修订版合同查看剩余风险。
5. **3:40–4:40 谈判助手**：复制一条话术。
6. **4:40–5:30 导出报告**：生成 A4 PDF 报告并保存到模拟器文件系统。
7. **5:30–6:00 历史记录**：展示本地保存的分析记录。

管理端演示：登录 → 数据看板 → 用户管理 → 合同模板 → 风险规则 → 法条库 → 分析与反馈。

## 当前限制

- 客户端账号、资料和分析历史已经走后端；合同模板/法条仍使用客户端内置数据。
- AI 分析由后端代理；需要在管理端“AI 设置”保存 Key，或设置 `DEEPSEEK_API_KEY` 兜底，否则客户端回退到本地分析。
- 合同导入支持 TXT、文本粘贴、PDF、Word、JPG/JPEG、PNG、WebP；图片合同最多 8 张，可追加、调整页面顺序、逐张移除并重新识别。每张图片上限 10 MB，多张合计上限 20 MB。图片和多页 PDF 的解析质量依赖模型。
- 报告支持导出 A4 PDF，也可以在页面复制全文。
- TXT 可导出完整修订版合同；PDF/图片合同会先由 AI 提取完整条款，提取成功后可导出完整修订版合同，失败时退化为已接受修订条款清单。
- 首次分析最多输出 12 条风险；AI 复审可能发现第一轮未列出的风险。“估算分”只按已接受建议计算，不等于重新审查修订版合同的结果。
- 客户端底部导航为“首页 / 历史 / 我的”，登录、注册和个人信息在“我的”中。
- 法条库是内置的小型集合，不是完整法律数据库。
- MySQL 模式需要本机或 Docker 中的 MySQL 8.0；默认 H2 模式无需额外安装。

## 后续可做

- 合同模板、法条库改为从后端加载。
- 增加劳动合同、装修合同模板。
- 报告长图分享和更多 PDF 主题模板。
- 用真实用户测试校准风险分类和话术。

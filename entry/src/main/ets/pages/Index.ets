import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { fileIo, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import {
  COLOR_AMBER,
  COLOR_AMBER_BG,
  COLOR_BG,
  COLOR_BLUE,
  COLOR_BLUE_BG,
  COLOR_BORDER,
  COLOR_CARD,
  COLOR_CREAM,
  COLOR_GOLD,
  COLOR_GREEN,
  COLOR_GREEN_BG,
  COLOR_MUTED,
  COLOR_NAVY,
  COLOR_RED,
  COLOR_RED_BG,
  COLOR_SECONDARY,
  COLOR_SOFT,
  COLOR_SOFT_SAND,
  COLOR_TEXT,
  barColor,
  levelBg,
  levelColor,
  levelLabel,
  scoreColor,
  scoreLabel
} from '../common/Theme';
import { HomeReviewHero } from '../components/HomeReviewHero';
import { SAMPLE_ANALYSIS, SAMPLE_CONTRACT } from '../data/SampleData';
import {
  AnalysisContextData,
  AnalysisResult,
  CategoryScore,
  Clause,
  Contract,
  ContractTemplateInfo,
  DiffSegment,
  HistoryRecord,
  LegalBasis,
  NegotiationScript,
  RiskItem,
  UserAccount
} from '../model/Models';
import { AiService } from '../service/AiService';
import { AnalysisContextService } from '../service/AnalysisContextService';
import { copyText } from '../service/ClipboardService';
import { diffText } from '../service/DiffService';
import { AiAttachment, BackendService } from '../service/BackendService';
import { HistoryPage, HistoryService } from '../service/HistoryService';
import { buildReport } from '../service/ReportService';
import { UserService } from '../service/UserService';

enum AppScreen {
  Home,
  Analysis,
  Risk,
  Revision,
  Diff,
  Negotiation,
  Report,
  Guide,
  ImportContract,
  ClauseExplain,
  History,
  Profile,
  Feedback,
  Password,
  DeleteAccount,
  ExportTemplateSelection
}

interface ReportPdfNegotiation {
  tone: string;
  text: string;
}

interface ReportPdfRisk {
  level: string;
  riskType: string;
  title: string;
  clauseTitle: string;
  clauseText: string;
  reason: string;
  consequence: string;
  suggestion: string;
  revisedClause: string;
  accepted: boolean;
  legalBases: string[];
  negotiation: ReportPdfNegotiation[];
}

interface ReportPdfPayload {
  contractName: string;
  analyzedAt: string;
  originalScore: number;
  currentScore: number;
  highCount: number;
  mediumCount: number;
  lowCount: number;
  summary: string;
  acceptedCount: number;
  risks: ReportPdfRisk[];
}

interface ContractPdfClause {
  title: string;
  text: string;
  changed: boolean;
  originalText: string;
}

interface ContractPdfPayload {
  contractName: string;
  parties: string;
  address: string;
  signedDate: string;
  source: string;
  templateId?: number;
  clauses: ContractPdfClause[];
}

function isClauseHeading(line: string): boolean {
  const text: string = line.trim();
  if (text.length < 3 || !text.startsWith('第')) {
    return false;
  }
  const index: number = text.indexOf('条');
  return index > 1 && index <= 12;
}

function parseImportedContract(content: string): Contract {
  const normalized: string = content.split('\r').join('');
  const lines: string[] = normalized.split('\n');
  let name: string = '导入的租房合同';
  let parties: string = '';
  let address: string = '地址未识别';
  let partyCount: number = 0;

  for (const raw of lines) {
    const text: string = raw.trim();
    if (text.length === 0) {
      continue;
    }
    if (name === '导入的租房合同' && text.includes('合同') && text.length <= 40) {
      name = text;
    }
    const chineseColon: number = text.indexOf('：');
    const englishColon: number = text.indexOf(':');
    let firstColon: number = -1;
    if (chineseColon >= 0 && englishColon >= 0) {
      firstColon = Math.min(chineseColon, englishColon);
    } else {
      firstColon = chineseColon >= 0 ? chineseColon : englishColon;
    }
    if (partyCount < 2 && (text.includes('甲方') || text.includes('乙方')) &&
      !text.startsWith('第') && firstColon >= 0 && firstColon <= 15 && text.length <= 80) {
      parties = parties.length === 0 ? text : parties + '  ' + text;
      partyCount++;
    }
    if (address === '地址未识别' && text.includes('位于')) {
      const start: number = text.indexOf('位于') + 2;
      const end: number = text.indexOf('的房屋', start);
      if (end > start) {
        address = text.substring(start, end).trim();
      }
    }
    if (address === '地址未识别' &&
      (text.includes('地址') || text.includes('坐落') || text.includes('房屋位置'))) {
      address = text;
    }
  }

  const clauses: Clause[] = [];
  let index: number = 0;
  const hasHeading: boolean = lines.some((line: string) => isClauseHeading(line));
  if (hasHeading) {
    let currentTitle: string = '';
    let body: string[] = [];
    let started: boolean = false;
    for (const raw of lines) {
      const text: string = raw.trim();
      if (isClauseHeading(text)) {
        if (started && currentTitle.length > 0 && clauses.length < 40) {
          index++;
          clauses.push({
            id: 'c' + index.toString(),
            title: currentTitle,
            text: body.length > 0 ? body.join('\n') : currentTitle,
            explanation: '导入条款，系统将结合合同上下文进行风险审查。'
          });
        }
        currentTitle = text;
        body = [];
        started = true;
      } else if (started && text.length > 0) {
        body.push(text);
      }
    }
    if (started && currentTitle.length > 0 && clauses.length < 40) {
      index++;
      clauses.push({
        id: 'c' + index.toString(),
        title: currentTitle,
        text: body.length > 0 ? body.join('\n') : currentTitle,
        explanation: '导入条款，系统将结合合同上下文进行风险审查。'
      });
    }
  } else {
    const blocks: string[] = normalized.split('\n\n');
    for (const block of blocks) {
      const text: string = block.trim();
      if (text.length === 0 || clauses.length >= 40) {
        continue;
      }
      index++;
      const firstLine: string = text.split('\n')[0].trim();
      const title: string = firstLine.length > 24 ? firstLine.substring(0, 24) : firstLine;
      clauses.push({
        id: 'c' + index.toString(),
        title: title.length > 0 ? title : '合同条款 ' + index.toString(),
        text: text,
        explanation: '导入条款，系统将结合合同上下文进行风险审查。'
      });
    }
    if (clauses.length === 0 && normalized.trim().length > 0) {
      clauses.push({
        id: 'c1',
        title: '合同正文',
        text: normalized.trim(),
        explanation: '导入条款，系统将结合合同上下文进行风险审查。'
      });
    }
  }

  return {
    id: 'import_' + Date.now().toString(),
    name: name,
    parties: parties.length > 0 ? parties : '甲方 / 乙方',
    address: address,
    signedDate: '',
    clauses: clauses
  };
}

@Component
struct UserAvatar {
  @Prop avatarSize: number = 64;
  @Prop avatarStyle: string = 'emerald';
  @Prop initialText: string = '合';

  getColor(): string {
    if (this.avatarStyle === 'gold') {
      return '#B6762A';
    }
    if (this.avatarStyle === 'blue') {
      return '#356B72';
    }
    if (this.avatarStyle === 'rose') {
      return '#A9524E';
    }
    return '#2F7D5B';
  }

  build() {
    Stack() {
      Text(this.initialText)
        .fontSize(this.avatarSize * 0.38)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
    }
    .width(this.avatarSize)
    .height(this.avatarSize)
    .backgroundColor(this.getColor())
    .borderRadius(this.avatarSize / 2)
    .border({ width: 2, color: '#FFFFFF' })
  }
}

@Entry
@Component
struct Index {
  @State screen: AppScreen = AppScreen.Home;
  @State contract: Contract = SAMPLE_CONTRACT;
  @State analysis: AnalysisResult = SAMPLE_ANALYSIS;
  @State selectedRiskId: string = '';
  @State acceptedRiskIds: string[] = [];
  @State history: HistoryRecord[] = [];
  @State currentHistoryId: string = '';
  @State historyKeyword: string = '';
  @State historyDays: number = 0;
  @State historyPage: number = 0;
  @State historyTotal: number = 0;
  @State historyHasMore: boolean = false;
  @State historyLoading: boolean = false;
  @State contextLoading: boolean = false;
  @State contextReady: boolean = false;
  @State reportText: string = '';
  @State analyzing: boolean = false;
  @State preparingContract: boolean = false;
  @State showAllClauses: boolean = false;
  @State elapsedSeconds: number = 0;
  @State loggedIn: boolean = false;
  @State sessionChecked: boolean = false;
  @State navWidth: number = 0;
  @State navPressedTarget: number = -1;
  @State currentUser: UserAccount = { id: 0, username: '', nickname: '', phone: '', avatar: '' };
  @State authMode: string = 'login';
  @State loginUsername: string = '';
  @State loginPassword: string = '';
  @State registerUsername: string = '';
  @State registerPassword: string = '';
  @State registerNickname: string = '';
  @State registerPhone: string = '';
  @State profileNickname: string = '';
  @State profilePhone: string = '';
  @State profileAvatar: string = 'emerald';
  @State deletePassword: string = '';
  @State deleteSubmitting: boolean = false;
  @State feedbackType: string = '功能建议';
  @State feedbackContent: string = '';
  @State feedbackAnalysisId: string = '';
  @State feedbackSubmitting: boolean = false;
  @State oldPassword: string = '';
  @State newPassword: string = '';
  @State confirmPassword: string = '';
  @State passwordSubmitting: boolean = false;
  @State authLoading: boolean = false;
  @State importText: string = '';
  @State importMode: string = 'choose';
  @State importing: boolean = false;
  @State attachmentBase64: string = '';
  @State attachmentName: string = '';
  @State attachmentMime: string = '';
  @State imageAttachments: AiAttachment[] = [];
  @State imagePicking: boolean = false;
  @State imageRecognitionError: string = '';
  @State imageAnalysisFailed: boolean = false;
  @State explainClauseId: string = '';
  @State explainClauseTitle: string = '';
  @State explainClauseText: string = '';
  @State explainFallback: string = '';
  @State explainText: string = '';
  @State explainDisplayText: string = '';
  @State explainLoading: boolean = false;
  @State explainUsingFallback: boolean = false;
  @State explainError: string = '';
  @State explainFromRisk: boolean = false;
  @State pdfExporting: boolean = false;
  @State contractPdfExporting: boolean = false;
  @State exportTemplates: ContractTemplateInfo[] = [];
  @State exportTemplateLoading: boolean = false;
  @State exportTemplateError: string = '';
  @State selectedExportTemplateId: number = 0;
  @State exportReturnScreen: AppScreen = AppScreen.Analysis;
  private timerId: number = -1;
  private explainTimerId: number = -1;
  private diffScroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.loadSession();
  }

  aboutToDisappear(): void {
    this.stopTimer();
    this.stopExplainTyping();
  }

  getGreeting(): string {
    const hour: number = new Date().getHours();
    if (hour < 6) {
      return '夜深了';
    }
    if (hour < 12) {
      return '早上好';
    }
    if (hour < 14) {
      return '中午好';
    }
    if (hour < 18) {
      return '下午好';
    }
    return '晚上好';
  }

  getDisplayName(): string {
    if (this.currentUser.nickname.length > 0) {
      return this.currentUser.nickname;
    }
    if (this.currentUser.username.length > 0) {
      return this.currentUser.username;
    }
    return '同学';
  }

  getAvatarColor(style: string): string {
    if (style === 'gold') {
      return '#B6762A';
    }
    if (style === 'blue') {
      return '#356B72';
    }
    if (style === 'rose') {
      return '#A9524E';
    }
    return COLOR_NAVY;
  }

  getAvatarInitial(): string {
    if (this.currentUser.nickname.length > 0) {
      return this.currentUser.nickname.substring(0, 1);
    }
    if (this.currentUser.username.length > 0) {
      return this.currentUser.username.substring(0, 1).toUpperCase();
    }
    return '合';
  }

  getNavIndicatorX(): number {
    if (this.navWidth <= 0) {
      return 0;
    }
    let index: number = 0;
    if (this.screen === AppScreen.History) {
      index = 1;
    } else if (this.screen === AppScreen.Profile) {
      index = 2;
    }
    const itemWidth: number = this.navWidth / 3;
    return itemWidth * index + 4;
  }

  startTimer(): void {
    this.stopTimer();
    this.elapsedSeconds = 0;
    this.timerId = setInterval(() => {
      this.elapsedSeconds = this.elapsedSeconds + 1;
    }, 1000);
  }

  stopTimer(): void {
    if (this.timerId !== -1) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  stopExplainTyping(): void {
    if (this.explainTimerId !== -1) {
      clearInterval(this.explainTimerId);
      this.explainTimerId = -1;
    }
  }

  startExplainTyping(text: string): void {
    this.stopExplainTyping();
    this.explainDisplayText = '';
    if (text.length === 0) {
      return;
    }
    const step: number = Math.max(1, Math.ceil(text.length / 80));
    let index: number = 0;
    this.explainTimerId = setInterval(() => {
      index += step;
      if (index >= text.length) {
        this.explainDisplayText = text;
        this.stopExplainTyping();
      } else {
        this.explainDisplayText = text.substring(0, index);
      }
    }, 24);
  }

  async loadHistory(): Promise<void> {
    if (!this.loggedIn) {
      this.history = [];
      this.historyTotal = 0;
      this.historyHasMore = false;
      return;
    }
    if (this.historyLoading) {
      return;
    }
    this.historyLoading = true;
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const page: HistoryPage = await HistoryService.loadPage(context, this.historyKeyword.trim(),
        this.historyDays, 0, 10);
      this.history = page.records;
      this.historyTotal = page.total;
      this.historyHasMore = page.hasMore;
      this.historyPage = 0;
    } catch (error) {
      promptAction.showToast({ message: '历史记录加载失败：' + (error as Error).message });
    } finally {
      this.historyLoading = false;
    }
  }

  async loadMoreHistory(): Promise<void> {
    if (!this.loggedIn || this.historyLoading || !this.historyHasMore) {
      return;
    }
    this.historyLoading = true;
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const nextPage: number = this.historyPage + 1;
      const page: HistoryPage = await HistoryService.loadPage(context, this.historyKeyword.trim(),
        this.historyDays, nextPage, 10);
      const seen: string[] = [];
      const merged: HistoryRecord[] = [];
      for (const record of this.history) {
        seen.push(record.id);
        merged.push(record);
      }
      for (const record of page.records) {
        if (seen.indexOf(record.id) < 0) {
          merged.push(record);
        }
      }
      this.history = merged;
      this.historyTotal = page.total;
      this.historyHasMore = page.hasMore;
      this.historyPage = nextPage;
    } catch (error) {
      promptAction.showToast({ message: '加载更多失败：' + (error as Error).message });
    } finally {
      this.historyLoading = false;
    }
  }

  applyHistoryFilter(): void {
    this.loadHistory();
  }

  setHistoryDays(days: number): void {
    this.historyDays = days;
    this.loadHistory();
  }

  hasHistoryFilter(): boolean {
    return this.historyKeyword.trim().length > 0 || this.historyDays > 0;
  }

  resetHistoryFilter(): void {
    this.historyKeyword = '';
    this.historyDays = 0;
    this.loadHistory();
  }

  confirmDeleteHistory(record: HistoryRecord): void {
    AlertDialog.show({
      title: '删除审查记录',
      message: '确定删除「' + record.contractName + '」吗？删除后无法恢复。',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: COLOR_RED,
        action: () => {
          this.deleteHistoryRecord(record.id);
        }
      }
    });
  }

  async deleteHistoryRecord(id: string): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      await HistoryService.delete(context, id);
      promptAction.showToast({ message: '已删除该记录' });
      await this.loadHistory();
    } catch (error) {
      promptAction.showToast({ message: '删除失败：' + (error as Error).message });
    }
  }

  async loadAnalysisContext(): Promise<void> {
    if (!this.loggedIn || this.contextLoading) {
      return;
    }
    this.contextLoading = true;
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const data: AnalysisContextData | undefined = await AnalysisContextService.refresh(context);
      this.contextReady = data !== undefined;
    } catch (error) {
      this.contextReady = false;
    } finally {
      this.contextLoading = false;
    }
  }

  async loadSession(): Promise<void> {
    const context = getContext(this) as common.UIAbilityContext;
    const user = await UserService.getSession(context);
    if (user !== undefined) {
      this.currentUser = user;
      this.loggedIn = true;
      this.profileNickname = user.nickname;
      this.profilePhone = user.phone;
      this.profileAvatar = user.avatar !== undefined && user.avatar !== null && user.avatar.length > 0
        ? user.avatar : 'emerald';
      await this.loadHistory();
      await this.loadAnalysisContext();
    } else {
      this.loggedIn = false;
      this.currentUser = { id: 0, username: '', nickname: '', phone: '', avatar: '' };
      this.history = [];
      this.currentHistoryId = '';
      this.contextReady = false;
      AnalysisContextService.clear();
      this.analysis = SAMPLE_ANALYSIS;
      this.acceptedRiskIds = [];
      this.selectedRiskId = '';
      this.showAllClauses = false;
    }
    this.sessionChecked = true;
  }

  async handleLogin(): Promise<void> {
    if (this.loginUsername.length === 0 || this.loginPassword.length === 0) {
      promptAction.showToast({ message: '请输入用户名和密码' });
      return;
    }
    if (!this.isValidUsername(this.loginUsername.trim()) || this.loginPassword.length < 6) {
      promptAction.showToast({ message: '用户名或密码错误' });
      return;
    }
    this.authLoading = true;
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const user = await UserService.login(context, this.loginUsername.trim(), this.loginPassword);
      this.currentUser = user;
      this.loggedIn = true;
      this.profileNickname = user.nickname;
      this.profilePhone = user.phone;
      this.profileAvatar = user.avatar !== undefined && user.avatar !== null && user.avatar.length > 0
        ? user.avatar : 'emerald';
      this.loginPassword = '';
      this.analysis = SAMPLE_ANALYSIS;
      this.acceptedRiskIds = [];
      this.historyKeyword = '';
      this.historyDays = 0;
      this.screen = AppScreen.Home;
      this.loadHistory();
      await this.loadAnalysisContext();
      promptAction.showToast({ message: '登录成功' });
    } catch (error) {
      promptAction.showToast({ message: (error as Error).message });
    } finally {
      this.authLoading = false;
    }
  }

  async handleRegister(): Promise<void> {
    if (this.registerUsername.length === 0 || this.registerPassword.length === 0) {
      promptAction.showToast({ message: '请输入用户名和密码' });
      return;
    }
    if (!this.isValidUsername(this.registerUsername.trim())) {
      promptAction.showToast({ message: '用户名需为 3-20 位字母、数字或下划线' });
      return;
    }
    if (!this.isValidPassword(this.registerPassword)) {
      promptAction.showToast({ message: '密码长度需为 6-32 位' });
      return;
    }
    if (this.registerNickname.trim().length > 20) {
      promptAction.showToast({ message: '昵称不能超过 20 个字符' });
      return;
    }
    if (!this.isValidPhone(this.registerPhone.trim())) {
      promptAction.showToast({ message: '请输入 11 位手机号' });
      return;
    }
    this.authLoading = true;
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const user = await UserService.register(context, this.registerUsername.trim(), this.registerPassword,
        this.registerNickname.trim(), this.registerPhone.trim());
      this.currentUser = user;
      this.loggedIn = true;
      this.profileNickname = user.nickname;
      this.profilePhone = user.phone;
      this.profileAvatar = user.avatar !== undefined && user.avatar !== null && user.avatar.length > 0
        ? user.avatar : 'emerald';
      this.registerPassword = '';
      this.authMode = 'login';
      this.analysis = SAMPLE_ANALYSIS;
      this.acceptedRiskIds = [];
      this.historyKeyword = '';
      this.historyDays = 0;
      this.screen = AppScreen.Home;
      this.loadHistory();
      await this.loadAnalysisContext();
      promptAction.showToast({ message: '注册成功' });
    } catch (error) {
      promptAction.showToast({ message: (error as Error).message });
    } finally {
      this.authLoading = false;
    }
  }

  async handleLogout(): Promise<void> {
    const context = getContext(this) as common.UIAbilityContext;
    await UserService.logout(context);
    this.loggedIn = false;
    this.currentUser = { id: 0, username: '', nickname: '', phone: '', avatar: '' };
    this.profileNickname = '';
    this.profilePhone = '';
    this.profileAvatar = 'emerald';
    this.authMode = 'login';
    this.loginUsername = '';
    this.loginPassword = '';
    this.registerUsername = '';
    this.registerPassword = '';
    this.registerNickname = '';
    this.registerPhone = '';
    this.history = [];
    this.currentHistoryId = '';
    this.historyKeyword = '';
    this.historyDays = 0;
    this.historyTotal = 0;
    this.historyHasMore = false;
    this.contextReady = false;
    AnalysisContextService.clear();
    this.analysis = SAMPLE_ANALYSIS;
    this.acceptedRiskIds = [];
    this.selectedRiskId = '';
    this.showAllClauses = false;
    this.screen = AppScreen.Home;
    promptAction.showToast({ message: '已退出登录' });
  }

  async saveProfile(): Promise<void> {
    if (this.profileNickname.trim().length === 0) {
      promptAction.showToast({ message: '请输入昵称' });
      return;
    }
    if (this.profileNickname.trim().length > 20) {
      promptAction.showToast({ message: '昵称不能超过 20 个字符' });
      return;
    }
    if (!this.isValidPhone(this.profilePhone.trim())) {
      promptAction.showToast({ message: '请输入 11 位手机号' });
      return;
    }
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const user = await UserService.updateProfile(context,
        this.profileNickname.trim(), this.profilePhone.trim(), this.profileAvatar);
      this.currentUser = user;
      this.profileNickname = user.nickname;
      this.profilePhone = user.phone;
      this.profileAvatar = user.avatar !== undefined && user.avatar !== null && user.avatar.length > 0
        ? user.avatar : 'emerald';
      promptAction.showToast({ message: '个人信息已保存' });
    } catch (error) {
      promptAction.showToast({ message: (error as Error).message });
    }
  }

  goTab(target: AppScreen): void {
    if (target === AppScreen.History) {
      this.loadHistory();
    }
    if (target === AppScreen.Profile) {
      this.loadSession();
    }
    this.screen = target;
  }

  async saveHistory(): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const revised: Contract | undefined = this.buildRevisedContract();
      const record: HistoryRecord = await HistoryService.save(context, this.analysis,
        JSON.stringify(this.contract),
        revised !== undefined ? JSON.stringify(revised) : '',
        JSON.stringify(this.acceptedRiskIds));
      this.currentHistoryId = record.id;
      this.historyTotal = this.historyTotal + 1;
      const next: HistoryRecord[] = [record];
      for (const item of this.history) {
        if (item.id !== record.id) {
          next.push(item);
        }
      }
      this.history = next.slice(0, 20);
      if (this.acceptedRiskIds.length > 0) {
        this.saveHistoryProgress();
      }
    } catch (error) {
      promptAction.showToast({ message: '分析记录保存失败：' + (error as Error).message });
    }
  }

  async saveHistoryProgress(): Promise<void> {
    if (this.currentHistoryId.length === 0) {
      return;
    }
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const revised: Contract | undefined = this.buildRevisedContract();
      await HistoryService.updateProgress(context, this.currentHistoryId,
        JSON.stringify(this.acceptedRiskIds),
        revised !== undefined ? JSON.stringify(revised) : '');
    } catch (error) {
      // 进度保存失败不打断用户操作，下一次接受/取消时会再次保存。
    }
  }

  async clearHistory(): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      await HistoryService.clear(context);
      this.history = [];
      this.currentHistoryId = '';
      this.historyTotal = 0;
      this.historyHasMore = false;
      this.historyPage = 0;
    } catch (error) {
      promptAction.showToast({ message: '清空历史失败：' + (error as Error).message });
    }
  }

  openGuide(): void {
    this.screen = AppScreen.Guide;
  }

  openFeedback(): void {
    this.feedbackType = '功能建议';
    this.feedbackContent = '';
    this.feedbackAnalysisId = '';
    this.loadHistory();
    this.screen = AppScreen.Feedback;
  }

  async submitFeedback(): Promise<void> {
    const text: string = this.feedbackContent.trim();
    if (text.length < 10) {
      promptAction.showToast({ message: '请至少填写 10 个字的问题描述' });
      return;
    }
    this.feedbackSubmitting = true;
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const token: string = await UserService.getToken(context);
      if (token.length === 0) {
        promptAction.showToast({ message: '请先登录' });
        return;
      }
      await BackendService.submitFeedback(token, this.feedbackAnalysisId,
        '[' + this.feedbackType + '] ' + text);
      this.feedbackContent = '';
      this.feedbackAnalysisId = '';
      promptAction.showToast({ message: '反馈已提交，管理员会尽快查看' });
      this.screen = AppScreen.Profile;
    } catch (error) {
      promptAction.showToast({ message: '提交失败：' + (error as Error).message });
    } finally {
      this.feedbackSubmitting = false;
    }
  }

  isValidUsername(value: string): boolean {
    return /^[A-Za-z0-9_]{3,20}$/.test(value);
  }

  isValidPassword(value: string): boolean {
    return value.length >= 6 && value.length <= 32;
  }

  isValidPhone(value: string): boolean {
    return value.length === 0 || /^1[3-9]\d{9}$/.test(value);
  }

  openPassword(): void {
    this.oldPassword = '';
    this.newPassword = '';
    this.confirmPassword = '';
    this.screen = AppScreen.Password;
  }

  async changePassword(): Promise<void> {
    if (this.oldPassword.length === 0) {
      promptAction.showToast({ message: '请输入当前密码' });
      return;
    }
    if (!this.isValidPassword(this.newPassword)) {
      promptAction.showToast({ message: '新密码长度需为 6-32 位' });
      return;
    }
    if (this.newPassword === this.oldPassword) {
      promptAction.showToast({ message: '新密码不能与当前密码相同' });
      return;
    }
    if (this.newPassword !== this.confirmPassword) {
      promptAction.showToast({ message: '两次输入的新密码不一致' });
      return;
    }
    this.passwordSubmitting = true;
    try {
      const context = getContext(this) as common.UIAbilityContext;
      await UserService.changePassword(context, this.oldPassword, this.newPassword);
      this.oldPassword = '';
      this.newPassword = '';
      this.confirmPassword = '';
      promptAction.showToast({ message: '密码已修改' });
      this.screen = AppScreen.Profile;
    } catch (error) {
      promptAction.showToast({ message: (error as Error).message });
    } finally {
      this.passwordSubmitting = false;
    }
  }

  openDeleteAccount(): void {
    this.deletePassword = '';
    this.screen = AppScreen.DeleteAccount;
  }

  async deleteAccount(): Promise<void> {
    if (this.deletePassword.length === 0) {
      promptAction.showToast({ message: '请输入密码确认注销' });
      return;
    }
    this.deleteSubmitting = true;
    try {
      const context = getContext(this) as common.UIAbilityContext;
      await UserService.deleteAccount(context, this.deletePassword);
      this.loggedIn = false;
      this.currentUser = { id: 0, username: '', nickname: '', phone: '', avatar: '' };
      this.profileNickname = '';
      this.profilePhone = '';
      this.profileAvatar = 'emerald';
      this.deletePassword = '';
      this.history = [];
      this.historyTotal = 0;
      this.historyHasMore = false;
      this.historyKeyword = '';
      this.historyDays = 0;
      this.currentHistoryId = '';
      AnalysisContextService.clear();
      this.screen = AppScreen.Home;
      promptAction.showToast({ message: '账号已注销' });
    } catch (error) {
      promptAction.showToast({ message: (error as Error).message });
    } finally {
      this.deleteSubmitting = false;
    }
  }

  openImport(): void {
    this.importMode = 'choose';
    this.loadAnalysisContext();
    this.screen = AppScreen.ImportContract;
  }

  chooseImportMode(mode: string): void {
    this.importMode = mode;
  }

  backToImportModes(): void {
    this.importMode = 'choose';
  }

  getImportModeTitle(): string {
    if (this.importMode === 'file') {
      return '上传合同文件';
    }
    if (this.importMode === 'images') {
      return '上传合同图片';
    }
    return '粘贴合同正文';
  }

  getFileMime(fileName: string): string {
    const lower: string = fileName.toLowerCase();
    if (lower.endsWith('.pdf')) {
      return 'application/pdf';
    }
    if (lower.endsWith('.docx')) {
      return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    }
    if (lower.endsWith('.doc')) {
      return 'application/msword';
    }
    if (lower.endsWith('.png')) {
      return 'image/png';
    }
    if (lower.endsWith('.webp')) {
      return 'image/webp';
    }
    if (lower.endsWith('.gif')) {
      return 'image/gif';
    }
    return 'image/jpeg';
  }

  async pickContractImages(): Promise<void> {
    if (this.importing || this.imagePicking) {
      return;
    }
    this.imagePicking = true;
    try {
      const imagePicker = new picker.PhotoViewPicker();
      const options = new picker.PhotoSelectOptions();
      const remaining: number = 8 - this.imageAttachments.length;
      if (remaining <= 0) {
        promptAction.showToast({ message: '最多选择 8 张合同图片' });
        return;
      }
      options.maxSelectNumber = remaining;
      options.MIMEType = picker.PhotoViewMIMETypes.IMAGE_TYPE;
      const result: picker.PhotoSelectResult = await imagePicker.select(options);
      const uris: string[] = result.photoUris;
      const oldCount: number = this.imageAttachments.length;
      const next: AiAttachment[] = this.imageAttachments.slice();
      let totalBytes: number = 0;
      for (const image of next) {
        const padding: number = image.base64.endsWith('==') ? 2 : (image.base64.endsWith('=') ? 1 : 0);
        totalBytes += image.base64.length * 3 / 4 - padding;
      }
      for (const uri of uris) {
        if (next.length >= 8) {
          break;
        }
        const lastSlash: number = uri.lastIndexOf('/');
        const fileName: string = decodeURIComponent(lastSlash >= 0 ? uri.substring(lastSlash + 1) : uri);
        const file: fileIo.File = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
        try {
          const stat: fileIo.Stat = fileIo.statSync(file.fd);
          if (stat.size <= 0 || stat.size > 10 * 1024 * 1024) {
            throw new Error(fileName + ' 大小超出限制（每张图片不超过 10 MB）');
          }
          totalBytes += stat.size;
          if (totalBytes > 20 * 1024 * 1024) {
            throw new Error('合同图片合计不能超过 20 MB');
          }
          const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
          if (fileIo.readSync(file.fd, buffer) !== stat.size) {
            throw new Error(fileName + ' 未能完整读取');
          }
          next.push({
            base64: new util.Base64Helper().encodeToStringSync(new Uint8Array(buffer)),
            name: fileName,
            mime: this.getFileMime(fileName)
          });
        } finally {
          fileIo.closeSync(file);
        }
      }
      if (uris.length > 0) {
        this.imageAttachments = next;
        this.attachmentBase64 = '';
        this.attachmentName = '';
        this.attachmentMime = '';
        this.importText = '';
        this.imageRecognitionError = '';
        promptAction.showToast({ message: '已添加 ' + (next.length - oldCount).toString() + ' 张合同图片' });
      }
    } catch (error) {
      promptAction.showToast({ message: '图片读取失败：' + (error as Error).message });
    } finally {
      this.imagePicking = false;
    }
  }

  removeContractImage(index: number): void {
    this.imageAttachments = this.imageAttachments.filter((_item: AiAttachment, itemIndex: number) =>
      itemIndex !== index);
    if (this.imageAttachments.length === 0) {
      this.imageRecognitionError = '';
      this.imageAnalysisFailed = false;
    }
  }

  moveContractImage(index: number, direction: number): void {
    const target: number = index + direction;
    if (target < 0 || target >= this.imageAttachments.length) {
      return;
    }
    const next: AiAttachment[] = this.imageAttachments.slice();
    const current: AiAttachment = next[index];
    next[index] = next[target];
    next[target] = current;
    this.imageAttachments = next;
  }

  clearAttachments(): void {
    this.attachmentBase64 = '';
    this.attachmentName = '';
    this.attachmentMime = '';
    this.imageAttachments = [];
    this.imageRecognitionError = '';
    this.imageAnalysisFailed = false;
  }

  async pickContractFile(): Promise<void> {
    if (this.importing) {
      return;
    }
    this.importing = true;
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const documentPicker = new picker.DocumentViewPicker(context);
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['.txt', '.pdf', '.doc', '.docx'];
      const uris: string[] = await documentPicker.select(options);
      if (uris.length === 0) {
        return;
      }
      const lastSlash: number = uris[0].lastIndexOf('/');
      const fileName: string = decodeURIComponent(lastSlash >= 0 ? uris[0].substring(lastSlash + 1) : uris[0]);
      const lower: string = fileName.toLowerCase();
      const file: fileIo.File = fileIo.openSync(uris[0], fileIo.OpenMode.READ_ONLY);
      try {
        const stat: fileIo.Stat = fileIo.statSync(file.fd);
        const limit: number = lower.endsWith('.txt') ? 1024 * 1024 : 25 * 1024 * 1024;
        if (stat.size <= 0 || stat.size > limit) {
          throw new Error('文件大小超出限制');
        }
        const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
        fileIo.readSync(file.fd, buffer);
        if (lower.endsWith('.txt')) {
          const decoder = new util.TextDecoder('utf-8');
          this.importText = decoder.decodeToString(new Uint8Array(buffer));
          this.clearAttachments();
          promptAction.showToast({ message: '文本合同读取成功，请确认后开始审查' });
        } else {
          this.clearAttachments();
          this.imageRecognitionError = '';
          this.attachmentBase64 = new util.Base64Helper().encodeToStringSync(new Uint8Array(buffer));
          this.attachmentName = fileName;
          this.attachmentMime = this.getFileMime(fileName);
          this.importText = '';
          promptAction.showToast({ message: '合同文件已选择，可由 AI 直接解析' });
        }
      } finally {
        fileIo.closeSync(file);
      }
    } catch (error) {
      promptAction.showToast({ message: '读取失败：' + (error as Error).message });
    } finally {
      this.importing = false;
    }
  }

  importAndAnalyze(): void {
    if (this.importMode === 'images' && this.imageAttachments.length > 0) {
      const firstName: string = this.imageAttachments[0].name;
      const dot: number = firstName.lastIndexOf('.');
      const contractName: string = dot > 0 ? firstName.substring(0, dot) : firstName;
      this.contract = {
        id: 'attachment_' + Date.now().toString(),
        name: contractName.length > 0 ? contractName : '导入的合同',
        parties: '上传图片合同',
        address: this.imageAttachments.length.toString() + ' 页图片',
        signedDate: '',
        clauses: [{ id: 'c1', title: '图片合同', text: '合同内容由 AI 按页面顺序提取。',
          explanation: '多页图片合同由视觉模型连续识别。' }]
      };
      this.analysis = SAMPLE_ANALYSIS;
      this.acceptedRiskIds = [];
      this.showAllClauses = false;
      this.imageRecognitionError = '';
      this.imageAnalysisFailed = false;
      promptAction.showToast({ message: '开始按页面顺序识别合同' });
      this.startAnalysis();
      return;
    }
    if (this.importMode === 'file' && this.attachmentBase64.length > 0) {
      const sourceName: string = this.attachmentName;
      const dot: number = sourceName.lastIndexOf('.');
      const name: string = dot > 0 ? sourceName.substring(0, dot) : sourceName;
      this.contract = {
        id: 'attachment_' + Date.now().toString(),
        name: name.length > 0 ? name : '导入的合同',
        parties: '上传文件',
        address: sourceName,
        signedDate: '',
        clauses: [{
          id: 'c1',
          title: '合同文件',
          text: '合同内容由 AI 从上传文件中解析。',
          explanation: '文件合同由视觉或文档模型直接读取。'
        }]
      };
      this.analysis = SAMPLE_ANALYSIS;
      this.acceptedRiskIds = [];
      this.showAllClauses = false;
      promptAction.showToast({ message: '开始解析合同文件' });
      this.startAnalysis();
      return;
    }

    if (this.importMode !== 'text') {
      promptAction.showToast({ message: '请先选择要审查的合同内容' });
      return;
    }
    const text: string = this.importText.trim();
    if (text.length < 20) {
      promptAction.showToast({ message: '请粘贴或上传完整的合同文本' });
      return;
    }
    const imported: Contract = parseImportedContract(text);
    if (imported.clauses.length === 0) {
      promptAction.showToast({ message: '未识别到合同条款，请检查文本内容' });
      return;
    }
    this.clearAttachments();
    this.contract = imported;
    this.analysis = SAMPLE_ANALYSIS;
    this.acceptedRiskIds = [];
    this.showAllClauses = false;
    promptAction.showToast({ message: '已导入 ' + imported.clauses.length.toString() + ' 条条款' });
    this.startAnalysis();
  }

  startAnalysis(): void {
    if (!this.loggedIn) {
      promptAction.showToast({ message: '请先登录后开始审查' });
      this.screen = AppScreen.Profile;
      return;
    }
    if (this.attachmentBase64.length > 0 || this.imageAttachments.length > 0) {
      this.startFileAnalysis();
      return;
    }
    this.acceptedRiskIds = [];
    this.currentHistoryId = '';
    this.preparingContract = false;
    this.analyzing = true;
    this.screen = AppScreen.Analysis;
    this.startTimer();
    const context = getContext(this) as common.UIAbilityContext;
    AiService.analyze(this.contract, context).then((result: AnalysisResult) => {
      this.finishAnalysis(result);
    }).catch(() => {
      this.finishAnalysis(SAMPLE_ANALYSIS);
    });
  }

  async startFileAnalysis(): Promise<void> {
    const context = getContext(this) as common.UIAbilityContext;
    const base64: string = this.attachmentBase64;
    const attachmentName: string = this.attachmentName;
    const attachmentMime: string = this.attachmentMime;
    const imageAttachments: AiAttachment[] = this.imageAttachments.slice();
    const placeholder: Contract = this.contract;
    this.acceptedRiskIds = [];
    this.currentHistoryId = '';
    this.analyzing = true;
    this.preparingContract = true;
    this.screen = AppScreen.Analysis;
    this.startTimer();
    try {
      let extracted: Contract;
      if (imageAttachments.length > 0) {
        extracted = await AiService.extractContractFromImages(placeholder.name, context, imageAttachments);
      } else {
        extracted = await AiService.extractContractFromFile(placeholder.name, context,
          base64, attachmentName, attachmentMime);
      }
      this.contract = extracted;
      this.clearAttachments();
      this.preparingContract = false;
      const result: AnalysisResult = await AiService.analyze(extracted, context);
      this.finishAnalysis(result);
    } catch (error) {
      this.preparingContract = false;
      try {
        if (imageAttachments.length > 0) {
          const result: AnalysisResult = await AiService.analyzeImageFiles(placeholder, context, imageAttachments);
          this.imageRecognitionError = '未能提取完整条款，当前结果为图片直接分析；可返回调整顺序后重新识别。';
          this.finishAnalysis(result);
          return;
        } else {
          const result: AnalysisResult = await AiService.analyzeFile(placeholder, context,
            base64, attachmentName, attachmentMime);
          this.finishAnalysis(result);
        }
      } catch (fallbackError) {
          this.imageRecognitionError = (error as Error).message;
          this.imageAnalysisFailed = true;
          this.finishAnalysis(SAMPLE_ANALYSIS);
      }
    }
  }

  finishAnalysis(result: AnalysisResult): void {
    this.stopTimer();
    this.analysis = result;
    this.analyzing = false;
    this.preparingContract = false;
    if (this.imageAnalysisFailed) {
      return;
    }
    this.saveHistory();
  }

  openHistory(record: HistoryRecord): void {
    let parsed: AnalysisResult;
    try {
      const stored: AnalysisResult = JSON.parse(record.resultJson) as AnalysisResult;
      parsed = stored !== null && stored.risks !== undefined && stored.risks !== null
        ? stored : this.buildHistoryAnalysis(record);
    } catch (error) {
      parsed = this.buildHistoryAnalysis(record);
    }
    this.analysis = parsed;
    this.contract = this.restoreHistoryContract(record, parsed);
    this.acceptedRiskIds = this.parseAcceptedRiskIds(record.acceptedRiskIds);
    this.currentHistoryId = record.id;
    this.selectedRiskId = '';
    this.showAllClauses = false;
    this.imageAnalysisFailed = false;
    this.imageRecognitionError = '';
    this.screen = AppScreen.Analysis;
  }

  restoreHistoryContract(record: HistoryRecord, analysis: AnalysisResult): Contract {
    if (record.contractJson !== undefined && record.contractJson !== null && record.contractJson.length > 0) {
      try {
        const saved: Contract = JSON.parse(record.contractJson) as Contract;
        if (saved !== null && saved.clauses !== undefined && saved.clauses !== null &&
          saved.clauses.length > 0) {
          return saved;
        }
      } catch (error) {
        // 旧记录没有合同 JSON 或内容损坏时，退回按风险条款还原。
      }
    }
    const clauses: Clause[] = [];
    const seenClauseIds: string[] = [];
    for (const risk of analysis.risks) {
      const clauseId: string = risk.clauseId.length > 0 ? risk.clauseId : 'history_' + risk.id;
      if (seenClauseIds.indexOf(clauseId) >= 0) {
        continue;
      }
      seenClauseIds.push(clauseId);
      clauses.push({
        id: clauseId,
        title: risk.clauseTitle.length > 0 ? risk.clauseTitle : risk.title,
        text: risk.clauseText.length > 0 ? risk.clauseText : risk.reason,
        explanation: risk.reason
      });
    }
    if (clauses.length === 0) {
      clauses.push({
        id: 'history_summary',
        title: '历史审查摘要',
        text: analysis.summary,
        explanation: '该记录来自旧版本，未保存合同正文，仅能查看分析摘要。'
      });
    }
    return {
      id: 'history_' + record.id,
      name: record.contractName,
      parties: '历史记录',
      address: '',
      signedDate: '',
      clauses: clauses
    };
  }

  parseAcceptedRiskIds(value: string): string[] {
    if (value === undefined || value === null || value.length === 0) {
      return [];
    }
    try {
      const ids: string[] = JSON.parse(value) as string[];
      return ids;
    } catch (error) {
      return value.split(',').filter((item: string) => item.length > 0);
    }
  }

  buildHistoryAnalysis(record: HistoryRecord): AnalysisResult {
    return {
      contractId: '',
      contractName: record.contractName,
      analyzedAt: record.analyzedAt,
      source: record.source,
      overallScore: record.score,
      highCount: record.highCount,
      mediumCount: record.mediumCount,
      lowCount: record.lowCount,
      summary: record.summary,
      categoryScores: [],
      risks: []
    };
  }

  back(): void {
    if (this.screen === AppScreen.ClauseExplain) {
      this.stopExplainTyping();
    }
    if (this.screen === AppScreen.ExportTemplateSelection) {
      this.screen = this.exportReturnScreen;
      this.selectedExportTemplateId = 0;
      return;
    }
    if (this.screen === AppScreen.Feedback || this.screen === AppScreen.Password ||
      this.screen === AppScreen.DeleteAccount) {
      this.screen = AppScreen.Profile;
    } else if (this.screen === AppScreen.Analysis || this.screen === AppScreen.History ||
      this.screen === AppScreen.Guide || this.screen === AppScreen.ImportContract) {
      this.screen = AppScreen.Home;
    } else if (this.screen === AppScreen.Risk) {
      this.screen = AppScreen.Analysis;
    } else if (this.screen === AppScreen.ClauseExplain) {
      this.screen = this.explainFromRisk ? AppScreen.Risk : AppScreen.Analysis;
    } else if (this.screen === AppScreen.Revision || this.screen === AppScreen.Diff ||
      this.screen === AppScreen.Negotiation || this.screen === AppScreen.Report) {
      this.screen = AppScreen.Analysis;
    }
  }

  getSelectedRisk(): RiskItem | undefined {
    for (const risk of this.analysis.risks) {
      if (risk.id === this.selectedRiskId) {
        return risk;
      }
    }
    return undefined;
  }

  getRiskForClause(clauseId: string): RiskItem | undefined {
    for (const risk of this.analysis.risks) {
      if (risk.clauseId === clauseId) {
        return risk;
      }
    }
    return undefined;
  }

  openRisk(riskId: string): void {
    this.selectedRiskId = riskId;
    this.screen = AppScreen.Risk;
  }

  openClause(clause: Clause): void {
    this.explainFromRisk = false;
    this.explainClauseId = clause.id;
    this.explainClauseTitle = clause.title;
    this.explainClauseText = clause.text;
    this.explainFallback = clause.explanation;
    this.explainText = '';
    this.explainDisplayText = '';
    this.explainError = '';
    this.explainUsingFallback = false;
    this.stopExplainTyping();
    this.screen = AppScreen.ClauseExplain;
    this.loadClauseExplanation();
  }

  openRiskExplanation(risk: RiskItem): void {
    const clause: Clause = {
      id: risk.clauseId,
      title: risk.clauseTitle,
      text: risk.clauseText.length > 0 ? risk.clauseText : risk.title,
      explanation: risk.reason
    };
    this.openClause(clause);
    this.explainFromRisk = true;
  }

  async loadClauseExplanation(): Promise<void> {
    this.stopExplainTyping();
    this.explainText = '';
    this.explainDisplayText = '';
    this.explainError = '';
    this.explainUsingFallback = false;
    this.explainLoading = true;
    const clause: Clause = {
      id: this.explainClauseId,
      title: this.explainClauseTitle,
      text: this.explainClauseText,
      explanation: this.explainFallback
    };
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const answer: string = await AiService.explainClause(this.contract, clause, context);
      this.explainText = answer;
      this.startExplainTyping(answer);
    } catch (error) {
      const fallback: string = this.explainFallback.length > 0
        ? this.explainFallback
        : '暂时无法生成解释，请稍后重试。';
      this.explainText = fallback;
      this.explainUsingFallback = true;
      this.explainError = 'AI 解释生成失败，已显示本地说明。';
      this.startExplainTyping(fallback);
    } finally {
      this.explainLoading = false;
    }
  }

  openRiskFromExplanation(): void {
    const risk = this.getRiskForClause(this.explainClauseId);
    if (risk !== undefined) {
      this.stopExplainTyping();
      this.openRisk(risk.id);
    }
  }

  isAccepted(riskId: string): boolean {
    return this.acceptedRiskIds.indexOf(riskId) >= 0;
  }

  setAccepted(riskId: string, accepted: boolean): void {
    let changed: boolean = false;
    if (accepted) {
      if (this.acceptedRiskIds.indexOf(riskId) < 0) {
        const next = this.acceptedRiskIds.slice();
        next.push(riskId);
        this.acceptedRiskIds = next;
        changed = true;
      }
    } else {
      const next: string[] = this.acceptedRiskIds.filter((item: string) => item !== riskId);
      if (next.length !== this.acceptedRiskIds.length) {
        this.acceptedRiskIds = next;
        changed = true;
      }
    }
    if (changed) {
      this.saveHistoryProgress();
    }
  }

  acceptAll(): void {
    this.acceptedRiskIds = this.analysis.risks.map((risk: RiskItem) => risk.id);
    this.saveHistoryProgress();
  }

  getAcceptedRisks(): RiskItem[] {
    return this.analysis.risks.filter((risk: RiskItem) => this.acceptedRiskIds.indexOf(risk.id) >= 0);
  }

  getTopRisks(limit: number): RiskItem[] {
    const sorted: RiskItem[] = this.analysis.risks.slice();
    sorted.sort((a: RiskItem, b: RiskItem) => {
      const weightA = a.level === 'high' ? 3 : (a.level === 'medium' ? 2 : 1);
      const weightB = b.level === 'high' ? 3 : (b.level === 'medium' ? 2 : 1);
      if (weightA !== weightB) {
        return weightB - weightA;
      }
      return b.scoreImpact - a.scoreImpact;
    });
    return sorted.slice(0, limit);
  }

  getUniqueLegalBases(risks: RiskItem[]): LegalBasis[] {
    const ids: string[] = [];
    for (const risk of risks) {
      for (const basisId of risk.legalBasisIds) {
        if (ids.indexOf(basisId) < 0) {
          ids.push(basisId);
        }
      }
    }
    return AnalysisContextService.resolveLegalBases(ids);
  }

  getRiskLegalBases(risk: RiskItem): LegalBasis[] {
    return AnalysisContextService.resolveLegalBases(risk.legalBasisIds);
  }

  getCurrentScore(): number {
    let score = this.analysis.overallScore;
    for (const risk of this.analysis.risks) {
      if (this.isAccepted(risk.id)) {
        score = score + risk.scoreImpact;
      }
    }
    if (score > 100) {
      return 100;
    }
    if (score < 0) {
      return 0;
    }
    return score;
  }

  getRemainingCount(level: string): number {
    let count: number = 0;
    for (const risk of this.analysis.risks) {
      if (risk.level === level && !this.isAccepted(risk.id)) {
        count++;
      }
    }
    return count;
  }

  getScoreLabel(): string {
    return scoreLabel(this.getCurrentScore());
  }

  getScoreColor(): string {
    return scoreColor(this.getCurrentScore());
  }

  getOriginalScoreColor(): string {
    return scoreColor(this.analysis.overallScore);
  }

  getHistoryScoreColor(record: HistoryRecord): string {
    return scoreColor(record.score);
  }

  openDiff(): void {
    if (this.acceptedRiskIds.length === 0) {
      promptAction.showToast({ message: '先接受至少一条修改建议' });
      return;
    }
    this.screen = AppScreen.Diff;
  }

  openReport(): void {
    this.reportText = buildReport(this.contract, this.analysis, this.acceptedRiskIds, this.getCurrentScore());
    this.screen = AppScreen.Report;
  }

  async exportReportPdf(): Promise<void> {
    if (this.pdfExporting) {
      return;
    }
    this.pdfExporting = true;
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const token: string = await UserService.getToken(context);
      if (token.length === 0) {
        promptAction.showToast({ message: '请先登录' });
        return;
      }
      const risks: ReportPdfRisk[] = [];
      for (const risk of this.analysis.risks) {
        const legalBases: string[] = [];
        for (const basis of this.getRiskLegalBases(risk)) {
          legalBases.push(basis.law + basis.article + '：' + basis.text);
        }
        const negotiation: ReportPdfNegotiation[] = [];
        for (const script of risk.negotiation) {
          negotiation.push({ tone: script.tone, text: script.text });
        }
        risks.push({
          level: risk.level,
          riskType: risk.riskType,
          title: risk.title,
          clauseTitle: risk.clauseTitle,
          clauseText: risk.clauseText,
          reason: risk.reason,
          consequence: risk.consequence,
          suggestion: risk.suggestion,
          revisedClause: risk.revisedClause,
          accepted: this.isAccepted(risk.id),
          legalBases: legalBases,
          negotiation: negotiation
        });
      }
      const payload: ReportPdfPayload = {
        contractName: this.contract.name,
        analyzedAt: this.analysis.analyzedAt,
        originalScore: this.analysis.overallScore,
        currentScore: this.getCurrentScore(),
        highCount: this.analysis.highCount,
        mediumCount: this.analysis.mediumCount,
        lowCount: this.analysis.lowCount,
        summary: this.analysis.summary,
        acceptedCount: this.acceptedRiskIds.length,
        risks: risks
      };

      const pdfBuffer: ArrayBuffer = await BackendService.exportReportPdf(token, JSON.stringify(payload));
      const documentPicker = new picker.DocumentViewPicker(context);
      const options = new picker.DocumentSaveOptions();
      options.newFileNames = ['租房合同风险报告.pdf'];
      const uris: string[] = await documentPicker.save(options);
      if (uris.length === 0) {
        return;
      }
      const file = fileIo.openSync(uris[0],
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(file.fd, pdfBuffer);
      } finally {
        fileIo.closeSync(file);
      }
      promptAction.showToast({ message: 'PDF 报告已导出' });
    } catch (error) {
      promptAction.showToast({ message: 'PDF 导出失败：' + (error as Error).message });
    } finally {
      this.pdfExporting = false;
    }
  }

  isChangesOnlyContract(): boolean {
    return this.analysis.contractId.startsWith('attachment_') ||
      this.contract.id.startsWith('attachment_');
  }

  buildRevisedContract(): Contract | undefined {
    if (this.isChangesOnlyContract()) {
      return undefined;
    }
    const acceptedRisks: RiskItem[] = this.getAcceptedRisks();
    if (acceptedRisks.length === 0) {
      return undefined;
    }
    const clauses: Clause[] = [];
    const usedRiskIds: string[] = [];
    for (const clause of this.contract.clauses) {
      let text: string = clause.text;
      for (const risk of acceptedRisks) {
        if (risk.clauseId === clause.id) {
          text = risk.revisedClause.length > 0 ? risk.revisedClause : clause.text;
          usedRiskIds.push(risk.id);
          break;
        }
      }
      clauses.push({
        id: clause.id,
        title: clause.title,
        text: text,
        explanation: clause.explanation
      });
    }
    for (const risk of acceptedRisks) {
      if (usedRiskIds.indexOf(risk.id) < 0) {
        clauses.push({
          id: 'revised_' + risk.id,
          title: risk.clauseTitle.length > 0 ? risk.clauseTitle : risk.title,
          text: risk.revisedClause.length > 0 ? risk.revisedClause : risk.suggestion,
          explanation: risk.reason
        });
      }
    }
    return {
      id: 'revised_' + Date.now().toString(),
      name: this.contract.name,
      parties: this.contract.parties,
      address: this.contract.address,
      signedDate: this.contract.signedDate,
      clauses: clauses
    };
  }

  reviewRevisedContract(): void {
    const revised: Contract | undefined = this.buildRevisedContract();
    if (revised === undefined) {
      promptAction.showToast({ message: '当前合同没有完整条款，无法复审' });
      return;
    }
    this.contract = revised;
    this.acceptedRiskIds = [];
    this.currentHistoryId = '';
    this.analyzing = true;
    this.preparingContract = false;
    this.screen = AppScreen.Analysis;
    this.startTimer();
    const context = getContext(this) as common.UIAbilityContext;
    AiService.analyze(revised, context).then((result: AnalysisResult) => {
      this.finishAnalysis(result);
    }).catch(() => {
      this.finishAnalysis(SAMPLE_ANALYSIS);
    });
  }

  private startExportFlow(returnScreen: AppScreen): void {
    if (this.contractPdfExporting || this.exportTemplateLoading) {
      return;
    }
    if (this.getAcceptedRisks().length === 0) {
      promptAction.showToast({ message: '先接受至少一条修改建议' });
      return;
    }
    if (this.isChangesOnlyContract()) {
      this.exportRevisedContractPdf();
      return;
    }
    this.openExportTemplateSelection(returnScreen);
  }

  async openExportTemplateSelection(returnScreen: AppScreen): Promise<void> {
    this.selectedExportTemplateId = 0;
    this.exportReturnScreen = returnScreen;
    this.exportTemplateLoading = true;
    this.exportTemplateError = '';
    this.exportTemplates = [];
    this.screen = AppScreen.ExportTemplateSelection;
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const token: string = await UserService.getToken(context);
      if (token.length === 0) {
        throw new Error('请先登录');
      }
      const templates: ContractTemplateInfo[] = await BackendService.listContractTemplates(token);
      this.exportTemplates = templates.filter((template: ContractTemplateInfo) =>
        this.isExportTemplateReady(template));
      if (this.exportTemplates.length === 0) {
        this.exportTemplateError = '后台暂时没有可用于导出的结构模板。请选择“标准排版导出”继续。';
      }
    } catch (error) {
      this.exportTemplateError = '读取合同模板失败：' + (error as Error).message;
    } finally {
      this.exportTemplateLoading = false;
    }
  }

  isExportTemplateReady(template: ContractTemplateInfo): boolean {
    if (template.templateJson === undefined || template.templateJson === null || template.templateJson.length === 0) {
      return false;
    }
    try {
      const parsed = JSON.parse(template.templateJson) as Object;
      const sections = (parsed as Record<string, Array<Record<string, string>>>).sections;
      return sections !== undefined && sections.length > 0;
    } catch (error) {
      return false;
    }
  }

  async exportRevisedContractPdf(templateId: number = 0): Promise<void> {
    if (this.contractPdfExporting) {
      return;
    }
    const acceptedRisks: RiskItem[] = this.getAcceptedRisks();
    if (acceptedRisks.length === 0) {
      promptAction.showToast({ message: '先接受至少一条修改建议' });
      return;
    }
    this.contractPdfExporting = true;
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const token: string = await UserService.getToken(context);
      if (token.length === 0) {
        promptAction.showToast({ message: '请先登录' });
        return;
      }
      const changesOnly: boolean = this.isChangesOnlyContract();
      const clauses: ContractPdfClause[] = [];
      if (changesOnly) {
        for (const risk of acceptedRisks) {
          clauses.push({
            title: risk.clauseTitle.length > 0 ? risk.clauseTitle : risk.title,
            text: risk.revisedClause.length > 0 ? risk.revisedClause : risk.suggestion,
            changed: true,
            originalText: risk.clauseText
          });
        }
      } else {
        const usedRiskIds: string[] = [];
        for (const clause of this.contract.clauses) {
          let revisedText: string = clause.text;
          let changed: boolean = false;
          let originalText: string = '';
          for (const risk of acceptedRisks) {
            if (risk.clauseId === clause.id) {
              revisedText = risk.revisedClause.length > 0 ? risk.revisedClause : clause.text;
              changed = true;
              originalText = risk.clauseText;
              usedRiskIds.push(risk.id);
              break;
            }
          }
          clauses.push({
            title: clause.title,
            text: revisedText,
            changed: changed,
            originalText: originalText
          });
        }
        for (const risk of acceptedRisks) {
          if (usedRiskIds.indexOf(risk.id) < 0) {
            clauses.push({
              title: risk.clauseTitle.length > 0 ? risk.clauseTitle : risk.title,
              text: risk.revisedClause.length > 0 ? risk.revisedClause : risk.suggestion,
              changed: true,
              originalText: risk.clauseText
            });
          }
        }
      }

      const payload: ContractPdfPayload = {
        contractName: changesOnly ? this.analysis.contractName : this.contract.name,
        parties: changesOnly ? '' : this.contract.parties,
        address: changesOnly ? '' : this.contract.address,
        signedDate: changesOnly ? '' : this.contract.signedDate,
        source: changesOnly ? 'changes' : 'full',
        clauses: clauses
      };
      if (!changesOnly && templateId > 0) {
        payload.templateId = templateId;
      }
      const pdfBuffer: ArrayBuffer = await BackendService.exportRevisedContractPdf(token, JSON.stringify(payload));
      const documentPicker = new picker.DocumentViewPicker(context);
      const options = new picker.DocumentSaveOptions();
      options.newFileNames = [changesOnly ? '合同修订条款汇总.pdf' : '房屋租赁合同_修订版.pdf'];
      const uris: string[] = await documentPicker.save(options);
      if (uris.length === 0) {
        return;
      }
      const file = fileIo.openSync(uris[0],
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(file.fd, pdfBuffer);
      } finally {
        fileIo.closeSync(file);
      }
      promptAction.showToast({ message: changesOnly ? '修订条款 PDF 已导出' : '修订版合同 PDF 已导出' });
    } catch (error) {
      promptAction.showToast({ message: '合同 PDF 导出失败：' + (error as Error).message });
    } finally {
      this.contractPdfExporting = false;
    }
  }

  copyToClipboard(text: string): void {
    copyText(text).then(() => {
      promptAction.showToast({ message: '已复制到剪贴板' });
    }).catch(() => {
      promptAction.showToast({ message: '复制失败，请重试' });
    });
  }

  getOriginalDiffSegments(risk: RiskItem): DiffSegment[] {
    return diffText(risk.clauseText, risk.revisedClause)
      .filter((segment: DiffSegment) => segment.type !== 'insert');
  }

  getRevisedDiffSegments(risk: RiskItem): DiffSegment[] {
    return diffText(risk.clauseText, risk.revisedClause)
      .filter((segment: DiffSegment) => segment.type !== 'delete');
  }

  build() {
    Column() {
      if (!this.sessionChecked) {
        this.SessionLoadingScreen()
      } else if (!this.loggedIn) {
        this.AuthGateScreen()
      } else {
        if (this.screen === AppScreen.Home) {
          this.HomeScreen()
        } else if (this.screen === AppScreen.Analysis) {
          this.AnalysisScreen()
        } else if (this.screen === AppScreen.Risk) {
          this.RiskScreen()
        } else if (this.screen === AppScreen.Revision) {
          this.RevisionScreen()
        } else if (this.screen === AppScreen.Diff) {
          this.DiffScreen()
        } else if (this.screen === AppScreen.Negotiation) {
          this.NegotiationScreen()
        } else if (this.screen === AppScreen.Report) {
          this.ReportScreen()
        } else if (this.screen === AppScreen.Guide) {
          this.GuideScreen()
        } else if (this.screen === AppScreen.ImportContract) {
          this.ImportContractScreen()
        } else if (this.screen === AppScreen.ClauseExplain) {
          this.ClauseExplanationScreen()
        } else if (this.screen === AppScreen.Profile) {
          this.ProfileScreen()
        } else if (this.screen === AppScreen.Feedback) {
          this.FeedbackScreen()
        } else if (this.screen === AppScreen.Password) {
          this.PasswordScreen()
        } else if (this.screen === AppScreen.DeleteAccount) {
          this.DeleteAccountScreen()
        } else if (this.screen === AppScreen.ExportTemplateSelection) {
          this.ExportTemplateSelectionScreen()
        } else {
          this.HistoryScreen()
        }

        if (this.screen === AppScreen.Home || this.screen === AppScreen.History ||
          this.screen === AppScreen.Profile) {
          this.BottomNav()
        }
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(COLOR_BG)
  }

  @Builder
  SessionLoadingScreen() {
    Column() {
      Image($r('app.media.analyzing'))
        .width(150)
        .height(150)
        .objectFit(ImageFit.Contain)
      Text('合同雷达')
        .fontSize(30)
        .fontWeight(FontWeight.Bold)
        .fontColor(COLOR_NAVY)
        .margin({ top: 4 })
      Text('签前 3 分钟，看清租房合同')
        .fontSize(13)
        .fontColor(COLOR_SECONDARY)
        .margin({ top: 8 })
      LoadingProgress()
        .width(28)
        .height(28)
        .color(COLOR_NAVY)
        .margin({ top: 20 })
      Text('正在恢复登录状态')
        .fontSize(11)
        .fontColor(COLOR_MUTED)
        .margin({ top: 10 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor(COLOR_BG)
  }

  @Builder
  AuthGateScreen() {
    Scroll() {
      Column() {
        Image($r('app.media.auth_hero'))
          .width('100%')
          .height(260)
          .objectFit(ImageFit.Contain)
          .margin({ top: 2 })

        Column() {
          Text('合同雷达')
            .fontSize(31)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_NAVY)
            .textAlign(TextAlign.Center)
            .width('100%')
          Text('签前 3 分钟，看清租房合同')
            .fontSize(14)
            .fontColor(COLOR_SECONDARY)
            .textAlign(TextAlign.Center)
            .width('100%')
            .margin({ top: 6 })
          this.AuthCard()
        }
        .width('100%')
        .padding({ left: 18, right: 18, bottom: 32 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .constraintSize({ minHeight: '100%' })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .backgroundColor(COLOR_BG)
  }

  @Builder
  TopBar(title: string, showBack: boolean) {
    Row() {
      if (showBack) {
        Stack() {
          Image($r('app.media.ic_back'))
            .width(20)
            .height(20)
        }
        .width(38)
        .height(38)
        .backgroundColor(COLOR_CARD)
        .borderRadius(19)
        .margin({ right: 12 })
        .onClick(() => this.back())
      }
      Text(title)
        .fontSize(19)
        .fontWeight(FontWeight.Bold)
        .fontColor(COLOR_TEXT)
      Blank()
      Row() {
        Row()
          .width(6)
          .height(6)
          .backgroundColor(COLOR_GOLD)
          .borderRadius(3)
        Text('合同雷达')
          .fontSize(10)
          .fontColor(COLOR_MUTED)
          .margin({ left: 5 })
      }
    }
    .width('100%')
    .height(58)
    .padding({ left: 16, right: 18 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  SectionTitle(title: string) {
    Text(title)
      .fontSize(15)
      .fontWeight(FontWeight.Medium)
      .fontColor(COLOR_TEXT)
      .margin({ top: 18, bottom: 8 })
  }

  @Builder
  AvatarOption(style: string) {
    Stack() {
      Text(this.getAvatarInitial())
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
    }
    .width(42)
    .height(42)
    .backgroundColor(this.getAvatarColor(style))
    .borderRadius(21)
    .border({
      width: this.profileAvatar === style ? 3 : 1,
      color: this.profileAvatar === style ? COLOR_GOLD : COLOR_BORDER
    })
    .margin({ right: 10 })
    .onClick(() => {
      this.profileAvatar = style;
    })
  }

  @Builder
  HomeScreen() {
    Scroll() {
      Column() {
        Row() {
          Column() {
            Text(this.getGreeting() + '，' + this.getDisplayName())
              .fontSize(13)
              .fontColor(COLOR_SECONDARY)
            Text('安心签约，从看清合同开始')
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor(COLOR_TEXT)
              .margin({ top: 5 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        HomeReviewHero({
          onReview: () => this.openImport(),
          onGuide: () => this.openGuide()
        })
          .margin({ top: 18 })

        if (this.history.length > 0) {
          Column() {
            Row() {
              Text('最近一次审查')
                .fontSize(12)
                .fontColor(COLOR_SECONDARY)
              Blank()
              Text(this.history[0].source.length > 0 ? this.history[0].source : '已完成')
                .fontSize(10)
                .fontColor(COLOR_NAVY)
                .backgroundColor(COLOR_SOFT)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                .borderRadius(10)
            }
            .width('100%')

            Row() {
              Image($r('app.media.contract_thumb'))
                .width(62)
                .height(78)
                .objectFit(ImageFit.Contain)
              Column() {
                Text(this.history[0].contractName)
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(COLOR_TEXT)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(this.history[0].analyzedAt)
                  .fontSize(10)
                  .fontColor(COLOR_SECONDARY)
                  .margin({ top: 6 })
                Row() {
                  Text('安全分 ' + this.history[0].score.toString())
                    .fontSize(10)
                    .fontColor(COLOR_NAVY)
                  Text('·')
                    .fontSize(10)
                    .fontColor(COLOR_MUTED)
                    .margin({ left: 5, right: 5 })
                  Text((this.history[0].highCount + this.history[0].mediumCount +
                    this.history[0].lowCount).toString() + ' 个风险点')
                    .fontSize(10)
                    .fontColor(COLOR_RED)
                }
                .margin({ top: 8 })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              .margin({ left: 12 })
            }
            .width('100%')
            .margin({ top: 10 })
            .onClick(() => this.openHistory(this.history[0]))

            Text('查看最近一次审查结果 ›')
              .fontSize(11)
              .fontColor(COLOR_NAVY)
              .margin({ top: 12 })
              .onClick(() => this.openHistory(this.history[0]))
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .backgroundColor(COLOR_CARD)
          .padding(16)
          .borderRadius(20)
          .margin({ top: 14 })
          .shadow({ radius: 14, color: '#0D123B36', offsetY: 5 })
        } else {
          Column() {
            Text('还没有审查记录')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(COLOR_TEXT)
            Text('导入一份租房合同后，最近一次审查结果会显示在这里。')
              .fontSize(11)
              .fontColor(COLOR_SECONDARY)
              .lineHeight(17)
              .margin({ top: 7 })
            Text('请使用上方“开始审查”导入合同')
              .fontSize(11)
              .fontColor(COLOR_NAVY)
              .margin({ top: 12 })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .backgroundColor(COLOR_CARD)
          .padding(18)
          .borderRadius(20)
          .margin({ top: 14 })
          .shadow({ radius: 14, color: '#0D123B36', offsetY: 5 })
        }

        Row() {
          this.QuickAction($r('app.media.tab_history_on'), '历史记录', '查看已分析合同', 'history', true)
          this.QuickAction($r('app.media.ic_help'), '使用说明', '如何看风险报告', 'usage', false)
        }
        .width('100%')
        .margin({ top: 12 })

        Row() {
          Image($r('app.media.ic_shield_alert'))
            .width(14)
            .height(14)
          Text('本工具仅提供合同风险提示与谈判参考，不构成正式法律意见。')
            .fontSize(10)
            .fontColor(COLOR_MUTED)
            .lineHeight(16)
            .margin({ left: 6 })
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .margin({ top: 18 })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 16, bottom: 28 })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
  }

  @Builder
  QuickAction(icon: Resource, title: string, subtitle: string, action: string, first: boolean) {
    Row() {
      Stack() {
        Image(icon)
          .width(22)
          .height(22)
      }
      .width(40)
      .height(40)
      .backgroundColor(COLOR_SOFT)
      .borderRadius(13)

      Column() {
        Text(title)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT)
        Text(subtitle)
          .fontSize(10)
          .fontColor(COLOR_SECONDARY)
          .margin({ top: 3 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 9 })

      Text('›')
        .fontSize(18)
        .fontColor(COLOR_MUTED)
    }
    .layoutWeight(1)
    .height(72)
    .backgroundColor(COLOR_CARD)
    .padding({ left: 12, right: 10 })
    .borderRadius(18)
    .margin({ left: first ? 0 : 10 })
    .onClick(() => {
      if (action === 'history') {
        this.loadHistory();
        this.screen = AppScreen.History;
      } else {
        this.openGuide();
      }
    })
  }

  @Builder
  ImportModeChooser() {
    Column() {
      Row() {
        Column() {
          Text('文件')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_NAVY)
          Text('TXT · PDF · Word')
            .fontSize(12)
            .fontColor(COLOR_SECONDARY)
            .margin({ top: 4 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Text('›')
          .fontSize(26)
          .fontColor(COLOR_MUTED)
      }
      .width('100%')
      .backgroundColor(COLOR_CARD)
      .padding(20)
      .constraintSize({ minHeight: 100 })
      .borderRadius(18)
      .onClick(() => this.chooseImportMode('file'))

      Row() {
        Column() {
          Text('多页合同图片')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_NAVY)
          Text('JPG · PNG · WebP，最多 8 张，可调整页序')
            .fontSize(12)
            .fontColor(COLOR_SECONDARY)
            .margin({ top: 4 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Text('›')
          .fontSize(26)
          .fontColor(COLOR_MUTED)
      }
      .width('100%')
      .backgroundColor(COLOR_CARD)
      .padding(20)
      .constraintSize({ minHeight: 100 })
      .borderRadius(18)
      .margin({ top: 14 })
      .onClick(() => this.chooseImportMode('images'))

      Row() {
        Column() {
          Text('粘贴合同正文')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_NAVY)
          Text('直接粘贴完整合同文本后开始审查')
            .fontSize(12)
            .fontColor(COLOR_SECONDARY)
            .margin({ top: 4 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Text('›')
          .fontSize(26)
          .fontColor(COLOR_MUTED)
      }
      .width('100%')
      .backgroundColor(COLOR_CARD)
      .padding(20)
      .constraintSize({ minHeight: 100 })
      .borderRadius(18)
      .margin({ top: 14 })
      .onClick(() => this.chooseImportMode('text'))

    }
    .width('100%')
    .margin({ top: 12 })
  }

  @Builder
  ImportContractScreen() {
    Column() {
      this.TopBar('导入合同', true)
      Row() {
        Column() {
          Text(this.importMode === 'choose' ? '选择导入方式' : this.getImportModeTitle())
            .fontSize(21)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_TEXT)
          Text(this.importMode === 'choose'
            ? '选择文件、图片或粘贴合同正文，进入后只显示对应的导入内容。'
            : '先导入合同，再开始审查。返回选择其他方式不会清除当前内容。')
            .fontSize(11)
            .fontColor(COLOR_SECONDARY)
            .lineHeight(17)
            .margin({ top: 6 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        Image($r('app.media.contract_thumb'))
          .width(58)
          .height(74)
          .objectFit(ImageFit.Contain)
      }
      .width('calc(100% - 32vp)')
      .backgroundColor(COLOR_CARD)
      .padding(18)
      .borderRadius(22)
      .alignItems(VerticalAlign.Center)
      .shadow({ radius: 14, color: '#0D123B36', offsetY: 5 })
      .margin({ left: 16, right: 16, top: 12 })
      Scroll() {
        Column() {
          if (this.importMode === 'choose') {
            this.ImportModeChooser()
          } else {
            Row() {
              Text('‹ 选择其他导入方式')
                .fontSize(12)
                .fontColor(COLOR_NAVY)
                .padding({ top: 8, bottom: 8, right: 12 })
                .onClick(() => this.backToImportModes())
              Blank()
            }
            .width('100%')
            .margin({ top: 10 })

          if (this.importMode === 'file') {
            Column() {
              Row() {
                Stack() {
                  Text('FILE')
                    .fontSize(9)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(COLOR_NAVY)
                }
                .width(42)
                .height(42)
                .backgroundColor(COLOR_SOFT)
                .borderRadius(13)
                Column() {
                  Text('从文件导入')
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(COLOR_TEXT)
                  Text('支持 TXT、PDF、Word 文件。')
                    .fontSize(10)
                    .fontColor(COLOR_SECONDARY)
                    .margin({ top: 4 })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                .margin({ left: 11 })
              }
              .width('100%')
              Button(this.importing ? '读取中...' : '选择合同文件')
                .width('100%')
                .height(44)
                .fontSize(13)
                .fontColor(COLOR_NAVY)
                .backgroundColor(COLOR_SOFT)
                .borderRadius(22)
                .margin({ top: 14 })
                .enabled(!this.importing)
                .onClick(() => this.pickContractFile())

              if (this.attachmentName.length > 0) {
                Row() {
                  Text('已选择：' + this.attachmentName)
                    .fontSize(10)
                    .fontColor(COLOR_GREEN)
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text('移除')
                    .fontSize(10)
                    .fontColor(COLOR_RED)
                    .margin({ left: 8 })
                    .onClick(() => this.clearAttachments())
                }
                .width('100%')
                .backgroundColor(COLOR_GREEN_BG)
                .padding({ left: 10, right: 10, top: 7, bottom: 7 })
                .borderRadius(10)
                .margin({ top: 10 })
              }

              Button(this.attachmentBase64.length > 0 ? '解析文件并开始审查' : '请选择合同文件')
                .width('100%')
                .height(46)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#FFFFFF')
                .backgroundColor(COLOR_NAVY)
                .borderRadius(23)
                .margin({ top: 12 })
                .enabled(this.attachmentBase64.length > 0)
                .onClick(() => this.importAndAnalyze())
            }
            .width('100%')
            .backgroundColor(COLOR_CARD)
            .padding(16)
            .borderRadius(20)
            .margin({ top: 12 })
            .alignItems(HorizontalAlign.Start)
            .shadow({ radius: 12, color: '#0A123B36', offsetY: 4 })
          } else if (this.importMode === 'images') {
            Column() {
              Text('多页合同图片')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_TEXT)
              Text('支持 JPG、PNG、WebP，最多 8 张；可按合同页序调整。')
                .fontSize(10)
                .fontColor(COLOR_SECONDARY)
                .margin({ top: 4 })

              Button(this.imagePicking ? '读取图片中...' : '选择或追加合同图片')
                .width('100%')
                .height(44)
                .fontSize(13)
                .fontColor(COLOR_NAVY)
                .backgroundColor(COLOR_SOFT_SAND)
                .borderRadius(22)
                .margin({ top: 14 })
                .enabled(!this.imagePicking && !this.importing)
                .onClick(() => this.pickContractImages())

              if (this.imageAttachments.length > 0) {
                Column() {
                  Row() {
                    Text('图片页面顺序')
                      .fontSize(12)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(COLOR_TEXT)
                    Blank()
                    Text(this.imageAttachments.length.toString() + ' / 8')
                      .fontSize(10)
                      .fontColor(COLOR_SECONDARY)
                  }
                  .width('100%')
                  ForEach(this.imageAttachments, (image: AiAttachment, index: number) => {
                    Row() {
                      Text('第 ' + (index + 1).toString() + ' 页')
                        .fontSize(10)
                        .fontColor(COLOR_NAVY)
                        .width(48)
                      Text(image.name)
                        .fontSize(10)
                        .fontColor(COLOR_GREEN)
                        .layoutWeight(1)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                      Text('↑')
                        .fontSize(14)
                        .fontColor(index > 0 ? COLOR_NAVY : COLOR_MUTED)
                        .padding({ left: 7, right: 7 })
                        .onClick(() => this.moveContractImage(index, -1))
                      Text('↓')
                        .fontSize(14)
                        .fontColor(index < this.imageAttachments.length - 1 ? COLOR_NAVY : COLOR_MUTED)
                        .padding({ left: 7, right: 7 })
                        .onClick(() => this.moveContractImage(index, 1))
                      Text('移除')
                        .fontSize(10)
                        .fontColor(COLOR_RED)
                        .margin({ left: 4 })
                        .onClick(() => this.removeContractImage(index))
                    }
                    .width('100%')
                    .padding({ top: 8, bottom: 8 })
                  }, (image: AiAttachment, index: number) => image.name + index.toString())
                }
                .width('100%')
                .backgroundColor(COLOR_GREEN_BG)
                .padding({ left: 10, right: 10, top: 9, bottom: 9 })
                .borderRadius(12)
                .margin({ top: 10 })

                if (this.imageRecognitionError.length > 0) {
                  Text('上次识别未完成：' + this.imageRecognitionError)
                    .fontSize(10)
                    .fontColor(COLOR_RED)
                    .margin({ top: 6 })
                  Text('调整页面顺序或移除不清晰图片后，可重新识别。')
                    .fontSize(10)
                    .fontColor(COLOR_SECONDARY)
                    .margin({ top: 4 })
                }

                Button('识别图片并开始审查')
                  .width('100%')
                  .height(46)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor('#FFFFFF')
                  .backgroundColor(COLOR_NAVY)
                  .borderRadius(23)
                  .margin({ top: 12 })
                  .onClick(() => this.importAndAnalyze())
              }
            }
            .width('100%')
            .backgroundColor(COLOR_CARD)
            .padding(16)
            .borderRadius(20)
            .margin({ top: 12 })
            .alignItems(HorizontalAlign.Start)
            .shadow({ radius: 12, color: '#0A123B36', offsetY: 4 })
          }

          if (this.importMode === 'text') {
            Column() {
              Text('粘贴合同正文')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_TEXT)
              Text('粘贴完整合同文本后开始审查。')
                .fontSize(10)
                .fontColor(COLOR_SECONDARY)
                .margin({ top: 4 })
              TextArea({ placeholder: '粘贴合同全文，例如：\n第一条 房屋基本情况……', text: this.importText })
                .width('100%')
                .height(210)
                .fontSize(12)
                .backgroundColor('#F8F6F1')
                .border({ width: 1, color: COLOR_BORDER })
                .borderRadius(14)
                .padding(12)
                .margin({ top: 12 })
                .onChange((value: string) => {
                  this.importText = value;
                })
              Row() {
                Text('已输入 ' + this.importText.length.toString() + ' 字')
                  .fontSize(10)
                  .fontColor(COLOR_MUTED)
                Blank()
                Text('至少 20 字')
                  .fontSize(10)
                  .fontColor(COLOR_MUTED)
              }
              .width('100%')
              .margin({ top: 8 })

              Button('导入并开始审查')
                .width('100%')
                .height(46)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#FFFFFF')
                .backgroundColor(COLOR_NAVY)
                .borderRadius(23)
                .margin({ top: 12 })
                .shadow({ radius: 10, color: '#1F123B36', offsetY: 4 })
                .onClick(() => this.importAndAnalyze())
            }
            .width('100%')
            .backgroundColor(COLOR_CARD)
            .padding(16)
            .borderRadius(20)
            .margin({ top: 12 })
            .alignItems(HorizontalAlign.Start)
            .shadow({ radius: 12, color: '#0A123B36', offsetY: 4 })
          }
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 20 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  GuideScreen() {
    Column() {
      this.TopBar('使用说明', true)
      Scroll() {
        Column() {
          Row() {
            Column() {
              Text('3 分钟看懂一份合同')
                .fontSize(21)
                .fontWeight(FontWeight.Bold)
                .fontColor(COLOR_TEXT)
              Text('从选择合同到导出报告，按四步完成审查。')
                .fontSize(11)
                .fontColor(COLOR_SECONDARY)
                .lineHeight(17)
                .margin({ top: 6 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Image($r('app.media.analyzing'))
              .width(108)
              .height(108)
              .objectFit(ImageFit.Contain)
          }
          .width('100%')
          .backgroundColor(COLOR_CARD)
          .padding({ left: 18, right: 10, top: 12, bottom: 12 })
          .borderRadius(22)
          .alignItems(VerticalAlign.Center)
          .shadow({ radius: 14, color: '#0D123B36', offsetY: 5 })

          this.SectionTitle('审查流程')
          this.GuideStep('01', '选择合同', '在首页确认待审查合同，点击“开始审查”。')
          this.GuideStep('02', '查看风险', '逐条查看风险等级、原因、可能后果和法律依据。')
          this.GuideStep('03', '生成修订版', '接受建议条款，查看原条款与建议条款的对比。')
          this.GuideStep('04', '保存与导出', '审查记录自动保存，可复制谈判话术或导出报告。')

          this.SectionTitle('风险等级怎么读')
          this.GuideLevel('high', '高风险', '可能造成较大经济损失，或双方权利义务明显不对等，建议优先谈判。')
          this.GuideLevel('medium', '中风险', '条款表述不够明确，存在争议空间，建议补充或调整。')
          this.GuideLevel('low', '低风险', '风险相对可控，但仍建议保留条款并留意履行细节。')

          this.SectionTitle('结果说明')
          Column() {
            Row() {
              Text('AI 分析')
                .fontSize(11)
                .fontColor(COLOR_GREEN)
                .backgroundColor(COLOR_GREEN_BG)
                .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                .borderRadius(8)
              Text('调用大模型实时识别风险，生成修改建议和谈判话术。')
                .fontSize(10)
                .fontColor(COLOR_SECONDARY)
                .lineHeight(16)
                .layoutWeight(1)
                .margin({ left: 8 })
            }
            .width('100%')
            Row() {
              Text('本地分析')
                .fontSize(11)
                .fontColor(COLOR_AMBER)
                .backgroundColor(COLOR_AMBER_BG)
                .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                .borderRadius(8)
              Text('网络或模型不可用时，使用内置风险库完成分析，保证流程可继续。')
                .fontSize(10)
                .fontColor(COLOR_SECONDARY)
                .lineHeight(16)
                .layoutWeight(1)
                .margin({ left: 8 })
            }
            .width('100%')
            .margin({ top: 12 })
          }
          .width('100%')
          .backgroundColor(COLOR_CARD)
          .padding(16)
          .borderRadius(18)
          .alignItems(HorizontalAlign.Start)
          .shadow({ radius: 12, color: '#0A123B36', offsetY: 4 })

          Column() {
            Text('隐私与边界')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(COLOR_TEXT)
            Text('账号、个人资料和审查记录保存在服务器；分析结果只用于风险提示，不构成正式法律意见。')
              .fontSize(10)
              .fontColor(COLOR_SECONDARY)
              .lineHeight(17)
              .margin({ top: 5 })
          }
          .width('100%')
          .backgroundColor(COLOR_SOFT_SAND)
          .padding(14)
          .borderRadius(16)
          .margin({ top: 14 })
          .alignItems(HorizontalAlign.Start)

          Text('本工具仅提供合同风险提示与谈判参考，不构成正式法律意见。')
            .fontSize(10)
            .fontColor(COLOR_MUTED)
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 18 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 30 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  GuideStep(index: string, title: string, description: string) {
    Row() {
      Stack() {
        Text(index)
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor(COLOR_NAVY)
      }
      .width(36)
      .height(36)
      .backgroundColor(COLOR_SOFT)
      .borderRadius(18)

      Column() {
        Text(title)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT)
        Text(description)
          .fontSize(10)
          .fontColor(COLOR_SECONDARY)
          .lineHeight(16)
          .margin({ top: 4 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 12 })
    }
    .width('100%')
    .backgroundColor(COLOR_CARD)
    .padding(14)
    .borderRadius(16)
    .margin({ top: 8 })
    .alignItems(VerticalAlign.Center)
    .shadow({ radius: 10, color: '#08123B36', offsetY: 3 })
  }

  @Builder
  GuideLevel(level: string, label: string, description: string) {
    Row() {
      Text(label)
        .fontSize(10)
        .fontColor(levelColor(level))
        .backgroundColor(levelBg(level))
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .borderRadius(8)
      Text(description)
        .fontSize(10)
        .fontColor(COLOR_SECONDARY)
        .lineHeight(16)
        .layoutWeight(1)
        .margin({ left: 10 })
    }
    .width('100%')
    .backgroundColor(COLOR_CARD)
    .padding(12)
    .borderRadius(14)
    .margin({ top: 8 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  AnalyzingView() {
    Column() {
      Image($r('app.media.analyzing'))
        .width(196)
        .height(196)
        .objectFit(ImageFit.Contain)
      LoadingProgress()
        .width(30)
        .height(30)
        .color(COLOR_NAVY)
        .margin({ top: 4 })

      Text('已等待')
        .fontSize(11)
        .fontColor(COLOR_MUTED)
        .margin({ top: 10 })
      Row() {
        Text(this.elapsedSeconds.toString())
          .fontSize(44)
          .fontWeight(FontWeight.Bold)
          .fontColor(COLOR_NAVY)
        Text('秒')
          .fontSize(14)
          .fontColor(COLOR_SECONDARY)
          .margin({ left: 4, bottom: 8 })
      }
      .alignItems(VerticalAlign.Bottom)

      Text(this.preparingContract
        ? '正在提取合同全文...'
        : (this.attachmentBase64.length > 0 || this.imageAttachments.length > 0
          ? (this.imageAttachments.length > 0 ? '正在识别合同图片' : '正在解析合同文件')
          : '正在分析 ' + this.contract.clauses.length.toString() + ' 条条款'))
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_TEXT)
        .margin({ top: 12 })
      Text('识别风险条款 · 匹配法律依据 · 生成修改建议')
        .fontSize(11)
        .fontColor(COLOR_SECONDARY)
        .margin({ top: 6 })
      Text('通常需要 10–20 秒，请稍候')
        .fontSize(10)
        .fontColor(COLOR_MUTED)
        .margin({ top: 10 })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  ImageRecognitionNotice() {
    Column() {
      Text(this.imageAnalysisFailed ? '图片合同识别失败' : '图片合同提取提示')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_RED)
      Text(this.imageRecognitionError)
        .fontSize(11)
        .fontColor(COLOR_SECONDARY)
        .margin({ top: 5 })
      Button('返回调整页面顺序并重新识别')
        .width('100%')
        .height(40)
        .fontSize(12)
        .fontColor(COLOR_NAVY)
        .backgroundColor(COLOR_SOFT)
        .borderRadius(20)
        .margin({ top: 10 })
        .onClick(() => {
            this.screen = AppScreen.ImportContract;
            this.importMode = 'images';
        })
    }
    .width('100%')
    .backgroundColor(COLOR_RED_BG)
    .padding(14)
    .borderRadius(14)
    .margin({ top: 12 })
  }

  @Builder
  AnalysisScreen() {
    Column() {
      this.TopBar('合同分析', true)
      if (this.analyzing) {
        this.AnalyzingView()
      } else if (this.imageAnalysisFailed) {
        Column() {
          this.ImageRecognitionNotice()
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      } else {
        Scroll() {
          Column() {
            Row() {
              Stack() {
                Progress({ value: this.getCurrentScore(), total: 100, type: ProgressType.Ring })
                  .width(116)
                  .height(116)
                  .color(this.getScoreColor())
                  .backgroundColor('#EDF2EE')
                  .style({ strokeWidth: 10 })
                Column() {
                  Text(this.getCurrentScore().toString())
                    .fontSize(34)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.getScoreColor())
                  Text(this.acceptedRiskIds.length > 0 ? '安全估算' : '安全分')
                    .fontSize(10)
                    .fontColor(COLOR_SECONDARY)
                }
                .alignItems(HorizontalAlign.Center)
              }
              .width(116)
              .height(116)

              Column() {
                Row() {
                  Text(this.getScoreLabel())
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(this.getScoreColor())
                  Text(this.analysis.source === 'api' ? 'AI 分析' : '本地分析')
                    .fontSize(9)
                    .fontColor(this.analysis.source === 'api' ? COLOR_GREEN : COLOR_SECONDARY)
                    .backgroundColor(this.analysis.source === 'api' ? COLOR_GREEN_BG : COLOR_SOFT)
                    .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                    .borderRadius(8)
                    .margin({ left: 8 })
                }
                .width('100%')
                Text('初次评分 ' + this.analysis.overallScore.toString())
                  .fontSize(10)
                  .fontColor(COLOR_MUTED)
                  .margin({ top: 4 })
                Text(this.analysis.summary)
                  .fontSize(11)
                  .fontColor(COLOR_SECONDARY)
                  .lineHeight(18)
                  .maxLines(3)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .margin({ top: 7 })
                Row() {
                  Text('高 ' + this.analysis.highCount.toString())
                    .fontSize(10)
                    .fontColor(COLOR_RED)
                    .backgroundColor(COLOR_RED_BG)
                    .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                    .borderRadius(8)
                  Text('中 ' + this.analysis.mediumCount.toString())
                    .fontSize(10)
                    .fontColor(COLOR_AMBER)
                    .backgroundColor(COLOR_AMBER_BG)
                    .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                    .borderRadius(8)
                    .margin({ left: 6 })
                  Text('低 ' + this.analysis.lowCount.toString())
                    .fontSize(10)
                    .fontColor(COLOR_GREEN)
                    .backgroundColor(COLOR_GREEN_BG)
                    .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                    .borderRadius(8)
                    .margin({ left: 6 })
                }
                .margin({ top: 8 })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              .margin({ left: 18 })
            }
            .width('100%')
            .backgroundColor(COLOR_CARD)
            .padding(18)
            .borderRadius(22)
            .shadow({ radius: 16, color: '#12123B36', offsetY: 6 })

            if (this.imageRecognitionError.length > 0) {
              this.ImageRecognitionNotice()
            }

            Column() {
              Row() {
                Text('风险维度')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(COLOR_TEXT)
                Blank()
                Text('分值越高越需关注')
                  .fontSize(9)
                  .fontColor(COLOR_MUTED)
              }
              .width('100%')
              ForEach(this.analysis.categoryScores, (category: CategoryScore) => {
                Column() {
                  Row() {
                    Row() {
                      Row()
                        .width(6)
                        .height(6)
                        .backgroundColor(barColor(category.score))
                        .borderRadius(3)
                      Text(category.name)
                        .fontSize(11)
                        .fontColor(COLOR_SECONDARY)
                        .margin({ left: 6 })
                    }
                    Blank()
                    Text(category.score.toString())
                      .fontSize(11)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(barColor(category.score))
                  }
                  .width('100%')
                  Progress({ value: category.score, total: 100, type: ProgressType.Linear })
                    .height(7)
                    .color(barColor(category.score))
                    .backgroundColor('#EEF2EE')
                    .borderRadius(4)
                    .margin({ top: 5 })
                }
                .width('100%')
                .margin({ top: 12 })
              }, (category: CategoryScore) => category.name)
            }
            .width('100%')
            .backgroundColor(COLOR_CARD)
            .padding(18)
            .borderRadius(22)
            .margin({ top: 12 })
            .alignItems(HorizontalAlign.Start)
            .shadow({ radius: 14, color: '#0D123B36', offsetY: 5 })

            Row() {
              Text('风险条款')
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor(COLOR_TEXT)
              Blank()
              Text(this.analysis.risks.length.toString() + ' 条')
                .fontSize(11)
                .fontColor(COLOR_SECONDARY)
            }
            .width('100%')
            .margin({ top: 20, bottom: 2 })

            ForEach(this.analysis.risks, (risk: RiskItem) => {
              this.RiskCard(risk)
            }, (risk: RiskItem) => risk.id)

            if (!this.isChangesOnlyContract()) {
              Button(this.showAllClauses ? '收起全部条款' : '查看全部 ' + this.contract.clauses.length.toString() + ' 条条款')
                .width('100%')
                .height(42)
                .fontSize(13)
                .fontColor(COLOR_NAVY)
                .backgroundColor(COLOR_CARD)
                .border({ width: 1, color: COLOR_BORDER })
                .borderRadius(21)
                .margin({ top: 14 })
                .onClick(() => {
                  this.showAllClauses = !this.showAllClauses;
                })

              if (this.showAllClauses) {
                ForEach(this.contract.clauses, (clause: Clause) => {
                  this.ClauseCard(clause)
                }, (clause: Clause) => clause.id)
              }
            }

            Row() {
              Button('生成建议修订版')
                .layoutWeight(1)
                .height(46)
                .fontSize(14)
                .fontColor('#FFFFFF')
                .backgroundColor(COLOR_NAVY)
                .borderRadius(23)
                .onClick(() => {
                  this.screen = AppScreen.Revision;
                })
              Button('谈判助手')
                .layoutWeight(1)
                .height(46)
                .fontSize(14)
                .fontColor(COLOR_NAVY)
                .backgroundColor(COLOR_CARD)
                .border({ width: 1, color: COLOR_BORDER })
                .borderRadius(23)
                .margin({ left: 10 })
                .onClick(() => {
                  this.screen = AppScreen.Negotiation;
                })
            }
            .width('100%')
            .margin({ top: 18 })
          }
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 28 })
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  RiskCard(risk: RiskItem) {
    Column() {
      Row() {
        Text(levelLabel(risk.level))
          .fontSize(10)
          .fontColor(levelColor(risk.level))
          .backgroundColor(levelBg(risk.level))
          .padding({ left: 7, right: 7, top: 3, bottom: 3 })
          .borderRadius(8)
        Text(risk.riskType)
          .fontSize(10)
          .fontColor(COLOR_SECONDARY)
          .backgroundColor(COLOR_SOFT_SAND)
          .padding({ left: 7, right: 7, top: 3, bottom: 3 })
          .borderRadius(8)
          .margin({ left: 6 })
        Blank()
        Text(risk.clauseTitle)
          .fontSize(10)
          .fontColor(COLOR_MUTED)
      }
      .width('100%')

      Text(risk.title)
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(COLOR_TEXT)
        .margin({ top: 10 })
      Text(risk.reason)
        .fontSize(11)
        .fontColor(COLOR_SECONDARY)
        .lineHeight(18)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 5 })
      Row() {
        Text('查看详情与话术')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_BLUE)
        Blank()
        if (this.isAccepted(risk.id)) {
          Text('已接受修改')
            .fontSize(10)
            .fontColor(COLOR_GREEN)
            .backgroundColor(COLOR_GREEN_BG)
            .padding({ left: 7, right: 7, top: 3, bottom: 3 })
            .borderRadius(8)
        }
        Text('›')
          .fontSize(18)
          .fontColor(COLOR_MUTED)
          .margin({ left: 6 })
      }
      .width('100%')
      .margin({ top: 12 })
    }
    .width('100%')
    .backgroundColor(COLOR_CARD)
    .padding(16)
    .borderRadius(18)
    .margin({ top: 10 })
    .alignItems(HorizontalAlign.Start)
    .shadow({ radius: 12, color: '#0A123B36', offsetY: 4 })
    .onClick(() => this.openRisk(risk.id))
  }

  @Builder
  ClauseCard(clause: Clause) {
    Column() {
      Row() {
        Text(clause.title)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT)
        Blank()
        if (this.getRiskForClause(clause.id) !== undefined) {
          Text('有风险')
            .fontSize(10)
            .fontColor(COLOR_RED)
            .backgroundColor(COLOR_RED_BG)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(4)
        }
      }
      .width('100%')
      Text(clause.text)
        .fontSize(12)
        .fontColor(COLOR_SECONDARY)
        .lineHeight(18)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 6 })
    }
    .width('100%')
    .backgroundColor(COLOR_CARD)
    .padding(14)
    .borderRadius(16)
    .margin({ top: 8 })
    .shadow({ radius: 10, color: '#08123B36', offsetY: 3 })
    .onClick(() => this.openClause(clause))
  }

  @Builder
  RiskScreen() {
    Column() {
      this.TopBar('风险详情', true)
      if (this.getSelectedRisk() !== undefined) {
        this.RiskDetailContent(this.getSelectedRisk() as RiskItem)
      } else {
        this.EmptyState('未选择风险', '返回合同分析重新选择')
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  RiskDetailContent(risk: RiskItem) {
    Scroll() {
      Column() {
        Row() {
          Text(levelLabel(risk.level))
            .fontSize(10)
            .fontColor(levelColor(risk.level))
            .backgroundColor(levelBg(risk.level))
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(4)
          Text(risk.riskType)
            .fontSize(10)
            .fontColor(COLOR_SECONDARY)
            .margin({ left: 8 })
          Blank()
          Text(risk.clauseTitle)
            .fontSize(10)
            .fontColor(COLOR_MUTED)
        }
        .width('100%')

        Text(risk.title)
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(COLOR_TEXT)
          .margin({ top: 10 })

        this.SectionTitle('原条款')
        Text(risk.clauseText)
          .fontSize(13)
          .fontColor(COLOR_TEXT)
          .lineHeight(21)
          .backgroundColor(COLOR_SOFT)
          .padding(14)
          .borderRadius(14)
          .width('100%')

        this.SectionTitle('风险在哪里')
        Text(risk.reason)
          .fontSize(13)
          .fontColor(COLOR_SECONDARY)
          .lineHeight(21)
          .width('100%')

        this.SectionTitle('可能后果')
        Text(risk.consequence)
          .fontSize(13)
          .fontColor(COLOR_SECONDARY)
          .lineHeight(21)
          .width('100%')

        this.SectionTitle('法律依据')
        ForEach(this.getRiskLegalBases(risk), (basis: LegalBasis) => {
          this.LegalCard(basis)
        }, (basis: LegalBasis) => basis.id)

        this.SectionTitle('建议改为')
        Text(risk.revisedClause)
          .fontSize(13)
          .fontColor(COLOR_GREEN)
          .lineHeight(21)
          .backgroundColor(COLOR_GREEN_BG)
          .padding(14)
          .borderRadius(14)
          .width('100%')

        this.SectionTitle('谈判话术')
        ForEach(risk.negotiation, (script: NegotiationScript, index: number) => {
          this.ScriptCard(script)
        }, (script: NegotiationScript, index: number) => risk.id + '_' + index.toString())

        Button(this.isAccepted(risk.id) ? '已接受这条修改' : '接受这条修改')
          .width('100%')
          .height(46)
          .fontSize(14)
          .fontColor('#FFFFFF')
          .backgroundColor(this.isAccepted(risk.id) ? COLOR_GREEN : COLOR_NAVY)
          .borderRadius(23)
          .margin({ top: 20 })
          .onClick(() => {
            this.setAccepted(risk.id, !this.isAccepted(risk.id));
          })

        Button('查看 AI 条款解释')
          .width('100%')
          .height(44)
          .fontSize(13)
          .fontColor(COLOR_NAVY)
          .backgroundColor(COLOR_SOFT)
          .borderRadius(22)
          .margin({ top: 10 })
          .onClick(() => this.openRiskExplanation(risk))

        Button('查看合同对比')
          .width('100%')
          .height(46)
          .fontSize(14)
          .fontColor(COLOR_NAVY)
          .backgroundColor(COLOR_CARD)
          .border({ width: 1, color: COLOR_BORDER })
          .borderRadius(23)
          .margin({ top: 10 })
          .onClick(() => this.openDiff())
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 28 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
  }

  @Builder
  LegalCard(basis: LegalBasis) {
    Column() {
      Text(basis.law + basis.article)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_NAVY)
      Text(basis.text)
        .fontSize(11)
        .fontColor(COLOR_SECONDARY)
        .lineHeight(18)
        .margin({ top: 6 })
    }
    .width('100%')
    .backgroundColor(COLOR_BLUE_BG)
    .padding(14)
    .borderRadius(14)
    .margin({ top: 8 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  ScriptCard(script: NegotiationScript) {
    Column() {
      Row() {
        Text(script.tone)
          .fontSize(10)
          .fontColor(COLOR_NAVY)
          .backgroundColor(COLOR_SOFT)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .borderRadius(4)
        Blank()
        Button('复制')
          .height(28)
          .fontSize(10)
          .fontColor(COLOR_BLUE)
          .backgroundColor(COLOR_BLUE_BG)
          .borderRadius(14)
          .onClick(() => this.copyToClipboard(script.text))
      }
      .width('100%')
      Text(script.text)
        .fontSize(13)
        .fontColor(COLOR_TEXT)
        .lineHeight(21)
        .margin({ top: 8 })
        .width('100%')
    }
    .width('100%')
    .backgroundColor(COLOR_SOFT_SAND)
    .padding(14)
    .borderRadius(14)
    .margin({ top: 8 })
  }

  @Builder
  RevisionScreen() {
    Column() {
      this.TopBar('建议修订版', true)
      Scroll() {
        Column() {
          Text('原合同只读，接受建议后系统在副本中替换对应条款。')
            .fontSize(12)
            .fontColor(COLOR_SECONDARY)
            .lineHeight(19)
          Row() {
            Text('已接受 ' + this.acceptedRiskIds.length.toString() + ' / ' + this.analysis.risks.length.toString() + ' 条')
              .fontSize(12)
              .fontColor(COLOR_TEXT)
            Blank()
            Button('全部接受')
              .height(32)
              .fontSize(11)
              .fontColor(COLOR_BLUE)
              .backgroundColor(COLOR_BLUE_BG)
              .borderRadius(16)
              .onClick(() => this.acceptAll())
          }
          .width('100%')
          .margin({ top: 14 })

          ForEach(this.analysis.risks, (risk: RiskItem) => {
            Column() {
              Row() {
                Text(risk.title)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(COLOR_TEXT)
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.isAccepted(risk.id) })
                  .selectedColor(COLOR_GREEN)
                  .onChange((isOn: boolean) => {
                    this.setAccepted(risk.id, isOn);
                  })
              }
              .width('100%')
              Text('原：' + risk.clauseText)
                .fontSize(11)
                .fontColor(COLOR_MUTED)
                .lineHeight(17)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ top: 8 })
              Text('改：' + risk.revisedClause)
                .fontSize(11)
                .fontColor(COLOR_GREEN)
                .lineHeight(17)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ top: 4 })
            }
            .width('100%')
            .backgroundColor(COLOR_CARD)
            .padding(14)
            .borderRadius(16)
            .margin({ top: 10 })
            .shadow({ radius: 10, color: '#08123B36', offsetY: 3 })
          }, (risk: RiskItem) => risk.id)

          Row() {
            Column() {
              Text('原安全分')
                .fontSize(10)
                .fontColor(COLOR_SECONDARY)
              Text(this.analysis.overallScore.toString())
                .fontSize(24)
                .fontWeight(FontWeight.Bold)
                .fontColor(scoreColor(this.analysis.overallScore))
            }
            .layoutWeight(1)
            Column() {
              Text('估算安全分')
                .fontSize(10)
                .fontColor(COLOR_SECONDARY)
              Text(this.getCurrentScore().toString())
                .fontSize(24)
                .fontWeight(FontWeight.Bold)
                .fontColor(scoreColor(this.getCurrentScore()))
            }
            .layoutWeight(1)
          }
          .width('100%')
          .backgroundColor(COLOR_CARD)
          .padding(16)
          .borderRadius(18)
          .margin({ top: 14 })
          .shadow({ radius: 12, color: '#0A123B36', offsetY: 4 })

          Button('导出修订版合同 PDF')
            .width('100%')
            .height(46)
            .fontSize(14)
            .fontColor('#FFFFFF')
            .backgroundColor(COLOR_NAVY)
            .borderRadius(23)
            .margin({ top: 16 })
            .enabled(!this.contractPdfExporting)
            .onClick(() => this.startExportFlow(AppScreen.Revision))

          Button('生成对比')
            .width('100%')
            .height(44)
            .fontSize(13)
            .fontColor(COLOR_NAVY)
            .backgroundColor(COLOR_SOFT)
            .borderRadius(22)
            .margin({ top: 10 })
            .onClick(() => this.openDiff())
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 28 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  DiffScreen() {
    Column() {
      this.TopBar('合同对比', true)
      Scroll(this.diffScroller) {
        Column() {
          Row() {
            Column() {
              Text('原安全分')
                .fontSize(10)
                .fontColor(COLOR_SECONDARY)
              Text(this.analysis.overallScore.toString())
                .fontSize(28)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.getOriginalScoreColor())
            }
            .layoutWeight(1)
            Text('→')
              .fontSize(20)
              .fontColor(COLOR_MUTED)
            Column() {
              Text('估算安全分')
                .fontSize(10)
                .fontColor(COLOR_SECONDARY)
              Text(this.getCurrentScore().toString())
                .fontSize(28)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.getScoreColor())
            }
            .layoutWeight(1)
          }
          .width('100%')
          .backgroundColor(COLOR_CARD)
          .padding(18)
          .borderRadius(22)
          .shadow({ radius: 14, color: '#0D123B36', offsetY: 5 })

          if (this.acceptedRiskIds.length > 0) {
            Text('估算分按已接受建议计算，不等于重新审查修订版合同的结果。')
              .fontSize(9)
              .fontColor(COLOR_MUTED)
              .lineHeight(15)
              .margin({ top: 8 })
          }

          if (this.getAcceptedRisks().length === 0) {
            this.EmptyState('还没有接受任何修改', '回到建议修订版，打开至少一条建议')
            Button('去接受修改')
              .width('100%')
              .height(44)
              .fontSize(13)
              .fontColor('#FFFFFF')
              .backgroundColor(COLOR_NAVY)
              .borderRadius(22)
              .margin({ top: 12 })
              .onClick(() => {
                this.screen = AppScreen.Revision;
              })
          } else {
            Text('共 ' + this.getAcceptedRisks().length.toString() + ' 条条款被修改')
              .fontSize(12)
              .fontColor(COLOR_SECONDARY)
              .margin({ top: 16, bottom: 2 })

            ForEach(this.getAcceptedRisks(), (risk: RiskItem) => {
              Column() {
                Row() {
                  Text(risk.clauseTitle)
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(COLOR_TEXT)
                  Blank()
                  Text('已修改')
                    .fontSize(10)
                    .fontColor(COLOR_GREEN)
                    .backgroundColor(COLOR_GREEN_BG)
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .borderRadius(4)
                }
                .width('100%')
                Row() {
                  Text('原条款')
                    .fontSize(11)
                    .fontColor(COLOR_SECONDARY)
                  Blank()
                  Text('红色为删除')
                    .fontSize(10)
                    .fontColor(COLOR_RED)
                }
                .width('100%')
                .margin({ top: 10 })
                Text() {
                  ForEach(this.getOriginalDiffSegments(risk), (segment: DiffSegment, index: number) => {
                    Span(segment.text)
                      .fontColor(segment.type === 'delete' ? COLOR_RED : COLOR_TEXT)
                      .decoration({
                        type: segment.type === 'delete' ? TextDecorationType.LineThrough : TextDecorationType.None
                      })
                  }, (segment: DiffSegment, index: number) => 'old_' + index.toString())
                }
                .fontSize(13)
                .lineHeight(22)
                .width('100%')
                .margin({ top: 4 })

                Row() {
                  Text('建议条款')
                    .fontSize(11)
                    .fontColor(COLOR_SECONDARY)
                  Blank()
                  Text('绿色为新增')
                    .fontSize(10)
                    .fontColor(COLOR_GREEN)
                }
                .width('100%')
                .margin({ top: 12 })
                Text() {
                  ForEach(this.getRevisedDiffSegments(risk), (segment: DiffSegment, index: number) => {
                    Span(segment.text)
                      .fontColor(segment.type === 'insert' ? COLOR_GREEN : COLOR_TEXT)
                      .decoration({
                        type: segment.type === 'insert' ? TextDecorationType.Underline : TextDecorationType.None
                      })
                  }, (segment: DiffSegment, index: number) => 'new_' + index.toString())
                }
                .fontSize(13)
                .lineHeight(22)
                .width('100%')
                .margin({ top: 4 })
              }
              .width('100%')
              .backgroundColor(COLOR_CARD)
              .padding(16)
              .borderRadius(18)
              .margin({ top: 10 })
              .alignItems(HorizontalAlign.Start)
              .shadow({ radius: 10, color: '#08123B36', offsetY: 3 })
            }, (risk: RiskItem) => risk.id)

            Button(this.contractPdfExporting ? '正在生成合同...'
              : (this.isChangesOnlyContract() ? '导出修订条款 PDF' : '导出修订版合同 PDF'))
              .width('100%')
              .height(46)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .backgroundColor(COLOR_NAVY)
              .borderRadius(23)
              .margin({ top: 16 })
              .enabled(!this.contractPdfExporting)
              .onClick(() => this.startExportFlow(AppScreen.Analysis))

            if (!this.isChangesOnlyContract()) {
              Button('复审修订版合同')
                .width('100%')
                .height(44)
                .fontSize(13)
                .fontColor(COLOR_NAVY)
                .backgroundColor(COLOR_SOFT)
                .borderRadius(22)
                .margin({ top: 10 })
                .onClick(() => this.reviewRevisedContract())
            }

            Button('导出风险报告')
              .width('100%')
              .height(44)
              .fontSize(13)
              .fontColor(COLOR_NAVY)
              .backgroundColor(COLOR_CARD)
              .border({ width: 1, color: COLOR_BORDER })
              .borderRadius(22)
              .margin({ top: 10 })
              .onClick(() => this.openReport())
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 28 })
        .alignItems(HorizontalAlign.Start)
        .constraintSize({ minHeight: '100%' })
        .justifyContent(FlexAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .onAppear(() => {
        this.diffScroller.scrollEdge(Edge.Top);
      })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  NegotiationScreen() {
    Column() {
      this.TopBar('谈判助手', true)
      Scroll() {
        Column() {
          Text('把每一句改成可以直接发给房东的话。')
            .fontSize(12)
            .fontColor(COLOR_SECONDARY)
            .lineHeight(19)
          ForEach(this.analysis.risks, (risk: RiskItem) => {
            Column() {
              Row() {
                Text(levelLabel(risk.level))
                  .fontSize(10)
                  .fontColor(levelColor(risk.level))
                  .backgroundColor(levelBg(risk.level))
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(4)
                Text(risk.clauseTitle)
                  .fontSize(10)
                  .fontColor(COLOR_MUTED)
                  .margin({ left: 8 })
              }
              .width('100%')
              Text(risk.title)
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_TEXT)
                .margin({ top: 8 })
              ForEach(risk.negotiation, (script: NegotiationScript, index: number) => {
                this.ScriptCard(script)
              }, (script: NegotiationScript, index: number) => risk.id + '_n_' + index.toString())
            }
            .width('100%')
            .backgroundColor(COLOR_CARD)
            .padding(16)
            .borderRadius(18)
            .margin({ top: 10 })
            .alignItems(HorizontalAlign.Start)
            .shadow({ radius: 10, color: '#08123B36', offsetY: 3 })
          }, (risk: RiskItem) => risk.id)

          Button('导出风险报告')
            .width('100%')
            .height(46)
            .fontSize(14)
            .fontColor('#FFFFFF')
            .backgroundColor(COLOR_NAVY)
            .borderRadius(23)
            .margin({ top: 16 })
            .onClick(() => this.openReport())
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 28 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  ReportScreen() {
    Column() {
      this.TopBar('风险报告', true)
      Scroll() {
        Column() {
          Column() {
            Row() {
              Text('签前风险报告')
                .fontSize(22)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FFFFFF')
              Blank()
              Text(this.analysis.source === 'api' ? 'AI 分析' : '本地分析')
                .fontSize(9)
                .fontColor('#FFFFFF')
                .backgroundColor(this.analysis.source === 'api' ? '#2E7D5B' : '#5A6F68')
                .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                .borderRadius(4)
            }
            .width('100%')
            Text(this.contract.name)
              .fontSize(13)
              .fontColor('#C9D9D3')
              .margin({ top: 8 })
            Text('分析时间 ' + this.analysis.analyzedAt)
              .fontSize(10)
              .fontColor('#A9BDB6')
              .margin({ top: 4 })

            Row() {
              Column() {
                Text(this.analysis.overallScore.toString())
                  .fontSize(34)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                Text('初次安全分')
                  .fontSize(10)
                  .fontColor('#C9D9D3')
              }
              .alignItems(HorizontalAlign.Start)
              Text('→')
                .fontSize(18)
                .fontColor('#A9BDB6')
                .margin({ left: 14, right: 14 })
              Column() {
                Text(this.getCurrentScore().toString())
                  .fontSize(34)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                Text('安全估算')
                  .fontSize(10)
                  .fontColor('#C9D9D3')
              }
              .alignItems(HorizontalAlign.Start)
              Blank()
              Column() {
                Text(this.acceptedRiskIds.length.toString())
                  .fontSize(24)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                Text('已接受修改')
                  .fontSize(10)
                  .fontColor('#C9D9D3')
              }
              .alignItems(HorizontalAlign.End)
            }
            .width('100%')
            .alignItems(VerticalAlign.Bottom)
            .margin({ top: 18 })
          }
          .width('100%')
          .backgroundColor(COLOR_NAVY)
          .padding(20)
          .borderRadius(22)
          .shadow({ radius: 16, color: '#1A123B36', offsetY: 6 })
          .alignItems(HorizontalAlign.Start)

          Column() {
            Text('总体结论')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(COLOR_TEXT)
            Text(this.analysis.summary)
              .fontSize(12)
              .fontColor(COLOR_SECONDARY)
              .lineHeight(19)
              .margin({ top: 6 })
            Row() {
              Text('高 ' + this.analysis.highCount.toString())
                .fontSize(10)
                .fontColor(COLOR_RED)
                .backgroundColor(COLOR_RED_BG)
                .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                .borderRadius(4)
              Text('中 ' + this.analysis.mediumCount.toString())
                .fontSize(10)
                .fontColor(COLOR_AMBER)
                .backgroundColor(COLOR_AMBER_BG)
                .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                .borderRadius(4)
                .margin({ left: 6 })
              Text('低 ' + this.analysis.lowCount.toString())
                .fontSize(10)
                .fontColor(COLOR_GREEN)
                .backgroundColor(COLOR_GREEN_BG)
                .padding({ left: 6, right: 6, top: 3, bottom: 3 })
                .borderRadius(4)
                .margin({ left: 6 })
            }
            .margin({ top: 10 })
          }
          .width('100%')
          .backgroundColor(COLOR_CARD)
          .padding(18)
          .borderRadius(20)
          .margin({ top: 12 })
          .shadow({ radius: 12, color: '#0D123B36', offsetY: 4 })
          .alignItems(HorizontalAlign.Start)

          if (this.getAcceptedRisks().length > 0) {
            Column() {
              Row() {
                Text('已接受的修改')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(COLOR_TEXT)
                Blank()
                Text(this.getAcceptedRisks().length.toString() + ' 条')
                  .fontSize(11)
                  .fontColor(COLOR_GREEN)
              }
              .width('100%')
              ForEach(this.getAcceptedRisks(), (risk: RiskItem) => {
                Row() {
                  Text('✓')
                    .fontSize(12)
                    .fontColor(COLOR_GREEN)
                    .width(18)
                  Column() {
                    Text(risk.clauseTitle)
                      .fontSize(11)
                      .fontColor(COLOR_SECONDARY)
                    Text(risk.title)
                      .fontSize(13)
                      .fontColor(COLOR_TEXT)
                      .margin({ top: 2 })
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                }
                .width('100%')
                .margin({ top: 10 })
              }, (risk: RiskItem) => 'accepted_' + risk.id)
            }
            .width('100%')
            .backgroundColor(COLOR_CARD)
            .padding(16)
            .borderRadius(16)
            .margin({ top: 12 })
            .alignItems(HorizontalAlign.Start)
          }

          Text('重点风险')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_TEXT)
            .margin({ top: 20, bottom: 2 })

          ForEach(this.getTopRisks(3), (risk: RiskItem) => {
            Column() {
              Row() {
                Text(levelLabel(risk.level))
                  .fontSize(10)
                  .fontColor(levelColor(risk.level))
                  .backgroundColor(levelBg(risk.level))
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(4)
                Text(risk.riskType)
                  .fontSize(10)
                  .fontColor(COLOR_SECONDARY)
                  .margin({ left: 8 })
                Blank()
                Text(risk.clauseTitle)
                  .fontSize(10)
                  .fontColor(COLOR_MUTED)
              }
              .width('100%')
              Text(risk.title)
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_TEXT)
                .margin({ top: 8 })
              Text(risk.reason)
                .fontSize(11)
                .fontColor(COLOR_SECONDARY)
                .lineHeight(17)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ top: 4 })
              Text('建议：' + risk.suggestion)
                .fontSize(11)
                .fontColor(COLOR_GREEN)
                .lineHeight(17)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ top: 6 })
            }
            .width('100%')
            .backgroundColor(COLOR_CARD)
            .padding(16)
            .borderRadius(18)
            .margin({ top: 10 })
            .alignItems(HorizontalAlign.Start)
            .shadow({ radius: 10, color: '#08123B36', offsetY: 3 })
          }, (risk: RiskItem) => 'top_' + risk.id)

          Text('法律依据')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_TEXT)
            .margin({ top: 20, bottom: 2 })

          ForEach(this.getUniqueLegalBases(this.getTopRisks(3)), (basis: LegalBasis) => {
            this.LegalCard(basis)
          }, (basis: LegalBasis) => 'report_' + basis.id)

          Text('谈判话术')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_TEXT)
            .margin({ top: 20, bottom: 2 })

          ForEach(this.getTopRisks(2), (risk: RiskItem) => {
            Column() {
              Text(risk.title)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_TEXT)
              ForEach(risk.negotiation, (script: NegotiationScript, index: number) => {
                this.ScriptCard(script)
              }, (script: NegotiationScript, index: number) => 'report_script_' + risk.id + '_' + index.toString())
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }, (risk: RiskItem) => 'report_neg_' + risk.id)

          Button(this.pdfExporting ? '正在生成 PDF...' : '导出 PDF 报告')
            .width('100%')
            .height(46)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .backgroundColor(COLOR_NAVY)
            .borderRadius(23)
            .margin({ top: 18 })
            .enabled(!this.pdfExporting)
            .onClick(() => this.exportReportPdf())

          if (!this.isChangesOnlyContract()) {
            Button('复审修订版合同')
              .width('100%')
              .height(44)
              .fontSize(13)
              .fontColor(COLOR_NAVY)
              .backgroundColor(COLOR_CARD)
              .border({ width: 1, color: COLOR_BORDER })
              .borderRadius(22)
              .margin({ top: 10 })
              .onClick(() => this.reviewRevisedContract())
          }

          Text('本报告由「合同雷达」生成，仅用于风险提示，不构成法律意见。')
            .fontSize(10)
            .fontColor(COLOR_MUTED)
            .lineHeight(16)
            .margin({ top: 14 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 28 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  ExportTemplateSelectionScreen() {
    Column() {
      this.TopBar('选择导出结构', true)
      Scroll() {
        Column() {
          Column() {
            Text('选择合同内容结构')
              .fontSize(19)
              .fontWeight(FontWeight.Bold)
              .fontColor(COLOR_TEXT)
            Text('模板只调整章节组织并补充标注为草稿的缺失章节，不会覆盖你已接受的修改；未匹配到的原合同条款也会保留。')
              .fontSize(12)
              .fontColor(COLOR_SECONDARY)
              .lineHeight(19)
              .margin({ top: 8 })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(16)
          .backgroundColor(COLOR_CARD)
          .borderRadius(18)

          if (this.exportTemplateLoading) {
            Column() {
              LoadingProgress().width(30).height(30).color(COLOR_NAVY)
              Text('正在读取后台模板…')
                .fontSize(12)
                .fontColor(COLOR_SECONDARY)
                .margin({ top: 10 })
            }
            .width('100%')
            .padding({ top: 30, bottom: 30 })
            .alignItems(HorizontalAlign.Center)
          } else {
            if (this.exportTemplateError.length > 0) {
              Text(this.exportTemplateError)
                .fontSize(11)
                .fontColor(COLOR_AMBER)
                .lineHeight(18)
                .width('100%')
                .padding(12)
                .backgroundColor(COLOR_AMBER_BG)
                .borderRadius(12)
                .margin({ top: 12 })
            }
            ForEach(this.exportTemplates, (template: ContractTemplateInfo) => {
              Column() {
                Row() {
                  Column() {
                    Text(template.name)
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(COLOR_TEXT)
                    Text(template.category.length > 0 ? template.category : '租房合同结构')
                      .fontSize(10)
                      .fontColor(COLOR_SECONDARY)
                      .margin({ top: 4 })
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)
                  Radio({ value: template.id.toString(), group: 'export-template' })
                    .checked(this.selectedExportTemplateId === template.id)
                    .onChange((checked: boolean) => {
                      if (checked) {
                        this.selectedExportTemplateId = template.id;
                      }
                    })
                }
                .width('100%')
                Text('匹配并整理原合同章节；模板中的预设内容会作为待确认草稿单独标注。')
                  .fontSize(10)
                  .fontColor(COLOR_SECONDARY)
                  .lineHeight(16)
                  .margin({ top: 9 })
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding(14)
              .backgroundColor(this.selectedExportTemplateId === template.id ? '#EFF2FF' : COLOR_CARD)
              .border({ width: 1, color: this.selectedExportTemplateId === template.id ? '#B8C4F0' : COLOR_BORDER })
              .borderRadius(16)
              .margin({ top: 10 })
              .onClick(() => {
                this.selectedExportTemplateId = template.id;
              })
            }, (template: ContractTemplateInfo) => template.id.toString())

            Button(this.contractPdfExporting ? '正在生成合同…' : '使用所选结构导出 PDF')
              .width('100%')
              .height(46)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .backgroundColor(COLOR_NAVY)
              .borderRadius(23)
              .margin({ top: 16 })
              .enabled(!this.contractPdfExporting && this.selectedExportTemplateId > 0)
              .onClick(() => this.exportRevisedContractPdf(this.selectedExportTemplateId))

            Button('使用标准排版导出')
              .width('100%')
              .height(44)
              .fontSize(12)
              .fontColor(COLOR_NAVY)
              .backgroundColor(COLOR_CARD)
              .border({ width: 1, color: COLOR_BORDER })
              .borderRadius(22)
              .margin({ top: 8 })
              .enabled(!this.contractPdfExporting)
              .onClick(() => this.exportRevisedContractPdf())
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 28 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  ClauseExplanationScreen() {
    Column() {
      this.TopBar('条款解释', true)
      Scroll() {
        Column() {
          Row() {
            Text(this.explainUsingFallback ? '本地说明' : 'AI 解释')
              .fontSize(10)
              .fontColor(this.explainUsingFallback ? COLOR_AMBER : COLOR_GREEN)
              .backgroundColor(this.explainUsingFallback ? COLOR_AMBER_BG : COLOR_GREEN_BG)
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .borderRadius(8)
            Blank()
            if (!this.explainLoading) {
              Button('重新生成')
                .height(30)
                .fontSize(10)
                .fontColor(COLOR_NAVY)
                .backgroundColor(COLOR_SOFT)
                .borderRadius(15)
                .onClick(() => this.loadClauseExplanation())
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Text(this.explainClauseTitle)
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_TEXT)
            .margin({ top: 14 })

          Text('原条款')
            .fontSize(11)
            .fontColor(COLOR_SECONDARY)
            .margin({ top: 18 })
          Text(this.explainClauseText)
            .fontSize(13)
            .fontColor(COLOR_TEXT)
            .lineHeight(22)
            .backgroundColor(COLOR_SOFT)
            .padding(14)
            .borderRadius(14)
            .width('100%')
            .margin({ top: 6 })

          Text('条款解释')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_TEXT)
            .margin({ top: 20, bottom: 8 })

          if (this.explainLoading) {
            Column() {
              LoadingProgress()
                .width(34)
                .height(34)
                .color(COLOR_NAVY)
              Text('AI 正在解释这条款...')
                .fontSize(11)
                .fontColor(COLOR_SECONDARY)
                .margin({ top: 10 })
            }
            .width('100%')
            .backgroundColor(COLOR_CARD)
            .padding({ top: 28, bottom: 28 })
            .borderRadius(18)
            .shadow({ radius: 12, color: '#0A123B36', offsetY: 4 })
          } else {
            if (this.explainError.length > 0) {
              Text(this.explainError)
                .fontSize(10)
                .fontColor(COLOR_AMBER)
                .lineHeight(16)
                .margin({ bottom: 8 })
            }
            Text(this.explainDisplayText.length > 0 ? this.explainDisplayText : '暂无解释内容')
              .fontSize(14)
              .fontColor(COLOR_TEXT)
              .lineHeight(24)
              .width('100%')
              .backgroundColor(COLOR_CARD)
              .padding(18)
              .borderRadius(18)
              .shadow({ radius: 12, color: '#0A123B36', offsetY: 4 })
          }

          if (this.getRiskForClause(this.explainClauseId) !== undefined) {
            Button('查看这条款的风险详情')
              .width('100%')
              .height(44)
              .fontSize(13)
              .fontColor(COLOR_NAVY)
              .backgroundColor(COLOR_CARD)
              .border({ width: 1, color: COLOR_BORDER })
              .borderRadius(22)
              .margin({ top: 16 })
              .onClick(() => this.openRiskFromExplanation())
          }

          Text('条款解释由 AI 生成，仅用于帮助理解合同内容，不构成正式法律意见。')
            .fontSize(10)
            .fontColor(COLOR_MUTED)
            .lineHeight(16)
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 20 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 30 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  HistoryFilterChip(label: string, days: number) {
    Text(label)
      .fontSize(11)
      .fontColor(this.historyDays === days ? '#FFFFFF' : COLOR_SECONDARY)
      .backgroundColor(this.historyDays === days ? COLOR_NAVY : COLOR_SOFT)
      .padding({ left: 12, right: 12, top: 7, bottom: 7 })
      .borderRadius(15)
      .margin({ right: 8 })
      .onClick(() => this.setHistoryDays(days))
  }

  @Builder
  HistoryScreen() {
    Column() {
      this.TopBar('历史记录', false)
      Scroll() {
        Column() {
          if (!this.loggedIn) {
            this.IllustratedEmpty($r('app.media.empty_history'), '登录后查看历史记录', '历史记录保存在服务器，并按账号隔离')
            Button('去登录')
              .width('100%')
              .height(46)
              .fontSize(14)
              .fontColor('#FFFFFF')
              .backgroundColor(COLOR_NAVY)
              .borderRadius(23)
              .margin({ top: 12 })
              .onClick(() => {
                this.screen = AppScreen.Profile;
              })
          } else {
            Row() {
              TextInput({ placeholder: '搜索合同名称', text: this.historyKeyword })
                .layoutWeight(1)
                .height(42)
                .fontSize(12)
                .backgroundColor(COLOR_CARD)
                .border({ width: 1, color: COLOR_BORDER })
                .borderRadius(13)
                .onChange((value: string) => {
                  this.historyKeyword = value;
                })
              Button('搜索')
                .height(42)
                .fontSize(12)
                .fontColor('#FFFFFF')
                .backgroundColor(COLOR_NAVY)
                .borderRadius(13)
                .margin({ left: 8 })
                .onClick(() => this.applyHistoryFilter())
            }
            .width('100%')

            Row() {
              this.HistoryFilterChip('全部', 0)
              this.HistoryFilterChip('近 7 天', 7)
              this.HistoryFilterChip('近 30 天', 30)
              Blank()
              Text(this.historyTotal.toString() + ' 次')
                .fontSize(11)
                .fontColor(COLOR_NAVY)
                .backgroundColor(COLOR_SOFT)
                .padding({ left: 9, right: 9, top: 5, bottom: 5 })
                .borderRadius(12)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
            .margin({ top: 12, bottom: 4 })

            if (this.historyLoading && this.history.length === 0) {
              Column() {
                LoadingProgress()
                  .width(28)
                  .height(28)
                  .color(COLOR_NAVY)
                Text('正在加载历史记录...')
                  .fontSize(11)
                  .fontColor(COLOR_SECONDARY)
                  .margin({ top: 10 })
              }
              .width('100%')
              .padding({ top: 40, bottom: 40 })
              .alignItems(HorizontalAlign.Center)
            } else if (this.history.length === 0) {
              this.IllustratedEmpty($r('app.media.empty_history'),
                this.hasHistoryFilter() ? '没有符合条件的记录' : '还没有审查记录',
                this.hasHistoryFilter() ? '换个合同名称或时间范围试试' : '分析一份合同后，记录会自动保存在这里')
              if (this.hasHistoryFilter()) {
                Button('重置筛选')
                  .width('100%')
                  .height(46)
                  .fontSize(14)
                  .fontColor(COLOR_NAVY)
                  .backgroundColor(COLOR_CARD)
                  .border({ width: 1, color: COLOR_BORDER })
                  .borderRadius(23)
                  .margin({ top: 12 })
                  .onClick(() => this.resetHistoryFilter())
              } else {
                Button('开始审查')
                  .width('100%')
                  .height(46)
                  .fontSize(14)
                  .fontColor('#FFFFFF')
                  .backgroundColor(COLOR_NAVY)
                  .borderRadius(23)
                  .margin({ top: 12 })
                  .onClick(() => this.openImport())
              }
            } else {
              ForEach(this.history, (record: HistoryRecord) => {
                Row() {
                  Row() {
                    Stack() {
                      Image($r('app.media.contract_thumb'))
                        .width(46)
                        .height(58)
                        .objectFit(ImageFit.Contain)
                    }
                  .width(54)
                  .height(64)
                  .backgroundColor(COLOR_SOFT)
                  .borderRadius(12)

                  Column() {
                    Text(record.contractName)
                      .fontSize(15)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(COLOR_TEXT)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(record.analyzedAt)
                      .fontSize(10)
                      .fontColor(COLOR_MUTED)
                      .margin({ top: 4 })
                    Row() {
                      Text(record.source === 'api' ? 'AI 分析' : '本地分析')
                        .fontSize(9)
                        .fontColor(record.source === 'api' ? COLOR_GREEN : COLOR_SECONDARY)
                        .backgroundColor(record.source === 'api' ? COLOR_GREEN_BG : COLOR_SOFT)
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .borderRadius(7)
                      Text('高 ' + record.highCount.toString() + ' · 中 ' + record.mediumCount.toString())
                        .fontSize(9)
                        .fontColor(COLOR_SECONDARY)
                        .margin({ left: 8 })
                      if (record.acceptedCount > 0) {
                        Text('已接受 ' + record.acceptedCount.toString())
                          .fontSize(9)
                          .fontColor(COLOR_GREEN)
                          .margin({ left: 8 })
                      }
                    }
                    .margin({ top: 5 })
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                  .margin({ left: 12 })

                  Column() {
                    Text(record.score.toString())
                      .fontSize(25)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(this.getHistoryScoreColor(record))
                    Text('安全分')
                      .fontSize(9)
                      .fontColor(COLOR_MUTED)
                  }
                  .alignItems(HorizontalAlign.End)
                  }
                  .layoutWeight(1)
                  .alignItems(VerticalAlign.Center)
                  .onClick(() => this.openHistory(record))

                  Text('删除')
                    .fontSize(9)
                    .fontColor(COLOR_RED)
                    .backgroundColor(COLOR_RED_BG)
                    .padding({ left: 7, right: 7, top: 4, bottom: 4 })
                    .borderRadius(10)
                    .margin({ left: 6 })
                    .onClick(() => this.confirmDeleteHistory(record))
                }
                .width('100%')
                .backgroundColor(COLOR_CARD)
                .padding(14)
                .borderRadius(18)
                .margin({ top: 10 })
                .alignItems(VerticalAlign.Center)
                .shadow({ radius: 12, color: '#0A123B36', offsetY: 4 })
              }, (record: HistoryRecord) => record.id)

              if (this.historyHasMore) {
                Button(this.historyLoading ? '加载中...' : '加载更多')
                  .width('100%')
                  .height(42)
                  .fontSize(12)
                  .fontColor(COLOR_NAVY)
                  .backgroundColor(COLOR_CARD)
                  .border({ width: 1, color: COLOR_BORDER })
                  .borderRadius(21)
                  .margin({ top: 12 })
                  .enabled(!this.historyLoading)
                  .onClick(() => this.loadMoreHistory())
              }

              Button('清空历史')
                .width('100%')
                .height(42)
                .fontSize(12)
                .fontColor(COLOR_SECONDARY)
                .backgroundColor('#00000000')
                .border({ width: 1, color: COLOR_BORDER })
                .borderRadius(21)
                .margin({ top: 12 })
                .onClick(() => this.clearHistory())
            }
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 28 })
        .alignItems(HorizontalAlign.Start)
        .constraintSize({ minHeight: '100%' })
        .justifyContent(FlexAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  ProfileScreen() {
    Column() {
      this.TopBar('我的', false)
      Scroll() {
        Column() {
          if (!this.loggedIn) {
            this.AuthCard()
          } else {
            this.ProfileCard()
            this.ProfileEditCard()
            this.ProfileMenuCard()
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 28 })
        .alignItems(HorizontalAlign.Start)
        .constraintSize({ minHeight: '100%' })
        .justifyContent(FlexAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  FeedbackScreen() {
    Column() {
      this.TopBar('意见反馈', true)
      Scroll() {
        Column() {
          Row() {
            Column() {
              Text('告诉我们哪里需要改进')
                .fontSize(21)
                .fontWeight(FontWeight.Bold)
                .fontColor(COLOR_TEXT)
              Text('反馈会提交到管理端，可关联最近一次审查记录。')
                .fontSize(11)
                .fontColor(COLOR_SECONDARY)
                .lineHeight(17)
                .margin({ top: 6 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Image($r('app.media.ic_help'))
              .width(58)
              .height(58)
              .objectFit(ImageFit.Contain)
          }
          .width('100%')
          .backgroundColor(COLOR_CARD)
          .padding(18)
          .borderRadius(22)
          .alignItems(VerticalAlign.Center)
          .shadow({ radius: 14, color: '#0D123B36', offsetY: 5 })

          Column() {
            Text('问题类型')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(COLOR_TEXT)
            Row() {
              this.FeedbackTypeChip('功能建议')
              this.FeedbackTypeChip('使用问题')
            }
            .width('100%')
            .margin({ top: 10 })
            Row() {
              this.FeedbackTypeChip('风险识别')
              this.FeedbackTypeChip('其他')
            }
            .width('100%')
            .margin({ top: 8 })
          }
          .width('100%')
          .backgroundColor(COLOR_CARD)
          .padding(16)
          .borderRadius(20)
          .margin({ top: 12 })
          .alignItems(HorizontalAlign.Start)
          .shadow({ radius: 12, color: '#0A123B36', offsetY: 4 })

          Column() {
            Row() {
              Text('问题描述')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_TEXT)
              Blank()
              Text(this.feedbackContent.length.toString() + ' / 500')
                .fontSize(10)
                .fontColor(COLOR_MUTED)
            }
            .width('100%')
            TextArea({
              placeholder: '请描述你遇到的问题、期望的功能或认为不准确的分析结果……',
              text: this.feedbackContent
            })
              .width('100%')
              .height(170)
              .fontSize(12)
              .maxLength(500)
              .backgroundColor('#F8F6F1')
              .border({ width: 1, color: COLOR_BORDER })
              .borderRadius(14)
              .padding(12)
              .margin({ top: 10 })
              .onChange((value: string) => {
                this.feedbackContent = value;
              })
            Text('建议至少填写 10 个字，便于定位问题。')
              .fontSize(10)
              .fontColor(COLOR_MUTED)
              .margin({ top: 8 })
          }
          .width('100%')
          .backgroundColor(COLOR_CARD)
          .padding(16)
          .borderRadius(20)
          .margin({ top: 12 })
          .alignItems(HorizontalAlign.Start)
          .shadow({ radius: 12, color: '#0A123B36', offsetY: 4 })

          Column() {
            Row() {
              Text('关联审查记录')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(COLOR_TEXT)
              Text('选填')
                .fontSize(9)
                .fontColor(COLOR_MUTED)
                .backgroundColor(COLOR_SOFT)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(8)
                .margin({ left: 6 })
              Blank()
              if (this.feedbackAnalysisId.length > 0) {
                Text('取消关联')
                  .fontSize(10)
                  .fontColor(COLOR_RED)
                  .onClick(() => {
                    this.feedbackAnalysisId = '';
                  })
              }
            }
            .width('100%')

            if (this.history.length === 0) {
              Text('暂无可关联的审查记录，可以直接提交反馈。')
                .fontSize(10)
                .fontColor(COLOR_MUTED)
                .margin({ top: 12 })
            } else {
              ForEach(this.history.slice(0, 3), (record: HistoryRecord) => {
                Row() {
                  Stack() {
                    if (this.feedbackAnalysisId === record.id) {
                      Text('✓')
                        .fontSize(11)
                        .fontColor('#FFFFFF')
                    }
                  }
                  .width(20)
                  .height(20)
                  .borderRadius(10)
                  .border({
                    width: 1,
                    color: this.feedbackAnalysisId === record.id ? COLOR_NAVY : COLOR_BORDER
                  })
                  .backgroundColor(this.feedbackAnalysisId === record.id ? COLOR_NAVY : '#00000000')
                  Column() {
                    Text(record.contractName)
                      .fontSize(12)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(COLOR_TEXT)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(record.analyzedAt + ' · 安全分 ' + record.score.toString())
                      .fontSize(9)
                      .fontColor(COLOR_SECONDARY)
                      .margin({ top: 3 })
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                  .margin({ left: 10 })
                }
                .width('100%')
                .padding(10)
                .borderRadius(12)
                .backgroundColor(this.feedbackAnalysisId === record.id ? COLOR_SOFT : '#00000000')
                .margin({ top: 8 })
                .onClick(() => {
                  this.feedbackAnalysisId = record.id;
                })
              }, (record: HistoryRecord) => record.id)
            }
          }
          .width('100%')
          .backgroundColor(COLOR_CARD)
          .padding(16)
          .borderRadius(20)
          .margin({ top: 12 })
          .alignItems(HorizontalAlign.Start)
          .shadow({ radius: 12, color: '#0A123B36', offsetY: 4 })

          Button(this.feedbackSubmitting ? '提交中...' : '提交反馈')
            .width('100%')
            .height(48)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .backgroundColor(COLOR_NAVY)
            .borderRadius(24)
            .margin({ top: 16 })
            .enabled(!this.feedbackSubmitting)
            .shadow({ radius: 12, color: '#26123B36', offsetY: 5 })
            .onClick(() => this.submitFeedback())

          Text('反馈内容会用于改进审查规则和产品体验，不构成法律意见。')
            .fontSize(10)
            .fontColor(COLOR_MUTED)
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 12 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 30 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  FeedbackTypeChip(label: string) {
    Text(label)
      .fontSize(12)
      .fontColor(this.feedbackType === label ? '#FFFFFF' : COLOR_SECONDARY)
      .backgroundColor(this.feedbackType === label ? COLOR_NAVY : COLOR_SOFT)
      .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      .borderRadius(16)
      .margin({ right: 8 })
      .onClick(() => {
        this.feedbackType = label;
      })
  }

  @Builder
  PasswordScreen() {
    Column() {
      this.TopBar('修改密码', true)
      Scroll() {
        Column() {
          Row() {
            Column() {
              Text('保护你的审查记录')
                .fontSize(21)
                .fontWeight(FontWeight.Bold)
                .fontColor(COLOR_TEXT)
              Text('修改后当前登录仍然有效，下次登录请使用新密码。')
                .fontSize(11)
                .fontColor(COLOR_SECONDARY)
                .lineHeight(17)
                .margin({ top: 6 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Stack() {
              Image($r('app.media.ic_lock'))
                .width(30)
                .height(30)
            }
            .width(58)
            .height(58)
            .backgroundColor(COLOR_SOFT)
            .borderRadius(18)
          }
          .width('100%')
          .backgroundColor(COLOR_CARD)
          .padding(18)
          .borderRadius(22)
          .alignItems(VerticalAlign.Center)
          .shadow({ radius: 14, color: '#0D123B36', offsetY: 5 })

          Column() {
            Text('当前密码')
              .fontSize(11)
              .fontColor(COLOR_SECONDARY)
            TextInput({ placeholder: '请输入当前密码', text: this.oldPassword })
              .type(InputType.Password)
              .width('100%')
              .height(48)
              .fontSize(14)
              .backgroundColor('#F8F6F1')
              .border({ width: 1, color: COLOR_BORDER })
              .borderRadius(14)
              .margin({ top: 6 })
              .onChange((value: string) => {
                this.oldPassword = value;
              })

            Text('新密码')
              .fontSize(11)
              .fontColor(COLOR_SECONDARY)
              .margin({ top: 14 })
            TextInput({ placeholder: '6-32 位新密码', text: this.newPassword })
              .type(InputType.Password)
              .width('100%')
              .height(48)
              .fontSize(14)
              .backgroundColor('#F8F6F1')
              .border({ width: 1, color: COLOR_BORDER })
              .borderRadius(14)
              .margin({ top: 6 })
              .onChange((value: string) => {
                this.newPassword = value;
              })

            Text('确认新密码')
              .fontSize(11)
              .fontColor(COLOR_SECONDARY)
              .margin({ top: 14 })
            TextInput({ placeholder: '再次输入新密码', text: this.confirmPassword })
              .type(InputType.Password)
              .width('100%')
              .height(48)
              .fontSize(14)
              .backgroundColor('#F8F6F1')
              .border({ width: 1, color: COLOR_BORDER })
              .borderRadius(14)
              .margin({ top: 6 })
              .onChange((value: string) => {
                this.confirmPassword = value;
              })

            Text('用户名需为 3-20 位字母、数字或下划线；密码长度为 6-32 位。')
              .fontSize(10)
              .fontColor(COLOR_MUTED)
              .lineHeight(16)
              .margin({ top: 12 })

            Button(this.passwordSubmitting ? '保存中...' : '确认修改')
              .width('100%')
              .height(48)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .backgroundColor(COLOR_NAVY)
              .borderRadius(24)
              .margin({ top: 16 })
              .enabled(!this.passwordSubmitting)
              .shadow({ radius: 12, color: '#26123B36', offsetY: 5 })
              .onClick(() => this.changePassword())
          }
          .width('100%')
          .backgroundColor(COLOR_CARD)
          .padding(16)
          .borderRadius(20)
          .margin({ top: 12 })
          .alignItems(HorizontalAlign.Start)
          .shadow({ radius: 12, color: '#0A123B36', offsetY: 4 })

          Text('密码仅以加密哈希形式保存在后端，不会明文存储。')
            .fontSize(10)
            .fontColor(COLOR_MUTED)
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 12 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 30 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  DeleteAccountScreen() {
    Column() {
      this.TopBar('注销账号', true)
      Scroll() {
        Column() {
          Column() {
            Text('此操作不可恢复')
              .fontSize(21)
              .fontWeight(FontWeight.Bold)
              .fontColor(COLOR_RED)
            Text('注销后会永久删除账号及其关联数据，无法找回。')
              .fontSize(11)
              .fontColor(COLOR_SECONDARY)
              .lineHeight(18)
              .margin({ top: 7 })
            Text('· 账号和登录信息')
              .fontSize(11)
              .fontColor(COLOR_TEXT)
              .margin({ top: 12 })
            Text('· 全部合同审查历史与修订版')
              .fontSize(11)
              .fontColor(COLOR_TEXT)
              .margin({ top: 5 })
            Text('· 已提交的意见反馈')
              .fontSize(11)
              .fontColor(COLOR_TEXT)
              .margin({ top: 5 })
          }
          .width('100%')
          .backgroundColor(COLOR_RED_BG)
          .padding(18)
          .borderRadius(22)
          .alignItems(HorizontalAlign.Start)
          .border({ width: 1, color: '#F2D4CE' })

          Column() {
            Text('输入当前密码确认')
              .fontSize(11)
              .fontColor(COLOR_SECONDARY)
            TextInput({ placeholder: '请输入当前密码', text: this.deletePassword })
              .type(InputType.Password)
              .width('100%')
              .height(48)
              .fontSize(14)
              .backgroundColor('#F8F6F1')
              .border({ width: 1, color: COLOR_BORDER })
              .borderRadius(14)
              .margin({ top: 8 })
              .onChange((value: string) => {
                this.deletePassword = value;
              })

            Button(this.deleteSubmitting ? '注销中...' : '确认注销账号')
              .width('100%')
              .height(48)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .backgroundColor(COLOR_RED)
              .borderRadius(24)
              .margin({ top: 18 })
              .enabled(!this.deleteSubmitting)
              .onClick(() => this.deleteAccount())

            Button('取消')
              .width('100%')
              .height(44)
              .fontSize(13)
              .fontColor(COLOR_SECONDARY)
              .backgroundColor('#00000000')
              .margin({ top: 6 })
              .onClick(() => {
                this.screen = AppScreen.Profile;
              })
          }
          .width('100%')
          .backgroundColor(COLOR_CARD)
          .padding(16)
          .borderRadius(20)
          .margin({ top: 12 })
          .alignItems(HorizontalAlign.Start)
          .shadow({ radius: 12, color: '#0A123B36', offsetY: 4 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 30 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  AuthCard() {
    Column() {
      Row() {
        Column() {
          Text(this.authMode === 'login' ? '欢迎回来' : '创建账号')
            .fontSize(23)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_TEXT)
          Text(this.authMode === 'login' ? '登录后继续查看你的合同审查记录' : '注册后即可开始合同风险审查')
            .fontSize(11)
            .fontColor(COLOR_SECONDARY)
            .margin({ top: 5 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Image($r('app.media.ic_shield_alert'))
          .width(34)
          .height(34)
      }
      .width('100%')

      Row() {
        Button('登录')
          .layoutWeight(1)
          .height(40)
          .fontSize(13)
          .fontColor(this.authMode === 'login' ? '#FFFFFF' : COLOR_SECONDARY)
          .backgroundColor(this.authMode === 'login' ? COLOR_NAVY : '#00000000')
          .borderRadius(12)
          .onClick(() => {
            this.authMode = 'login';
          })
        Button('注册')
          .layoutWeight(1)
          .height(40)
          .fontSize(13)
          .fontColor(this.authMode === 'register' ? '#FFFFFF' : COLOR_SECONDARY)
          .backgroundColor(this.authMode === 'register' ? COLOR_NAVY : '#00000000')
          .borderRadius(12)
          .margin({ left: 4 })
          .onClick(() => {
            this.authMode = 'register';
          })
      }
      .width('100%')
      .padding(4)
      .backgroundColor('#F5F2EA')
      .borderRadius(16)
      .margin({ top: 18 })

      if (this.authMode === 'login') {
        Row() {
          Image($r('app.media.ic_user'))
            .width(18)
            .height(18)
            .margin({ left: 14, right: 10 })
          TextInput({ placeholder: '请输入用户名', text: this.loginUsername })
            .layoutWeight(1)
            .height(48)
            .fontSize(14)
            .backgroundColor('#00000000')
            .padding({ left: 0 })
            .onChange((value: string) => {
              this.loginUsername = value;
            })
        }
        .width('100%')
        .height(48)
        .backgroundColor('#F8F6F1')
        .border({ width: 1, color: COLOR_BORDER })
        .borderRadius(14)
        .margin({ top: 16 })

        Row() {
          Image($r('app.media.ic_lock'))
            .width(18)
            .height(18)
            .margin({ left: 14, right: 10 })
          TextInput({ placeholder: '请输入密码', text: this.loginPassword })
            .type(InputType.Password)
            .layoutWeight(1)
            .height(48)
            .fontSize(14)
            .backgroundColor('#00000000')
            .padding({ left: 0 })
            .onChange((value: string) => {
              this.loginPassword = value;
            })
        }
        .width('100%')
        .height(48)
        .backgroundColor('#F8F6F1')
        .border({ width: 1, color: COLOR_BORDER })
        .borderRadius(14)
        .margin({ top: 10 })

        Button(this.authLoading ? '登录中...' : '登录')
          .width('100%')
          .height(48)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .backgroundColor(COLOR_NAVY)
          .borderRadius(24)
          .margin({ top: 18 })
          .shadow({ radius: 12, color: '#26123B36', offsetY: 5 })
          .enabled(!this.authLoading)
          .onClick(() => this.handleLogin())
        Text('默认体验账号：student01 / 123456')
          .fontSize(10)
          .fontColor(COLOR_MUTED)
          .width('100%')
          .textAlign(TextAlign.Center)
          .margin({ top: 12 })
      } else {
        Row() {
          Image($r('app.media.ic_user'))
            .width(18)
            .height(18)
            .margin({ left: 14, right: 10 })
          TextInput({ placeholder: '用户名（至少 3 个字符）', text: this.registerUsername })
            .layoutWeight(1)
            .height(48)
            .fontSize(14)
            .backgroundColor('#00000000')
            .padding({ left: 0 })
            .onChange((value: string) => {
              this.registerUsername = value;
            })
        }
        .width('100%')
        .height(48)
        .backgroundColor('#F8F6F1')
        .border({ width: 1, color: COLOR_BORDER })
        .borderRadius(14)
        .margin({ top: 16 })

        Row() {
          Image($r('app.media.ic_lock'))
            .width(18)
            .height(18)
            .margin({ left: 14, right: 10 })
          TextInput({ placeholder: '密码（至少 6 个字符）', text: this.registerPassword })
            .type(InputType.Password)
            .layoutWeight(1)
            .height(48)
            .fontSize(14)
            .backgroundColor('#00000000')
            .padding({ left: 0 })
            .onChange((value: string) => {
              this.registerPassword = value;
            })
        }
        .width('100%')
        .height(48)
        .backgroundColor('#F8F6F1')
        .border({ width: 1, color: COLOR_BORDER })
        .borderRadius(14)
        .margin({ top: 10 })

        Row() {
          Image($r('app.media.ic_user'))
            .width(18)
            .height(18)
            .margin({ left: 14, right: 10 })
          TextInput({ placeholder: '昵称', text: this.registerNickname })
            .layoutWeight(1)
            .height(48)
            .fontSize(14)
            .backgroundColor('#00000000')
            .padding({ left: 0 })
            .onChange((value: string) => {
              this.registerNickname = value;
            })
        }
        .width('100%')
        .height(48)
        .backgroundColor('#F8F6F1')
        .border({ width: 1, color: COLOR_BORDER })
        .borderRadius(14)
        .margin({ top: 10 })

        Row() {
          Image($r('app.media.ic_lock'))
            .width(18)
            .height(18)
            .margin({ left: 14, right: 10 })
          TextInput({ placeholder: '手机号（选填）', text: this.registerPhone })
            .layoutWeight(1)
            .height(48)
            .fontSize(14)
            .backgroundColor('#00000000')
            .padding({ left: 0 })
            .onChange((value: string) => {
              this.registerPhone = value;
            })
        }
        .width('100%')
        .height(48)
        .backgroundColor('#F8F6F1')
        .border({ width: 1, color: COLOR_BORDER })
        .borderRadius(14)
        .margin({ top: 10 })

        Button(this.authLoading ? '注册中...' : '注册')
          .width('100%')
          .height(48)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .backgroundColor(COLOR_NAVY)
          .borderRadius(24)
          .margin({ top: 18 })
          .shadow({ radius: 12, color: '#26123B36', offsetY: 5 })
          .enabled(!this.authLoading)
          .onClick(() => this.handleRegister())
      }

      Text('账号、个人资料和审查记录均保存在服务器')
        .fontSize(10)
        .fontColor(COLOR_MUTED)
        .width('100%')
        .textAlign(TextAlign.Center)
        .margin({ top: 14 })
    }
    .width('100%')
    .backgroundColor(COLOR_CARD)
    .padding(20)
    .borderRadius(24)
    .margin({ top: 20 })
    .alignItems(HorizontalAlign.Start)
    .shadow({ radius: 18, color: '#14123B36', offsetY: 8 })
  }

  @Builder
  ProfileCard() {
    Column() {
      Stack({ alignContent: Alignment.BottomStart }) {
        Row() {
          Stack() {
          UserAvatar({ avatarSize: 64, avatarStyle: this.currentUser.avatar, initialText: this.getAvatarInitial() })
          }
          .width(64)
          .height(64)
          .borderRadius(32)
          .shadow({ radius: 8, color: '#33000000', offsetY: 4 })
          Column() {
            Row() {
              Text(this.currentUser.nickname)
                .fontSize(20)
                .fontWeight(FontWeight.Bold)
                .fontColor('#FFFFFF')
              Text('已登录')
                .fontSize(9)
                .fontColor(COLOR_CREAM)
                .backgroundColor('#26FFFFFF')
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(8)
                .margin({ left: 8 })
            }
            Text('@' + this.currentUser.username)
              .fontSize(11)
              .fontColor('#C9D9D3')
              .margin({ top: 4 })
            if (this.currentUser.phone.length > 0) {
              Text(this.currentUser.phone)
                .fontSize(11)
                .fontColor('#C9D9D3')
                .margin({ top: 3 })
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          .margin({ left: 12 })
        }
        .width('100%')
        .padding({ left: 18, right: 18, bottom: 18 })
        .alignItems(VerticalAlign.Bottom)
      }
      .width('100%')
      .height(144)
      .linearGradient({ angle: 120, colors: [['#283878', 0], ['#4B56AA', 0.62], ['#6669B9', 1]] })
      .clip(true)
      .borderRadius(22)

      Row() {
        Text(this.historyTotal.toString())
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#35449C')
        Text('审查记录')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor('#5964B3')
          .margin({ left: 8 })
        Blank()
        Text('查看审查历史 ›')
          .fontSize(10)
          .fontColor('#5964B3')
      }
      .width('100%')
      .height(48)
      .padding({ left: 16, right: 14 })
      .backgroundColor('#EFF2FF')
      .borderRadius(15)
      .margin({ top: 12 })
      .onClick(() => this.goTab(AppScreen.History))
    }
    .width('100%')
    .backgroundColor(COLOR_CARD)
    .borderRadius(22)
    .shadow({ radius: 16, color: '#12123B36', offsetY: 6 })
  }

  @Builder
  ProfileEditCard() {
    Column() {
      Row() {
        Text('个人信息')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(COLOR_TEXT)
      }
      .width('100%')

      Text('头像样式')
        .fontSize(11)
        .fontColor(COLOR_SECONDARY)
        .margin({ top: 16 })
      Row() {
        this.AvatarOption('emerald')
        this.AvatarOption('gold')
        this.AvatarOption('blue')
        this.AvatarOption('rose')
        Text('选好后点击“保存资料”生效')
          .fontSize(9)
          .fontColor(COLOR_MUTED)
          .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .margin({ top: 8 })

      Text('昵称')
        .fontSize(11)
        .fontColor(COLOR_SECONDARY)
        .margin({ top: 16 })
      TextInput({ placeholder: '请输入昵称', text: this.profileNickname })
        .width('100%')
        .height(48)
        .fontSize(14)
        .backgroundColor('#F8F6F1')
        .border({ width: 1, color: COLOR_BORDER })
        .borderRadius(14)
        .margin({ top: 6 })
        .onChange((value: string) => {
          this.profileNickname = value;
        })

      Text('手机号')
        .fontSize(11)
        .fontColor(COLOR_SECONDARY)
        .margin({ top: 12 })
      TextInput({ placeholder: '请输入手机号', text: this.profilePhone })
        .width('100%')
        .height(48)
        .fontSize(14)
        .backgroundColor('#F8F6F1')
        .border({ width: 1, color: COLOR_BORDER })
        .borderRadius(14)
        .margin({ top: 6 })
        .onChange((value: string) => {
          this.profilePhone = value;
        })

      Button('保存资料')
        .width('100%')
        .height(46)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .backgroundColor(COLOR_NAVY)
        .borderRadius(23)
        .margin({ top: 16 })
        .shadow({ radius: 10, color: '#1F123B36', offsetY: 4 })
        .onClick(() => this.saveProfile())
    }
    .width('100%')
    .backgroundColor(COLOR_CARD)
    .padding(18)
    .borderRadius(22)
    .margin({ top: 14 })
    .alignItems(HorizontalAlign.Start)
    .shadow({ radius: 14, color: '#0D123B36', offsetY: 5 })
  }

  @Builder
  ProfileMenuCard() {
    Column() {
      Row() {
        Stack() {
          Image($r('app.media.tab_history_on'))
            .width(20)
            .height(20)
        }
        .width(38)
        .height(38)
        .backgroundColor(COLOR_SOFT)
        .borderRadius(12)
        Text('历史记录')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT)
          .margin({ left: 12 })
        Blank()
        Text(this.historyTotal.toString() + ' 条')
          .fontSize(11)
          .fontColor(COLOR_SECONDARY)
        Text('›')
          .fontSize(20)
          .fontColor(COLOR_MUTED)
          .margin({ left: 6 })
      }
      .width('100%')
      .height(58)
      .onClick(() => this.goTab(AppScreen.History))

      Divider()
        .color(COLOR_BORDER)
        .margin({ left: 50 })

      Row() {
        Stack() {
          Text('✎')
            .fontSize(18)
            .fontColor(COLOR_BLUE)
        }
        .width(38)
        .height(38)
        .backgroundColor(COLOR_BLUE_BG)
        .borderRadius(12)
        Text('意见反馈')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT)
          .margin({ left: 12 })
        Blank()
        Text('帮助改进')
          .fontSize(10)
          .fontColor(COLOR_MUTED)
        Text('›')
          .fontSize(20)
          .fontColor(COLOR_MUTED)
          .margin({ left: 6 })
      }
      .width('100%')
      .height(58)
      .onClick(() => this.openFeedback())

      Divider()
        .color(COLOR_BORDER)
        .margin({ left: 50 })

      Row() {
        Stack() {
          Image($r('app.media.ic_lock'))
            .width(20)
            .height(20)
        }
        .width(38)
        .height(38)
        .backgroundColor(COLOR_SOFT)
        .borderRadius(12)
        Text('修改密码')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_TEXT)
          .margin({ left: 12 })
        Blank()
        Text('›')
          .fontSize(20)
          .fontColor(COLOR_MUTED)
      }
      .width('100%')
      .height(58)
      .onClick(() => this.openPassword())

      Divider()
        .color(COLOR_BORDER)
        .margin({ left: 50 })

      Row() {
        Stack() {
          Text('!')
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(COLOR_RED)
        }
        .width(38)
        .height(38)
        .backgroundColor(COLOR_RED_BG)
        .borderRadius(12)
        Text('注销账号')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_RED)
          .margin({ left: 12 })
        Blank()
        Text('›')
          .fontSize(20)
          .fontColor(COLOR_MUTED)
      }
      .width('100%')
      .height(58)
      .onClick(() => this.openDeleteAccount())

      Divider()
        .color(COLOR_BORDER)
        .margin({ left: 50 })

      Row() {
        Stack() {
          Image($r('app.media.ic_logout'))
            .width(20)
            .height(20)
        }
        .width(38)
        .height(38)
        .backgroundColor(COLOR_RED_BG)
        .borderRadius(12)
        Text('退出登录')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_RED)
          .margin({ left: 12 })
        Blank()
        Text('›')
          .fontSize(20)
          .fontColor(COLOR_MUTED)
      }
      .width('100%')
      .height(58)
      .onClick(() => this.handleLogout())
    }
    .width('100%')
    .backgroundColor(COLOR_CARD)
    .padding({ left: 16, right: 16 })
    .borderRadius(22)
    .margin({ top: 14 })
    .alignItems(HorizontalAlign.Start)
    .shadow({ radius: 14, color: '#0D123B36', offsetY: 5 })
  }

  @Builder
  BottomNav() {
    Column() {
      Row() {
        Stack({ alignContent: Alignment.TopStart }) {
          Row()
            .width(Math.max(0, this.navWidth / 3 - 8))
            .height(56)
            .linearGradient({ angle: 120, colors: [['#E8ECFF', 0], ['#F0F2FF', 1]] })
            .border({ width: 1, color: '#DDE3FC' })
            .borderRadius(22)
            .opacity(this.navWidth > 0 ? 1 : 0)
            .position({ x: 0, y: 7 })
            .translate({ x: this.getNavIndicatorX() })
            .animation({ duration: 220, curve: Curve.EaseOut })
            .hitTestBehavior(HitTestMode.None)
            .accessibilityLevel('no')
            .id('bottom_nav_indicator')

          Row() {
            this.NavItem('首页', AppScreen.Home, $r('app.media.nav_home'))
            this.NavItem('历史', AppScreen.History, $r('app.media.nav_history'))
            this.NavItem('我的', AppScreen.Profile, $r('app.media.nav_profile'))
          }
          .width('100%')
          .height('100%')
        }
        .width('100%')
        .height(70)
        .onAreaChange((oldValue: Area, newValue: Area) => {
          this.navWidth = Number(newValue.width);
        })
      }
      .width('100%')
      .height(70)
      .padding({ left: 8, right: 8 })
      .backgroundColor('#FCFFFFFF')
      .border({ width: 1, color: '#E5E8F4' })
      .borderRadius(35)
      .shadow({ radius: 20, color: '#18434F91', offsetY: 6 })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 6, bottom: 14 })
    .backgroundColor('#00000000')
    .id('bottom_navigation')
  }

  @Builder
  NavItem(label: string, target: AppScreen, icon: Resource) {
    Column({ space: 4 }) {
      Image(icon)
        .width(24)
        .height(24)
        .objectFit(ImageFit.Contain)
        .fillColor(this.screen === target ? '#35449C' : '#7D879E')
        .scale({ x: this.screen === target ? 1.04 : 1, y: this.screen === target ? 1.04 : 1 })
        .animation({ duration: 220, curve: Curve.EaseOut })
        .accessibilityLevel('no')

      Text(label)
        .fontSize(11)
        .fontWeight(this.screen === target ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.screen === target ? '#35449C' : '#7D879E')
        .animation({ duration: 220, curve: Curve.EaseOut })
        .accessibilityLevel('no')
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#00000000')
    .scale({ x: this.navPressedTarget === target ? 0.94 : 1, y: this.navPressedTarget === target ? 0.94 : 1 })
    .animation({ duration: 120, curve: Curve.EaseOut })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.navPressedTarget = target;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.navPressedTarget = -1;
      }
    })
    .onClick(() => {
      this.navPressedTarget = -1;
      this.goTab(target);
    })
    .accessibilityGroup(true)
    .accessibilityText(label + (this.screen === target ? '，已选中' : ''))
    .accessibilityLevel('yes')
    .id('bottom_nav_' + target.toString())
  }

  @Builder
  EmptyState(title: string, subtitle: string) {
    Column() {
      Text(title)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(COLOR_TEXT)
      Text(subtitle)
        .fontSize(12)
        .fontColor(COLOR_SECONDARY)
        .margin({ top: 6 })
    }
    .width('100%')
    .padding({ top: 60, bottom: 40 })
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  IllustratedEmpty(image: Resource, title: string, subtitle: string) {
    Column() {
      Image(image)
        .width(200)
        .height(150)
        .objectFit(ImageFit.Contain)
      Text(title)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(COLOR_TEXT)
        .margin({ top: 4 })
      Text(subtitle)
        .fontSize(11)
        .fontColor(COLOR_SECONDARY)
        .textAlign(TextAlign.Center)
        .margin({ top: 6 })
    }
    .width('100%')
    .padding({ top: 36, bottom: 18 })
    .alignItems(HorizontalAlign.Center)
  }
}
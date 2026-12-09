import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { UserAccount } from '../model/Models';
import { BackendService, ClientSessionData } from './BackendService';

const STORE_NAME: string = 'contract_radar_session';
const TOKEN_KEY: string = 'token';

export class UserService {
  static async login(context: common.UIAbilityContext, username: string,
                     password: string): Promise<UserAccount> {
    const session: ClientSessionData = await BackendService.login(username, password);
    await UserService.saveToken(context, session.token);
    return session.user;
  }

  static async register(context: common.UIAbilityContext, username: string, password: string,
                        nickname: string, phone: string): Promise<UserAccount> {
    const session: ClientSessionData = await BackendService.register(username, password, nickname, phone);
    await UserService.saveToken(context, session.token);
    return session.user;
  }

  static async getSession(context: common.UIAbilityContext): Promise<UserAccount | undefined> {
    const token: string = await UserService.getToken(context);
    if (token.length === 0) {
      return undefined;
    }
    try {
      return await BackendService.me(token);
    } catch (error) {
      return undefined;
    }
  }

  static async updateProfile(context: common.UIAbilityContext, nickname: string,
                             phone: string, avatar: string): Promise<UserAccount> {
    const token: string = await UserService.getToken(context);
    if (token.length === 0) {
      throw new Error('请先登录');
    }
    return BackendService.updateProfile(token, nickname, phone, avatar);
  }

  static async deleteAccount(context: common.UIAbilityContext, password: string): Promise<void> {
    const token: string = await UserService.getToken(context);
    if (token.length === 0) {
      throw new Error('请先登录');
    }
    await BackendService.deleteAccount(token, password);
    await UserService.logout(context);
  }

  static async changePassword(context: common.UIAbilityContext, oldPassword: string,
                              newPassword: string): Promise<void> {
    const token: string = await UserService.getToken(context);
    if (token.length === 0) {
      throw new Error('请先登录');
    }
    await BackendService.changePassword(token, oldPassword, newPassword);
  }

  static async logout(context: common.UIAbilityContext): Promise<void> {
    const store = await preferences.getPreferences(context, STORE_NAME);
    await store.delete(TOKEN_KEY);
    await store.flush();
  }

  static async getToken(context: common.UIAbilityContext): Promise<string> {
    const store = await preferences.getPreferences(context, STORE_NAME);
    return await store.get(TOKEN_KEY, '') as string;
  }

  private static async saveToken(context: common.UIAbilityContext, token: string): Promise<void> {
    const store = await preferences.getPreferences(context, STORE_NAME);
    await store.put(TOKEN_KEY, token);
    await store.flush();
  }
}

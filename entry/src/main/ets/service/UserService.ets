import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { buffer } from '@kit.ArkTS';
import { UserAccount } from '../model/Models';

const STORE_NAME: string = 'contract_radar_accounts';
const USERS_KEY: string = 'users';
const SESSION_KEY: string = 'session';

async function hashPassword(password: string): Promise<string> {
  const md = cryptoFramework.createMd('SHA256');
  const bytes = new Uint8Array(buffer.from(password, 'utf-8').buffer);
  await md.update({ data: bytes });
  const digest = await md.digest();
  let result = '';
  for (let i = 0; i < digest.data.length; i++) {
    result += digest.data[i].toString(16).padStart(2, '0');
  }
  return result;
}

export class UserService {
  static async loadUsers(context: common.UIAbilityContext): Promise<UserAccount[]> {
    const store = await preferences.getPreferences(context, STORE_NAME);
    const value = await store.get(USERS_KEY, '[]');
    const users = JSON.parse(value as string) as UserAccount[];
    if (users.length === 0) {
      const defaultUser: UserAccount = {
        username: 'student01',
        passwordHash: await hashPassword('123456'),
        nickname: '王同学',
        phone: '13800000001'
      };
      await UserService.saveUsers(context, [defaultUser]);
      return [defaultUser];
    }
    return users;
  }

  static async saveUsers(context: common.UIAbilityContext, users: UserAccount[]): Promise<void> {
    const store = await preferences.getPreferences(context, STORE_NAME);
    await store.put(USERS_KEY, JSON.stringify(users));
    await store.flush();
  }

  static async login(context: common.UIAbilityContext, username: string, password: string): Promise<UserAccount> {
    const users = await UserService.loadUsers(context);
    const passwordHash = await hashPassword(password);
    const user = users.find((item: UserAccount) => item.username === username);
    if (user === undefined || user.passwordHash !== passwordHash) {
      throw new Error('用户名或密码错误');
    }
    await UserService.setSession(context, username);
    return user;
  }

  static async register(context: common.UIAbilityContext, username: string, password: string,
                        nickname: string, phone: string): Promise<UserAccount> {
    const users = await UserService.loadUsers(context);
    if (username.length < 3) {
      throw new Error('用户名至少 3 个字符');
    }
    if (password.length < 6) {
      throw new Error('密码至少 6 个字符');
    }
    if (users.find((item: UserAccount) => item.username === username) !== undefined) {
      throw new Error('用户名已存在');
    }
    const user: UserAccount = {
      username: username,
      passwordHash: await hashPassword(password),
      nickname: nickname.length > 0 ? nickname : username,
      phone: phone
    };
    users.push(user);
    await UserService.saveUsers(context, users);
    await UserService.setSession(context, username);
    return user;
  }

  static async getSession(context: common.UIAbilityContext): Promise<UserAccount | undefined> {
    const store = await preferences.getPreferences(context, STORE_NAME);
    const username = await store.get(SESSION_KEY, '') as string;
    if (username.length === 0) {
      return undefined;
    }
    const users = await UserService.loadUsers(context);
    return users.find((item: UserAccount) => item.username === username);
  }

  static async updateProfile(context: common.UIAbilityContext, username: string,
                             nickname: string, phone: string): Promise<UserAccount> {
    const users = await UserService.loadUsers(context);
    const index = users.findIndex((item: UserAccount) => item.username === username);
    if (index < 0) {
      throw new Error('用户不存在');
    }
    users[index].nickname = nickname;
    users[index].phone = phone;
    await UserService.saveUsers(context, users);
    return users[index];
  }

  static async logout(context: common.UIAbilityContext): Promise<void> {
    const store = await preferences.getPreferences(context, STORE_NAME);
    await store.delete(SESSION_KEY);
    await store.flush();
  }

  private static async setSession(context: common.UIAbilityContext, username: string): Promise<void> {
    const store = await preferences.getPreferences(context, STORE_NAME);
    await store.put(SESSION_KEY, username);
    await store.flush();
  }
}
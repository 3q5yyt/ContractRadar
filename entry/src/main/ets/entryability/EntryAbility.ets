import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(0x0000, 'testTag', '%{public}s', 'Ability onCreate');
  }

  onDestroy(): void {
    hilog.info(0x0000, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(0x0000, 'testTag', '%{public}s', 'Ability onWindowStageCreate');

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(0x0000, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err) ?? '');
        return;
      }
      hilog.info(0x0000, 'testTag', 'Succeeded in loading the content.');

      // 页面加载完成后再设置系统栏颜色，避免窗口尚未进入正常状态时调用失败。
      const mainWindow = windowStage.getMainWindowSync();
      try {
        mainWindow.setWindowBackgroundColor('#F6F3EC');
      } catch (error) {
        hilog.error(0x0000, 'testTag', 'Failed to set window background: %{public}s', String(error));
      }
      mainWindow.setWindowSystemBarProperties({
        statusBarColor: '#F6F3EC',
        navigationBarColor: '#F6F3EC',
        statusBarContentColor: '#1C2A28',
        navigationBarContentColor: '#1C2A28'
      }).catch((error: Error) => {
        hilog.error(0x0000, 'testTag', 'Failed to set system bar colors: %{public}s', String(error));
      });
    });
  }

  onWindowStageDestroy(): void {
    // Main window is destroyed, release UI related resources
    hilog.info(0x0000, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    // Ability has brought to foreground
    hilog.info(0x0000, 'testTag', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    // Ability has back to background
    hilog.info(0x0000, 'testTag', '%{public}s', 'Ability onBackground');
  }
}

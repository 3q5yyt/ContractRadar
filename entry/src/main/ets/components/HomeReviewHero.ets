@Component
export struct HomeReviewHero {
  onReview: () => void = () => {};
  onGuide: () => void = () => {};
  @State private entered: boolean = false;
  @State private floating: number = 0;
  @State private reviewPressed: boolean = false;
  @State private guidePressed: boolean = false;
  private motionActive: boolean = false;
  private motionVersion: number = 0;

  aboutToDisappear(): void {
    this.stopMotion();
  }

  startMotion(): void {
    if (this.motionActive) {
      return;
    }
    this.motionActive = true;
    this.motionVersion++;
    this.getUIContext().animateTo({ duration: 400, curve: Curve.EaseOut }, () => {
      this.entered = true;
    });
    this.floatDecoration(this.motionVersion, 1);
  }

  floatDecoration(version: number, target: number): void {
    if (!this.motionActive || version !== this.motionVersion) {
      return;
    }
    this.getUIContext().animateTo({
      duration: 2500,
      curve: Curve.EaseInOut,
      onFinish: () => {
        if (this.motionActive && version === this.motionVersion) {
          this.floatDecoration(version, target === 1 ? 0 : 1);
        }
      }
    }, () => {
      this.floating = target;
    });
  }

  stopMotion(): void {
    this.motionActive = false;
    this.motionVersion++;
    this.getUIContext().animateTo({ duration: 0 }, () => {
      this.floating = 0;
      this.entered = false;
    });
    this.reviewPressed = false;
    this.guidePressed = false;
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Circle()
          .width(210)
          .height(210)
          .fill('#187F9CFF')
          .translate({ x: 60, y: -74 + this.floating * 10 })
        Circle()
          .width(150)
          .height(150)
          .fill('#147FD4FF')
          .translate({ x: 24 - this.floating * 8, y: 104 })
        Column({ space: 6 }) {
          Row() {
            Text('合同')
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .fontColor('#5964B3')
            Blank()
            Text('✓')
              .fontSize(13)
              .fontColor('#5964B3')
          }
          .width('100%')
          Rect().width('85%').height(3).fill('#CCD2F3').borderRadius(2)
          Rect().width('100%').height(3).fill('#E0E4F7').borderRadius(2)
          Rect().width('65%').height(3).fill('#CCD2F3').borderRadius(2)
        }
        .width(76)
        .padding(12)
        .alignItems(HorizontalAlign.Start)
        .backgroundColor('#EAF0FF')
        .borderRadius(12)
        .rotate({ angle: 10 })
        .translate({ x: -20, y: 26 - this.floating * 6 })
      }
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no-hide-descendants')

      Column() {
        Text('AI 智能审查')
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor('#E2E7FF')
          .backgroundColor('#22FFFFFF')
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius(12)
        Text('AI 合同风险审查')
          .fontSize(23)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .margin({ top: 14 })
        Text('签约之前，让每一条约定更清楚')
          .fontSize(12)
          .fontColor('#E0E5FF')
          .margin({ top: 8 })
        Text('押金 · 违约金 · 维修责任 · 提前解约')
          .fontSize(10)
          .fontColor('#BAC8FF')
          .margin({ top: 8 })
        Row() {
          Button('开始审查')
            .layoutWeight(1)
            .height(44)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#35449C')
            .backgroundColor('#FFFFFF')
            .borderRadius(15)
            .scale({ x: this.reviewPressed ? 0.97 : 1, y: this.reviewPressed ? 0.97 : 1 })
            .animation({ duration: 120, curve: Curve.EaseOut })
            .onTouch((event: TouchEvent) => {
              this.reviewPressed = event.type === TouchType.Down ||
                (event.type === TouchType.Move && this.reviewPressed);
            })
            .onClick(() => this.onReview())
          Button('审查说明')
            .layoutWeight(1)
            .height(44)
            .fontSize(13)
            .fontColor('#F0F2FF')
            .backgroundColor('#16FFFFFF')
            .border({ width: 1, color: '#55FFFFFF' })
            .borderRadius(15)
            .margin({ left: 12 })
            .scale({ x: this.guidePressed ? 0.97 : 1, y: this.guidePressed ? 0.97 : 1 })
            .animation({ duration: 120, curve: Curve.EaseOut })
            .onTouch((event: TouchEvent) => {
              this.guidePressed = event.type === TouchType.Down ||
                (event.type === TouchType.Move && this.guidePressed);
            })
            .onClick(() => this.onGuide())
        }
        .width('100%')
        .margin({ top: 24 })
      }
      .width('100%')
      .padding(22)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height(250)
    .linearGradient({ angle: 120, colors: [['#283878', 0], ['#4B56AA', 0.62], ['#6669B9', 1]] })
    .borderRadius(24)
    .clip(true)
    .shadow({ radius: 18, color: '#243C478F', offsetY: 8 })
    .opacity(this.entered ? 1 : 0.15)
    .translate({ y: this.entered ? 0 : 10 })
    .onVisibleAreaChange([0, 0.1], (visible: boolean, ratio: number) => {
      if (visible && ratio >= 0.1) {
        this.startMotion();
      } else {
        this.stopMotion();
      }
    })
  }
}

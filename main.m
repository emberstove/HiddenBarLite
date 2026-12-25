// HiddenBarLite — 极简菜单栏图标隐藏工具（复刻 Hidden Bar 核心功能）
// 纯 Objective-C + AppKit，单文件，无 SwiftUI / Swift 运行时，常驻内存极低。
//
// 架构（v1.5 起）：只有一个真正的状态项（anchor，autosaveName = HBL.Lite.Toggle），内容宽 kSlotExtra
// → 状态项窗口 kArrowWidth pt（= 16pt 图标位 + 两侧各 8pt 系统默认边距，等同标准 16pt 模板图标的普通状态项），
// 什么都不绘制；它既是"分界线"也是"箭头占位"。
//   · 展开态：anchor 长度 kSlotExtra（kArrowWidth 槽位），位于 [被隐藏图标…] 与 [保持可见图标…] 之间。
//   · 收起态：anchor 长度拉到 10000pt（系统截到约 5000pt），它的右端原地不动，
//     左侧所有图标被一起顶出屏幕 —— 隐藏区 = 箭头左侧的一切。
// 箭头本身由自绘浮层（HBLOverlayPanel：无边框、非激活、层级比菜单栏高 1）画在 anchor
// 窗口最右端的 kArrowWidth pt 上（在槽位正中），并接收鼠标事件（左键切换；无右键菜单、无退出项）。
//
// 为什么不再用"分界项 + 箭头项"两个状态项：两者相邻时，系统允许把图标 ⌘-拖到它们之间
// 的缝里，该位置在视觉上紧挨箭头，却位于分界项右侧（可见区），收起时不会被藏起来，
// 即"有个位置容易放错"。现在边界就是箭头本身，箭头左侧一定被隐藏、右侧一定保持可见。
//
// 用法：点箭头展开 → 按住 ⌘ 把想隐藏的图标拖到箭头左侧 → 点箭头收起。
// 收起态下也可以直接 ⌘-拖右侧图标到箭头左侧：一拖动就会自动展开隐藏区（避免超长 anchor 被系统的
// 拖拽排序推着走），放到箭头左侧即成为隐藏区图标；拖完点击箭头收起，或指针离开菜单栏 5 秒后自动收起。
// v1.12：拖拽导致 anchor 窗口位移时，箭头不再自己另走一套动画，而是以 1/120s 直接读取 anchor 宿主窗口的
// 实时动画位置（系统原生 ease-out ~0.45s），只加一层很轻的指数平滑把整数点台阶抹圆 —— 其他图标怎么滑，
// 箭头就怎么滑（起步不滞后、无过冲回弹）；切换展开 / 收起时箭头右端不动，因此不会有多余滑动。
// v1.13：常驻更省更稳 —— 定时器按状态自适应（展开 4Hz 供 5 秒自动收起计时，收起 1Hz 仅做兜底同步）、
// 提示文本仅在变化时更新；休眠 / 唤醒后自动重新同步浮层并自检；单实例保护。
// v1.14：去掉右键菜单（及菜单里的自动收起 / 登录自启开关、退出项）—— 自动收起与登录自启都是固定开启的默认行为，
// 登录自启由 ~/Library/LaunchAgents/com.jing.hbl.lite.plist 负责（RunAtLoad 登录自启；KeepAlive 非零退出自动拉起），
// 应用常驻、不在菜单里提供退出；右键点击箭头不再有任何反应，只保留左键单击切换。
// v1.15：清理全部调试代码与未使用的偏好字段；定时器加入 tolerance 允许系统合并唤醒以省电。
// v1.16：失联图标巡检 —— 获辅助功能权限时，约每 20 秒在后台只读遍历其他 App 的 AXExtrasMenuBar，
// 若有状态项落在屏幕底部角落 / 完全出屏（被系统「停放」，本工具拉不回来），箭头改画成系统橙色告警，
// 悬停提示列出这些 App（偏好 patrolWarn 默认 YES；不给权限则跳过巡检并在提示里说明）。
// 登录自启改为经 /usr/bin/open -g -W 拉起，避免直接 exec 让系统把状态栏图标登记为「停放」。
// 排列顺序由系统记住（autosaveName + 应用偏好），重启后保持。

#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>
#import <sys/file.h>

static const CGFloat kHiddenLength = 10000.0;   // 收起态：anchor 拉长，把左侧图标顶出屏幕（系统上限 10000）
// 箭头槽位：系统下限 16pt 之外，左右各再加 kSlotExtra/2 pt（窗口加宽时右端锚定不动，多出的宽度落在左侧；
// 箭头在新槽位里居中绘制，于是左右两侧的留白各增加 kSlotExtra/2，间距保持一致）。
// v1.8：槽位 = 16pt 图标位 + 系统默认 16pt 水平边距（左右各 8pt）= 32pt，即一个装着标准 16pt 模板图标
// 的普通 NSStatusItem 的默认宽度。于是箭头两侧到相邻图标的可见间距 ≈ 邻居内部留白(12pt) + 8pt + 图标位留白(5.5pt) ≈ 25.5pt，
// 与左侧「列表图标 ↔ 圆环图标」这一对普通图标的 25pt 间距一致。
static const CGFloat kSlotExtra    = 16.0;      // 槽位额外宽度（= 2 × 系统默认边距 8pt）
static const CGFloat kBaseWidth    = 16.0;      // 状态项窗口的系统最小宽度（内容长 0 时）
static const CGFloat kToggleLength = kSlotExtra;                    // 展开态：内容长 = 额外空间 → 窗口 16 + 额外
static const CGFloat kArrowWidth   = kBaseWidth + kSlotExtra;       // 箭头槽位宽度（浮层窗口宽）
static const NSTimeInterval kAutoHideDelay = 5.0;
// 箭头"滑动跟随"（v1.12）：要让箭头像其他图标一样动，关键是发现系统自身就在把菜单栏状态项窗口做原生滑动动画
// （ease-out，约 0.45–0.5s），而 anchor 的 NSWindowDidMove 通知要晚约 90ms 才到（远程宿主窗口），
// 靠这条通知驱动就会起步就落后一截；v1.11 的弹簧又额外加了滞后和回弹。
// 现在：⌘-拖拽期间以 1/120s 直接读取 anchor 宿主窗口（Control Center 合成层）的实时位置作为目标，和原生图标
// 处在同一条动画时间线上；再用一阶低通（kGlideSmoothTau）把系统 60Hz 的整数点台阶抹成连续滑动。
// 非拖拽时的目标变化走同一套轻平滑；不移动时无任何定时器。
static const NSTimeInterval kGlideSmoothTau = 0.022;         // 轻平滑时间常数（s）：匀速跟随只滞后 ~3pt，肉眼几乎无感
static const NSTimeInterval kTrackInterval  = 1.0 / 120.0;   // 拖拽跟踪采样间隔
static NSString *const kToggleASN = @"HBL.Lite.Toggle";

#pragma mark - 绘制图标（纯代码绘制，不依赖图片资源 / SF Symbols）

// 箭头外观样式（用户偏好 arrowStyle，默认 0）：
//   0 原始粗 ‹ 1.7pt  圆头，不透明（默认：与 v1.0–v1.5 一开始的箭头一致）
//   1 发丝 ‹   0.9pt  平头，尖角，不透明度 0.55（最细最淡）
//   2 双细角 « 1.0pt  圆头，不透明度 0.60（guillemet 风格）
//   3 尖角 ‹   1.25pt 平头 + 尖角，不透明度 0.66（书名号 / 字形的尖锐感）
//   9 原始粗 ‹ 同 0 号（旧版回退别名）
// 全部按 pointLeft 方向定义，向右时以 x = 16 - x 镜像；坐标位于 16×16 中心框内。
static void HBLDrawArrow(BOOL pointLeft, NSInteger style, BOOL warning) {
    CGFloat width, alpha;
    NSLineCapStyle cap;
    NSLineJoinStyle join;
    CGFloat geo[2][3];          // 每条折线：{ 尖点 x, 端点 x, 半高 }
    int count = 1;
    switch (style) {
        case 1:
            width = 0.9;  alpha = 0.55; cap = NSLineCapStyleButt; join = NSLineJoinStyleMiter;
            geo[0][0] = 6.6; geo[0][1] = 9.8; geo[0][2] = 3.0;
            break;
        case 2:
            width = 1.0;  alpha = 0.60; cap = NSLineCapStyleRound; join = NSLineJoinStyleRound;
            count = 2;
            geo[0][0] = 4.9; geo[0][1] = 7.7; geo[0][2] = 3.2;
            geo[1][0] = 8.2; geo[1][1] = 11.0; geo[1][2] = 3.2;
            break;
        case 3:
            width = 1.25; alpha = 0.66; cap = NSLineCapStyleButt; join = NSLineJoinStyleMiter;
            geo[0][0] = 6.4; geo[0][1] = 9.8; geo[0][2] = 3.5;
            break;
        default:   // 0 号（默认）与 9 号：一开始的原始箭头
            width = 1.7;  alpha = 1.0;  cap = NSLineCapStyleRound; join = NSLineJoinStyleRound;
            geo[0][0] = 5.2; geo[0][1] = 9.6; geo[0][2] = 4.6;
            break;
    }

    // 告警态（有 App 图标被系统停放到屏幕外）用系统橙，否则随菜单栏明暗自动取白 / 黑
    if (warning) [[NSColor systemOrangeColor] setStroke];
    else [[NSColor.labelColor colorWithAlphaComponent:alpha] setStroke];
    for (int i = 0; i < count; i++) {
        CGFloat apexX = pointLeft ? geo[i][0] : (16.0 - geo[i][0]);
        CGFloat tipX  = pointLeft ? geo[i][1] : (16.0 - geo[i][1]);
        CGFloat hh    = geo[i][2];
        NSBezierPath *p = [NSBezierPath bezierPath];
        p.lineWidth = width;
        p.lineCapStyle = cap;
        p.lineJoinStyle = join;
        [p moveToPoint:NSMakePoint(tipX, 8.0 + hh)];
        [p lineToPoint:NSMakePoint(apexX, 8.0)];
        [p lineToPoint:NSMakePoint(tipX, 8.0 - hh)];
        [p stroke];
    }
}

// 箭头自绘视图：铺满浮层窗口（16 × 菜单栏高度）
@interface HBLBadgeView : NSView
@property (assign) BOOL pointLeft;
@property (assign) NSInteger arrowStyle;
@property (assign) BOOL warning;               // YES：有 App 图标被系统停放，箭头改橙色提示
@property (copy) void (^clickHandler)(void);   // 左键单击 → 切换展开 / 收起
@end
@implementation HBLBadgeView
- (BOOL)isOpaque { return NO; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }
- (void)drawRect:(NSRect)dirty {
    NSRect b = self.bounds;
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *t = [NSAffineTransform transform];
    [t translateXBy:(b.size.width - 16.0) / 2.0 yBy:(b.size.height - 16.0) / 2.0];
    [t concat];
    HBLDrawArrow(self.pointLeft, self.arrowStyle, self.warning);
    [NSGraphicsContext restoreGraphicsState];
}
- (void)mouseDown:(NSEvent *)e {
    if (self.clickHandler) self.clickHandler();
}
- (void)rightMouseDown:(NSEvent *)e {
    // 不再提供右键菜单：右键点击不做任何事（也不把事件传给系统）
}
@end

// 箭头浮层：无边框、非激活（点击不抢走当前应用的键盘焦点）、层级 = 菜单栏 + 1
@interface HBLOverlayPanel : NSPanel
@end
@implementation HBLOverlayPanel
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeMainWindow { return NO; }
@end

#pragma mark - AppDelegate

typedef NS_ENUM(NSInteger, HBLLayoutCheck) {
    HBLLayoutOK = 0,          // 布局有效
    HBLLayoutInvalid = 1,     // 布局无效（收起态 anchor 未被拉长或右端不在屏幕内；展开态窗口仍异常宽）
    HBLLayoutUnknown = 2,     // 窗口尚未创建，跳过校验
};

@interface HBLAppDelegate : NSObject <NSApplicationDelegate>
@property (strong) NSStatusItem *toggleItem;        // 边界状态项（anchor）：自己就是分界线 + 箭头占位
@property (strong) HBLOverlayPanel *overlay;        // 自绘箭头浮层
@property (strong) HBLBadgeView *badgeView;
@property (weak) NSWindow *observedAnchorWindow;
@property (assign, nonatomic) BOOL expanded;
@property (assign, nonatomic) BOOL layoutWarned;
@property (assign, nonatomic) CFAbsoluteTime anchorTime;
@property (assign, nonatomic) CFAbsoluteTime lastStateChangeTime;   // 最近一次主动改长度的时刻（避免把自己的收起重排误判成拖拽）
@property (assign, nonatomic) CGFloat lastRightEdge;   // 最近一次可信的 anchor 窗口右端 x（过渡期间防止箭头闪烁）
@property (assign, nonatomic) CGFloat overlayX;          // 浮层当前显示左缘 x
@property (assign, nonatomic) CGFloat overlayTargetX;    // 浮层目标左缘 x（= anchor 右端 - kArrowWidth）
@property (assign, nonatomic) BOOL overlayXValid;        // overlayX 是否可信（首次出现 / 从屏幕外回来时为 NO → 直接落位）
@property (assign, nonatomic) CFAbsoluteTime glideLastTime;
@property (strong) NSTimer *glideTimer;                  // 轻平滑跟随（仅箭头移动期间运行，停稳即销毁）
@property (strong) NSTimer *dragTrackerTimer;            // 拖拽期间高频读取 anchor 宿主窗口实时位置（仅按下鼠标时运行）
@property (strong) id mouseMonitor;                      // 全局左键监听（鼠标事件无需辅助功能权限）
@property (assign, nonatomic) BOOL cgTracking;           // 正在用宿主窗口实时位置驱动目标（期间忽略迟到的 NSWindow 通知）
@property (assign, nonatomic) CGWindowID anchorCGNumber; // anchor 宿主窗口的 CGWindowID
@property (assign, nonatomic) CGFloat cgTrackX, cgTrackW; // 最近一次读到的宿主窗口 bounds
@property (assign, nonatomic) CGFloat cgTrackRight;       // 最近一次读到的宿主窗口右端 x（窗口被重建时用于按"右端不动"重新认出）
@property (assign, nonatomic) CFAbsoluteTime cgLastChangeTime;
@property (assign, nonatomic) CFAbsoluteTime cgFailSince;     // 展开态下开始读不到宿主窗口的时刻（超时即交回普通路径）
@property (assign, nonatomic) CFAbsoluteTime cgNextResolveTime; // 重新认宿主窗口的限频时间点
@property (strong) NSTimer *tickTimer;
@property (copy) NSArray<NSString *> *parkedNames;   // 被系统停放（图标移出菜单栏且拉不回来）的 App 名称
@property (assign) CFAbsoluteTime lastPatrolTime;    // 上次巡检时刻（限频约 20s）
@property (assign) BOOL patrolling;                  // 后台巡检进行中（防重入）
@property (assign) BOOL axTrusted;                   // 是否已获辅助功能权限（否则读不到他人状态项）
@end

@implementation HBLAppDelegate

- (void)applicationWillFinishLaunching:(NSNotification *)n {
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
}

- (void)applicationDidFinishLaunching:(NSNotification *)n {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    [ud registerDefaults:@{@"expanded": @NO, @"arrowStyle": @0, @"patrolWarn": @YES}];
    self.axTrusted = AXIsProcessTrusted();
    // 失联图标巡检需要辅助功能权限（只读）；首次无权限时弹一次系统授权引导
    if ([ud boolForKey:@"patrolWarn"] && !AXIsProcessTrusted()) {
        NSDictionary *opt = @{(__bridge NSString *)kAXTrustedCheckOptionPrompt: @YES};
        AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)opt);
    }
    self.expanded = [ud boolForKey:@"expanded"];

    [self createStatusItem];
    [self setupOverlay];
    [self setupMouseTracking];
    [self applyState];
    [self scheduleVerifyAfter:0.45];      // 启动后自检一次（同时覆盖"收起态启动"的情况）
    // 启动后稍等布局稳定再巡检一次（首次巡检不必等 5 秒节流）
    __weak typeof(self) ws0 = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [ws0 patrolParkedItems];
    });
    [self startTimer];
    [NSNotificationCenter.defaultCenter addObserver:self
                                           selector:@selector(screenParametersChanged:)
                                               name:NSApplicationDidChangeScreenParametersNotification
                                             object:nil];
    // 休眠唤醒 / 显示器唤醒后系统会重排状态项与浮层，主动重新同步一次（并自检收起态是否仍然有效）
    [NSNotificationCenter.defaultCenter addObserver:self
                                           selector:@selector(systemDidWake:)
                                               name:NSWorkspaceDidWakeNotification
                                             object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self
                                           selector:@selector(systemDidWake:)
                                               name:NSWorkspaceScreensDidWakeNotification
                                             object:nil];
}

- (BOOL)applicationSupportsSecureRestorableState:(NSApplication *)app { return YES; }

- (void)applicationWillTerminate:(NSNotification *)n {
    [NSNotificationCenter.defaultCenter removeObserver:self];
    if (self.mouseMonitor) { [NSEvent removeMonitor:self.mouseMonitor]; self.mouseMonitor = nil; }
    [self stopGlide];
    [self stopDragTracking];
    if (self.tickTimer) { [self.tickTimer invalidate]; self.tickTimer = nil; }
}

#pragma mark 状态项与箭头浮层

- (void)createStatusItem {
    // 单个状态项：既是分界锚点，也是箭头占位（自身不绘制任何内容）
    self.toggleItem = [NSStatusBar.systemStatusBar statusItemWithLength:kToggleLength];
    self.toggleItem.autosaveName = kToggleASN;
    NSStatusBarButton *tb = self.toggleItem.button;
    tb.title = @"";
    tb.imagePosition = NSNoImage;
    self.toggleItem.visible = YES;   // 自恢复：防止曾被 ⌘-拖离菜单栏后系统记住 isVisible=NO 导致失联
}

- (void)setupOverlay {
    if (self.overlay) return;
    HBLOverlayPanel *p = [[HBLOverlayPanel alloc] initWithContentRect:NSMakeRect(0, 0, kArrowWidth, 33)
                                                             styleMask:(NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel)
                                                               backing:NSBackingStoreBuffered
                                                                 defer:NO];
    p.opaque = NO;
    p.backgroundColor = NSColor.clearColor;
    p.hasShadow = NO;
    p.level = NSStatusWindowLevel + 1;   // 盖在菜单栏状态项（层级 25）之上
    p.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorStationary | NSWindowCollectionBehaviorIgnoresCycle;
    p.becomesKeyOnlyIfNeeded = YES;
    p.hidesOnDeactivate = NO;
    p.releasedWhenClosed = NO;
    p.excludedFromWindowsMenu = YES;
    p.animationBehavior = NSWindowAnimationBehaviorNone;
    p.movable = NO;
    p.movableByWindowBackground = NO;
    p.ignoresMouseEvents = NO;
    self.overlay = p;

    self.badgeView = [[HBLBadgeView alloc] initWithFrame:p.contentView.bounds];
    self.badgeView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    self.badgeView.arrowStyle = [NSUserDefaults.standardUserDefaults integerForKey:@"arrowStyle"];
    __weak typeof(self) ws = self;
    self.badgeView.clickHandler = ^{ [ws requestToggle]; };
    [p.contentView addSubview:self.badgeView];
    self.badgeView.pointLeft = !self.expanded;
    [self updateBadgeAppearance];
}

- (void)updateBadgeAppearance {
    BOOL pl = !self.expanded;
    if (self.badgeView.pointLeft != pl) {
        self.badgeView.pointLeft = pl;
        [self.badgeView setNeedsDisplay:YES];
    }
    BOOL warn = self.parkedNames.count > 0 &&
                [NSUserDefaults.standardUserDefaults boolForKey:@"patrolWarn"];
    if (self.badgeView.warning != warn) {
        self.badgeView.warning = warn;
        [self.badgeView setNeedsDisplay:YES];
    }
    NSString *tip = self.expanded ? @"点击收起左侧图标" : @"点击展开左侧被隐藏的图标";
    if (!self.axTrusted && [NSUserDefaults.standardUserDefaults boolForKey:@"patrolWarn"]) {
        tip = [tip stringByAppendingString:@"\n（授予「辅助功能」权限后可巡检是否有 App 图标被系统停放）"];
    }
    if (warn) {
        tip = [tip stringByAppendingFormat:@"\n已检测到 %lu 个 App 图标被系统停放到屏幕外：%@\n重启这些 App 未必能恢复，需修复其启动方式或更换 Bundle ID",
               (unsigned long)self.parkedNames.count,
               [self.parkedNames componentsJoinedByString:@"、"]];
    }
    if (![self.badgeView.toolTip isEqualToString:tip]) self.badgeView.toolTip = tip;
}

#pragma mark 失联图标巡检（他人状态项被系统停放到屏幕外角落，本工具拉不回来，只做告警）

- (void)patrolParkedItems {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (now - self.lastPatrolTime < 19.0 || self.patrolling) return;
    self.lastPatrolTime = now;
    self.axTrusted = AXIsProcessTrusted();
    if (!self.axTrusted || ![NSUserDefaults.standardUserDefaults boolForKey:@"patrolWarn"]) {
        if (self.parkedNames.count) { self.parkedNames = @[]; [self updateBadgeAppearance]; }
        return;
    }
    // 只读巡检，后台线程执行（避免占用主线程拖慢箭头动画）：
    // 遍历其他 App 的菜单栏附加项（AXExtrasMenuBar），状态项窗口的竖直中心应落在某块屏幕顶部的
    // 菜单栏条带内；落在屏幕底部角落（如 7,955 / -1,955）或完全出屏的就是被系统「停放」的图标。
    // 本应用收起态把自己的 anchor 拉长到屏幕左侧，但竖直方向仍贴着菜单栏（y≈4），不会误报。
    // 注意：被停放的项不会出现在 CGWindowList 里，只能经辅助功能接口读到。
    self.patrolling = YES;
    pid_t me = getpid();
    __weak typeof(self) ws = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        static const CGFloat kBarBand = 48.0;
        CGDirectDisplayID ids[8]; uint32_t n = 0;
        NSMutableArray<NSString *> *found = [NSMutableArray array];
        if (CGGetActiveDisplayList(8, ids, &n) == kCGErrorSuccess && n > 0) {
            CGRect bars[8];
            for (uint32_t i = 0; i < n && i < 8; i++) {
                CGRect b = CGDisplayBounds(ids[i]);   // AX/CG 坐标：原点在主屏左上角，y 向下
                bars[i] = CGRectMake(b.origin.x, b.origin.y - 2.0, b.size.width, kBarBand);
            }
            for (NSRunningApplication *app in NSWorkspace.sharedWorkspace.runningApplications) {
                if (app.processIdentifier == me || app.isTerminated) continue;
                if (app.activationPolicy == NSApplicationActivationPolicyProhibited) continue;
                NSString *bid = app.bundleIdentifier ?: @"";
                if (bid.length == 0 || [bid hasPrefix:@"com.apple."]) continue;
                AXUIElementRef ax = AXUIElementCreateApplication(app.processIdentifier);
                if (!ax) continue;
                AXUIElementSetMessagingTimeout(ax, 0.4);
                CFTypeRef mb = NULL;
                BOOL parked = NO;
                if (AXUIElementCopyAttributeValue(ax, CFSTR("AXExtrasMenuBar"), &mb) == kAXErrorSuccess && mb) {
                    CFTypeRef kidsRef = NULL;
                    if (AXUIElementCopyAttributeValue((AXUIElementRef)mb, kAXChildrenAttribute, &kidsRef) == kAXErrorSuccess && kidsRef) {
                        NSArray *kids = CFBridgingRelease(kidsRef);
                        for (id k in kids) {
                            CGPoint p = CGPointZero; CGSize s = CGSizeZero;
                            CFTypeRef pv = NULL, sv = NULL;
                            if (AXUIElementCopyAttributeValue((AXUIElementRef)k, kAXPositionAttribute, &pv) == kAXErrorSuccess && pv) {
                                AXValueGetValue((AXValueRef)pv, kAXValueCGPointType, &p); CFRelease(pv);
                            }
                            if (AXUIElementCopyAttributeValue((AXUIElementRef)k, kAXSizeAttribute, &sv) == kAXErrorSuccess && sv) {
                                AXValueGetValue((AXValueRef)sv, kAXValueCGSizeType, &s); CFRelease(sv);
                            }
                            if (s.width < 2.0 || s.height < 2.0) continue;   // 系统零尺寸占位项
                            CGFloat cy = p.y + s.height / 2.0;
                            BOOL onBar = NO;
                            for (uint32_t i = 0; i < n && i < 8; i++) {
                                if (cy >= CGRectGetMinY(bars[i]) && cy <= CGRectGetMaxY(bars[i])) { onBar = YES; break; }
                            }
                            if (!onBar) { parked = YES; break; }
                        }
                    } else if (kidsRef) CFRelease(kidsRef);
                    CFRelease(mb);
                }
                CFRelease(ax);
                if (parked) {
                    NSString *name = app.localizedName ?: bid;
                    if (name.length && ![found containsObject:name]) [found addObject:name];
                }
            }
        }
        NSArray<NSString *> *sorted = [found sortedArrayUsingSelector:@selector(localizedCompare:)];
        dispatch_async(dispatch_get_main_queue(), ^{
            ws.patrolling = NO;
            if (![sorted isEqualToArray:ws.parkedNames]) {
                ws.parkedNames = sorted;
                [ws updateBadgeAppearance];
            }
        });
    });
}

// 把箭头浮层贴到 anchor 窗口的【最右端 kArrowWidth pt】：
// 展开态 anchor 窗口 32pt 宽 → 浮层正好盖满；收起态 anchor 窗口被拉长到约 5000pt 且系统不再
// 渲染其可见端内容 → 由浮层在右端原地绘制箭头，位置与收起前完全一致。
// 水平方向不瞬移：目标位置变化时由轻平滑（glideStep）抹圆系统逐帧位移的小台阶，纵向 / 尺寸直接对齐。
// ⌘-拖拽期间目标由 trackStep 直接跟随宿主窗口的实时动画位置，这里不再用迟到的 NSWindow frame 覆盖它。
- (void)syncOverlay {
    if (!self.toggleItem) return;
    if (!self.overlay) [self setupOverlay];
    NSWindow *aw = self.toggleItem.button.window;
    if (!aw || aw.frame.size.width < 1.0) return;

    NSRect af = aw.frame;   // Cocoa 坐标（左下原点）
    // 系统切换长度时，窗口会先原地改变宽度、下一拍才移动到最终槽位（展开瞬间 x 会短暂留在屏幕外）。
    // 若此刻算出的右端不在任何屏幕内，就沿用上一次可信的右端，避免箭头闪一下。
    CGFloat right = NSMaxX(af);
    BOOL plausible = NO;
    for (NSScreen *s in NSScreen.screens) {
        NSRect sf = s.frame;
        if (right > sf.origin.x + 1.0 && right <= NSMaxX(sf) + 1.0) { plausible = YES; break; }
    }
    if (plausible) self.lastRightEdge = right;
    else if (self.lastRightEdge > 0.0) right = self.lastRightEdge;
    else return;

    NSRect want = NSMakeRect(right - kArrowWidth, NSMinY(af), kArrowWidth, af.size.height);

    // 箭头必须落在某块屏幕的菜单栏水平范围内，才显示浮层
    BOOL onBar = NO;
    for (NSScreen *s in NSScreen.screens) {
        NSRect sf = s.frame;
        if (NSMaxX(want) > sf.origin.x + 1.0 && NSMinX(want) < NSMaxX(sf) - 1.0 &&
            NSMinY(want) >= sf.origin.y + sf.size.height - 80.0) { onBar = YES; break; }
    }

    if (onBar) {
        if (!self.overlayXValid) {
            // 首次出现 / 从屏幕外回来（隐藏区里被顶出屏幕的图标滑回、箭头从屏外回来等）：直接落到目标位置，不做滑入
            [self snapOverlayToWant:want];
            if (!self.overlay.isVisible) [self.overlay orderFrontRegardless];
        } else {
            // 纵向 / 高度立即对齐（菜单栏高度、屏幕参数变化）；水平位置留给轻平滑跟随
            NSRect f = self.overlay.frame;
            f.origin.y = want.origin.y;
            f.size = NSMakeSize(kArrowWidth, want.size.height);
            if (!NSEqualRects(f, self.overlay.frame)) [self.overlay setFrame:f display:YES];
            if (!self.cgTracking) {
                self.overlayTargetX = want.origin.x;
                if (fabs(self.overlayX - self.overlayTargetX) > 0.05 || self.glideTimer) [self startGlideIfNeeded];
            }
        }
    } else {
        // 箭头位置离开菜单栏（如收起态被拖到屏幕外 / 显示器重排）：立即隐藏并作废当前位置，下次出现时直接落位
        [self stopGlide];
        self.overlayXValid = NO;
        if (self.overlay.isVisible) [self.overlay orderOut:nil];
    }

    // 沿用菜单栏状态项窗口的外观（VibrantDark / VibrantLight），箭头颜色才能随菜单栏明暗自动取白 / 黑
    NSAppearance *barApp = aw.effectiveAppearance;
    if (barApp && ![self.overlay.appearance isEqual:barApp]) {
        self.overlay.appearance = barApp;
        [self.badgeView setNeedsDisplay:YES];
    }
    [self updateBadgeAppearance];
}

#pragma mark 箭头滑动跟随（轻平滑 + 拖拽期间实时跟踪系统动画）

- (void)snapOverlayToWant:(NSRect)want {
    [self stopGlide];
    self.overlayX = self.overlayTargetX = want.origin.x;
    self.overlayXValid = YES;
    if (!NSEqualRects(self.overlay.frame, want)) [self.overlay setFrame:want display:YES];
}

- (void)stopGlide {
    if (!self.glideTimer) return;
    [self.glideTimer invalidate];
    self.glideTimer = nil;
}

- (void)startGlideIfNeeded {
    if (self.glideTimer) return;
    self.glideLastTime = CFAbsoluteTimeGetCurrent();
    __weak typeof(self) ws = self;
    // 120Hz 驱动：把目标位置的逐帧台阶抹成连续曲线；箭头的显示位置只由 overlayX 决定
    self.glideTimer = [NSTimer timerWithTimeInterval:1.0 / 120.0 repeats:YES block:^(NSTimer *t) {
        [ws glideStep];
    }];
    self.glideTimer.tolerance = 0.004;      // 允许系统在 4ms 内合并唤醒（省电；实际 dt 积分不受影响）
    [NSRunLoop.mainRunLoop addTimer:self.glideTimer forMode:NSRunLoopCommonModes];
}

// 一阶低通（指数平滑，无过冲、无回弹）：每拍走掉剩余距离的 1 - e^(-dt/τ)。
// τ = 22ms → 匀速目标下稳态滞后约 3pt（看不出掉队），但系统 60Hz 整数点位移的 1~4pt 小台阶会被抹圆成连续滑动。
- (void)glideStep {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    CGFloat dt = now - self.glideLastTime;
    self.glideLastTime = now;
    if (dt <= 0.0) return;
    if (dt > 0.05) dt = 0.05;          // 主线程被卡顿后不跳变
    const CGFloat target = self.overlayTargetX;
    CGFloat x = self.overlayX + (target - self.overlayX) * (1.0 - exp(-dt / kGlideSmoothTau));
    BOOL settled = (fabs(target - x) < 0.08);
    if (settled) x = target;
    self.overlayX = x;
    NSRect f = self.overlay.frame;
    if (fabs(f.origin.x - x) > 0.001) {
        f.origin.x = x;
        [self.overlay setFrame:f display:NO];   // 仅移动窗口，不重绘内容
    }
    if (settled) [self stopGlide];
}

#pragma mark 拖拽期间的实时跟踪（与系统原生图标同一条动画时间线）

// 全局左键监听（鼠标事件无需辅助功能权限）：按下时若指针在菜单栏内 → 开启拖拽跟踪；
// 松手只刷新时间戳，由跟踪器在动画/让位停稳后自行收尾，空闲时没有任何跟踪定时器。
- (void)setupMouseTracking {
    if (self.mouseMonitor) return;
    __weak typeof(self) ws = self;
    self.mouseMonitor = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskLeftMouseUp
                                                                  handler:^(NSEvent *e) {
        void (^apply)(void) = ^{
            if (e.type == NSEventTypeLeftMouseDown) {
                if ([ws pointerInsideMenuBarZone]) [ws startDragTracking];
            } else if (e.type == NSEventTypeLeftMouseUp) {
                ws.cgLastChangeTime = CFAbsoluteTimeGetCurrent();   // 松手后系统还会滑 ~0.5s（图标入位 + anchor 让位）
            }
        };
        if (NSThread.isMainThread) apply(); else dispatch_async(dispatch_get_main_queue(), apply);
    }];
}

// anchor 状态项窗口由 Control Center 远程合成（NSWindow 代理的 windowNumber 不是 CGWindowID）。
// 1) 先按"层级 25 + 与该状态项 NSWindow.frame 完全重合的 bounds"在窗口列表里认；
// 2) 找不到时（长度切换瞬间宿主窗口被重建、旧 frame 还是过渡值）再按"右端与箭头/上次一致 + 菜单栏高度"认
//    —— 切换长度时右端本来就不动，因此能立刻认出新的宿主窗口，不必等迟到的 frame 通知。
// 仅需要 bounds/层级/编号（无需屏幕录制权限）。
- (void)resolveAnchorCGWindow {
    NSWindow *aw = self.toggleItem.button.window;
    if (!aw) { self.anchorCGNumber = 0; return; }
    NSRect f = aw.frame;
    CGFloat screenH = NSScreen.screens.firstObject.frame.size.height;
    CGFloat cgY = screenH - NSMaxY(f);        // Cocoa 左下原点 → CG 左上原点（仅 y 翻转）
    CGWindowID byFrame = 0, byArrow = 0, byRight = 0;
    CGFloat arrowRight = self.overlayX + kArrowWidth;   // 箭头此刻的右端 = 切换长度时保持不动的 anchor 右端
    @autoreleasepool {
        NSArray *list = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionAll, kCGNullWindowID));
        for (NSDictionary *d in list) {
            if ([d[(id)kCGWindowLayer] intValue] != (int)NSStatusWindowLevel) continue;
            NSDictionary *b = d[(id)kCGWindowBounds];
            CGFloat x = [b[@"X"] doubleValue], y = [b[@"Y"] doubleValue];
            CGFloat w = [b[@"Width"] doubleValue], h = [b[@"Height"] doubleValue];
            if (fabs(y - cgY) >= 1.5 || fabs(h - f.size.height) >= 1.5) continue;
            CGWindowID num = [d[(id)kCGWindowNumber] unsignedIntValue];
            if (byFrame == 0 && fabs(x - f.origin.x) < 1.5 && fabs(w - f.size.width) < 1.5) byFrame = num;
            if (byArrow == 0 && self.overlayXValid && fabs(x + w - arrowRight) < 8.0) byArrow = num;
            if (byRight == 0 && self.cgTrackRight > 1.0 && fabs(x + w - self.cgTrackRight) < 1.5) byRight = num;
        }
    }
    self.anchorCGNumber = byFrame ? byFrame : (byArrow ? byArrow : byRight);
}

- (void)startDragTracking {
    NSWindow *aw = self.toggleItem.button.window;
    if (!aw || !self.overlay) return;
    self.cgLastChangeTime = CFAbsoluteTimeGetCurrent();
    self.cgFailSince = 0.0;
    self.cgNextResolveTime = 0.0;
    self.anchorCGNumber = 0;
    NSRect f0 = aw.frame;
    self.cgTrackRight = f0.origin.x + f0.size.width;
    [self resolveAnchorCGWindow];                 // 按下瞬间 anchor 静止，按几何可一次认出宿主窗口
    self.cgTrackX = NAN; self.cgTrackW = NAN;      // 首拍记为"变化"并刷新时间戳
    self.cgTracking = YES;
    if (self.dragTrackerTimer) return;
    __weak typeof(self) ws = self;
    // 1/120s 读取 anchor 宿主窗口的实时 bounds：系统正在给它做原生滑动动画（ease-out ~0.45s）。
    // 直接用这个位置作为目标，箭头就和其他图标在同一条动画时间线上，包括 ⌘-拖拽开始、
    // 拖过其他图标时的重排、松手后的入位与 anchor 让位。
    self.dragTrackerTimer = [NSTimer timerWithTimeInterval:kTrackInterval repeats:YES block:^(NSTimer *t) {
        [ws trackStep];
    }];
    self.dragTrackerTimer.tolerance = 0.001;
    [NSRunLoop.mainRunLoop addTimer:self.dragTrackerTimer forMode:NSRunLoopCommonModes];
}

- (void)stopDragTracking {
    self.cgTracking = NO;
    self.anchorCGNumber = 0;
    self.cgTrackRight = 0.0;
    self.cgFailSince = 0.0;
    self.cgNextResolveTime = 0.0;
    if (self.dragTrackerTimer) {
        [self.dragTrackerTimer invalidate];
        self.dragTrackerTimer = nil;
    }
}

- (void)trackStep {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    NSWindow *aw = self.toggleItem.button.window;
    if (!aw) { [self stopDragTracking]; return; }
    BOOL pressed = (NSEvent.pressedMouseButtons & 0x1) != 0;
    CGFloat x = 0.0, w = 0.0;
    BOOL ok = NO;
    CGWindowID wid = self.anchorCGNumber;
    if (wid == 0 && now >= self.cgNextResolveTime) {   // 还没认出宿主窗口：限频重试（不每拍全量扫）
        self.cgNextResolveTime = now + 0.1;
        [self resolveAnchorCGWindow];
        wid = self.anchorCGNumber;
    }
    if (wid != 0) {
        @autoreleasepool {
            NSArray *list = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionIncludingWindow, wid));
            for (NSDictionary *d in list) {
                if ([d[(id)kCGWindowNumber] unsignedIntValue] != wid) continue;
                NSDictionary *b = d[(id)kCGWindowBounds];
                x = [b[@"X"] doubleValue];
                w = [b[@"Width"] doubleValue];
                ok = (w >= 1.0 && !isnan(x));
                break;
            }
        }
    }
    if (ok) {
        self.cgFailSince = 0.0;
        if (x != self.cgTrackX || w != self.cgTrackW) {
            self.cgTrackX = x; self.cgTrackW = w;
            self.cgTrackRight = x + w;
            self.cgLastChangeTime = now;
            // 展开态才跟随：收起态超长 anchor 被系统推着走时右端不可靠，仍交给 auto-expand 逻辑处理
            if (self.expanded && self.overlayXValid) {
                CGFloat right = x + w;
                if (right > 1.0) {
                    self.lastRightEdge = right;
                    self.overlayTargetX = right - kArrowWidth;
                    if (fabs(self.overlayX - self.overlayTargetX) > 0.03 || self.glideTimer) [self startGlideIfNeeded];
                }
            }
        }
    } else if (self.expanded) {
        // 展开态读不到 anchor：长度切换可能重建了宿主窗口 → 限频立即重认；新窗口出现就继续。
        // 0.25s 仍无解则交回 NSWindow 通知路径，箭头不会卡住。
        if (now >= self.cgNextResolveTime) {
            self.cgNextResolveTime = now + 0.05;
            CGWindowID old = wid;
            [self resolveAnchorCGWindow];
            wid = self.anchorCGNumber;
            if (wid != 0 && wid != old) { self.cgFailSince = 0.0; return; }   // 下一拍用新窗口
        }
        if (self.cgFailSince == 0.0) self.cgFailSince = now;
        if (now - self.cgFailSince > 0.25) {
            [self stopDragTracking];
            [self syncOverlay];
            return;
        }
    }
    // 收起态 offscreen 长窗口查不到属正常：此时不跟随、也不反复全量扫描，仅靠自动展开接管；
    // 鼠标已松开且 anchor 位置稳定 0.35s → 动画结束，停表交回零开销路径（空闲时不再有任何采样）
    if (!pressed && now - self.cgLastChangeTime > 0.35) {
        [self stopDragTracking];
        [self syncOverlay];
    }
}

#pragma mark 状态切换

- (void)applyState {
    self.lastStateChangeTime = CFAbsoluteTimeGetCurrent();
    // 收起态：由 anchor 自己拉长把左侧一切（被隐藏图标 + 夹在中间的任何图标）顶出屏幕；
    // 箭头由浮层画在其右端 16pt，所以箭头仍留在原位。
    // 展开态：长度归零 → 16pt 槽位，左侧图标滑回可见区域。
    self.toggleItem.length = self.expanded ? kToggleLength : kHiddenLength;

    [self syncOverlay];
    // 系统重排窗口尺寸是异步的：稍后再同步几次箭头位置
    for (NSNumber *d in @[@0.04, @0.15, @0.4]) {
        __weak typeof(self) ws = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [ws syncOverlay];
        });
    }

    [NSUserDefaults.standardUserDefaults setBool:self.expanded forKey:@"expanded"];
    if (self.expanded) self.anchorTime = CFAbsoluteTimeGetCurrent();
    [self restartTimerForCurrentState];     // 展开 4Hz（自动收起计时）/ 收起 1Hz（仅兜底同步）
}

// 用户手势 / 菜单触发的切换请求
- (void)requestToggle {
    if (!self.expanded) {
        _expanded = YES;
        [self applyState];
        [self scheduleVerifyAfter:0.35];
        return;
    }
    HBLLayoutCheck c = [self checkArrangement];
    if (c == HBLLayoutInvalid) {
        [self warnLayoutBroken];
        return;
    }
    _expanded = NO;
    [self applyState];
    [self scheduleVerifyAfter:0.3];
}

- (void)screenParametersChanged:(NSNotification *)n {
    [self syncOverlay];
    [self scheduleVerifyAfter:0.5];
    [self patrolParkedItems];
}

- (void)systemDidWake:(NSNotification *)n {
    // 系统唤醒后菜单栏布局/浮层层级可能被重排：半秒后统一重新同步并自检一次
    __weak typeof(self) ws = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [ws observeAnchorWindow];
        [ws syncOverlay];
        [ws scheduleVerifyAfter:0.5];
        [ws patrolParkedItems];
    });
}

- (void)observeAnchorWindow {
    NSWindow *aw = self.toggleItem.button.window;
    if (!aw || aw == self.observedAnchorWindow) return;
    self.observedAnchorWindow = aw;
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:self selector:@selector(anchorWindowGeometryChanged:) name:NSWindowDidMoveNotification object:aw];
    [nc addObserver:self selector:@selector(anchorWindowGeometryChanged:) name:NSWindowDidResizeNotification object:aw];
}

- (void)anchorWindowGeometryChanged:(NSNotification *)n {
    // v1.10 修复"收起态把右侧图标拖到箭头左侧时箭头跟着鼠标往左跑/抖动"：
    // 收起态 anchor 被拉长到 10000pt，其窗口中点落在屏幕外很左侧；系统拖拽排序按位置比较时
    // 会把任何屏幕内落点都判在 anchor 右侧，导致被拖图标挂在 anchor 后、anchor 右端（箭头位置）
    // 实时跟着鼠标左移，松手后又弹回。检测到"鼠标按住 + 指针在菜单栏内"时 anchor 长窗被动位移，
    // 就自动展开隐藏区：anchor 回到 32pt 槽位参与正常排序，此时把图标放到箭头左侧就是放进隐藏区。
    NSWindow *aw = self.toggleItem.button.window;
    BOOL moved = aw && fabs(NSMaxX(aw.frame) - self.lastRightEdge) > 0.5;   // 自身切换动画的过渡帧右端不变，不算
    if (moved && [self shouldAutoExpandForDrag]) {
        _expanded = YES;
        [self applyState];          // 重新拉回短槽位（同时记录 lastStateChangeTime，避免二次触发）
        [self scheduleVerifyAfter:0.35];
        return;
    }
    [self syncOverlay];
}

// 收起态、左键按住、指针在菜单栏内，且 anchor 仍是收起态的拉长窗口 → 认为正在用 ⌘-拖拽图标
- (BOOL)shouldAutoExpandForDrag {
    if (self.expanded) return NO;
    if (CFAbsoluteTimeGetCurrent() - self.lastStateChangeTime < 0.6) return NO;
    if ((NSEvent.pressedMouseButtons & 0x1) == 0) return NO;
    if (![self pointerInsideMenuBarZone]) return NO;
    NSWindow *aw = self.toggleItem.button.window;
    return aw && aw.frame.size.width >= 1000.0;
}

#pragma mark 排列自检

// 直接用自家状态项窗口的 NSWindow frame 判定（不依赖屏幕录制权限）
- (HBLLayoutCheck)checkArrangement {
    NSWindow *aw = self.toggleItem.button.window;
    if (!aw) return HBLLayoutUnknown;
    NSRect f = aw.frame;
    if (self.expanded) {
        // 展开态：anchor 只应占 16pt 槽位
        return (f.size.width <= 40.0) ? HBLLayoutOK : HBLLayoutInvalid;
    }
    // 收起态：anchor 应被拉长（系统截到约 5000pt），且右端落在屏幕内（箭头可见、可点）
    CGFloat right = NSMaxX(f);
    CGFloat screenW = NSZeroRect.size.width;
    for (NSScreen *s in NSScreen.screens) {
        if (s.frame.size.width > screenW) screenW = s.frame.size.width;
    }
    BOOL grown = f.size.width >= 1000.0;
    BOOL rightVisible = (right > 1.0 && right <= screenW + 1.0);
    return (grown && rightVisible) ? HBLLayoutOK : HBLLayoutInvalid;
}

- (void)scheduleVerifyAfter:(NSTimeInterval)delay {
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf verifyLayoutNow];
    });
}

- (void)verifyLayoutNow {
    [self verifyLayoutDepth:0];
}

// 系统切换长度后的重排是异步的：第一次发现异常时先按当前状态重新施加一次长度、稍后复查，
// 避免把"过渡态"误判成故障而弹出警告或错误地救援展开。
- (void)verifyLayoutDepth:(int)depth {
    HBLLayoutCheck c = [self checkArrangement];
    if (c == HBLLayoutOK) { self.layoutWarned = NO; [self syncOverlay]; return; }
    if (c == HBLLayoutUnknown) return;

    if (depth == 0) {
        self.toggleItem.length = self.expanded ? kToggleLength : kHiddenLength;
        [self syncOverlay];
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf verifyLayoutDepth:1];
        });
        return;
    }

    if (!self.expanded) {
        // 重试后仍异常：收起态却没能拉长（箭头可能被埋在隐藏区）→ 展开救援，把界面还给用户
        _expanded = YES;
        [self applyState];
        [self warnLayoutBroken];
    } else {
        [self warnLayoutBroken];
    }
}

- (void)warnLayoutBroken {
    if (self.layoutWarned) return;
    self.layoutWarned = YES;
    NSAlert *a = [[NSAlert alloc] init];
    a.messageText = @"菜单栏布局异常";
    a.informativeText = @"已取消收起，图标保持可见。\n请重新启动 HiddenBar Lite 以恢复默认状态。";
    [a addButtonWithTitle:@"知道了"];
    [NSApp activateIgnoringOtherApps:YES];
    [a runModal];
}

#pragma mark 常驻定时器：同步箭头 + 自动收起计时（几何无关：指针在菜单栏条带内就不计时）
// 空闲开销：收起态 1Hz（自动收起不需要计时，仅兜底几何通知漏掉的情况）；展开态 4Hz（5 秒自动收起计时精度 0.25s）。

- (void)startTimer {
    if (self.tickTimer) return;
    __weak typeof(self) weakSelf = self;
    NSTimeInterval interval = self.expanded ? 0.25 : 1.0;
    self.tickTimer = [NSTimer timerWithTimeInterval:interval repeats:YES block:^(NSTimer *t) {
        [weakSelf tick];
    }];
    // 允许系统在 20% 周期内合并唤醒（省电）：收起态 1Hz ±0.2s 只做兜底同步，展开态 ±50ms 不影响 5 秒自动收起精度
    self.tickTimer.tolerance = interval * 0.2;
    [NSRunLoop.mainRunLoop addTimer:self.tickTimer forMode:NSRunLoopCommonModes];
}

- (void)restartTimerForCurrentState {
    if (!self.tickTimer) { [self startTimer]; return; }
    [self.tickTimer invalidate];
    self.tickTimer = nil;
    [self startTimer];
}

- (BOOL)pointerInsideMenuBarZone {
    NSPoint m = NSEvent.mouseLocation;
    for (NSScreen *s in NSScreen.screens) {
        NSRect f = s.frame;
        if (m.x >= f.origin.x && m.x <= f.origin.x + f.size.width &&
            m.y >= f.origin.y && m.y <= f.origin.y + f.size.height) {
            CGFloat zone = NSStatusBar.systemStatusBar.thickness + 6.0;
            return m.y >= f.origin.y + f.size.height - zone;
        }
    }
    return NO;
}

- (void)tick {
    [self observeAnchorWindow];
    [self syncOverlay];
    if (CFAbsoluteTimeGetCurrent() - self.lastPatrolTime >= 20.0) [self patrolParkedItems];
    if (!self.expanded) return;
    // 指针还在菜单栏里 → 视为用户正在操作（点图标、⌘-拖拽等），不计时
    if ([self pointerInsideMenuBarZone]) {
        self.anchorTime = CFAbsoluteTimeGetCurrent();
        return;
    }
    if (CFAbsoluteTimeGetCurrent() - self.anchorTime >= kAutoHideDelay) {
        [self requestToggle];
    }
}

@end

#pragma mark - main

// 单实例锁：登录自启的 LaunchAgent 注册后会立刻拉起一次进程，而用户通常已经手动开着本应用；
// 第二个实例在这里拿不到锁就直接以退出码 0 结束（launchd KeepAlive 只在非零退出时重启，不会形成循环）。
// 锁由内核在进程退出 / 崩溃时自动释放。
static int gInstanceLockFD = -1;
static BOOL HBLClaimSingleInstance(void) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"com.jing.hbl.lite.lock"];
    int fd = open(path.fileSystemRepresentation, O_CREAT | O_RDWR, 0600);
    if (fd < 0) return YES;                 // 拿不到锁文件也不阻止启动
    if (flock(fd, LOCK_EX | LOCK_NB) != 0) { close(fd); return NO; }
    fcntl(fd, F_SETFD, FD_CLOEXEC);
    gInstanceLockFD = fd;                   // 持有到进程结束
    return YES;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (!HBLClaimSingleInstance()) return 0;
        NSApplication *app = NSApplication.sharedApplication;
        HBLAppDelegate *delegate = [[HBLAppDelegate alloc] init];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}

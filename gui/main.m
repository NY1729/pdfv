// pdfv GUI - 最小限の PDF ビューア (Cocoa + PDFKit)
//   ・⌘O / ⌘T / タブバーの「＋」でファイル選択 (複数可)、Dock へのドロップ、コマンドライン引数
//   ・ネイティブのウィンドウタブ (1 ファイル = 1 タブ、タブバーは常に表示)
//   ・⌘+ / ⌘= / ⌘- / ⌘0 とトラックパッドのピンチで拡大縮小
//   ・選択して ⌘C でコピー、⌘A で全選択
#import <Cocoa/Cocoa.h>
#import <PDFKit/PDFKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSString *const kTabID = @"pdfv.tab";
static NSString *const kClosed = @"pdfv.closed";

@interface DocController : NSObject <NSWindowDelegate>
@property (strong) NSWindow *window;
@property (strong) PDFView *pdfView;
- (instancetype)initWithURL:(NSURL *)url pdf:(PDFDocument *)pdf;
@end

@implementation DocController
- (instancetype)initWithURL:(NSURL *)url pdf:(PDFDocument *)pdf {
    if (!(self = [super init])) return nil;
    // 初期サイズ: 860x960 を上限に、画面の表示領域 (メニューバー/Dock を除く) の 85% 以内に収める
    NSRect vis = (NSScreen.mainScreen ?: NSScreen.screens.firstObject).visibleFrame;
    NSRect frame = NSMakeRect(0, 0, MIN(860, NSWidth(vis) * 0.85), MIN(960, NSHeight(vis) * 0.85));
    _window = [[NSWindow alloc] initWithContentRect:frame
                                          styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
                                            backing:NSBackingStoreBuffered defer:NO];
    _window.title = url.lastPathComponent;
    _window.representedURL = url;
    _window.delegate = self;
    _window.releasedWhenClosed = NO;
    _window.tabbingMode = NSWindowTabbingModePreferred;
    _window.tabbingIdentifier = kTabID;

    _pdfView = [[PDFView alloc] initWithFrame:frame];
    _pdfView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    _pdfView.displayMode = kPDFDisplaySinglePageContinuous;
    _pdfView.displaysPageBreaks = YES;
    _pdfView.autoScales = YES;
    _pdfView.document = pdf;
    _window.contentView = _pdfView;
    return self;
}
- (void)windowWillClose:(NSNotification *)n {
    [NSNotificationCenter.defaultCenter postNotificationName:kClosed object:self];
}
- (void)zoomIn    { [_pdfView zoomIn:nil]; }
- (void)zoomOut   { [_pdfView zoomOut:nil]; }
- (void)zoomReset { _pdfView.autoScales = YES; }
@end

// ------------------------------------------------------------------
@interface AppDelegate : NSObject <NSApplicationDelegate>
@property (strong) NSMutableArray<DocController *> *docs;
@property (nonatomic) int pending;      // 読み込み中のファイル数
@property (nonatomic) BOOL inPanel;     // ファイル選択パネル表示中
@end

@implementation AppDelegate

- (DocController *)current {
    for (DocController *d in _docs) if (d.window == NSApp.keyWindow) return d;
    return nil;
}

// application:openURLs: は applicationDidFinishLaunching より先に呼ばれることがあるので、状態は init で用意する
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _docs = [NSMutableArray new];
    [NSNotificationCenter.defaultCenter addObserverForName:kClosed object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        DocController *d = note.object;
        dispatch_async(dispatch_get_main_queue(), ^{ [self->_docs removeObject:d]; [self ensureTabBars]; });
    }];
    return self;
}

- (void)applicationDidFinishLaunching:(NSNotification *)n {
    [self buildMenu];
    // ⌘= でも拡大できるようにする (⌘+ は Shift が要るため)
    __weak AppDelegate *ws = self;
    [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *e) {
        NSEventModifierFlags m = e.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask;
        if (m == NSEventModifierFlagCommand && [e.charactersIgnoringModifiers isEqualToString:@"="]) { [ws zoomIn:nil]; return nil; }
        return e;
    }];
    NSArray *args = NSProcessInfo.processInfo.arguments;
    for (NSUInteger i = 1; i < args.count; i++) {
        NSString *a = args[i];
        if ([a hasPrefix:@"-"] || ![NSFileManager.defaultManager fileExistsAtPath:a]) continue;
        [self openURL:[NSURL fileURLWithPath:a]];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1500 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (!self->_docs.count && !self->_pending) [self openDocument:nil];
    });
}

- (void)application:(NSApplication *)app openURLs:(NSArray<NSURL *> *)urls {
    for (NSURL *u in urls) [self openURL:u];
}

// 最後のタブを閉じたら終了。ただしファイル選択パネルを閉じただけ・読み込み中は終了しない
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)a {
    return !_inPanel && !_pending;
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)a hasVisibleWindows:(BOOL)f {
    if (!f && !_pending && !_inPanel) [self openDocument:nil];
    return YES;
}

- (void)openURL:(NSURL *)url {
    _pending++;
    dispatch_async(dispatch_get_main_queue(), ^{
        self->_pending--;
        PDFDocument *pdf = [[PDFDocument alloc] initWithURL:url];
        if (pdf.isLocked && ![self unlock:pdf name:url.lastPathComponent]) pdf = nil;
        if (!pdf) {
            NSError *err = nil;
            NSData *data = [NSData dataWithContentsOfURL:url options:0 error:&err];
            NSAlert *al = [NSAlert new];
            al.messageText = [NSString stringWithFormat:@"“%@” を開けませんでした", url.lastPathComponent];
            al.informativeText = data ? @"PDF として読み取れませんでした (破損・非対応形式、またはパスワードが違います)。"
                : [NSString stringWithFormat:@"ファイルを読み込めません: %@\n(フォルダへのアクセス許可が必要な場合は、システム設定 > プライバシーとセキュリティ > ファイルとフォルダ で pdfv を許可してください)", err.localizedDescription];
            [al runModal];
            return;
        }
        [self show:[[DocController alloc] initWithURL:url pdf:pdf]];
    });
}

// パスワード付き PDF: 最大 3 回まで入力を求める
- (BOOL)unlock:(PDFDocument *)pdf name:(NSString *)name {
    for (int i = 0; i < 3; i++) {
        NSAlert *al = [NSAlert new];
        al.messageText = [NSString stringWithFormat:@"“%@” はパスワードで保護されています", name];
        [al addButtonWithTitle:@"開く"]; [al addButtonWithTitle:@"キャンセル"];
        NSSecureTextField *f = [[NSSecureTextField alloc] initWithFrame:NSMakeRect(0, 0, 240, 24)];
        al.accessoryView = f; al.window.initialFirstResponder = f;
        if ([al runModal] != NSAlertFirstButtonReturn) return NO;
        if ([pdf unlockWithPassword:f.stringValue]) return YES;
    }
    return NO;
}

- (void)show:(DocController *)d {
    NSWindow *host = nil;
    NSWindow *key = NSApp.keyWindow;
    if (key && [key.tabbingIdentifier isEqualToString:kTabID]) host = key;
    else for (DocController *x in _docs) host = x.window;    // keyWindow が無くても既存ウィンドウのタブにする
    [_docs addObject:d];
    if (host) [host addTabbedWindow:d.window ordered:NSWindowAbove];
    else [d.window center];
    [d.window makeKeyAndOrderFront:nil];
    [self ensureTabBars];
    [NSApp activateIgnoringOtherApps:YES];
}

// タブが 1 つだけでもタブバー (と「＋」ボタン) を出す
- (void)ensureTabBars {
    for (DocController *x in _docs) if (x.window.tabGroup && !x.window.tabGroup.tabBarVisible) [x.window toggleTabBar:nil];
}
- (void)newWindowForTab:(id)sender { [self openDocument:sender]; }   // タブバーの「＋」

- (void)openDocument:(id)sender {
    if (_inPanel) return;
    NSOpenPanel *p = [NSOpenPanel openPanel];
    p.allowedContentTypes = @[UTTypePDF];
    p.allowsMultipleSelection = YES;
    p.canChooseDirectories = NO;
    _inPanel = YES;                       // パネルが閉じた時点で「最後のウィンドウ」と判定されて終了しないように
    NSModalResponse r = [p runModal];
    if (r == NSModalResponseOK) for (NSURL *u in p.URLs) [self openURL:u];   // pending を先に立てる
    _inPanel = NO;
}

- (void)zoomIn:(id)s    { [[self current] zoomIn]; }
- (void)zoomOut:(id)s   { [[self current] zoomOut]; }
- (void)zoomReset:(id)s { [[self current] zoomReset]; }

- (void)buildMenu {
    NSMenu *bar = [NSMenu new]; NSApp.mainMenu = bar;
    NSMenu *m;
    #define ITEM(menu, title, sel, key) [menu addItemWithTitle:title action:@selector(sel) keyEquivalent:key]
    #define TOP(title) ({ NSMenuItem *it = [NSMenuItem new]; [bar addItem:it]; NSMenu *mm = [[NSMenu alloc] initWithTitle:title]; it.submenu = mm; mm; })

    m = TOP(@"pdfv");
    ITEM(m, @"pdfv について", orderFrontStandardAboutPanel:, @"");
    [m addItem:NSMenuItem.separatorItem];
    ITEM(m, @"pdfv を終了", terminate:, @"q");

    m = TOP(@"ファイル");
    ITEM(m, @"開く…", openDocument:, @"o");
    ITEM(m, @"新しいタブ", openDocument:, @"t");
    [m addItem:NSMenuItem.separatorItem];
    ITEM(m, @"タブを閉じる", performClose:, @"w");

    m = TOP(@"編集");
    ITEM(m, @"コピー", copy:, @"c");
    ITEM(m, @"すべてを選択", selectAll:, @"a");

    m = TOP(@"表示");
    ITEM(m, @"拡大", zoomIn:, @"+");
    ITEM(m, @"縮小", zoomOut:, @"-");
    ITEM(m, @"幅に合わせる", zoomReset:, @"0");
    [m addItem:NSMenuItem.separatorItem];
    ITEM(m, @"タブバーを表示/非表示", toggleTabBar:, @"");

    m = TOP(@"ウインドウ");
    ITEM(m, @"しまう", performMiniaturize:, @"m");
    ITEM(m, @"次のタブ", selectNextTab:, @"");
    ITEM(m, @"前のタブ", selectPreviousTab:, @"");
    NSApp.windowsMenu = m;
    for (NSMenuItem *it in bar.itemArray) for (NSMenuItem *sub in it.submenu.itemArray)
        if (sub.action == @selector(openDocument:) || sub.action == @selector(zoomIn:) || sub.action == @selector(zoomOut:) || sub.action == @selector(zoomReset:)) sub.target = self;
}
@end

int main(int argc, const char **argv) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        app.activationPolicy = NSApplicationActivationPolicyRegular;
        AppDelegate *d = [AppDelegate new];
        app.delegate = d;
        [app run];
    }
    return 0;
}

// Karaokê Party na Apple TV: mostra o palco do PWA numa página web.
// O tvOS traz o WebKit mas não o oferece aos apps; aqui é carregado em execução.
// É API privada: serve só para testes na própria Apple TV, nunca para a App Store.
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>

static NSString *const kHome = @"https://kfesta.vercel.app/tv";

@protocol WebLike <NSObject>
- (id)loadRequest:(NSURLRequest *)request;
- (id)loadHTMLString:(NSString *)html baseURL:(NSURL *)url;
- (id)reload;
- (void)evaluateJavaScript:(NSString *)js completionHandler:(void (^)(id, NSError *))done;
- (void)setNavigationDelegate:(id)delegate;
- (UIScrollView *)scrollView;
@end

@interface StageController : UIViewController
- (void)key:(NSString *)name;
- (BOOL)back;
@end

/// O controle remoto chega aqui antes de qualquer outra vista.
@interface RemoteWindow : UIWindow
@end
@implementation RemoteWindow
- (void)sendEvent:(UIEvent *)event {
    StageController *stage = (StageController *)self.rootViewController;
    if (event.type != UIEventTypePresses || stage.presentedViewController) { [super sendEvent:event]; return; }
    for (UIPress *p in ((UIPressesEvent *)event).allPresses) {
        if (p.type == UIPressTypeMenu) { if (p.phase == UIPressPhaseBegan && ![stage back]) exit(0); continue; }
        if (p.phase != UIPressPhaseBegan) continue;
        switch (p.type) {
            case UIPressTypeUpArrow: [stage key:@"up"]; break;
            case UIPressTypeDownArrow: [stage key:@"down"]; break;
            case UIPressTypeLeftArrow: [stage key:@"left"]; break;
            case UIPressTypeRightArrow: [stage key:@"right"]; break;
            case UIPressTypeSelect: [stage key:@"select"]; break;
            case UIPressTypePlayPause: [stage key:@"play"]; break;
            default: break;
        }
    }
}
@end

// A Apple TV reserva uma margem à volta da tela, e o YouTube empurra o vídeo para a direita essa medida.
static UIEdgeInsets noInsets(id self, SEL _cmd) { return UIEdgeInsetsZero; }
static Class withoutMargins(Class web) {
    Class c = objc_allocateClassPair(web, "KaraokeWebView", 0);
    if (!c) return NSClassFromString(@"KaraokeWebView") ?: web;
    Method m = class_getInstanceMethod(UIView.class, @selector(safeAreaInsets));
    class_addMethod(c, @selector(safeAreaInsets), (IMP)noInsets, method_getTypeEncoding(m));
    objc_registerClassPair(c);
    return c;
}

// Corre na página: leva o controle remoto aos botões que lá estão.
static NSString *const kRemote = @""
"(function(){if(window.kpTV)return;"
"var s=document.createElement('style');s.textContent='.kp-foco{outline:.35rem solid #FFD95A!important;outline-offset:.35rem!important}';document.head.appendChild(s);"
"var cur=null;"
"function mark(e){if(cur)cur.classList.remove('kp-foco');cur=e;if(e){e.classList.add('kp-foco');e.focus({preventScroll:false})}}"
"function list(){var d=document.querySelectorAll('[role=dialog]'),root=d.length?d[d.length-1]:document;"
"return [].filter.call(root.querySelectorAll('button,a[href],input,select,textarea,[role=tab]'),function(e){var r=e.getBoundingClientRect(),c=getComputedStyle(e);"
"return !e.disabled&&r.width>4&&r.height>4&&c.visibility!=='hidden'&&!e.closest('.controls.off')})}"
"function mid(e){var r=e.getBoundingClientRect();return{x:r.left+r.width/2,y:r.top+r.height/2}}"
"function move(k){var l=list();if(!l.length)return mark(null);if(!cur||l.indexOf(cur)<0){return mark(l.indexOf(document.activeElement)>=0?document.activeElement:l[0])}"
"var a=mid(cur),best=null,score=1e9;l.forEach(function(e){if(e===cur)return;var b=mid(e),dx=b.x-a.x,dy=b.y-a.y,f=k==='left'?-dx:k==='right'?dx:k==='up'?-dy:dy,o=(k==='left'||k==='right')?Math.abs(dy):Math.abs(dx);"
"if(f<=2)return;var n=f+o*2.5;if(n<score){score=n;best=e}});if(best)mark(best)}"
"function named(n){return [].filter.call(document.querySelectorAll('button'),function(b){return n.indexOf(b.getAttribute('aria-label')||b.textContent.trim())>=0})[0]}"
"window.kpTV={key:function(k){window.dispatchEvent(new Event('pointermove'));"
"if(k==='play'){var p=named(['Pausar','Continuar','Iniciar o palco']);if(p)p.click();return''}"
"if(k!=='select'){setTimeout(function(){move(k)},60);return''}"
"var e=cur&&document.contains(cur)?cur:document.activeElement;if(!e||e===document.body){move('down');return''}"
"if(/^(INPUT|TEXTAREA)$/.test(e.tagName)&&!/^(checkbox|radio|range)$/.test(e.type)){mark(e);return JSON.stringify({label:(e.labels&&e.labels[0]?e.labels[0].textContent:e.placeholder)||'',value:e.value,number:e.inputMode==='numeric'})}"
"e.click();return''},"
"type:function(v){var e=cur||document.activeElement;if(!e)return;var p=Object.getOwnPropertyDescriptor(e.tagName==='INPUT'?HTMLInputElement.prototype:HTMLTextAreaElement.prototype,'value');p.set.call(e,v);e.dispatchEvent(new Event('input',{bubbles:true}));setTimeout(function(){move('down')},80)},"
"back:function(){var d=document.querySelectorAll('[role=dialog]');if(d.length){var b=d[d.length-1].querySelector('[aria-label=Fechar]');if(b){b.click();return 1}}return 0}}})();";

@implementation StageController { UIView<WebLike> *_web; UILabel *_note; BOOL _dialog; NSTimer *_probe; int _ticks; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:.086 green:.039 blue:.212 alpha:1];
    _note = [[UILabel alloc] initWithFrame:CGRectInset(self.view.bounds, 160, 160)];
    _note.numberOfLines = 0; _note.textAlignment = NSTextAlignmentCenter; _note.textColor = UIColor.whiteColor;
    _note.font = [UIFont systemFontOfSize:44 weight:UIFontWeightSemibold]; _note.text = @"Abrindo o Karaokê Party…";
    [self.view addSubview:_note];

    void *lib = dlopen("/System/Library/Frameworks/WebKit.framework/WebKit", RTLD_NOW);
    if (!lib) lib = dlopen("/System/Library/PrivateFrameworks/WebKit.framework/WebKit", RTLD_NOW);
    Class Web = NSClassFromString(@"WKWebView"), Config = NSClassFromString(@"WKWebViewConfiguration");
    NSLog(@"KP webkit=%d classe=%d tvOS=%@", lib != NULL, Web != nil, UIDevice.currentDevice.systemVersion);
    if (!Web || !Config) { _note.text = [NSString stringWithFormat:@"Este tvOS (%@) não deixou carregar o motor web.\nO experimento não funciona nesta versão.", UIDevice.currentDevice.systemVersion]; return; }

    if (![NSUserDefaults.standardUserDefaults boolForKey:@"margens"]) Web = withoutMargins(Web);
    id config = [Config new];
    [self set:config sel:@"setAllowsInlineMediaPlayback:" to:1];
    [self set:config sel:@"setMediaTypesRequiringUserActionForPlayback:" to:0];
    [self set:config sel:@"setAllowsPictureInPictureMediaPlayback:" to:0];
    _web = ((id (*)(id, SEL, CGRect, id))objc_msgSend)([Web alloc], NSSelectorFromString(@"initWithFrame:configuration:"), UIScreen.mainScreen.bounds, config);
    _web.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _web.scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _web.scrollView.scrollEnabled = NO;
    _web.opaque = NO; _web.backgroundColor = UIColor.clearColor;
    [_web setNavigationDelegate:self];
    [self.view addSubview:_web];

    // Deslizar no controle vale como as setas.
    NSArray *names = @[@"right", @"left", @"up", @"down"];
    for (int i = 0; i < 4; i++) {
        UISwipeGestureRecognizer *g = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swiped:)];
        g.direction = 1 << i; g.name = names[i]; g.allowedTouchTypes = @[@(UITouchTypeIndirect)];
        [self.view addGestureRecognizer:g];
    }
    NSString *mode = [NSUserDefaults.standardUserDefaults stringForKey:@"teste"];
    if (mode.length) [self probe:mode]; else [self load];
}
- (void)set:(id)o sel:(NSString *)name to:(NSUInteger)v {
    SEL s = NSSelectorFromString(name);
    BOOL has = [o respondsToSelector:s];
    NSLog(@"KP %@ %d", name, has);
    if (!has) return;
    if ([name containsString:@"mediaTypes"] || [name containsString:@"MediaTypes"]) ((void (*)(id, SEL, NSUInteger))objc_msgSend)(o, s, v);
    else ((void (*)(id, SEL, BOOL))objc_msgSend)(o, s, v != 0);
}
- (void)load { [_web loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:kHome]]]; }

- (void)webView:(id)w didFinishNavigation:(id)n { _note.hidden = YES; NSLog(@"KP pagina aberta"); [_web evaluateJavaScript:kRemote completionHandler:^(id r, NSError *e) { if (e) NSLog(@"KP erro controle %@", e); }]; }
- (void)webView:(id)w didFailProvisionalNavigation:(id)n withError:(NSError *)e { [self failed:e]; }
- (void)webView:(id)w didFailNavigation:(id)n withError:(NSError *)e { [self failed:e]; }
- (void)webViewWebContentProcessDidTerminate:(id)w { NSLog(@"KP processo web terminou"); [_web reload]; }
- (void)failed:(NSError *)e {
    NSLog(@"KP falhou %@", e);
    _note.hidden = NO; _note.text = @"Sem ligação ao karaokê. Tentando de novo…"; [self.view bringSubviewToFront:_note];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [self load]; });
}

- (void)swiped:(UISwipeGestureRecognizer *)g { [self key:g.name]; }
- (void)key:(NSString *)name {
    [_web evaluateJavaScript:[NSString stringWithFormat:@"window.kpTV?kpTV.key('%@'):''", name] completionHandler:^(id r, NSError *e) {
        if ([r isKindOfClass:NSString.class] && [r length]) [self ask:[NSJSONSerialization JSONObjectWithData:[r dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil]];
        [self->_web evaluateJavaScript:@"document.querySelectorAll('[role=dialog] [aria-label=Fechar]').length>0" completionHandler:^(id d, NSError *x) { self->_dialog = [d boolValue]; }];
    }];
}
/// Voltar fecha o que estiver aberto; sem nada aberto, sai do app.
- (BOOL)back {
    if (!_dialog) return NO;
    _dialog = NO; [_web evaluateJavaScript:@"kpTV.back()" completionHandler:nil];
    return YES;
}
/// O teclado da Apple TV, para escrever nos campos da página.
- (void)ask:(NSDictionary *)field {
    if (!field) return;
    UIAlertController *a = [UIAlertController alertControllerWithTitle:field[@"label"] message:nil preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *t) { t.text = field[@"value"]; if ([field[@"number"] boolValue]) t.keyboardType = UIKeyboardTypeNumberPad; }];
    [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSData *d = [NSJSONSerialization dataWithJSONObject:@[a.textFields[0].text ?: @""] options:0 error:nil];
        [self->_web evaluateJavaScript:[NSString stringWithFormat:@"kpTV.type(%@[0])", [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding]] completionHandler:nil];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancelar" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

// ── Só para o simulador: -teste mp4 ou -teste ID_DO_YOUTUBE ──
- (void)probe:(NSString *)mode {
    NSString *ua = [NSUserDefaults.standardUserDefaults stringForKey:@"ua"];
    SEL custom = NSSelectorFromString(@"setCustomUserAgent:");
    if (ua.length && [_web respondsToSelector:custom]) ((void (*)(id, SEL, id))objc_msgSend)(_web, custom, ua);
    if ([mode isEqualToString:@"palco"]) [self load];
    else [_web loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:[@"https://kfesta.vercel.app/tv?yt=" stringByAppendingString:mode]]]];
    if (![mode isEqualToString:@"palco"]) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        // Player oficial, na origem verdadeira do karaokê.
        NSString *js = [NSString stringWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"teste" ofType:@"js"] encoding:NSUTF8StringEncoding error:nil];
        [self->_web evaluateJavaScript:[js stringByReplacingOccurrencesOfString:@"VIDEO" withString:mode] completionHandler:^(id r, NSError *e) { if (e) NSLog(@"KP erro teste %@", e); }];
    });
    _probe = [NSTimer scheduledTimerWithTimeInterval:5 repeats:YES block:^(NSTimer *t) {
        self->_ticks += 5;
        [self->_web evaluateJavaScript:@"(window.st?st():document.title+' | '+innerWidth+'x'+innerHeight+' | '+document.body.innerText.slice(0,200).replace(/\\n/g,' / '))+' | '+(function(){var d=document.createElement('div');d.style.cssText='position:fixed;padding:env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left)';document.body.appendChild(d);var m=getComputedStyle(d).padding;d.remove();return 'margens '+m})()+' MSE='+!!(window.MediaSource||window.ManagedMediaSource)" completionHandler:^(id r, NSError *e) { NSLog(@"KP %ds %@ %@", self->_ticks, r, e ?: @""); }];
    }];
}
@end

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback error:nil];
    [AVAudioSession.sharedInstance setActive:YES error:nil];
    app.idleTimerDisabled = YES; // a TV não adormece durante a festa
    self.window = [[RemoteWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController = [StageController new];
    [self.window makeKeyAndVisible];
    return YES;
}
@end

int main(int argc, char *argv[]) { @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class)); } }

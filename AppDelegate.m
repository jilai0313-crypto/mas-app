#import "AppDelegate.h"
#import "MainViewController.h"
#import <CoreImage/CoreImage.h>
#import <objc/runtime.h>

static IMP gOrigCIContextInitWithOptions = NULL;

static id SafeCIContextInitWithOptions(id self, SEL _cmd, NSDictionary *options) {
    NSMutableDictionary *opts = options ? [options mutableCopy] : [NSMutableDictionary dictionary];
    opts[kCIContextUseSoftwareRenderer] = @YES;
    return ((id (*)(id, SEL, NSDictionary *))gOrigCIContextInitWithOptions)(self, _cmd, opts);
}

static CIContext *SafeSharedCIContextIMP(id self, SEL _cmd) {
    static CIContext *sSoftwareContext = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sSoftwareContext = [CIContext contextWithOptions:@{
            kCIContextUseSoftwareRenderer: @YES
        }];
    });
    return sSoftwareContext;
}

static void InstallSoftwareRendererPatches(void) {
    static dispatch_once_t patchOnce;
    dispatch_once(&patchOnce, ^{
        // 1. 直接拦截公开类 -[CIContext initWithOptions:]，强制走 CPU 软渲染，彻底杜绝 CI::GLContext 空指针崩溃
        Method initMethod = class_getInstanceMethod([CIContext class], @selector(initWithOptions:));
        if (initMethod) {
            gOrigCIContextInitWithOptions = method_getImplementation(initMethod);
            method_setImplementation(initMethod, (IMP)SafeCIContextInitWithOptions);
        }

        // 2. 同时兜底拦截 CoreUI +[CUIShapeEffectStack sharedCIContext]
        Class cuiClass = NSClassFromString(@"CUIShapeEffectStack");
        if (cuiClass) {
            Method m = class_getClassMethod(cuiClass, NSSelectorFromString(@"sharedCIContext"));
            if (m) {
                method_setImplementation(m, (IMP)SafeSharedCIContextIMP);
            }
        }
    });
}

@implementation AppDelegate

+ (void)load {
    InstallSoftwareRendererPatches();
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    InstallSoftwareRendererPatches();
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    MainViewController *rootVC = [[MainViewController alloc] init];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:rootVC];
    nav.navigationBar.prefersLargeTitles = NO;
    self.window.rootViewController = nav;
    [self.window makeKeyAndVisible];
    return YES;
}

@end

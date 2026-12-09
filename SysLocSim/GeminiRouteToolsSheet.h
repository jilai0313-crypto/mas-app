#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, GeminiRouteToolAction) {
    GeminiRouteToolActionSmartGenerate = 0,
    GeminiRouteToolActionTrack400m = 1,
    GeminiRouteToolActionImportGPX = 2,
    GeminiRouteToolActionSavedLibrary = 3,
    GeminiRouteToolActionPrelockStart = 4,
    GeminiRouteToolActionToggleManualDraw = 5,
    GeminiRouteToolActionUndoWaypoint = 6,
    GeminiRouteToolActionClearRoute = 7,
    GeminiRouteToolActionToggleKeepAlive = 8,
    GeminiRouteToolActionExportGPX = 9
};

/// 2 列分组式 Gemini 毛玻璃「路线与操场工具」弹出面板
@interface GeminiRouteToolsSheetViewController : UIViewController

@property (nonatomic, assign) BOOL hasRoute;
@property (nonatomic, assign) BOOL manualDrawEnabled;
@property (nonatomic, assign) NSUInteger waypointCount;
@property (nonatomic, assign) NSUInteger savedRouteCount;
@property (nonatomic, assign) BOOL backgroundKeepAliveEnabled;
@property (nonatomic, copy, nullable) void (^onSelectAction)(GeminiRouteToolAction action);

@end

/// Gemini 风格「根据内容自动生成路线」输入面板（支持快捷模板与自由描述）
@interface GeminiSmartRoutePromptViewController : UIViewController

@property (nonatomic, copy, nullable) void (^onSubmitPrompt)(NSString *prompt);

@end

NS_ASSUME_NONNULL_END

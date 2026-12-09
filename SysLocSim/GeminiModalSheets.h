#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

#pragma mark - 通用 Gemini 毛玻璃单选面板

@interface GeminiSheetOption : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy, nullable) NSString *subtitle;
@property (nonatomic, copy, nullable) NSString *symbolName;
@property (nonatomic, strong, nullable) UIColor *accentColor;
@property (nonatomic, assign) BOOL selected;
@property (nonatomic, assign) BOOL destructive;

+ (instancetype)optionWithTitle:(NSString *)title
                       subtitle:(nullable NSString *)subtitle
                     symbolName:(nullable NSString *)symbolName
                    accentColor:(nullable UIColor *)accentColor
                       selected:(BOOL)selected;
@end

@interface GeminiOptionSheetViewController : UIViewController
@property (nonatomic, copy) NSString *sheetTitle;
@property (nonatomic, copy, nullable) NSString *sheetSubtitle;
@property (nonatomic, copy, nullable) NSString *headerSymbol;
@property (nonatomic, copy) NSArray<GeminiSheetOption *> *options;
@property (nonatomic, copy, nullable) void (^onSelectIndex)(NSInteger index);
@end

#pragma mark - 收藏夹 / 轨迹库单条管理面板（支持左滑删除、单条重命名与全部清空）

@interface GeminiLibraryItem : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *symbolName;
@end

@interface GeminiLibrarySheetViewController : UIViewController
@property (nonatomic, copy) NSString *sheetTitle;
@property (nonatomic, copy) NSString *sheetSubtitle;
@property (nonatomic, copy) NSString *headerSymbol;
@property (nonatomic, strong) UIColor *accentColor;
@property (nonatomic, copy) NSArray<GeminiLibraryItem *> *items;

@property (nonatomic, copy, nullable) void (^onSelectIndex)(NSInteger index);
@property (nonatomic, copy, nullable) void (^onDeleteIndex)(NSInteger index);
@property (nonatomic, copy, nullable) void (^onRenameIndex)(NSInteger index, NSString *currentName);
@property (nonatomic, copy, nullable) void (^onClearAll)(void);
@end

#pragma mark - 通用 Gemini 毛玻璃输入弹窗（支持 1~2 个输入框与快捷预设）

@interface GeminiInputFieldSpec : NSObject
@property (nonatomic, copy) NSString *placeholder;
@property (nonatomic, copy, nullable) NSString *initialText;
@property (nonatomic, assign) UIKeyboardType keyboardType;

+ (instancetype)fieldWithPlaceholder:(NSString *)placeholder
                         initialText:(nullable NSString *)initialText
                        keyboardType:(UIKeyboardType)keyboardType;
@end

@interface GeminiInputModalViewController : UIViewController
@property (nonatomic, copy) NSString *modalTitle;
@property (nonatomic, copy, nullable) NSString *modalSubtitle;
@property (nonatomic, copy, nullable) NSString *headerSymbol;
@property (nonatomic, copy) NSArray<GeminiInputFieldSpec *> *fields;
@property (nonatomic, copy, nullable) NSArray<NSString *> *quickPresets; // 点选直接填入第 1 栏
@property (nonatomic, copy) NSString *confirmTitle;
@property (nonatomic, copy, nullable) NSString *secondaryConfirmTitle;

@property (nonatomic, copy, nullable) void (^onConfirm)(NSArray<NSString *> *values);
@property (nonatomic, copy, nullable) void (^onSecondaryConfirm)(NSArray<NSString *> *values);
@end

NS_ASSUME_NONNULL_END

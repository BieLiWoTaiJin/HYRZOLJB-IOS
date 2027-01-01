//
//  LC2Store.h
//  配置与模板图持久化。所有文件位于被注入 App 沙盒 Documents/LC2/。
//

#import <UIKit/UIKit.h>
#import "LC2Action.h"

NS_ASSUME_NONNULL_BEGIN

@interface LC2Store : NSObject

+ (instancetype)shared;

@property (nonatomic, strong) LC2Config *config;
@property (nonatomic, copy, readonly) NSString *rootDir;
@property (nonatomic, copy, readonly) NSString *templatesDir;
@property (nonatomic, copy, readonly) NSString *configPath;

- (void)reload;
- (BOOL)save;

/// 把模板图以 <uid>.png 存入 templates 目录，返回文件名（写入失败返回 nil）。
- (nullable NSString *)saveTemplateImage:(UIImage *)image forActionUID:(NSString *)uid;
- (nullable UIImage *)templateImageForAction:(LC2Action *)action;
- (nullable NSString *)templatePathForFile:(NSString *)fileName;

@end

NS_ASSUME_NONNULL_END

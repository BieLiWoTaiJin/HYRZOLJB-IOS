//
//  LC2Store.h
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "LC2Types.h"

@interface LC2Store : NSObject
@property (nonatomic, strong) LC2Config *config;

+ (instancetype)shared;
- (void)load;
- (void)save;

- (NSString *)templatesDir;
- (NSString *)templatePathForName:(NSString *)name;
- (UIImage *)templateImageForName:(NSString *)name;
- (BOOL)saveTemplateImage:(UIImage *)img name:(NSString **)outName;
- (void)deleteTemplate:(NSString *)name;

// 脚本：JSON = 配置 + 引用到的模板（base64）
- (NSString *)scriptsDir;
- (NSArray<NSString *> *)savedScriptNames;
- (BOOL)saveScriptNamed:(NSString *)name;
- (BOOL)loadScriptNamed:(NSString *)name;
- (NSString *)exportScriptFile;
- (BOOL)importScriptData:(NSData *)data error:(NSString **)errorOut;
@end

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
@end

//
//  LC2Matcher.m
//

#import "LC2Matcher.h"
#import "LC2MatchC.h"
#import "LC2Log.h"
#import <math.h>

@implementation LC2MatchResult
@end

@implementation LC2Matcher

/// 把 UIImage 转成紧凑 8-bit 灰度缓冲（左上原点，行 0 = 视觉顶部）。
/// 调用方负责 free(*outGray)。
+ (uint8_t *)grayBufferFromImage:(UIImage *)image
                           width:(int *)outW
                          height:(int *)outH
                          stride:(int *)outStride {
    CGImageRef cg = image.CGImage;
    if (!cg) return NULL;
    size_t w = CGImageGetWidth(cg);
    size_t h = CGImageGetHeight(cg);
    if (w == 0 || h == 0) return NULL;

    uint8_t *gray = (uint8_t *)malloc(w * h);
    if (!gray) return NULL;

    CGColorSpaceRef grayCS = CGColorSpaceCreateDeviceGray();
    CGContextRef ctx = CGBitmapContextCreate(gray, w, h, 8, w, grayCS,
                                             kCGImageAlphaNone);
    CGColorSpaceRelease(grayCS);
    if (!ctx) {
        free(gray);
        return NULL;
    }
    // CG 上下文原点在左下；翻转 CTM 后绘制，使缓冲行 0 对应视觉顶部，
    // 与 UIImage point 坐标系（左上原点）保持一致。
    CGContextTranslateCTM(ctx, 0, (CGFloat)h);
    CGContextScaleCTM(ctx, 1.0, -1.0);
    CGContextDrawImage(ctx, CGRectMake(0, 0, (CGFloat)w, (CGFloat)h), cg);
    CGContextRelease(ctx);

    if (outW) *outW = (int)w;
    if (outH) *outH = (int)h;
    if (outStride) *outStride = (int)w;
    return gray;
}

+ (LC2MatchResult *)resultFromMatch:(LC2Match)m screenScale:(CGFloat)scale {
    LC2MatchResult *r = [[LC2MatchResult alloc] init];
    r.score = m.score;
    r.center = CGPointMake(m.cx / scale, m.cy / scale);
    r.rect = CGRectMake(m.x / scale, m.y / scale, m.w / scale, m.h / scale);
    return r;
}

+ (LC2MatchResult *)matchTemplate:(UIImage *)tpl
                        inScreen:(UIImage *)screen
                   normalizedROI:(CGRect)roi
                       threshold:(double)threshold
                        lastBest:(LC2MatchResult **)lastBest {
    if (lastBest) *lastBest = nil;
    if (!tpl || !screen) return nil;

    int sw, sh, ss, tw, th, ts;
    uint8_t *screenGray = [self grayBufferFromImage:screen width:&sw height:&sh stride:&ss];
    uint8_t *tplGray = [self grayBufferFromImage:tpl width:&tw height:&th stride:&ts];
    if (!screenGray || !tplGray) {
        free(screenGray);
        free(tplGray);
        LC2Logf(@"识图失败：无法生成灰度缓冲");
        return nil;
    }

    CGFloat scale = screen.scale > 0 ? screen.scale : 1.0;

    int rx = 0, ry = 0, rw = 0, rh = 0;  // 0 宽高 = 全屏
    if (roi.size.width > 0.01 && roi.size.height > 0.01) {
        rx = (int)lround(roi.origin.x * sw);
        ry = (int)lround(roi.origin.y * sh);
        rw = (int)lround(roi.size.width * sw);
        rh = (int)lround(roi.size.height * sh);
    }

    LC2Match m;
    int rc = LC2MatchBest(screenGray, sw, sh, ss,
                          tplGray, tw, th, ts,
                          rx, ry, rw, rh,
                          (float)threshold, &m);

    LC2MatchResult *best = [self resultFromMatch:m screenScale:scale];
    if (lastBest) *lastBest = best;

    free(screenGray);
    free(tplGray);

    if (rc == 1) return best;
    return nil;
}

+ (UIImage *)cropImage:(UIImage *)image inRect:(CGRect)rectPoints {
    if (!image || rectPoints.size.width < 2 || rectPoints.size.height < 2) return nil;

    CGFloat scale = image.scale > 0 ? image.scale : 1.0;
    CGSize targetSize = rectPoints.size;

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.scale = scale;
    fmt.opaque = YES;

    UIGraphicsImageRenderer *renderer =
        [[UIGraphicsImageRenderer alloc] initWithSize:targetSize format:fmt];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        // UIKit 坐标系左上原点；把原图向左上偏移裁剪原点即可。
        [image drawAtPoint:CGPointMake(-rectPoints.origin.x, -rectPoints.origin.y)];
    }];
}

@end

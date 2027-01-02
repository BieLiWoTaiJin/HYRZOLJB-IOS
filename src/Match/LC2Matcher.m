//
//  LC2Matcher.m
//

#import "LC2Matcher.h"
#import "LC2MatchC.h"
#import "LC2Log.h"
#include <string.h>

@implementation LC2MatchResult
@end

static uint8_t *LC2ImageToGray(UIImage *img, int *outW, int *outH) {
    *outW = 0; *outH = 0;
    if (!img) return NULL;
    CGImageRef cg = img.CGImage;
    if (!cg) return NULL;
    size_t w = CGImageGetWidth(cg), h = CGImageGetHeight(cg);
    if (w == 0 || h == 0) return NULL;

    uint8_t *rgba = (uint8_t *)malloc(w * h * 4);
    if (!rgba) return NULL;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(rgba, w, h, 8, w * 4, cs,
                                             (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);
    if (!ctx) { free(rgba); return NULL; }

    // CGBitmapContext 自身 y 轴向上、内存首行即图像顶行，直接绘制即正向（不能再翻转）
    CGContextDrawImage(ctx, CGRectMake(0, 0, (CGFloat)w, (CGFloat)h), cg);
    CGContextRelease(ctx);

    uint8_t *gray = (uint8_t *)malloc(w * h);
    if (!gray) { free(rgba); return NULL; }
    for (size_t i = 0, n = w * h; i < n; i++) {
        CGFloat r = rgba[i*4], g = rgba[i*4+1], b = rgba[i*4+2];
        int v = (int)(0.299 * r + 0.587 * g + 0.114 * b + 0.5);
        gray[i] = (uint8_t)(v > 255 ? 255 : v);
    }
    free(rgba);

    *outW = (int)w; *outH = (int)h;
    return gray;
}

@implementation LC2Matcher

+ (LC2MatchResult *)matchInImage:(UIImage *)screen
                       templImage:(UIImage *)tpl
                        threshold:(CGFloat)threshold
                      searchRect:(CGRect)searchRect
                screenPointSize:(CGSize)screenPointSize {
    LC2MatchResult *res = [[LC2MatchResult alloc] init];
    res.found = NO;
    res.score = 0;
    if (!screen || !tpl || screen.size.width <= 0 || screen.size.height <= 0) return res;

    int sw = 0, sh = 0, tw = 0, th = 0;
    uint8_t *sg = LC2ImageToGray(screen, &sw, &sh);
    uint8_t *tg = LC2ImageToGray(tpl, &tw, &th);
    if (!sg || !tg) {
        free(sg); free(tg);
        return res;
    }

    // 模板是截图原始像素裁剪；重新加载后（imageWithData: 的 scale=1）像素尺寸即屏幕像素，按 1:1 匹配。
    // shortcut: 不支持跨分辨率设备复用模板，换设备/换截图倍率需重新框选。
    CGFloat ratio = (screenPointSize.width > 1) ? (screenPointSize.width / (CGFloat)sw)
                                                : (screen.scale > 0 ? 1.0 / screen.scale : 1.0);
    int rx = (int)floor(searchRect.origin.x / ratio);
    int ry = (int)floor(searchRect.origin.y / ratio);
    int rw = (int)floor(searchRect.size.width / ratio);
    int rh = (int)floor(searchRect.size.height / ratio);

    LC2Match m;
    memset(&m, 0, sizeof(m));
    NSTimeInterval t0 = NSProcessInfo.processInfo.systemUptime;
    int rc = LC2MatchBest(sg, sw, sh, sw, tg, tw, th, tw,
                          rx, ry, rw, rh, (float)threshold, &m);
    NSTimeInterval ms = (NSProcessInfo.processInfo.systemUptime - t0) * 1000.0;

    if (rc >= 0) {
        res.score = m.score;
        res.found = (rc == 1);
        res.rect = CGRectMake(m.x * ratio, m.y * ratio, tw * ratio, th * ratio);
        res.center = CGPointMake(CGRectGetMidX(res.rect), CGRectGetMidY(res.rect));
    }
    LC2Logf(@"[match] 屏%dx%d 模板%dx%d ROI(%d,%d %dx%d) => rc=%d 得分%.3f @(%.0f,%.0f) %.0fms",
            sw, sh, tw, th, rx, ry, rw, rh, rc, m.score,
            res.center.x, res.center.y, ms);

    free(sg);
    free(tg);
    return res;
}

@end

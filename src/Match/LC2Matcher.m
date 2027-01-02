//
//  LC2Matcher.m
//

#import "LC2Matcher.h"
#import "LC2MatchC.h"
#import "LC2Log.h"
#include <string.h>

@implementation LC2MatchResult
@end

static uint8_t *LC2ImageToGray(UIImage *img, int *outW, int *outH, CGFloat *outScale) {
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
    *outScale = (CGFloat)w / MAX(1.0, img.size.width);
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
    CGFloat sScale = 1, tScale = 1;
    uint8_t *sg = LC2ImageToGray(screen, &sw, &sh, &sScale);
    uint8_t *tg = LC2ImageToGray(tpl, &tw, &th, &tScale);
    if (!sg || !tg) {
        free(sg); free(tg);
        return res;
    }

    // 模板像素 -> 截图屏幕像素比例：模板是按 point 尺寸记录的截图区域或用户裁剪区域。
    // 模板图本身的像素密度可能和当前截图不同，这里按“目标窗口 point”尺寸对齐：
    // 模板在屏幕上的期望 point 宽 = tpl.size.width（point），换算到截图像素 = * (sw / screenPointSize.width)
    CGFloat k = (screenPointSize.width > 1) ? ((CGFloat)sw / screenPointSize.width) : sScale;
    int expectTW = MAX(8, (int)round(tpl.size.width * k));
    int expectTH = MAX(8, (int)round(tpl.size.height * k));

    uint8_t *finalT = tg;
    int ftw = tw, fth = th;
    uint8_t *scaled = NULL;

    if (abs(expectTW - tw) > 2 || abs(expectTH - th) > 2) {
        // 尺寸不一致时重采样模板到屏幕像素尺度（模板截图缩放/不同窗口像素密度情况）
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceGray();
        void *buf = malloc((size_t)expectTW * (size_t)expectTH);
        CGContextRef ctx = buf ? CGBitmapContextCreate(buf, expectTW, expectTH, 8,
                                                       (size_t)expectTW, cs, 0) : NULL;
        CGColorSpaceRelease(cs);
        if (ctx) {
            // 从原图放大到目标尺寸
            CGImageRef cg = tpl.CGImage;
            if (cg) {
                CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
                uint8_t *tmp = (uint8_t *)calloc(1, (size_t)expectTW * (size_t)expectTH * 4);
                CGContextRef c2 = tmp ? CGBitmapContextCreate(tmp, expectTW, expectTH, 8,
                                                              (size_t)expectTW * 4, rgb,
                                                              kCGImageAlphaPremultipliedLast) : NULL;
                CGColorSpaceRelease(rgb);
                if (c2) {
                    CGContextDrawImage(c2, CGRectMake(0, 0, (CGFloat)expectTW, (CGFloat)expectTH), cg);
                    CGContextRelease(c2);
                    for (int i = 0, n = expectTW * expectTH; i < n; i++) {
                        int v = (int)(0.299*tmp[i*4] + 0.587*tmp[i*4+1] + 0.114*tmp[i*4+2] + 0.5);
                        ((uint8_t *)buf)[i] = (uint8_t)(v > 255 ? 255 : v);
                    }
                    scaled = (uint8_t *)buf;
                    finalT = scaled; ftw = expectTW; fth = expectTH;
                } else {
                    free(buf);
                }
                free(tmp);
            } else {
                free(buf);
            }
        } else {
            free(buf);
        }
    }

    CGFloat ratio = (screenPointSize.width > 1) ? (screenPointSize.width / (CGFloat)sw)
                                                : (screen.scale > 0 ? 1.0 / screen.scale : 1.0);
    int rx = (int)floor(searchRect.origin.x / ratio);
    int ry = (int)floor(searchRect.origin.y / ratio);
    int rw = (int)floor(searchRect.size.width / ratio);
    int rh = (int)floor(searchRect.size.height / ratio);

    LC2Match m;
    memset(&m, 0, sizeof(m));
    NSTimeInterval t0 = NSProcessInfo.processInfo.systemUptime;
    int rc = LC2MatchBest(sg, sw, sh, sw, finalT, ftw, fth, ftw,
                          rx, ry, rw, rh, (float)threshold, &m);
    NSTimeInterval ms = (NSProcessInfo.processInfo.systemUptime - t0) * 1000.0;

    if (rc >= 0) {
        res.score = m.score;
        res.found = (rc == 1);
        res.rect = CGRectMake(m.x * ratio, m.y * ratio, ftw * ratio, fth * ratio);
        res.center = CGPointMake(CGRectGetMidX(res.rect), CGRectGetMidY(res.rect));
    }
    LC2Logf(@"[match] 屏%dx%d 模板%dx%d(用%dx%d) ROI(%d,%d %dx%d) => rc=%d 得分%.3f @(%.0f,%.0f) %.0fms",
            sw, sh, tw, th, ftw, fth, rx, ry, rw, rh, rc, m.score,
            res.center.x, res.center.y, ms);

    free(sg);
    free(tg);
    free(scaled);
    return res;
}

@end

//
//  LC2MatchC.c
//

#include "LC2MatchC.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

int LC2DownsampleGray(const uint8_t *src, int w, int h, int stride, int factor,
                      uint8_t **dst, int *outW, int *outH, int *outStride) {
    if (!src || !dst || !outW || !outH || !outStride) return -1;
    if (w <= 0 || h <= 0 || stride < w || factor < 1) return -1;
    if (w % factor != 0 || h % factor != 0) {
        // 非整除时按向上取整输出尺寸，边缘按有效像素数平均。
    }
    int ow = (w + factor - 1) / factor;
    int oh = (h + factor - 1) / factor;
    uint8_t *buf = (uint8_t *)malloc((size_t)ow * (size_t)oh);
    if (!buf) return -1;

    for (int y = 0; y < oh; y++) {
        int y0 = y * factor, y1 = y0 + factor;
        if (y1 > h) y1 = h;
        for (int x = 0; x < ow; x++) {
            int x0 = x * factor, x1 = x0 + factor;
            if (x1 > w) x1 = w;
            long sum = 0, cnt = 0;
            for (int yy = y0; yy < y1; yy++) {
                const uint8_t *row = src + (size_t)yy * (size_t)stride + x0;
                for (int xx = 0; xx < x1 - x0; xx++) sum += row[xx];
                cnt += (x1 - x0);
            }
            buf[(size_t)y * (size_t)ow + (size_t)x] =
                cnt > 0 ? (uint8_t)(sum / cnt) : 0;
        }
    }
    *dst = buf;
    *outW = ow;
    *outH = oh;
    *outStride = ow;
    return 0;
}

typedef struct {
    int idx;
    float score;
} LC2Cand;

static int cmp_cand_desc(const void *a, const void *b) {
    float sa = ((const LC2Cand *)a)->score;
    float sb = ((const LC2Cand *)b)->score;
    return (sa < sb) ? 1 : (sa > sb) ? -1 : 0;
}

// 单尺度精确 NCC，返回 score，同时检查数值稳定性。
static float ncc_at(const uint8_t *img, int istride, int x, int y,
                    const uint8_t *tpl, int tstride, int tw, int th) {
    const size_t n = (size_t)tw * (size_t)th;
    double sumT = 0.0, sumT2 = 0.0, sumI = 0.0, sumI2 = 0.0, sumTI = 0.0;
    for (int j = 0; j < th; j++) {
        const uint8_t *tr = tpl + (size_t)j * (size_t)tstride;
        const uint8_t *ir = img + (size_t)(y + j) * (size_t)istride + x;
        for (int i = 0; i < tw; i++) {
            double tv = tr[i], iv = ir[i];
            sumT += tv; sumI += iv;
            sumT2 += tv * tv; sumI2 += iv * iv;
            sumTI += tv * iv;
        }
    }
    double num = sumTI - sumT * sumI / (double)n;
    double denT = sumT2 - sumT * sumT / (double)n;
    double denI = sumI2 - sumI * sumI / (double)n;
    double den = sqrt(denT * denI);
    if (den < 1e-9) {
        // 模板接近纯色：退化为平均亮度差匹配
        return (fabs(sumT - sumI) / (double)n < 6.0) ? 0.85f : 0.0f;
    }
    return (float)(num / den);
}

static int find_at_scale(const uint8_t *img, int iw, int ih, int is,
                         const uint8_t *tpl, int tw, int th, int ts,
                         int rx, int ry, int rw, int rh,
                         float minScore, int step, int maxKeep,
                         LC2Match **outArr, int *outCount, int *outBestIdx,
                         float *outBestScore) {
    *outArr = NULL; *outCount = 0;
    if (tw > iw || th > ih) return -1;

    // ROI 约束：匹配窗口必须完整落在 [rx,rx+rw] x [ry,ry+rh] 内
    if (rw <= 0 || rh <= 0 || rx < 0 || ry < 0 || rx + rw > iw || ry + rh > ih) {
        if (rw <= 0 || rh <= 0) {
            rx = 0; ry = 0; rw = iw; rh = ih;
        } else {
            if (rx < 0) rx = 0;
            if (ry < 0) ry = 0;
            if (rx > iw - 1) rx = iw - 1;
            if (ry > ih - 1) ry = ih - 1;
            rw = iw - rx; rh = ih - ry;
        }
    }
    int minX = rx, maxX = rx + rw - tw;
    int minY = ry, maxY = ry + rh - th;
    if (maxX < minX || maxY < minY) return -1;

    LC2Cand *cands = (LC2Cand *)malloc(sizeof(LC2Cand) * (size_t)(maxKeep > 64 ? maxKeep : 64));
    if (!cands) return -1;
    int count = 0, cap = (maxKeep > 64 ? maxKeep : 64);

    for (int y = minY; y <= maxY; y += step) {
        for (int x = minX; x <= maxX; x += step) {
            float s = ncc_at(img, is, x, y, tpl, ts, tw, th);
            if (s < minScore) continue;
            if (count >= cap) {
                // 扩容（不丢失更优候选）
                int ncap = cap * 2;
                LC2Cand *nc = (LC2Cand *)realloc(cands, sizeof(LC2Cand) * (size_t)ncap);
                if (!nc) break;
                cands = nc; cap = ncap;
            }
            cands[count].idx = y * iw + x; // 暂存坐标索引（iw 已知）
            cands[count].score = s;
            count++;
        }
    }

    // 同时记录精确最佳（覆盖 maxX/maxY 边界）
    LC2Match best = {minX, minY, minX + tw / 2, minY + th / 2, -2.0f};
    float bs = -2.0f;
    if (count > 0) {
        qsort(cands, (size_t)count, sizeof(LC2Cand), cmp_cand_desc);
        bs = cands[0].score;
        int bi = cands[0].idx;
        best.x = bi % iw; best.y = bi / iw;
        best.cx = best.x + tw / 2; best.cy = best.y + th / 2;
        best.score = bs;
    } else {
        // 没有超过 minScore 的候选时，在网格里找最高分，保证 out 有意义
        for (int y = minY; y <= maxY; y += step) {
            for (int x = minX; x <= maxX; x += step) {
                float s = ncc_at(img, is, x, y, tpl, ts, tw, th);
                if (s > bs) {
                    bs = s;
                    best.x = x; best.y = y; best.cx = x + tw / 2; best.cy = y + th / 2; best.score = s;
                }
            }
        }
        if (bs == -2.0f) {
            float s = ncc_at(img, is, minX, minY, tpl, ts, tw, th);
            best.score = s; bs = s;
        }
    }

    int n = (count < maxKeep) ? count : maxKeep;
    LC2Match *arr = n > 0 ? (LC2Match *)malloc(sizeof(LC2Match) * (size_t)n) : NULL;
    for (int i = 0; i < n; i++) {
        int bi = cands[i].idx;
        arr[i].x = bi % iw; arr[i].y = bi / iw;
        arr[i].cx = arr[i].x + tw / 2; arr[i].cy = arr[i].y + th / 2;
        arr[i].score = cands[i].score;
    }
    free(cands);

    // 若 n>0，确保 arr[0] 就是全局最佳（粗网格最高点），精修后可能更新
    *outArr = arr;
    *outCount = n;
    *outBestIdx = -1; // 精修在外层做
    *outBestScore = bs;
    return n;
}

int LC2MatchBest(const uint8_t *screen, int sw, int sh, int sstride,
                 const uint8_t *tpl, int tw, int th, int tstride,
                 int rx, int ry, int rw, int rh,
                 float threshold, LC2Match *out) {
    LC2Match empty = {0, 0, 0, 0, 0.0f};
    if (out) *out = empty;
    if (!screen || !tpl || sw <= 0 || sh <= 0 || tw <= 0 || th <= 0) return -1;
    if (sstride < sw || tstride < tw) return -1;
    if (tw > sw || th > sh) return -1;

    // 小图或模板较大时直接原尺度搜索，保证小图精度
    if (sw <= 384 || tw < 24 || th < 24) {
        LC2Match *cands = NULL; int n = 0, bi = -1; float bs = 0;
        int rc = find_at_scale(screen, sw, sh, sstride, tpl, tw, th, tstride,
                               rx, ry, rw, rh, threshold - 0.15f, 1, 64,
                               &cands, &n, &bi, &bs);
        if (rc < 0) return -1;

        LC2Match best = {0, 0, 0, 0, -2.0f};
        int found = 0;
        if (n > 0) {
            for (int i = 0; i < n; i++) {
                if (cands[i].score > best.score) best = cands[i];
            }
            found = (best.score >= threshold) ? 1 : 0;
            // 最高候选若低于阈值，仍给出全局最高分（find_at_scale 的 best 可能高于 cands 已筛）
        } else {
            // 重新扫一遍找最高分（不受 threshold 过滤）
            float minx = 1e9f;
            (void)minx;
            int maxX = sw - tw, maxY = sh - th;
            if (rw > 0 && rh > 0 && rx >= 0 && ry >= 0 && rx + rw <= sw && ry + rh <= sh) {
                maxX = rx + rw - tw;
                int mxY = ry + rh - th;
                if (maxY > mxY) maxY = mxY;
            }
            best.x = 0; best.y = 0; best.cx = tw / 2; best.cy = th / 2; best.score = -2.0f;
            for (int y = (ry > 0 ? ry : 0); y <= maxY; y++) {
                for (int x = (rx > 0 ? rx : 0); x <= maxX; x++) {
                    float s = ncc_at(screen, sstride, x, y, tpl, tstride, tw, th);
                    if (s > best.score) {
                        best.score = s; best.x = x; best.y = y;
                        best.cx = x + tw / 2; best.cy = y + th / 2;
                    }
                }
            }
            found = (best.score >= threshold) ? 1 : 0;
        }
        free(cands);
        if (out) *out = best;
        return found ? 1 : 0;
    }

    // 大图：factor 2 降采样粗搜 + 原图邻域精修
    const int factor = 2;
    uint8_t *ds = NULL, *dt = NULL;
    int dw = 0, dh = 0, dsStride = 0, tdw = 0, tdh = 0, dtStride = 0;
    if (LC2DownsampleGray(screen, sw, sh, sstride, factor, &ds, &dw, &dh, &dsStride) != 0) return -1;
    if (LC2DownsampleGray(tpl, tw, th, tstride, factor, &dt, &tdw, &tdh, &dtStride) != 0) {
        free(ds); return -1;
    }

    LC2Match *cands = NULL; int n = 0, bi = -1; float bs = 0;
    find_at_scale(ds, dw, dh, dsStride, dt, tdw, tdh, dtStride,
                  rx / factor, ry / factor, rw > 0 ? rw / factor : 0, rh > 0 ? rh / factor : 0,
                  threshold - 0.16f, 2, 48, &cands, &n, &bi, &bs);

    LC2Match best = {0, 0, 0, 0, -2.0f};
    int found = 0;

    if (n > 0) {
        for (int i = 0; i < n; i++) {
            int gx = cands[i].x * factor, gy = cands[i].y * factor;
            for (int dy = -factor * 2; dy <= factor * 2; dy += 1) {
                for (int dx = -factor * 2; dx <= factor * 2; dx += 1) {
                    int x = gx + dx, y = gy + dy;
                    if (x < 0 || y < 0 || x + tw > sw || y + th > sh) continue;
                    // 保证精修窗口不越出有效 ROI
                    if (rw > 0 && rh > 0 && (x < rx || y < ry || x + tw > rx + rw || y + th > ry + rh)) continue;
                    float s = ncc_at(screen, sstride, x, y, tpl, tstride, tw, th);
                    if (s > best.score) {
                        best.score = s; best.x = x; best.y = y;
                        best.cx = x + tw / 2; best.cy = y + th / 2;
                    }
                }
            }
        }
        found = (best.score >= threshold) ? 1 : 0;
    }

    if (!found) {
        // 原尺度兜底搜索（ROI 内）
        int minX = 0, minY = 0, maxX = sw - tw, maxY = sh - th;
        if (rw > 0 && rh > 0) {
            minX = (rx > 0) ? rx : 0;
            minY = (ry > 0) ? ry : 0;
            if (rx + rw <= sw) maxX = rx + rw - tw;
            if (ry + rh <= sh) maxY = ry + rh - th;
        }
        if (maxX >= minX && maxY >= minY) {
            LC2Match fallback = {minX, minY, minX + tw / 2, minY + th / 2, -2.0f};
            int step = (sw > 1500) ? 3 : 2;
            for (int y = minY; y <= maxY; y += step) {
                for (int x = minX; x <= maxX; x += step) {
                    float s = ncc_at(screen, sstride, x, y, tpl, tstride, tw, th);
                    if (s >= threshold) {
                        // 局部精修
                        for (int dy = -step; dy <= step; dy++) {
                            int yy = y + dy;
                            if (yy < minY || yy > maxY) continue;
                            for (int dx = -step; dx <= step; dx++) {
                                int xx = x + dx;
                                if (xx < minX || xx > maxX) continue;
                                float ss = ncc_at(screen, sstride, xx, yy, tpl, tstride, tw, th);
                                if (ss > fallback.score) {
                                    fallback.score = ss; fallback.x = xx; fallback.y = yy;
                                    fallback.cx = xx + tw / 2; fallback.cy = yy + th / 2;
                                }
                            }
                        }
                        if (fallback.score > best.score) best = fallback;
                    } else if (best.score < 0.0f && s > best.score) {
                        best.score = s; best.x = x; best.y = y;
                        best.cx = x + tw / 2; best.cy = y + th / 2;
                    }
                }
            }
            if (best.score >= threshold) found = 1;
        }
    }

    free(ds); free(dt); free(cands);
    if (out) *out = best;
    return found ? 1 : 0;
}

//
//  LC2MatchC.c
//

#include "LC2MatchC.h"

#include <math.h>
#include <stdlib.h>
#include <string.h>

// ---------------------------------------------------------------------------
// 降采样（区域平均）
// ---------------------------------------------------------------------------
int LC2DownsampleGray(const uint8_t *src, int w, int h, int stride,
                      int factor, uint8_t **outData,
                      int *outW, int *outH, int *outStride) {
    if (!src || w <= 0 || h <= 0 || stride < w || factor < 1 || !outData) return -1;
    if (factor == 1) {
        // 直接拷贝成紧凑布局。
        uint8_t *dst = (uint8_t *)malloc((size_t)w * h);
        if (!dst) return -2;
        for (int y = 0; y < h; y++) memcpy(dst + (size_t)y * w, src + (size_t)y * stride, w);
        *outData = dst;
        if (outW) *outW = w;
        if (outH) *outH = h;
        if (outStride) *outStride = w;
        return 0;
    }

    int ow = w / factor;
    int oh = h / factor;
    if (ow < 2 || oh < 2) return -3;
    uint8_t *dst = (uint8_t *)malloc((size_t)ow * oh);
    if (!dst) return -2;

    for (int y = 0; y < oh; y++) {
        for (int x = 0; x < ow; x++) {
            int sum = 0, cnt = 0;
            int y0 = y * factor, x0 = x * factor;
            int y1 = y0 + factor, x1 = x0 + factor;
            if (y1 > h) y1 = h;
            if (x1 > w) x1 = w;
            for (int yy = y0; yy < y1; yy++) {
                const uint8_t *row = src + (size_t)yy * stride;
                for (int xx = x0; xx < x1; xx++) {
                    sum += row[xx];
                    cnt++;
                }
            }
            dst[(size_t)y * ow + x] = (uint8_t)(cnt ? (sum / cnt) : 0);
        }
    }
    *outData = dst;
    if (outW) *outW = ow;
    if (outH) *outH = oh;
    if (outStride) *outStride = ow;
    return 0;
}

// ---------------------------------------------------------------------------
// NCC（归一化互相关）。单次遍历模板像素，同时累加窗口统计量。
// 对亮度的线性变化（a*x+b）不变，适合截图亮度/对比度轻微变化的场景。
// ---------------------------------------------------------------------------
static float nccAt(const uint8_t *s, int sstride,
                   const uint8_t *t, int tstride,
                   int tw, int th, int ox, int oy,
                   double tSum, double tSum2) {
    const double n = (double)tw * th;
    const double tVar = tSum2 - (tSum * tSum) / n;
    if (tVar <= 1e-6) return -1.0f;  // 无纹理模板（纯色），NCC 无定义

    double sumI = 0.0, sumI2 = 0.0, sumIT = 0.0;
    for (int j = 0; j < th; j++) {
        const uint8_t *srow = s + (size_t)(oy + j) * sstride + ox;
        const uint8_t *trow = t + (size_t)j * tstride;
        for (int i = 0; i < tw; i++) {
            double iv = srow[i];
            double tv = trow[i];
            sumI  += iv;
            sumI2 += iv * iv;
            sumIT += iv * tv;
        }
    }
    double iVar = sumI2 - (sumI * sumI) / n;
    if (iVar <= 1e-6) return -1.0f;  // 候选窗口无纹理

    double cov = sumIT - (sumI * tSum) / n;
    double ncc = cov / sqrt(iVar * tVar);
    if (ncc > 1.0) ncc = 1.0;
    if (ncc < -1.0) ncc = -1.0;
    return (float)ncc;
}

static void grayStats(const uint8_t *p, int w, int h, int stride,
                      double *outSum, double *outSum2) {
    double s = 0.0, s2 = 0.0;
    for (int j = 0; j < h; j++) {
        const uint8_t *row = p + (size_t)j * stride;
        for (int i = 0; i < w; i++) {
            double v = row[i];
            s += v;
            s2 += v * v;
        }
    }
    if (outSum) *outSum = s;
    if (outSum2) *outSum2 = s2;
}

// ---------------------------------------------------------------------------
// 粗扫候选：在降采样图上做步长 2 的 NCC，空间非极大值保留若干候选。
// ---------------------------------------------------------------------------
#define LC2_MAX_CAND 8

typedef struct {
    int x, y;
    float score;
} Cand;

static void candOffer(Cand *c, int *n, int x, int y, float score, int suppress) {
    // 若靠近已有候选，保留分数更高者。
    for (int i = 0; i < *n; i++) {
        int dx = c[i].x - x, dy = c[i].y - y;
        if (dx * dx + dy * dy <= suppress * suppress) {
            if (score > c[i].score) { c[i].x = x; c[i].y = y; c[i].score = score; }
            return;
        }
    }
    if (*n < LC2_MAX_CAND) {
        c[*n].x = x; c[*n].y = y; c[*n].score = score;
        (*n)++;
        return;
    }
    // 候选已满：替换分数最低者。
    int worst = 0;
    for (int i = 1; i < *n; i++) if (c[i].score < c[worst].score) worst = i;
    if (score > c[worst].score) { c[worst].x = x; c[worst].y = y; c[worst].score = score; }
}

int LC2MatchBest(const uint8_t *screen, int sw, int sh, int sstride,
                 const uint8_t *tpl, int tw, int th, int tstride,
                 int roiX, int roiY, int roiW, int roiH,
                 float threshold, LC2Match *out) {
    if (out) memset(out, 0, sizeof(*out));
    if (!screen || !tpl || sw <= 0 || sh <= 0 || tw <= 0 || th <= 0 ||
        sstride < sw || tstride < tw) {
        return -1;
    }
    if (tw > sw || th > sh) return -1;

    double tSum = 0.0, tSum2 = 0.0;
    grayStats(tpl, tw, th, tstride, &tSum, &tSum2);

    // ROI 裁剪与合法性处理。
    int rx = roiX, ry = roiY, rw = roiW, rh = roiH;
    if (rw <= 0 || rh <= 0) { rx = 0; ry = 0; rw = sw; rh = sh; }
    if (rx < 0) { rw += rx; rx = 0; }
    if (ry < 0) { rh += ry; ry = 0; }
    if (rx + rw > sw) rw = sw - rx;
    if (ry + rh > sh) rh = sh - ry;
    if (rw < tw || rh < th) {
        // ROI 比模板还小：退回全屏，避免配置失误导致永远找不到。
        rx = 0; ry = 0; rw = sw; rh = sh;
    }

    // ---- 1) 决定降采样倍数：粗图宽约 180，同时保证模板粗尺寸 >= 8 ----
    int factor = (sw + 179) / 180;
    if (factor < 1) factor = 1;
    int fByTpl = (tw < th ? tw : th) / 8;
    if (fByTpl >= 1 && factor > fByTpl) factor = fByTpl;
    if (factor < 1) factor = 1;

    uint8_t *cs = NULL, *ct = NULL;
    int cw, ch, cstride, ctw, cth, ctstride;
    int borrowed = 0;
    int rc = LC2DownsampleGray(screen, sw, sh, sstride, factor, &cs, &cw, &ch, &cstride);
    int rt = LC2DownsampleGray(tpl, tw, th, tstride, factor, &ct, &ctw, &cth, &ctstride);
    if (rc != 0 || rt != 0 || ctw >= cw || cth >= ch) {
        // 降采样不可用：直接在全分辨率粗扫。
        free(cs); free(ct);
        factor = 1;
        cw = sw; ch = sh; cstride = sstride;
        ctw = tw; cth = th; ctstride = tstride;
        cs = (uint8_t *)screen;
        ct = (uint8_t *)tpl;
        borrowed = 1;
    }

    double ctSum = 0.0, ctSum2 = 0.0;
    grayStats(ct, ctw, cth, ctstride, &ctSum, &ctSum2);

    // ROI 映射到粗图坐标。
    int crx = rx / factor, cry = ry / factor;
    int crx1 = (rx + rw) / factor, cry1 = (ry + rh) / factor;
    int xMax = crx1 - ctw, yMax = cry1 - cth;
    if (xMax < crx) xMax = crx;
    if (yMax < cry) yMax = cry;

    Cand cands[LC2_MAX_CAND];
    int nCand = 0;
    int suppress = (ctw < cth ? ctw : cth) / 2;
    if (suppress < 4) suppress = 4;

    // 步长必须为 1：降采样块网格与模板裁剪起点不一定同相，步长 2 可能恰好
    // 跳过对齐位置（合成噪声图上会导致粗扫丢失目标）。粗图很小，全步长可接受。
    const int step = 1;
    for (int y = cry; y <= yMax; y += step) {
        for (int x = crx; x <= xMax; x += step) {
            float s = nccAt(cs, cstride, ct, ctstride, ctw, cth, x, y, ctSum, ctSum2);
            candOffer(cands, &nCand, x, y, s, suppress);
        }
    }

    if (!borrowed) { free(cs); free(ct); }

    if (nCand == 0) return -1;

    // ---- 2) 候选邻域全分辨率 NCC 精修 ----
    int radius = factor * 2 + 2;
    float bestScore = -2.0f;
    int bestX = 0, bestY = 0;

    for (int c = 0; c < nCand; c++) {
        int gx = cands[c].x * factor;
        int gy = cands[c].y * factor;
        int x0 = gx - radius, x1 = gx + radius;
        int y0 = gy - radius, y1 = gy + radius;
        // 搜索的是模板左上角，必须落在 ROI 与屏幕合法范围内。
        if (x0 < rx) x0 = rx;
        if (y0 < ry) y0 = ry;
        if (x1 > rx + rw - tw) x1 = rx + rw - tw;
        if (y1 > ry + rh - th) y1 = ry + rh - th;
        if (x0 > x1 || y0 > y1) {
            // 候选点本身越界时，至少评估裁剪后的映射点。
            x0 = x1 = gx;
            y0 = y1 = gy;
            if (x0 < rx) x0 = rx;
            if (y0 < ry) y0 = ry;
            if (x0 > rx + rw - tw) x0 = rx + rw - tw;
            if (y0 > ry + rh - th) y0 = ry + rh - th;
        }
        for (int y = y0; y <= y1; y++) {
            for (int x = x0; x <= x1; x++) {
                float s = nccAt(screen, sstride, tpl, tstride, tw, th, x, y, tSum, tSum2);
                if (s > bestScore) {
                    bestScore = s;
                    bestX = x;
                    bestY = y;
                }
            }
        }
    }

    if (out) {
        out->x = bestX;
        out->y = bestY;
        out->w = tw;
        out->h = th;
        out->cx = bestX + tw / 2;
        out->cy = bestY + th / 2;
        out->score = bestScore;
    }
    return bestScore >= threshold ? 1 : 0;
}

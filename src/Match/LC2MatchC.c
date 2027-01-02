//
//  LC2MatchC.c
//  灰度模板匹配：积分图 NCC + 图像金字塔粗到细搜索。
//  图像统计量（ΣI、ΣI²）由积分图 O(1) 取得，每个位置只做一次模板互相关，
//  整次搜索工作量有上限（大图不再退化为全分辨率穷举）。
//

#include "LC2MatchC.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

#define LC2_MAX_CAND 20

int LC2DownsampleGray(const uint8_t *src, int w, int h, int stride, int factor,
                      uint8_t **dst, int *outW, int *outH, int *outStride) {
    if (!src || !dst || !outW || !outH || !outStride) return -1;
    if (w <= 0 || h <= 0 || stride < w || factor < 1) return -1;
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

// 模板降采样：只取完整块（floor），使粗层坐标 x 严格对应原图 [x*f, (x+1)*f)。
static uint8_t *LC2DownsampleFloor(const uint8_t *src, int w, int h, int stride, int factor,
                                   int *outW, int *outH) {
    int ow = w / factor, oh = h / factor;
    if (ow < 1) ow = 1;
    if (oh < 1) oh = 1;
    uint8_t *buf = (uint8_t *)malloc((size_t)ow * (size_t)oh);
    if (!buf) return NULL;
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
            buf[(size_t)y * (size_t)ow + (size_t)x] = cnt > 0 ? (uint8_t)(sum / cnt) : 0;
        }
    }
    *outW = ow;
    *outH = oh;
    return buf;
}

// 生成去均值模板（float），并返回模板方差/均值。
static float *LC2CenterTpl(const uint8_t *tpl, int tw, int th, int stride,
                           double *outVar, double *outMean) {
    int n = tw * th;
    double sum = 0, sum2 = 0;
    for (int y = 0; y < th; y++) {
        const uint8_t *r = tpl + (size_t)y * (size_t)stride;
        for (int x = 0; x < tw; x++) {
            double v = r[x];
            sum += v;
            sum2 += v * v;
        }
    }
    double mean = sum / (double)n;
    double var = sum2 - sum * sum / (double)n;
    if (var < 0) var = 0;
    float *tc = (float *)malloc(sizeof(float) * (size_t)n);
    if (!tc) return NULL;
    for (int y = 0; y < th; y++) {
        const uint8_t *r = tpl + (size_t)y * (size_t)stride;
        float *o = tc + (size_t)y * (size_t)tw;
        for (int x = 0; x < tw; x++) o[x] = (float)((double)r[x] - mean);
    }
    *outVar = var;
    *outMean = mean;
    return tc;
}

static inline float LC2ClampScore(double s) {
    if (s > 1.0) return 1.0f;
    if (s < -1.0) return -1.0f;
    return (float)s;
}

static int LC2BuildIntegral(const uint8_t *img, int w, int h, int stride,
                            uint32_t **outS, uint64_t **outS2) {
    int ws = w + 1;
    size_t cells = (size_t)ws * (size_t)(h + 1);
    uint32_t *s = (uint32_t *)calloc(cells, sizeof(uint32_t));
    uint64_t *s2 = (uint64_t *)calloc(cells, sizeof(uint64_t));
    if (!s || !s2) { free(s); free(s2); return -1; }
    for (int y = 0; y < h; y++) {
        uint32_t rs = 0;
        uint64_t rs2 = 0;
        const uint8_t *row = img + (size_t)y * (size_t)stride;
        const uint32_t *prev = s + (size_t)y * (size_t)ws;
        uint32_t *cur = s + (size_t)(y + 1) * (size_t)ws;
        const uint64_t *prev2 = s2 + (size_t)y * (size_t)ws;
        uint64_t *cur2 = s2 + (size_t)(y + 1) * (size_t)ws;
        for (int x = 0; x < w; x++) {
            uint32_t v = row[x];
            rs += v;
            rs2 += (uint64_t)v * (uint64_t)v;
            cur[x + 1] = prev[x + 1] + rs;
            cur2[x + 1] = prev2[x + 1] + rs2;
        }
    }
    *outS = s;
    *outS2 = s2;
    return 0;
}

// 积分图版 NCC：图像均值/方差 O(1)，仅互相关需要遍历模板像素。
static float LC2NccIntegral(const uint8_t *img, int istride, int x, int y,
                            const float *tc, int tw, int th,
                            double tVar, double tMean, double invN,
                            const uint32_t *iis, const uint64_t *iis2, int isw) {
    int x1 = x + tw, y1 = y + th;
    uint32_t sI = iis[(size_t)y1 * (size_t)isw + x1] - iis[(size_t)y * (size_t)isw + x1]
                - iis[(size_t)y1 * (size_t)isw + x] + iis[(size_t)y * (size_t)isw + x];
    if (tVar < 1e-6) {
        // 纯色模板：退化为平均亮度差
        double d = fabs((double)sI * invN - tMean);
        double sc = 1.0 - d / 32.0;
        return (float)(sc < 0 ? 0 : sc > 1 ? 1 : sc);
    }
    uint64_t sI2 = iis2[(size_t)y1 * (size_t)isw + x1] - iis2[(size_t)y * (size_t)isw + x1]
                 - iis2[(size_t)y1 * (size_t)isw + x] + iis2[(size_t)y * (size_t)isw + x];
    double varI = (double)sI2 - (double)sI * (double)sI * invN;
    if (varI < 1e-3) return 0.0f;
    float cross = 0.0f;
    for (int j = 0; j < th; j++) {
        const uint8_t *ir = img + (size_t)(y + j) * (size_t)istride + x;
        const float *tr = tc + (size_t)j * (size_t)tw;
        for (int i = 0; i < tw; i++) cross += ir[i] * tr[i];
    }
    return LC2ClampScore((double)cross / sqrt(tVar * varI));
}

// 非积分图版 NCC（原分辨率精修用，只评估少量位置）。
static float LC2NccDirect(const uint8_t *img, int istride, int x, int y,
                          const float *tc, int tw, int th,
                          double tVar, double tMean, double invN) {
    double sI = 0, sI2 = 0, cross = 0;
    if (tVar < 1e-6) {
        for (int j = 0; j < th; j++) {
            const uint8_t *ir = img + (size_t)(y + j) * (size_t)istride + x;
            for (int i = 0; i < tw; i++) sI += ir[i];
        }
        double d = fabs(sI * invN - tMean);
        double sc = 1.0 - d / 32.0;
        return (float)(sc < 0 ? 0 : sc > 1 ? 1 : sc);
    }
    for (int j = 0; j < th; j++) {
        const uint8_t *ir = img + (size_t)(y + j) * (size_t)istride + x;
        const float *tr = tc + (size_t)j * (size_t)tw;
        for (int i = 0; i < tw; i++) {
            double v = ir[i];
            sI += v;
            sI2 += v * v;
            cross += v * tr[i];
        }
    }
    double varI = sI2 - sI * sI * invN;
    if (varI < 1e-3) return 0.0f;
    return LC2ClampScore(cross / sqrt(tVar * varI));
}

typedef struct {
    int f, w, h;
    uint8_t *img;
    int tw, th;
    float *tc;
    double tVar, tMean, invN;
    uint32_t *iis;
    uint64_t *iis2;
    int isw;
} LC2Level;

typedef struct {
    int x, y;
    float score;
} LC2Pt;

static void LC2LevelFree(LC2Level *L) {
    free(L->img);
    free(L->tc);
    free(L->iis);
    free(L->iis2);
    memset(L, 0, sizeof(*L));
}

static int LC2LevelInit(LC2Level *L, const uint8_t *screen, int sw, int sh, int sstride,
                        const uint8_t *tpl, int tw0, int th0, int tstride, int f) {
    memset(L, 0, sizeof(*L));
    L->f = f;
    uint8_t *ds = NULL;
    int dw = 0, dh = 0, dsStride = 0;
    if (LC2DownsampleGray(screen, sw, sh, sstride, f, &ds, &dw, &dh, &dsStride) != 0) return -1;
    L->img = ds;
    L->w = dw;
    L->h = dh;
    int ltw = 0, lth = 0;
    uint8_t *lt = LC2DownsampleFloor(tpl, tw0, th0, tstride, f, &ltw, &lth);
    if (!lt) { LC2LevelFree(L); return -1; }
    L->tw = ltw;
    L->th = lth;
    L->tc = LC2CenterTpl(lt, ltw, lth, ltw, &L->tVar, &L->tMean);
    free(lt);
    if (!L->tc) { LC2LevelFree(L); return -1; }
    L->invN = 1.0 / ((double)ltw * (double)lth);
    if (LC2BuildIntegral(L->img, L->w, L->h, dsStride, &L->iis, &L->iis2) != 0) {
        LC2LevelFree(L);
        return -1;
    }
    L->isw = L->w + 1;
    return 0;
}

// 粗层扫描：找出得分最高的若干互不重叠候选（NMS）。
static int LC2ScanCoarse(const LC2Level *L, int minX, int maxX, int minY, int maxY,
                         LC2Pt *cands, int maxCand, int nmsR) {
    int n = 0;
    float floorScore = -2.0f;
    for (int y = minY; y <= maxY; y++) {
        for (int x = minX; x <= maxX; x++) {
            float sc = LC2NccIntegral(L->img, L->w, x, y, L->tc, L->tw, L->th,
                                      L->tVar, L->tMean, L->invN, L->iis, L->iis2, L->isw);
            if (n == maxCand && sc <= floorScore) continue;
            int hit = -1;
            for (int i = 0; i < n; i++) {
                if (cands[i].x - x >= -nmsR && cands[i].x - x <= nmsR &&
                    cands[i].y - y >= -nmsR && cands[i].y - y <= nmsR) {
                    hit = i;
                    break;
                }
            }
            if (hit >= 0) {
                if (sc > cands[hit].score) {
                    cands[hit].x = x;
                    cands[hit].y = y;
                    cands[hit].score = sc;
                }
            } else if (n < maxCand) {
                cands[n].x = x;
                cands[n].y = y;
                cands[n].score = sc;
                n++;
            } else {
                int lo = 0;
                for (int i = 1; i < n; i++) if (cands[i].score < cands[lo].score) lo = i;
                if (sc > cands[lo].score) {
                    cands[lo].x = x;
                    cands[lo].y = y;
                    cands[lo].score = sc;
                }
            }
            if (n == maxCand) {
                floorScore = cands[0].score;
                for (int i = 1; i < n; i++) if (cands[i].score < floorScore) floorScore = cands[i].score;
            }
        }
    }
    // 按得分降序
    for (int i = 1; i < n; i++) {
        LC2Pt v = cands[i];
        int j = i - 1;
        while (j >= 0 && cands[j].score < v.score) {
            cands[j + 1] = cands[j];
            j--;
        }
        cands[j + 1] = v;
    }
    return n;
}

// 候选逐层细化到原分辨率：每一层只在上一层的 2 倍坐标 ±2 范围内搜索。
static void LC2RefineCandidate(const LC2Level *levels, int nlev, int startIdx,
                               const uint8_t *screen, int sstride,
                               const float *tcFull, int tw0, int th0,
                               double tVarFull, double tMeanFull, double invNFull,
                               int minX, int minY, int maxX, int maxY,
                               int startX, int startY,
                               float *bestScore, int *bestX, int *bestY) {
    int px = startX, py = startY;
    for (int li = startIdx + 1; li < nlev; li++) {
        const LC2Level *L = &levels[li];
        int ex = px * 2, ey = py * 2;
        int limX = L->w - L->tw, limY = L->h - L->th;
        int loX = ex - 2, hiX = ex + 2, loY = ey - 2, hiY = ey + 2;
        if (loX < 0) loX = 0;
        if (loY < 0) loY = 0;
        if (hiX > limX) hiX = limX;
        if (hiY > limY) hiY = limY;
        if (loX > hiX) { int t = ex < 0 ? 0 : (ex > limX ? limX : ex); loX = hiX = t; }
        if (loY > hiY) { int t = ey < 0 ? 0 : (ey > limY ? limY : ey); loY = hiY = t; }
        float bs = -2.0f;
        int bx = loX, by = loY;
        for (int yy = loY; yy <= hiY; yy++) {
            for (int xx = loX; xx <= hiX; xx++) {
                float sc = LC2NccIntegral(L->img, L->w, xx, yy, L->tc, L->tw, L->th,
                                          L->tVar, L->tMean, L->invN, L->iis, L->iis2, L->isw);
                if (sc > bs) { bs = sc; bx = xx; by = yy; }
            }
        }
        px = bx;
        py = by;
    }
    // 原分辨率 ±2 精修（限制在 ROI 内）
    int ex = px * 2, ey = py * 2;
    int loX = ex - 2, hiX = ex + 2, loY = ey - 2, hiY = ey + 2;
    if (loX < minX) loX = minX;
    if (loY < minY) loY = minY;
    if (hiX > maxX) hiX = maxX;
    if (hiY > maxY) hiY = maxY;
    if (loX > hiX) { int t = ex < minX ? minX : (ex > maxX ? maxX : ex); loX = hiX = t; }
    if (loY > hiY) { int t = ey < minY ? minY : (ey > maxY ? maxY : ey); loY = hiY = t; }
    float bs = -2.0f;
    int bx = loX, by = loY;
    for (int yy = loY; yy <= hiY; yy++) {
        for (int xx = loX; xx <= hiX; xx++) {
            float sc = LC2NccDirect(screen, sstride, xx, yy, tcFull, tw0, th0,
                                    tVarFull, tMeanFull, invNFull);
            if (sc > bs) { bs = sc; bx = xx; by = yy; }
        }
    }
    if (bs > *bestScore) {
        *bestScore = bs;
        *bestX = bx;
        *bestY = by;
    }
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

    // ROI 归一化
    if (rw <= 0 || rh <= 0) { rx = 0; ry = 0; rw = sw; rh = sh; }
    if (rx < 0) { rw += rx; rx = 0; }
    if (ry < 0) { rh += ry; ry = 0; }
    if (rx + rw > sw) rw = sw - rx;
    if (ry + rh > sh) rh = sh - ry;
    if (rw < tw || rh < th) return -1;
    int minX = rx, minY = ry;
    int maxX = rx + rw - tw, maxY = ry + rh - th;

    double tVarFull = 0, tMeanFull = 0;
    float *tcFull = LC2CenterTpl(tpl, tw, th, tstride, &tVarFull, &tMeanFull);
    if (!tcFull) return -1;
    double invNFull = 1.0 / ((double)tw * (double)th);

    float bestScore = -2.0f;
    int bx = minX, by = minY;

    // 粗层因子：模板短边在粗层至少 6 像素，最大 16；过小模板直接原分辨率扫描
    int F = 1;
    int mind = tw < th ? tw : th;
    while (F * 2 <= 16 && mind / (F * 2) >= 6) F *= 2;

    if (F == 1) {
        for (int y = minY; y <= maxY; y++) {
            for (int x = minX; x <= maxX; x++) {
                float sc = LC2NccDirect(screen, sstride, x, y, tcFull, tw, th,
                                        tVarFull, tMeanFull, invNFull);
                if (sc > bestScore) { bestScore = sc; bx = x; by = y; }
            }
        }
        free(tcFull);
        if (out) {
            out->x = bx; out->y = by;
            out->cx = bx + tw / 2; out->cy = by + th / 2;
            out->score = bestScore;
        }
        return bestScore >= threshold ? 1 : 0;
    }

    int nlev = 0;
    for (int f = F; f >= 2; f /= 2) nlev++;
    LC2Level *levels = (LC2Level *)calloc((size_t)nlev, sizeof(LC2Level));
    if (!levels) { free(tcFull); return -1; }
    int ok = 1;
    for (int i = 0, f = F; i < nlev; i++, f /= 2) {
        if (LC2LevelInit(&levels[i], screen, sw, sh, sstride, tpl, tw, th, tstride, f) != 0) {
            ok = 0;
            break;
        }
    }
    if (!ok) {
        for (int i = 0; i < nlev; i++) LC2LevelFree(&levels[i]);
        free(levels);
        free(tcFull);
        return -1;
    }

    LC2Pt cands[LC2_MAX_CAND];
    // 由粗到细逐层尝试；粗层未达阈值时退到更细一层重新粗搜（工作量有上限）
    for (int li = 0; li < nlev; li++) {
        const LC2Level *L = &levels[li];
        if (li > 0) {
            double posX = (double)(maxX - minX + 1) / L->f + 1.0;
            double posY = (double)(maxY - minY + 1) / L->f + 1.0;
            double work = posX * posY * (double)L->tw * (double)L->th;
            if (work > 250e6) break;
        }
        int limX = L->w - L->tw, limY = L->h - L->th;
        if (limX < 0 || limY < 0) continue;
        int cMinX = minX / L->f, cMinY = minY / L->f;
        int cMaxX = maxX / L->f + 1, cMaxY = maxY / L->f + 1;
        if (cMinX < 0) cMinX = 0;
        if (cMinY < 0) cMinY = 0;
        if (cMinX > limX) cMinX = limX;
        if (cMinY > limY) cMinY = limY;
        if (cMaxX > limX) cMaxX = limX;
        if (cMaxY > limY) cMaxY = limY;
        int nmsR = (L->tw < L->th ? L->tw : L->th) / 4;
        if (nmsR < 1) nmsR = 1;
        int n = LC2ScanCoarse(L, cMinX, cMaxX, cMinY, cMaxY, cands, LC2_MAX_CAND, nmsR);
        for (int i = 0; i < n; i++) {
            LC2RefineCandidate(levels, nlev, li, screen, sstride, tcFull, tw, th,
                               tVarFull, tMeanFull, invNFull, minX, minY, maxX, maxY,
                               cands[i].x, cands[i].y, &bestScore, &bx, &by);
            if (bestScore >= threshold) break; // 已命中，无需再验证其余候选
        }
        if (bestScore >= threshold) break;
    }

    for (int i = 0; i < nlev; i++) LC2LevelFree(&levels[i]);
    free(levels);
    free(tcFull);

    if (out) {
        out->x = bx; out->y = by;
        out->cx = bx + tw / 2; out->cy = by + th / 2;
        out->score = bestScore;
    }
    return bestScore >= threshold ? 1 : 0;
}

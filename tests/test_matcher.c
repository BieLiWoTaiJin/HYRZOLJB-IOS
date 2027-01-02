//
//  test_matcher.c — LC2MatchC 主机端自测（gcc/clang 直接编译，不依赖 iOS）。
//  构造合成灰度图验证：精确命中、亮度/噪声鲁棒、ROI 约束、目标缺失、大图降采样。
//

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <time.h>
#include "LC2MatchC.h"

static int g_failures = 0;
static int g_checks = 0;

#define CHECK(cond, ...) do { \
    g_checks++; \
    if (!(cond)) { g_failures++; printf("FAIL %s:%d: ", __FILE__, __LINE__); printf(__VA_ARGS__); printf("\n"); } \
    else { printf("ok   %s\n", #cond); } \
} while (0)

// 确定性伪随机。
static unsigned rng_state = 123456789u;
static int rnd(int mod) {
    rng_state = rng_state * 1103515245u + 12345u;
    return (int)((rng_state >> 16) % (unsigned)mod);
}

static uint8_t *make_screen(int w, int h) {
    uint8_t *s = (uint8_t *)malloc((size_t)w * h);
    for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
            int v = 40 + (x * 120 / w) + (y * 60 / h) + (rnd(31) - 15);
            if (v < 0) v = 0;
            if (v > 255) v = 255;
            s[(size_t)y * w + x] = (uint8_t)v;
        }
    }
    return s;
}

static uint8_t *copy_patch(const uint8_t *screen, int sw,
                           int px, int py, int pw, int ph) {
    uint8_t *t = (uint8_t *)malloc((size_t)pw * ph);
    for (int j = 0; j < ph; j++)
        memcpy(t + (size_t)j * pw, screen + (size_t)(py + j) * sw + px, pw);
    return t;
}

int main(void) {
    // ---- 用例 1：小图精确命中（走 factor=2 粗扫 + 精修）----
    {
        const int W = 320, H = 560, PX = 120, PY = 240, PW = 40, PH = 40;
        uint8_t *screen = make_screen(W, H);
        uint8_t *tpl = copy_patch(screen, W, PX, PY, PW, PH);
        LC2Match m;
        int r = LC2MatchBest(screen, W, H, W, tpl, PW, PH, PW,
                             0, 0, 0, 0, 0.82f, &m);
        CHECK(r == 1, "exact patch should match, r=%d score=%.3f", r, m.score);
        CHECK(abs(m.cx - (PX + PW / 2)) <= 2, "cx=%d expect~%d", m.cx, PX + PW / 2);
        CHECK(abs(m.cy - (PY + PH / 2)) <= 2, "cy=%d expect~%d", m.cy, PY + PH / 2);
        CHECK(m.score > 0.95f, "score=%.3f", m.score);
        free(tpl); free(screen);
    }

    // ---- 用例 2：模板整体提亮 + 额外噪声（NCC 对线性亮度变化应鲁棒）----
    {
        const int W = 320, H = 560, PX = 60, PY = 400, PW = 48, PH = 36;
        uint8_t *screen = make_screen(W, H);
        uint8_t *tpl = copy_patch(screen, W, PX, PY, PW, PH);
        for (int i = 0; i < PW * PH; i++) {
            // 线性提亮（NCC 应完全免疫）+ 少量新噪声（模拟截图差异）。
            int v = tpl[i] + 20 + (rnd(9) - 4);
            tpl[i] = (uint8_t)(v < 0 ? 0 : v > 255 ? 255 : v);
        }
        LC2Match m;
        int r = LC2MatchBest(screen, W, H, W, tpl, PW, PH, PW,
                             0, 0, 0, 0, 0.75f, &m);
        CHECK(r == 1, "brightness-shifted patch should match, r=%d score=%.3f", r, m.score);
        CHECK(abs(m.cx - (PX + PW / 2)) <= 3, "cx=%d expect~%d", m.cx, PX + PW / 2);
        CHECK(abs(m.cy - (PY + PH / 2)) <= 3, "cy=%d expect~%d", m.cy, PY + PH / 2);
        free(tpl); free(screen);
    }

    // ---- 用例 3：ROI 内不存在目标（目标在 ROI 外），不应报命中 ----
    {
        const int W = 320, H = 560, PX = 220, PY = 420, PW = 36, PH = 36;
        uint8_t *screen = make_screen(W, H);
        uint8_t *tpl = copy_patch(screen, W, PX, PY, PW, PH);
        LC2Match m;
        // ROI 左上角 120x120，模板 36x36 放得下，因此不会触发全屏回退。
        int r = LC2MatchBest(screen, W, H, W, tpl, PW, PH, PW,
                             0, 0, 120, 120, 0.82f, &m);
        CHECK(r == 0, "target outside ROI should not match, r=%d score=%.3f at %d,%d",
              r, m.score, m.x, m.y);
        CHECK(m.x + PW <= 120 && m.y + PH <= 120, "best should stay inside ROI, got %d,%d",
              m.x, m.y);
        free(tpl); free(screen);
    }

    // ---- 用例 4：目标根本不存在（随机噪声屏 + 强结构模板）----
    {
        const int W = 200, H = 200, TW = 32, TH = 32;
        uint8_t *screen = (uint8_t *)malloc((size_t)W * H);
        for (int i = 0; i < W * H; i++) screen[i] = (uint8_t)rnd(256);
        uint8_t *tpl = (uint8_t *)malloc((size_t)TW * TH);
        for (int y = 0; y < TH; y++)
            for (int x = 0; x < TW; x++)
                tpl[y * TW + x] = ((x / 8 + y / 8) % 2) ? 220 : 30;  // 棋盘格
        LC2Match m;
        int r = LC2MatchBest(screen, W, H, W, tpl, TW, TH, TW,
                             0, 0, 0, 0, 0.85f, &m);
        CHECK(r == 0, "absent target should not match, r=%d score=%.3f", r, m.score);
        free(tpl); free(screen);
    }

    // ---- 用例 5：大图走明显降采样（factor=3），仍应定位准确 ----
    {
        const int W = 600, H = 900, PX = 400, PY = 620, PW = 60, PH = 60;
        uint8_t *screen = make_screen(W, H);
        uint8_t *tpl = copy_patch(screen, W, PX, PY, PW, PH);
        LC2Match m;
        int r = LC2MatchBest(screen, W, H, W, tpl, PW, PH, PW,
                             0, 0, 0, 0, 0.82f, &m);
        CHECK(r == 1, "large-image patch should match, r=%d score=%.3f", r, m.score);
        CHECK(abs(m.cx - (PX + PW / 2)) <= 4, "cx=%d expect~%d", m.cx, PX + PW / 2);
        CHECK(abs(m.cy - (PY + PH / 2)) <= 4, "cy=%d expect~%d", m.cy, PY + PH / 2);
        free(tpl); free(screen);
    }

    // ---- 用例 6：非法参数 ----
    {
        LC2Match m;
        uint8_t buf[16] = {0};
        CHECK(LC2MatchBest(NULL, 4, 4, 4, buf, 2, 2, 2, 0,0,0,0, 0.8f, &m) == -1, "null screen");
        CHECK(LC2MatchBest(buf, 4, 4, 4, buf, 8, 2, 8, 0,0,0,0, 0.8f, &m) == -1, "template wider than screen");
    }

    // ---- 用例 7：降采样函数基本正确性（均值）----
    {
        uint8_t src[4 * 4] = {
            0, 10, 20, 30,
            40, 50, 60, 70,
            80, 90,100,110,
           120,130,140,150
        };
        uint8_t *dst = NULL; int ow, oh, st;
        int rc = LC2DownsampleGray(src, 4, 4, 4, 2, &dst, &ow, &oh, &st);
        CHECK(rc == 0 && ow == 2 && oh == 2, "downsample dims %d %d rc=%d", ow, oh, rc);
        // 左上 2x2 均值 = (0+10+40+50)/4 = 25
        CHECK(dst && dst[0] == 25, "downsample avg[0]=%d expect 25", dst ? dst[0] : -1);
        free(dst);
    }

    // ---- 用例 8：真机尺寸 1320x2868 + 90x90 模板，必须快速命中 ----
    {
        const int W = 1320, H = 2868, PX = 700, PY = 1500, PW = 90, PH = 90;
        uint8_t *screen = make_screen(W, H);
        uint8_t *tpl = copy_patch(screen, W, PX, PY, PW, PH);
        LC2Match m;
        clock_t t0 = clock();
        int r = LC2MatchBest(screen, W, H, W, tpl, PW, PH, PW,
                             0, 0, 0, 0, 0.85f, &m);
        double ms = (double)(clock() - t0) * 1000.0 / CLOCKS_PER_SEC;
        printf("     large 1320x2868 match: r=%d score=%.3f at (%d,%d) %.1fms\n",
               r, m.score, m.cx, m.cy, ms);
        CHECK(r == 1, "real-size screen should match, r=%d score=%.3f", r, m.score);
        CHECK(abs(m.cx - (PX + PW / 2)) <= 3, "cx=%d expect~%d", m.cx, PX + PW / 2);
        CHECK(abs(m.cy - (PY + PH / 2)) <= 3, "cy=%d expect~%d", m.cy, PY + PH / 2);
        CHECK(ms < 1500.0, "match too slow: %.1fms", ms);
        free(tpl); free(screen);
    }

    // ---- 用例 9：真机尺寸下目标不存在，耗时仍应有界（不卡死）----
    {
        const int W = 1320, H = 2868, TW = 90, TH = 90;
        uint8_t *screen = make_screen(W, H);
        uint8_t *tpl = (uint8_t *)malloc((size_t)TW * TH);
        for (int y = 0; y < TH; y++)
            for (int x = 0; x < TW; x++)
                tpl[y * TW + x] = ((x / 9 + y / 9) % 2) ? 230 : 25;
        LC2Match m;
        clock_t t0 = clock();
        int r = LC2MatchBest(screen, W, H, W, tpl, TW, TH, TW,
                             0, 0, 0, 0, 0.85f, &m);
        double ms = (double)(clock() - t0) * 1000.0 / CLOCKS_PER_SEC;
        printf("     large 1320x2868 absent: r=%d score=%.3f %.1fms\n", r, m.score, ms);
        CHECK(r == 0, "absent template should not match, r=%d score=%.3f", r, m.score);
        CHECK(ms < 3000.0, "absent match too slow: %.1fms", ms);
        free(tpl); free(screen);
    }

    printf("\n==== %d checks, %d failures ====\n", g_checks, g_failures);
    return g_failures ? 1 : 0;
}

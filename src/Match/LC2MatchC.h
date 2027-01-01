//
//  LC2MatchC.h
//  纯 C 灰度模板匹配核心（无 UIKit / 无第三方依赖），可在主机 gcc/clang 单测。
//
//  策略：降采样粗扫（粗图 NCC + 空间非极大值保留若干候选）→ 候选邻域全分辨率
//  NCC 精修。模板由同设备截图裁剪，不存在跨分辨率尺度问题。
//

#ifndef LC2_MATCH_C_H
#define LC2_MATCH_C_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    int x, y;     // 最佳匹配左上角（屏幕像素坐标，左上原点）
    int w, h;     // 模板宽高（像素）
    int cx, cy;   // 最佳匹配中心（屏幕像素坐标）
    float score;  // NCC 相似度，范围约 -1..1，越大越相似
} LC2Match;

// screen/tpl 均为 8-bit 灰度、逐行存储；stride 为每行字节数（>= width）。
// ROI 为屏幕像素矩形；roiW<=0 表示全屏。若模板比 ROI 大，自动退回全屏搜索。
// 返回：1=最佳分数达到 threshold；0=完成搜索但未达阈值（out 仍写入最佳结果）；
//      -1=参数错误（尺寸非法等）。
int LC2MatchBest(const uint8_t *screen, int sw, int sh, int sstride,
                 const uint8_t *tpl, int tw, int th, int tstride,
                 int roiX, int roiY, int roiW, int roiH,
                 float threshold, LC2Match *out);

// 区域平均降采样。成功返回 0，*outData 由调用方 free()。
int LC2DownsampleGray(const uint8_t *src, int w, int h, int stride,
                      int factor, uint8_t **outData,
                      int *outW, int *outH, int *outStride);

#ifdef __cplusplus
}
#endif

#endif /* LC2_MATCH_C_H */

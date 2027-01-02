//
//  LC2MatchC.h
//  纯 C 灰度模板匹配（区域平均降采样 + NCC 粗到细搜索）
//

#ifndef LC2MatchC_h
#define LC2MatchC_h

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    int x;      // 左上角 x（原图像素）
    int y;      // 左上角 y（原图像素）
    int cx;     // 中心 x（原图像素）
    int cy;     // 中心 y（原图像素）
    float score; // NCC 得分（约 -1~1）
} LC2Match;

/**
 * 在灰度图中搜索模板。
 * @param rx,ry,rw,rh 搜索 ROI（像素），rw<=0 或 rh<=0 表示全图。
 * @param threshold 最低相似度（0~1）
 * @return 1=找到；0=未找到（out 仍写入最高候选）；-1=参数非法
 */
int LC2MatchBest(const uint8_t *screen, int sw, int sh, int sstride,
                 const uint8_t *tpl, int tw, int th, int tstride,
                 int rx, int ry, int rw, int rh,
                 float threshold, LC2Match *out);

/** 区域平均降采样。factor>=1。返回 0 成功，-1 失败（*dst 由调用方 free）。 */
int LC2DownsampleGray(const uint8_t *src, int w, int h, int stride, int factor,
                      uint8_t **dst, int *outW, int *outH, int *outStride);

#ifdef __cplusplus
}
#endif

#endif /* LC2MatchC_h */

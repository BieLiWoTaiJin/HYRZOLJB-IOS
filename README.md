# LC2Click · LiveContainer 顺序动作连点器 dylib

注入到 **LiveContainer（LC）** 内 App 使用的 iOS arm64 dylib：屏幕上一个可拖动悬浮球，
点开是**紧凑小窗面板**（约 272×440，可拖标题栏移动），可添加多个动作并**按顺序循环执行**：

- **👆 点击指定坐标**：全屏十字线拾取坐标，可设按住时长；
- **🔍 识图获取坐标再点击**：从实时截图框选模板，自研灰度匹配（降采样粗扫 + NCC 精修，
  不依赖 OpenCV），命中后点匹配中心（可加偏移），支持阈值、搜索区域、有限/无限重试；
- **⏱ 等待**：固定毫秒；
- 序列级 **循环 1 遍 / N 遍 / 无限**、默认间隔；运行中点悬浮球即停止；
- 动作支持开关、左滑删除、排序模式拖拽；配置与模板 JSON/PNG 持久化；
- **触摸轨迹**：每次触发点击（坐标点击 / 识图命中 / 自检测试）都在实际注入位置显示
  扩散圆环 + 中心点 + 坐标，约 0.7s 淡出，面板「触摸轨迹」开关可关（默认开）；
- 内置**截图 / 坐标点击 / 识图**自检、触摸引擎切换和环形运行日志。

> 全新原创代码。触摸合成参考了公开同类实现所揭示的系统私有结构（UITouch ivar、
> `UITouchesEvent _initWithEvent:touches:`、IOHID 数字事件），并按同设备真机有效的
> 老贝贝连点器反汇编校准了 HID 事件字段/坐标类型；实现为自己的双引擎方案，
> 不含任何第三方 dylib 或其反编译代码。

---

## 1. 目录

```
连点器v2/
├─ Makefile                     # macOS + Xcode：make 出 build/LC2Click.dylib
├─ .github/workflows/build.yml  # 主机单测 + arm64 编译 + 上传 artifact
├─ tools/push_github_api.py      # 仅标准库的 GitHub API 推送脚本
├─ tests/test_matcher.c         # 匹配核心主机端单测
└─ src/
   ├─ LC2Main.m                 # constructor 入口
   ├─ Core/   模型/存储/执行器/触摸(双引擎)/截图/日志
   ├─ Match/  纯 C 匹配核心 + UIImage 封装
   └─ UI/     悬浮窗/悬浮球/紧凑面板/编辑卡片/拾取裁剪/卡片模态
```

## 2. 编译

- **GitHub Actions（推荐）**：推送后自动跑主机单测、`make` 出 arm64 dylib，在该次运行
  Artifacts 下载 `LC2Click-dylib`。
- **本机 macOS**：`make test && make`，产物 `build/LC2Click.dylib`（未签名，LC 会自动重签）。
- **WSL/Linux 只跑算法单测**：`bash tests/run_host_tests.sh`。

## 3. 安装到 LiveContainer

1. 取得 `LC2Click.dylib`（CI artifact 或 `dist/`）；
2. LC → **Tweaks** → 新建文件夹（如 `lc2`）→ 导入 dylib；
3. 目标 App 设置里把 **Tweak Folder** 选为 `lc2`（不要开 Don't Inject TweakLoader）；
4. 启动 App，出现绿色 **LC** 球即成功。

## 4. 使用（紧凑小窗版）

1. **点悬浮球**打开小面板；拖动顶部标题栏可移动面板；
2. 点底部 **＋ 添加动作**，选择类型后弹出**编辑小卡片**（不是全屏页）：
   - **点击**：“点击位置”→ 在屏幕上点/拖十字线 → 确定；设按住时长；可用“测试点击此坐标”；
   - **识图**：“截取 / 更换模板”→ 在截图上拖框选中目标 → 调相似度（默认 0.82）、
     可选“指定区域”、失败重试（默认无限，200ms 一次）；可用“识图测试”；
   - **等待**：填毫秒；
   - 编辑卡片右上角“保存”，左上角“取消”；
3. 面板里设循环（1遍 / N遍 / ∞）和默认间隔；
4. 点 **▶ 开始**：面板会自动收起，悬浮球变橙色 ●；**运行中点悬浮球 = 停止**；
   空闲时点悬浮球重新打开面板；
5. 动作行内开关可临时禁用，左滑删除，点“排序”进入拖拽排序；
6. 配置保存在被注入 App 沙盒：`Documents/LC2/config.json`、`Documents/LC2/templates/*.png`。

### 真机自检与“点击没反应”排查（重要）

面板 → **自检**：

- **① 截图测试**：确认能抓到游戏画面（若全黑 = 受保护/特殊渲染，见已知限制）；
- **② 坐标点击测试**：拾取一个明显按钮的位置，1 秒后自动点击。
  - 日志会记录 `[touch] #1 begin(x,y) win=... hit=...`：`hit=` 是实际命中的视图类名，
    可据此判断坐标/命中是否正确；
- **③ 识图测试**：显示命中框、中心坐标与相似度；
- **④ 触摸引擎切换**：默认 **HID 事件**（按同设备真机有效的老贝贝路线校准：arm64
  `IOHIDFloat=double` 坐标、digitizer 字段、接触半径 2.0、`BKSHIDEventSetDigitizerInfo`
  绑定窗口 `_contextId`、`IOHIDEventSystemClientDispatchEvent` 投递）。若目标游戏不响应，
  切到 **UIKit 合成**再测。

如果两种引擎都无效：点面板 **日志 → 复制**，把含 `[touch]`、`[touch-hid]`、`[自检]` 的日志反馈，
并说明是竖屏还是横屏、目标 App/游戏名称。

## 5. 工作原理

- **触摸（双引擎，默认 HID）**：
  - HID（默认）：构造 Digitizer(parent)+Finger(child) IOHID 事件，按老贝贝真机有效参数设置
    字段（display integrated / transducer / radius=2.0 / touch+range），绑定目标窗口
    `_contextId` 后通过 `IOHIDEventSystemClientDispatchEvent` 投递；
  - UIKit（备选）：写 UITouch 私有 ivar（位置/相位/触摸标志/标识），用 `UITouchesEvent`
    `_initWithEvent:touches:` + GSEvent 代理构造事件，`sendEvent:` + 直接 `touches*` 双投递；
    若 UITouch 结构在当前 iOS 上不兼容会自动回退 HID 并记录日志。
- **截图**：主线程对目标 keyWindow `drawViewHierarchyInRect:`，失败回退 `renderInContext:`；
- **识图**：灰度 → 区域平均降采样 → 粗图 NCC 全步长搜索保留空间候选 → 候选邻域全分辨率 NCC 精修；
- **执行**：独立串行队列，截图回主线程、匹配在后台，等待按 20ms 分片可即时停止；
- **悬浮窗**：独立 `UIWindow`（Alert+2），window 与根视图 `hitTest` 对空白返回 nil，
  面板/球之外的触摸穿透到游戏。

## 6. 已知限制 / 风险

1. **尚未经真机验证**：编译与算法单测已通过，但触摸在具体 iOS 版本/游戏（尤其 Metal、
   横屏）上的表现仍需用上面的自检确认；轨迹 + `[touch]`/`[touch-hid]` 日志用于快速定位。
2. **Metal/DRM/防截屏画面**：`drawViewHierarchy` 对普通 UIKit 与多数 Unity 游戏有效，
   对显式保护的 Surface 可能黑屏；若自检①全黑，后续需加 Metal 纹理回读 / ReplayKit 抓帧。
3. **横屏坐标**：当前统一使用目标窗口 point 坐标（与拾取/识图一致）；HID 事件也按同一坐标传入。
   若出现整体偏移，用自检②对照轨迹坐标与 `[touch-hid]` 日志中的 `win/ctx` 判断。
4. **私有 API**：UITouch/UITouchesEvent/IOHID/BKS 随系统版本可能变化；已做存在性判断、
   @try 与引擎切换/回退，避免直接崩溃。
5. 配置在**当前被注入 App 的沙盒**内，卸载/清数据会丢失；配置导入导出、滑动/长按/双击、
   识色/OCR、录制等为后续增量（触摸层已保留 move 原语）。

## 7. 免责声明

仅供学习 iOS 运行时、图形匹配与自动化技术；请遵守目标 App 协议与当地法规，勿用于作弊、
骚扰等不当用途，风险自负。

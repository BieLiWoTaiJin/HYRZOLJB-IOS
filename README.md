# LC2Click · LiveContainer 顺序动作连点器 dylib

一个注入到 **LiveContainer（LC）** 内 App 使用的 iOS arm64 dylib：屏幕上有一个可拖动悬浮球，
点开是配置面板，可以添加多个动作并**按顺序循环执行**：

- **👆 点击指定坐标**：全屏十字线拾取坐标，可设按住时长；
- **🔍 识图获取坐标再点击**：从实时截图框选模板图，自研灰度匹配（降采样粗扫 + NCC 精修，
  不依赖 OpenCV），命中后点匹配中心（可加偏移），支持相似度阈值、搜索区域、失败有限/无限重试；
- **⏱ 等待**：固定毫秒等待；
- 序列级 **循环 1 遍 / N 遍 / 无限**、默认动作间隔、运行中随时停止（等待 20ms 粒度可中断）；
- 动作列表支持开关、删除、拖拽排序；配置与模板图 JSON/PNG 持久化，杀进程不丢；
- 内置**截图 / 坐标点击 / 识图**三个自检工具和环形运行日志，方便真机校准。

> 本工程为**全新原创代码**，仅参考了公开的进程内触摸合成路线
> （IOHID 数字事件 + `_enqueueHIDEvent:`，与公开项目 TouchSimulator-iOS16 及常见 LC 连点器一致），
> 不包含任何第三方 dylib 的二进制或反编译代码。

---

## 1. 目录结构

```
连点器v2/
├─ Makefile                     # macOS + Xcode 直接 make 出 build/LC2Click.dylib
├─ .github/workflows/build.yml  # GitHub Actions：主机单测 + arm64 编译 + 上传 artifact
├─ tools/push_github_api.py      # 仅用标准库的 GitHub API 推送脚本（token 走环境变量）
├─ tests/test_matcher.c         # 匹配核心主机端单测（gcc/clang，无需 iOS）
└─ src/
   ├─ LC2Main.m                 # dylib constructor 入口
   ├─ Core/                     # 模型、存储、执行器、触摸、截图、日志
   ├─ Match/                    # 纯 C 匹配核心 + UIImage 封装
   └─ UI/                       # 悬浮窗、悬浮球、主面板、编辑页、拾取/裁剪覆盖层
```

## 2. 编译

### 方式 A：GitHub Actions（推荐，无需 Mac）

把本工程推到 GitHub 仓库后，Actions 会自动：

1. 在 macOS runner 上用主机 clang 编译并运行 `tests/test_matcher.c`（17 项断言）；
2. `make` 编译出 `build/LC2Click.dylib`（arm64，iOS 14+）；
3. 在该次运行的 **Artifacts** 下载 `LC2Click-dylib`（解压得到 dylib）。

也可以在仓库 Actions 页手动 `Run workflow`。

### 方式 B：本机 macOS

```bash
make test     # 可选：先跑匹配算法单测
make          # 产物：build/LC2Click.dylib
```

需要完整 Xcode（提供 iphoneos SDK 与 `xcrun clang`）。产物未签名，属正常，LC 会在启动前自动重签名。

### 方式 C：WSL / Linux 只跑算法单测

```bash
bash tests/run_host_tests.sh
```

## 3. 安装到 LiveContainer

1. 拿到 `LC2Click.dylib`（CI artifact 或本机编译产物）；
2. 打开 LiveContainer → **Tweaks**：
   - 全局生效：导入到根 `Tweaks` 文件夹；
   - 只对某个游戏生效（推荐）：新建一个文件夹（如 `lc2`），把 dylib 导入进去，
     然后到该 App 的设置里把 **Tweak Folder** 选为这个文件夹；
3. 确保该 App 没有关闭 TweakLoader（App 设置里不要开 “Don't Inject TweakLoader”）；
4. 启动 App，屏幕右侧出现绿色 **LC** 悬浮球即注入成功。

> LC 会在 App 启动前自动对 tweak 重签名；若提示签名问题，在 Tweaks 页对该文件手动 **Sign**。

## 4. 使用

1. 点悬浮球打开面板；
2. 底部 **＋点击 / ＋识图 / ＋等待** 添加动作，添加后自动进入编辑页：
   - **点击**：点“点击位置”→ 在屏幕上点/拖十字线 → 确定；可设按住时长；
   - **识图**：点“截取 / 更换模板”→ 在当前截图上拖框选中目标按钮/图标 → 确定；
     调相似度（默认 0.82）、可选“指定区域”缩小搜索范围、设失败重试（默认无限，200ms 一次）；
   - **等待**：填毫秒；
3. 在面板顶部设循环次数（1 遍 / N 遍 / 无限）和默认动作间隔；
4. 点 **开始**：悬浮球变橙色 ●，状态行显示当前动作；点 **停止**（或悬浮球）可中断；
5. 动作可拖动排序（先点“排序/删除”）、用行内开关临时禁用、左滑删除；
6. 配置自动保存到被注入 App 沙盒：`Documents/LC2/config.json` 与 `Documents/LC2/templates/*.png`。

### 真机校准（重要）

不同设备/方向下坐标与截图可能需要校准，面板 **自检** 提供：

- **① 截图测试**：显示抓到的画面与尺寸。若全黑，说明目标 App 用了受保护/特殊渲染
  （见“已知限制”）；
- **② 坐标点击测试**：拾取一个点后 1.2s 自动点击，验证触摸注入与坐标空间是否正确；
- **③ 识图测试**：选一个识图动作，立即截当前屏匹配，显示命中框/最高相似度/耗时相关日志。

**日志** 按钮可查看、复制最近 200 条运行日志（同时输出到系统 NSLog，可用 Console.app 过滤 `[LC2]`）。

## 5. 工作原理（简述）

- **触摸**：`LC2Touch` 构造 Hand + Finger 的 IOHID 数字事件，用
  `BKSHIDEventSetDigitizerInfo` 绑定目标窗口 `_contextId`，优先经
  `-[UIApplication _enqueueHIDEvent:]` 在**进程内**投递（无需系统级 HID 权限），
  并以 `IOHIDEventSystemClientDispatchEvent` 兜底；
- **截图**：主线程对目标 keyWindow `drawViewHierarchyInRect:`，失败回退 `renderInContext:`；
- **识图**：截图与模板都转 8-bit 灰度 → 区域平均降采样 → 粗图 NCC 全步长搜索并保留
  空间候选 → 候选邻域全分辨率 NCC 精修，返回最佳中心与相似度；
- **执行**：独立串行队列跑序列，截图 `dispatch_sync` 回主线程，匹配在后台，
  等待按 20ms 分片以便停止即时生效；
- **界面**：独立 `UIWindow`（`UIWindowLevelAlert+2`），根视图与 window 的 `hitTest`
  对空白区域返回 nil，因此面板/悬浮球之外的触摸照常穿透到游戏。

## 6. 已知限制 / 风险

1. **尚未经真机验证**：编译与算法单测已在主机通过，但触摸坐标方向、截图兼容性、
   各 iOS 版本私有 API 行为需要按“真机校准”流程实测；如有问题请把 **日志** 复制反馈。
2. **Metal/DRM/防截屏画面**：`drawViewHierarchy` 对普通 UIKit/多数 Unity 游戏有效
   （同类 LC 连点器长期使用同一路线），但对显式保护的 Surface 可能截到黑屏；
   若自检①全黑，后续版本需加 Metal 纹理回读 / ReplayKit 抓帧。
3. **横竖屏与分辨率**：模板由同一台设备的实时截图裁剪，天然匹配当前分辨率；
   切换横竖屏后建议重新框选模板与坐标。
4. **私有 API**：`_enqueueHIDEvent:`、IOHID、BackBoard 符号随 iOS 版本可能变化；
   已做弱符号/双路径处理，但若未来系统移除该入口，需要更新触摸层。
5. 配置保存在**当前被注入 App 的沙盒**内；卸载/重装该 App 或清除其数据会丢失配置，
   可先用“日志/截图”留存模板，后续版本再加配置导入导出。

## 7. 免责声明

本项目仅用于学习 iOS 运行时、图形匹配与自动化技术；请遵守目标 App 的用户协议与当地法律法规，
勿用于作弊、批量骚扰等不当用途。使用风险由使用者自行承担。

# LC2Click · LiveContainer 顺序动作 / 识图连点器 dylib

注入到 **LiveContainer（LC）** 内 App 使用的 iOS arm64 dylib：屏幕上一个可拖动 **LC2 悬浮球**，
点开是**紧凑小窗面板**（宽 340pt 内，标题栏可拖动），可添加多个动作并**按顺序循环执行**：

- **点按**：点击指定坐标（屏幕取点，自动换算 point 坐标），可设按住时长；
- **识图**：从实时截图框选模板（或选已有模板），自研纯 C 灰度匹配（图像金字塔 + 积分图
  NCC 粗到细搜索，不依赖 OpenCV）；支持相似度阈值、局部搜索区域、超时、
  重试间隔、最大重试（0 = 超时内不限次数），并可设置“成功后操作”（点击命中 / 不点击继续 /
  中断）与“失败后操作”（跳过继续 / 中断）；成功后还可挂载子动作列表（点按/识图/暂停/中断，
  可继续嵌套识图），命中后按顺序执行；
- **暂停**：等待指定毫秒数（可被停止/点击悬浮球打断）；
- **中断**：执行到该动作时立即停止后续所有动作；
- 面板/编辑卡/日志卡每次打开都居中弹出，可拖标题栏自由移动；框选模板或搜索区域画出选区后，
  可拖动选区内部移动、拖四边/四角缩放，点「确定」生效；
- **脚本**：面板底部可「保存脚本」（存本机脚本列表）、「导出脚本」（JSON 含配置与引用到的
  模板 base64，可分享/存文件）、「导入脚本」（从已存脚本或文件导入）；
- 序列级 **单次 / 次数 / 无限** 循环与默认间隔，每个动作可单独启用、后延时、上移/下移/删除；
- **触摸轨迹**：每次触发点击都在注入位置显示扩散圆环 + 坐标，面板「轨迹」开关可关；
- **命中框**：识图命中/点击位置短暂绿框提示；
- 面板内可切换触摸引擎（默认 **HID**，备选 UIKit 合成）、查看运行日志。

> 原创实现；触摸层字段按同设备真机有效的连点器反汇编校准，不含第三方 dylib 或其反编译代码。

## 目录

```
├─ Makefile                     # macOS + Xcode：make 出 build/LC2Click.dylib
├─ .github/workflows/build.yml  # 主机单测 + arm64 编译 + 上传 artifact
├─ tools/push_github_api.py      # 仅标准库的 GitHub API 推送脚本
├─ tests/test_matcher.c         # 匹配核心主机端单测
└─ src/
   ├─ LC2Main.m                 # constructor +load 入口（延迟 1.2s 安装）
   ├─ Core/   LC2Types / LC2Store / LC2Log / LC2Screen / LC2Touch / LC2Runner
   ├─ Match/  LC2MatchC(.c/.h) 纯 C 匹配核心 + LC2Matcher UIImage 封装
   └─ UI/     LC2UI / LC2PanelView / LC2EditView / LC2PickerView / LC2App
```

## 编译与测试

- **GitHub Actions（推荐）**：推送后自动跑主机单测、`make -k`、校验二进制并上传 artifact
  `LC2Click-dylib`。
- **本机 macOS**：`make test && make` → `build/LC2Click.dylib`（未签名，LC 加载时自动签名）。
- **WSL/Linux 只跑算法单测**：`bash tests/run_host_tests.sh`。

## 安装到 LiveContainer

1. 取得 `LC2Click.dylib`（CI artifact 或 `dist/`）；
2. LC → **Tweaks** → 新建文件夹（如 `lc2`）→ 导入 dylib；
3. 目标 App 设置里把 **Tweak Folder** 选为 `lc2`（不要开 Don't Inject TweakLoader）；
4. 启动 App，出现蓝色 **LC2** 球即加载成功。

## 使用

1. **长按悬浮球**打开/收起小面板（约 0.45s）；拖动悬浮球可移动；面板/编辑卡/日志卡
   均可拖标题栏自由移动，但每次打开都重新在屏幕正中间弹出；
   面板打开时，面板外的触摸直接穿透给游戏；
2. 点 **＋ 点按 / ＋ 识图 / ＋ 暂停 / ＋ 中断** 添加动作，编辑卡内：
   - **点按**：填 X/Y 或点「点选屏幕坐标」→ 在冻结截图上轻点一下；
     「测试点击」按当前坐标/按住时长立即点一次并显示轨迹；
   - **识图**：点「截图框选」→ 在冻结截图上拖框选目标，选区画好后可拖动内部移动、拖四边/
     四角缩放，点「确定」裁剪；「已有」可选历史模板；
     「搜索区域」同样可移动/缩放，轻点空白=全屏；调相似度/超时/重试间隔/最大重试；
     「成功后动作」可点「+ 添加动作」添加点按/识图/暂停/中断子动作，点行进入子动作编辑、
     「删」移除；「测试识图」截当前屏单次匹配、不点击，结果栏和日志显示是否命中/相似度/坐标/耗时；
   - 卡片底部可 **上移 / 下移 / 删除**；右上「保存」、左上「取消」；动作行左滑删除；
3. 面板设循环模式、次数、默认间隔（动作后延时 > 0 时优先生效）；
4. 面板底部「保存脚本 / 导出脚本 / 导入脚本」管理脚本；导入时「已存：xxx」加载本机保存的
   脚本，「从文件导入…」选择 JSON 文件；
5. 点 **▶ 开始**：面板自动收起为只剩悬浮球（球变红），执行完毕/停止后恢复面板；
   运行中**轻点悬浮球 = 停止**，长按悬浮球 = 开关面板；
6. 面板内「HID/UIKit」切换引擎、「轨迹」开关触摸轨迹、「日志」查看/清空运行日志；
7. 配置与脚本保存在被注入 App 沙盒：`Documents/LC2Click/lc2_config.json`、
   `Documents/LC2Click/templates/*.png`、`Documents/LC2Click/scripts/*.json`。

## 触摸与窗口（排查用）

- **默认 HID**：构造 Digitizer(parent) + Finger(child) 事件（child index/identity=1、mask=7、
  接触半径 0.04；parent 0x23 + 字段 0xB0019/0xB000D/0xB000E/0xB000F），通过
  `BKSHIDEventSetDigitizerInfo` 绑定目标窗口 `_contextId`，先 `_enqueueHIDEvent:`，
  再设 sender `0xDEFACEDBEEFFECE5` 并 `IOHIDEventSystemClientDispatchEvent` 双路投递；
- **UIKit 备选**：写 UITouch 私有 ivar（位置/相位/点击次数/窗口/视图），用
  `UITouchesEvent _initWithEvent:touches:` + `sendEvent:` 投递；
- **窗口选择**（`LC2Screen.targetWindow`）：排除自身悬浮窗、键盘/状态栏窗；存在非 LC 启动器
  窗口（不含 `LCTabView`）时优先之；优先 `keyWindow`，否则最大面积；候选只在变化时记录
  一条 `[win] 目标=... 候选: [...]` 日志；
- **keyWindow 归还**：悬浮窗仅在输入文字时借用 keyWindow，结束编辑/收起面板即恢复；
  每次 HID 注入前若 keyWindow 不是目标游戏窗口，先 `makeKeyWindow` 还给目标窗口；
- **日志样例行**：
  `[win] 目标=... root=... ctx=0x... 候选: [...]`、
  `[touch-hid] #1 phase=0 (x,y) win=... ctx=0x... bks=1 enq=1 disp=1 key=1 hit=...`。
  若点击无效，请把 `[touch-hid]` 与 `[win]` 日志反馈（含横竖屏、机型）。

## 已知限制 / 风险

1. **尚未在真机上验证**：编译/主机单测通过不代表所有 iOS 版本/游戏都生效；
2. 截图按 `afterScreenUpdates:YES` → `NO` → `layer` → `snapshotView` → 其它候选窗口 依次回退，
   并用亮度检测识别“返回成功但全黑”；若日志 `[capture] ... luma=0.0` 仍全黑，说明该游戏画面
   无法用 UIKit 截图路径获取，识图会失效（坐标点按不受影响）；
3. 坐标统一用目标窗口 point 坐标；横屏若整体偏移，用 `[win]`/`[touch-hid]` 日志定位；
4. IOIHD/BKS/UITouch 私有接口随系统版本可能变化，已做符号存在性检查与引擎切换；
5. 配置在被注入 App 沙盒内，卸载/清数据会丢失；
6. 识图按灰度归一化互相关（NCC）匹配，模板按截图原始像素 1:1 匹配，暂不支持跨分辨率设备复用模板（换设备/换倍率请重新框选）；
7. 导入脚本时，脚本内同名模板会覆盖本机同名模板；识图成功子动作最多嵌套 8 层（防止异常配置递归）。

## 免责声明

仅供学习 iOS 运行时与自动化技术；请遵守目标 App 协议与当地法规，勿用于作弊、骚扰等不当用途，风险自负。

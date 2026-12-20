# Anchor 开发预览版验收

[性能基准与复测步骤](PERFORMANCE.md)

## 图层、导出与播放一致性

- `tests/editor/rigid_drag.gd` 在内置示例上拖动身体、腰、髋和肩，比较头、夹克和大腿的实际变形位置。再将右腕放在夹克前，切换顺序，验证重叠像素会选中当前最前层。
- `tests/integration/delivery.gd` 在图形设备上复制八条腿、镜像多节机械臂，检查撤销、运行时控制和导出前检查。两段动画各取五帧，每页四格。逐帧比对切片与 PNG，检查切换时机、原点和挂点。另测单片段导出与目录不覆盖。
- `tests/integration/parity.gd` 生成三种模式下的可编辑工程和烘焙动作。Rust compare 对照命名挂点、隐藏层过滤后的动态绘制顺序和每帧顶点。

## 紧凑工作区回归

scripts/verify.ps1 运行 tests/editor/workspace.gd，检查默认窗口、960×620 和当前屏幕最大化下的按钮尺寸、碰撞、画布和视口比例。另测图层过滤、右键操作、数值取消、布局保存与恢复、命令搜索及键盘执行。

examples/steps/create.gd 检查左右脚两段动画共 96 帧的身体漂移、脚踝位置、腿长和换图时机。tests/integration/steps.gd 从模板打开，在时间轴选择脚踝轨道后拖动，验证重新采样、序列化、撤销和播放。两段动作另与 Rust 对照。

2026-12-17，Windows x64，Godot 4.8 stable，Compatibility / OpenGL，AMD Radeon RX 580 2048SP。以下记录来自本机实测。原有 v0.9.0 标签保持不变，不能凭标签推断这里的能力。

## 如何复现

1. 按 [README](../README.md) 的命令安装可选测试依赖并运行 scripts/verify.ps1。它会启动多个图形窗口。脚本将测试环境的 APPDATA 指到项目内 .local，和常用工程的用户数据分开。运行前请确保本机有足够空间存放解码图层和完整的 PNG 序列。
2. 重点看 tests/integration/workflow.gd。测试从空白文档开始，用 [独立图稿](../examples/lamp/art.gd) 生成五张原始图层和一张替换图。它派发 Godot 视口的鼠标、键盘输入，经过面板和时间轴，再打开工程和导出。文件拖入、选择路径和部分菜单通过控件信号注入。没有测试操作系统文件选择器本身。它并非由真人完成的可用性研究。
3. 可在 .local/workflow 打开 lamp.anchor.json 和 lamp.motion.json，sequence.txt 指向本次生成的透明图序列。tests/integration/export.gd 单独验证截取范围、取景、取消和音频。tools/check_exports.py 使用 Pillow 和 ffprobe 解码或检查实际成片。
4. Rust 单独运行 `cargo test --release --locked`。在生成工作灯后运行 `cargo run --manifest-path ../anchor-rust/Cargo.toml --release --locked --example compare -- .local/workflow/lamp.anchor.json .local/workflow/lamp.motion.json`。对照程序检查动作名、帧率、事件、可见层顺序、UV、拓扑、贴图内容、透明度和每个整数帧的顶点。顶点偏差大于 0.01 像素即失败。
5. 完整构建用 scripts/package.ps1。打包前重跑验证。脚本通过 git archive 收集版本库文件，另行放入运行所需的引擎、依赖许可证、Rust 二进制和工作灯数据。在带有中文和空格的新目录解压，以隔离的用户配置运行包内 Godot 引擎，检查模板读写、网格、播放器项目以及两种 Rust 输入。

## 观测结果

在本地重新克隆提交 73619e4，单独安装 Python 环境并编译 Rust 后运行完整验证。以下是该轮的代表结果。构建目录的 verification.log 包含打包时的后续复测，性能数值允许随机器负载变化。

| 检查 | 实测结果 |
| --- | --- |
| 32×240 独立三点图 | 直接采样、顺序播放、重开后乱序访问的误差在六位小数内为零 |
| 双段约束 | 三组不等或等长尺寸、四种转角范围、三种越界模式，拖动和位置轨道共 5,184 个用例。最大目标误差约 0.000034 像素 |
| 工作灯交互 | 固定底座，拖动灯罩和电线，网格内部两点距离变化约 1.58 像素。图层拖放、撤销、重做、换图、存档重开、播放和导出通过 |
| 跨运行时 | Rust 直读与 Godot 烘焙对照，工作灯 48 帧 26,160 个顶点最大差 0，内置角色 48 帧 77,712 个顶点最大差 0.0000157 像素 |
| 其他对照 | 三种模式分别测试 fold 和 network 两段动作，共 180 帧，含滑轨、关节、曲线、纹理和效果堆叠，最大差约 0.000061 像素 |
| 独立 Godot 工程 | 两节点 48 帧顶点和换图一致。相同过滤下第 24 帧两个角色区域像素差 0 |
| Rust 与 Godot 图像 | 内置角色第 24 帧，最近邻设置，预乘 RGBA 平均绝对误差 0.0106 / 255 |
| 导出 | 48 张 1024 方图有内容且不触边。截取 384×240、12 帧的 GIF 和 WebP 保留透明角，MP4 视频与音频各 0.500 秒 |
| 文档安全 | 取消离开、保存后继续、磁盘冲突、恢复副本轮换、撤销分支、跨片段删改和变速冲突均有测试 |
| 耗时 | 内置角色 CPU 姿势和网格中位 4.21 ms，P95 6.03 ms。此项不含 UI、屏幕绘制和编码 |

## 长时间播放

[原始记录](playback-soak.csv) 由 tests/performance/playback.gd 的 1,800 秒模式生成。用两个 Godot 节点手动推进，切换正向、倒放、不同速度和暂停。1,800.02 秒内完成 54,004 次更新，每个播放器计入 5,021 个事件，未发现时间游标或事件顺序差异。末尾重复行来自整分钟和退出时各写一次。该轮在后续 UI 和过滤设置调整前完成。最终验证重跑短测，长测没有覆盖 Rust、编码器或连续编辑，也不能据此认定没有内存泄漏。

重跑长测可在完整验证后执行以下脚本。生成的新日志在 .local/playback-soak.csv，不会改动仓库中保留的原始记录。

```powershell
$env:APPDATA = "$PWD\.local"
godot --headless --path . --script tests/performance/playback.gd -- --seconds=1800
```

## 可选的 Windows 发布构建

需要生成 GitHub Release 附件时，在编辑器仓库执行 `scripts/package.ps1`。脚本从四个同级仓库读取已提交的文件，并在 BUILD.txt 记录四个提交号。

- Anchor-Windows-x64.zip 解压后运行 examples/Lamp.cmd 或 Anchor.cmd。采用 Godot Windows 主程序加载随包源码。未制作安装程序，也没有签名。FFmpeg 和 Python 虚拟环境需按需另装。
- Anchor-Godot.zip 包含独立播放器项目，可将 addons/anchor 复制到游戏。Anchor-source.zip 展开后为四个平级源码目录。SHA256SUMS.txt 可核对交付目录顶层文件。
- lamp.mp4 为 48 张透明 PNG 合成深色背景后的无声演示。samples/preview.gif 来自 Rust 命令行。

## 未覆盖的范围

目前没有验证 Linux、macOS、移动端和其他显卡。没有给出超大画布、数百层工程、复杂闭环、蒙版混合或变形极限的稳定性承诺。时间线上显示与编辑的是锚点及图层属性，尚无通用角色重定向、分层混合树或第三方插件隔离环境。还没有发布 GitHub Release。

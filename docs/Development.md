# 开发与验证

[工作区与检出](WORKSPACE.md) · [开发计划](../TODO.md) · [版本历史](CHANGELOG.md) · [交互走查](编辑器交互走查.md) · [性能基准](PERFORMANCE.md) · [验收记录](QA.md)

在编辑器仓库根目录执行。基础测试会同步插件并调用 Cargo，依赖编辑器、anchor-godot 和 anchor-rust 三个同级仓库。完整验证另需 anchor-spec。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/test.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/setup-psd.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/verify.ps1
```

完整验证需要 uv、Rust/Cargo、FFmpeg 与 ffprobe，并允许打开图形窗口。测试使用 .local 目录。可选的 Windows 发布构建见 [QA.md](QA.md)。

## 界面回放

[P2 制作对照与验收记录](#p2-制作对照与验收记录)列出运行顺序、首次执行与重复回放的区别、画面检查方法和结果。

完成播放器同步后，在编辑器仓库根目录用 Godot 4.8 运行以下场景。把 `godot` 换成本机可执行文件名。

```sh
godot --path . --script res://tests/integration/ui_replay.gd
godot --path . --script res://tests/integration/capsule.gd
godot --path . --script res://tests/integration/workflow.gd -- --export-workflow
```

[输入检查](../tests/integration/ui_replay.gd)在两种窗口尺寸下点击时间尺，检查搜索框焦点、按键路由和按钮命中。测试会主动遮挡和禁用按钮，确认日志报告拦截原因，移除遮挡后只触发一次点击。

[角色制作回放](../tests/integration/capsule.gd)用示例猫的头盔和两只鞋组装三层角色。导入整张素材表，预览拆分并验证各部件的位置。追加 `-- --split-checks` 测试双向切割、多选合并、取消、撤销与重做。追加 `-- --precut` 回放撤销整图后改用三张 PNG 的旧流程。回放覆盖放错锚点后的撤销、四个片段的制作与预览、保存工程及导出当前跳跃片段。Godot 播放器从保存的工程读取全部片段，依次切换待机、走路、跑步、跳跃和待机。

[辅助绑定回放](../tests/integration/binding_assistant.gd)在拆分角色和工作灯上分别用手动和辅助方式放置相同的三个点，核对坐标、所属图层和整批撤销。运行 `godot --path . --script res://tests/integration/binding_assistant.gd`，查看 `.local/workflow/assistant/binding.jsonl` 中各阶段的 `binding_time`。计时包含输入和等待，验收用的撤销、重做单独记录。追加 `-- --review` 保存预览截图，此时截图开销也计入用时。追加 `-- --playback` 可在角色绑定后转入四个动作的制作、导出和播放。

[工作灯回放](../tests/integration/workflow.gd)从空文档导入五张图片，绑定锚点、拖动关节、切换贴图、记录关键帧，保存后重开，再从格式菜单分别导出 Motion 和 PNG。文件选择使用 Godot 内嵌窗口。系统原生选择器和桌面拖入需在对应平台单独验证。

[局部加密回放](../tests/integration/refine.gd)沿用工作灯流程，在第 24 帧给电线绘制权重、框选预览、取消、单击细分和反向拖框，再验证手动增删点、撤销重做、保存重开和全片段烘焙。运行 `godot --path . --script res://tests/integration/refine.gd`，对照 `.local/workflow/refine/` 下的 `preview.png` 与 `refined.png`。运行 `godot --headless --path . --script res://tests/editor/mesh_refine.gd` 检查三角形绕序、边界、四个材料通道插值和顶点上限。

[输入驱动](../tests/integration/ui_driver.gd)提供按名称选择图层、点击属性按钮、时间尺定位、拖拽、键盘输入和带超时的条件等待。新增场景继承驱动并实现 `run()`，用 `start_trace("名称")` 启用日志。用界面输入修改工程，读取工程状态做断言。

回放结果位于 `.local/workflow/`。

- `replay.jsonl` 首行记录场景和运行参数。用同一条命令重放，按阶段和步骤编号定位输入、耗时和断言。无窗口回归单独写入 `headless.jsonl`。
- `capsule/baseline.jsonl` 和 `capsule/split.jsonl` 分别记录旧流程与拆分流程。`total` 包含从空工程操作到播放器检查的耗时。用相同窗口尺寸和素材复测。对照 `capsule/sheet.png`、`capsule/bound.png` 和 `capsule/player-*.png` 检查图层位置和鞋口接缝。
- `driver/checks.jsonl` 和 `driver/blocked-*.png` 记录命中检查。首个断言失败时查看对应目录的 `failure-*.png`。
- 对照 `binding.png`、`pose.png`、`joint.png` 和 `reopened.png` 检查姿势与关节。按 `sequence.txt` 指向的目录逐帧查看连续导出图，尤其注意关节、换图和循环边界。

## P2 制作对照与验收记录

使用 Godot 4.8 图形窗口（1180 × 750），在仓库根目录逐项运行。每次从空工程开始，回放通过视口发送鼠标和键盘输入。先将示例猫的三个部件排入同一张透明 PNG，再从这张素材表开始计时。两条路径都故意放错一个点，撤销重放后创建 idle、walk、run、jump，保存工程，烘焙当前跳跃片段，在 Godot 中读取工程并切换四个动作。

```sh
godot --path . --script res://tests/integration/capsule.gd -- --first-run
godot --path . --script res://tests/integration/capsule.gd -- --precut
godot --path . --script res://tests/integration/capsule.gd
godot --path . --script res://tests/integration/binding_assistant.gd
godot --path . --script res://tests/integration/binding_assistant.gd -- --playback
godot --path . --script res://tests/integration/shapes.gd
godot --path . --script res://tests/integration/inspect.gd
godot --headless --path . --script res://tests/editor/frame_checks.gd
godot --path . --script res://tests/integration/prop.gd
godot --path . --script res://tests/integration/review.gd
```

### 制作成本

| 路径 | 用时 | 点击 | 拖动 | 重新导入 | 手动摆放 | 放错点后撤销 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 外部预拆件回放 | 20.116 s | 60 | 31 | 1 | 3 | 1 |
| 编辑器拆分首次执行 | 16.777 s | 56 | 30 | 0 | 2 | 1 |
| 编辑器拆分重复回放 1 | 20.316 s | 56 | 30 | 0 | 2 | 1 |
| 编辑器拆分重复回放 2 | 18.754 s | 56 | 30 | 0 | 2 | 1 |

首次执行使用尚未保存过工程的 `capsule-first` 目录。再次使用该目录前需另存之前的记录。各行均为一次脚本操作，包含等待、截图和播放检查，未计入准备预拆 PNG 的外部耗时。真人首次上手耗时尚无完整样本。文件选择、窗口刷新和磁盘负载影响总时长，两次重复回放分别比旧流程多 0.2 秒、少 1.362 秒。可以确认减少了输入和外部拆件依赖，尚不能证明总耗时稳定下降。鞋子仍需移至连接位置，手工摆放也使两条路径的最终间距略有不同。

以相同的三个锚点和所属图层单独对照绑定。角色手动 718 ms，辅助 553 ms。工作灯手动 1166 ms，辅助 816 ms。结果见 `assistant/binding.jsonl` 的 `binding_time`，运行带 `--playback` 的版本前先保留该日志。

### 检查画面与数据

- `shapes` 在一张腿靴贴图上放四个点，试弯、换贴图、绘制和擦除局部牵引，核对固定区域与重开后的顶点。检查 `bend.png`、`paint.png`、`probe.png` 和 `reopened.png`。
- `inspect` 在工作灯的底座与电线交叠处检查默认顺序和第 24 帧的绘制顺序，设置上游、撤销、批量隐藏四层并恢复。给五层开启防翻转时三层无网格，应明确标出跳过原因。故意把灯罩与电线声明为接缝，验证定位、忽略、复查及撤销。翻折测试另用交换顶点的网格，验证忽略仅影响当前帧。
- `prop` 从透明图拆出软管喷嘴与独立色块。软管的四个点控制起点、弯折、分界与朝向。在第 12 帧拖动弯折点，末帧回到原位。工程保留隐藏原图，Motion 只包含可见层。比较时先过滤隐藏层，再按导出次序对齐，48 帧最大顶点偏差为 0 px，断言阈值为 0.02 px。
- `review` 依赖上面生成的角色与软管工程。在 `.local/workflow/review/` 中从左到右逐行查看每张图，每行 12 帧。四动作角色 192 帧、软管 48 帧、八足角色 72 帧、宝箱 36 帧、旗帜 72 帧。另有四条过渡序列，以 1/48 秒步长采样，第五格切换目标。检查鞋口、喷嘴分界、关节、箱盖转轴和旗缘。缩略图用于检查连续性，疑似错位应回看原尺寸截图。

### 回放观察

在工作灯上，带一个接缝探针的单帧检查耗时 8.447 ms。连续拖动的十次鼠标移动分发耗时为 0.030 至 6.106 ms，拖动期间检查 0 次，松手后检查 1 次。分发用时不包含 GPU 绘制或显示器延迟。接缝宽度和网格数量会影响单帧检查耗时。

首次重复回放在跳跃第 40 帧出现过双脚重叠。为防止丢失松键后拖走上一个点，编辑器会在收到未按左键的移动事件时结束锚点和图层拖动。用按下后直接悬停的输入验证旧点坐标不变。该回归用例覆盖一种可能原因，单张失败截图无法确定当时的事件顺序。

逐帧缩略图中，角色抬脚和落地时两只鞋保持分开，八足角色左右肢体持续可见，箱盖围绕左侧转轴开合，旗缘连续摆动。软管第一次回放中弯折后一直保持到末帧，循环会跳回原位。补入末端姿势后，喷嘴随软管回正。用 Rust 对照 `prop/hose.anchor.json` 和 `prop/hose.motion.json` 共 13,296 个顶点样本，最大偏差 0 px。完整验证的 CPU 姿势与网格基准中位数 1.240 ms，P95 为 3.110 ms。不同设备需单独测量。

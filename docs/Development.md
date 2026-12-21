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

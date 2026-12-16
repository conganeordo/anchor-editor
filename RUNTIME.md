# Anchor 运行时

选择编辑器顶部的导出类型，循环至 MOTION，导出当前片段。每个 .motion.json 独立打包贴图、三角形、逐帧顶点和动画事件。烘焙后不需要插件或关节求解器。导出的是角色本地空间，忽略编辑器缩放与平移。

## Rust

```powershell
cargo test --locked --release
cargo run --locked --release -- .local/demo.motion.json .local/frame.png 24
cargo run --locked --release -- .local/demo.motion.json .local/loop.gif
```

将本仓库用作 path 依赖，调用 anchor_runtime::Player::load(bytes) 后，可以在游戏循环里通过 sample(seconds * fps, skin) 取得可交给引擎的顶点、三角形、纹理、透明度和 UV。render(frame, size, scale, skin) 另提供 CPU 参考光栅化。events() 提供事件列表。示例 CLI 第三个参数为浮点帧号，第四个为可选套装名。CLI 的 GIF 为 512 方图，PNG 为 1024 方图。

## Godot

- 运行时只需要 motion_player.gd。挂到 Node2D，source 指向 .motion.json。设置 playing、speed、skin，调用 seek(frame)，或连接 animation_event 信号。
- 如果需要运行时修改锚点，使用可编辑工程和 anchor_player.gd。将 rig.gd、limb_solver.gd、stage.gd、document.gd、effects.gd、motion.gd、mesh_tools.gd 一并放在 Godot 工程根目录。source 指向 .anchor.json，节点支持 play_clip、set_skin、seek。导出项目时包含 JSON 文件。

## 一致性验收

test.ps1 生成 .local/demo.motion.json。用 Rust CLI 渲染第 24 帧到 .local/rust.png，用 Godot 图形模式运行 `--path . -- --compare` 生成 .local/godot.png。运行 .local/psd/Scripts/python.exe tools/compare.py 校验形状、非空和预乘 RGBA 平均绝对差。两端都用最近邻采样，目标低于 2/255。该测试针对单个对照帧，不能保证极端网格重叠时逐像素相同。

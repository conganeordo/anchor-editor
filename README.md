# Anchor · 2D 锚点动画编辑器

用共享锚点连接图层，在时间轴上制作动作。一个点可以带动整层，多个点可以让连续贴图弯曲。支持导出图集、视频和可在 Godot 或 Rust 播放的动画。

## 下载 v0.10.0

在 [GitHub Releases](https://github.com/conganeordo/anchor-editor/releases/tag/v0.10.0) 选择适合的压缩包。

| 文件 | 用途 |
| --- | --- |
| `Anchor-Windows-x64.zip` | 完整解压到可写目录，双击 `Anchor/Anchor.cmd`。已包含 Godot 和 Rust 运行时。 |
| `Anchor-Godot.zip` | 用 Godot 4.8 标准版导入 `GodotPlayer/project.godot`，按 F5 对照播放原工程和烘焙动作。内置 Windows x64 动态库。 |
| `Anchor-source.zip` | 同一版本的编辑器、Godot 插件、Rust 核心和格式规范源码。完整解压后四个目录保持并列。 |

便携包里可以双击 `examples/Lamp.cmd` 打开工作灯，或用 `examples/Gallery.cmd` 试播八足角色、宝箱和旗帜。视频及 GIF、WebP 编码需另装 FFmpeg，PSD 导入需配置 [Python 环境](docs/Guide.md#导出和依赖)。

## 从源码启动

安装 Godot 4.8 标准版、Rust 1.94+ 和平台链接器。把三个仓库克隆到同一目录，在 PowerShell 中执行以下命令。将 Godot 加入 PATH 或把 GODOT 设为引擎可执行文件路径。

```powershell
git clone https://github.com/conganeordo/anchor-rust.git
git clone https://github.com/conganeordo/anchor-godot.git
git clone https://github.com/conganeordo/anchor-editor.git
cd anchor-editor
./scripts/sync-runtime.ps1
```

同步脚本编译本机播放器。随后用 Godot 导入 project.godot 并按 F5。Windows 也可直接双击 Anchor.cmd，它会在源码启动时自动同步。

## 第一个动作

1. 打开内置星际猫，选中需要绑定的图层。按 A，在贴图内单击添加锚点。已有锚点可以直接使用。
2. 按 V 拖动锚点，观察连接层。在第 0 帧按 K 记录姿势。
3. 点时间尺第 24 帧，移动锚点并再次按 K。按空格播放，Ctrl+Shift+S 另存工程。

[星际猫图解教程](docs/Anchor-快速上手.html) 可下载后用浏览器打开。也可以用 Ctrl+O 打开[宝箱](examples/gallery/chest.anchor.json)、[旗帜](examples/gallery/flag.anchor.json)或[八足角色](examples/gallery/spider.anchor.json)。

## 制作与接入

- [工作区、编辑操作与导出](docs/Guide.md) · [层序与批量绑定](docs/DELIVERY.md)
- [造型与接触](docs/Authoring.md) · [连接与修正](docs/Connections.md) · [连续形变](docs/Deformation.md)
- [二次运动与体检](docs/SecondaryMotion.md) · [关键帧、姿势与自动化](docs/AnimationTools.md)
- [接入 Godot 和 Rust](docs/RUNTIME.md) · [开发与验证](docs/Development.md)

v0.10.0 · Compatibility · [MIT](LICENSE)

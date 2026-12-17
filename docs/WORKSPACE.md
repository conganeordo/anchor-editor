# Anchor 工作区

[开发清单](../TODO.md) · [启动与验证](../README.md) · [运行时接入](RUNTIME.md)

| 仓库 | 工作目录 | 负责内容 |
|---|---|---|
| 编辑器 | 根目录 | Godot 编辑器、示例、跨仓回归和发布 |
| anchor-godot | [addons/anchor](../addons/anchor) | 共享工程模型、求解器、变形、渲染与 Godot 播放器 |
| anchor-rust | [packages/rust](../packages/rust) | Rust 库、命令行和独立测试 |
| anchor-spec | [packages/spec](../packages/spec) | 文件规范、JSON Schema、效果接口 |

主仓库记录三个子模块的提交。原有版本标签和拆分前的完整历史保留在主仓库。组件仓库保留各自文件的相关历史。

## 获取和更新

当前本地源是 D 盘根目录的 anchor 和三个同级裸仓库 anchor-godot.git、anchor-rust.git、anchor-spec.git。日常改代码直接在表中的工作目录操作。不要在裸仓库里编辑文件。

在这台机器上检出到新目录时，用以下命令。仅对可信本地源临时允许 file 协议。

```powershell
git -c protocol.file.allow=always clone --recurse-submodules D:/anchor D:/anchor-copy
```

已有 Git 检出可在工作区根目录执行 `git -c protocol.file.allow=always submodule update --init --recursive`。子模块通常处于分离 HEAD，开发前在该组件中切换到分支。先提交组件并同步其来源，再在根仓库提交更新后的指针。用 `git submodule status` 核对版本。将来发布到同一组织时，保持三个组件与主仓同级且名称匹配 .gitmodules，先发布组件再发布主仓。

## 找文件

- `editor/editor.gd` 保留编辑器状态、生命周期和动作入口。`editor/ui` 管理界面、快捷键、布局。`editor/project` 管理会话、文件、恢复和 PSD。
- `editor/rigging` 管理图层、锚点、网格、外观。`editor/animation` 管理曲线、轨道、时间轴与片段。`editor/export` 管理导出界面、烘焙和任务。
- `tests/core` 是核心测试，`tests/editor` 是编辑交互，`tests/integration` 覆盖导出、跨运行时与便携包，`tests/performance` 是性能与长测。
- `scripts` 提供 PowerShell 入口，`tools` 是辅助工具，`examples` 包含示例和启动器。`build` 和 `.local` 存放本机产物，不入库。

## 离线分发

直接使用 Anchor-source.zip 可获得展开后的四仓源码。带历史迁移需同时保存 Anchor.bundle、Anchor-godot.bundle（Godot）、Anchor-rust.bundle 和 Anchor-spec.bundle。组件包以 HEAD 为入口，主仓包以 main 为入口。Windows 便携包自带引擎，运行 Anchor.cmd 即可。

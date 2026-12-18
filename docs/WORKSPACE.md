# Anchor · GitHub 工作区

工作区是一个普通目录。每个子目录都是独立的 Git 仓库，有自己的提交、分支、远端和版本标签。

| 仓库名 | 用途 |
|---|---|
| anchor-editor | 编辑器、示例、路线图、跨仓测试 |
| anchor-godot | GDExtension、资源导入、Godot 节点与渲染 |
| anchor-rust | 共享动画核心、命令行与测试 |
| anchor-spec | 文件格式、JSON Schema、效果接口 |
| anchor-orbit | 横版游戏、角色工程与运行时回归 |
| anchor-python | Python SDK、打包配置和程序化动画示例 |
| anchor-skills | Agent Skill、命令参考和工作流示例 |

## 从 GitHub 获取

在同一个空目录内运行。将 OWNER 换成 GitHub 用户名或组织名。只开发编辑器时，前三条克隆命令就够了。

```sh
git clone https://github.com/OWNER/anchor-editor.git
git clone https://github.com/OWNER/anchor-godot.git
git clone https://github.com/OWNER/anchor-rust.git
git clone https://github.com/OWNER/anchor-spec.git
git clone https://github.com/OWNER/anchor-orbit.git
git clone https://github.com/OWNER/anchor-python.git
git clone https://github.com/OWNER/anchor-skills.git
```

## 日常开发

进入 `anchor-editor`。Windows 下设置 GODOT 为 Godot 4.8 可执行文件，或者让 PATH 提供 godot4 或 godot。运行 Anchor.cmd 会用 Cargo 编译原生扩展，并将同级 anchor-godot 的脚本、动态库和许可同步到本机的 `addons/anchor/`。此目录由 Git 忽略，修改播放逻辑请编辑源仓库。用 Godot 编辑器打开 project.godot 前、更新播放器后，运行一次同步。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/sync-runtime.ps1
```

需要 Rust 1.94+ 和平台链接器。其他系统先在 anchor-godot 中执行 `pwsh -File scripts/build-native.ps1`，再将 `anchor-godot/addons/anchor/` 的内容和仓库根目录的 LICENSE 复制到该目录。Rust 的独立测试可在 anchor-rust 内用 `cargo test --locked` 运行。编辑器完整验证见 [README](../README.md)。

## 首次发布

先在 GitHub 创建七个同名空仓库。不要在 GitHub 自动初始化 README 或许可证。每个仓库单独查看 `git status`、提交记录和准备发布的内容。以下以编辑器为例，其余六个替换目录名与远端仓库名。若已经从 GitHub 克隆，跳过添加 origin。

```sh
cd anchor-editor
git remote add origin https://github.com/OWNER/anchor-editor.git
git push -u origin main
```

日常只在修改过的仓库中提交并推送。跨仓改动应在各个 PR 中注明需要搭配的提交。编辑器保留拆分前的提交和标签，发布前也应检查历史中是否有不希望公开的信息。无需先生成归档。

## 找文件

- `editor/editor.gd` 保留编辑器状态、生命周期和动作入口。`editor/ui` 管理界面、快捷键、布局。`editor/project` 管理会话、文件、恢复和 PSD。
- `editor/rigging` 管理图层、锚点、网格、外观。`editor/animation` 管理曲线、轨道、时间轴与片段。`editor/export` 管理导出界面、烘焙和任务。
- `tests/core` 是核心测试，`tests/editor` 是编辑交互，`tests/integration` 覆盖导出、跨运行时与便携包，`tests/performance` 是性能与长测。
- `scripts` 提供 PowerShell 入口，`tools` 是辅助工具，`examples` 包含示例和启动器。`build` 和 `.local` 存放本机产物，不入库。

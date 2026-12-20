# 开发与验证

[工作区与检出](WORKSPACE.md) · [开发计划](../TODO.md) · [版本历史](CHANGELOG.md) · [交互走查](编辑器交互走查.md) · [性能基准](PERFORMANCE.md) · [验收记录](QA.md)

在编辑器仓库根目录执行。基础测试会同步插件并调用 Cargo，依赖编辑器、anchor-godot 和 anchor-rust 三个同级仓库。完整验证另需 anchor-spec。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/test.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/setup-psd.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/verify.ps1
```

完整验证需要 uv、Rust/Cargo、FFmpeg 与 ffprobe，并允许打开图形窗口。测试使用 .local 目录。可选的 Windows 发布构建见 [QA.md](QA.md)。

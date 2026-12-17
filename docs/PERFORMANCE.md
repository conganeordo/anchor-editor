# Anchor 性能基准

2026-12-17 在同一台 Windows 机器上使用 Godot 4.8 stable 和 Rust release 构建。基线为 editor df2c779、godot b863331、orbit d080d12、rust e64d43e。两边使用同一份基准脚本和角色资源，编辑器加载对应版本的 Godot 插件。

## CPU 耗时

每格为中位数 / P95，单位为微秒。每项各跑一轮，适合定位热点。机器负载、模型复杂度和缓存命中率都会影响结果。

| 操作 | 优化前 | 优化后 |
| --- | ---: | ---: |
| 编辑器半帧步进定位 | 9654 / 16153 | 1368 / 2180 |
| 编辑器重复刷新同一姿势 | 4499 / 8202 | 128 / 192 |
| 烘焙单帧采样 | 5191 / 7750 | 1492 / 2414 |
| Godot 待机 | 4556 / 7103 | 2166 / 2883 |
| Godot 行走 | 4840 / 7593 | 2247 / 4362 |
| Godot 跑步 | 4886 / 8466 | 2224 / 3627 |
| Godot 战斗 | 4669 / 8091 | 2158 / 3362 |
| Rust 待机 | 112.240 / 169.245 | 52.178 / 80.451 |
| Rust 行走 | 109.112 / 173.325 | 48.120 / 79.035 |
| Rust 跑步 | 107.631 / 131.571 | 49.048 / 80.760 |
| Rust 战斗 | 109.253 / 129.039 | 55.457 / 93.485 |
| Rust 跳跃 | 130.325 / 179.617 | 63.946 / 91.335 |

编辑器每项预热 12 次再测 192 次。烘焙只计 Bake.sample，完整导出的 JSON 编码和磁盘写入另计。Godot 测 Orbit Cat 的 actor.advance，每次推进 1/60 秒，预热 12 次再测 180 次。Rust 测 Project.sample，每组 64 次取平均，预热 5 组再统计 100 组，脚本原始单位为纳秒。两个播放器的测量范围不同，均不含 GPU 绘制。

Godot 预计算变形权重和距离，每个 rig 最多缓存 64 份拟合表和 128 份最近网格，达到上限时清理。自定义网格和效果绕过最近网格缓存。游戏将同一物理帧内的姿势调整合并刷新。Rust 预计算绑定数据，CPU 光栅化的像素标记从 usize 改为 u8，在 64 位系统上 1024 × 1024 的标记缓冲从 8 MiB 降到 1 MiB。该数字仅覆盖这一块缓冲。

## 复测

在各仓库根目录执行，先按项目说明导入资源并同步插件。对旧版本复测时也复制相同的基准脚本和带固定随机种子的回放测试。

```sh
# anchor-editor
godot --headless --path . --script res://tests/performance/pipeline.gd
godot --headless --path . --script res://tests/core/mesh_cache.gd

# anchor-orbit
godot --headless --path . --script res://tests/bench.gd
godot --headless --path . --script res://tests/motion.gd
godot --path . --audio-driver Dummy --disable-vsync --fixed-fps 60 --quit-after 2000 --script res://tests/feet.gd
godot --path . --audio-driver Dummy --disable-vsync --fixed-fps 60 --quit-after 2000 --script res://tests/play.gd

# anchor-rust
cargo run --release --locked --example bench -- ../anchor-orbit/art/Orbit.anchor.json
cargo test --release --locked
```

## 回归结果

- 图形模式下同一路线首次通关回放从 20.59 秒缩短至 14.05 秒。固定时间步并关闭垂直同步，墙钟时间包括启动和截图，不能换算为实际游戏帧率。
- 再用种子 7411 固定粒子后，两版 .local 下的 feet.csv 共 180 帧，连同 2 张脚部拼图及 6 张关卡截图逐文件哈希一致。25 种切换与接地测试通过。重新导出的 Windows PCK 完成全关，共跳跃 8 次、击败 4 个敌人、收集 26 颗星。
- 编辑器验收覆盖 5184 个肢体姿势、播放一致性 180 次更新和 26 个事件。Godot 与 Rust CPU 渲染的预乘 RGBA 平均绝对误差为 0.0106 / 255。

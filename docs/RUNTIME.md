# Anchor 运行时接入

两种输入都能用于 Godot 和 Rust。可编辑工程使用 `anchor=2`，按时间重新计算关节和网格。动作包使用 `anchor_motion=1`，记录单片段的可见图层和逐帧顶点。编辑器选择 MOTION 即可生成。后者可以播放宿主不支持的插件效果，代价是文件变大，中间帧按邻近顶点线性插值。

## 原地播放

编辑器 v0.11.0 可为片段选择参考锚点和原地轴。可编辑工程需要同版源码构建的运行时，Windows x64 可直接使用发行包附带的 Godot 示例中的插件。Motion 文件已写入修正后的顶点及挂点，可继续用支持 AVM1 的播放器读取。游戏应通过自身的角色逻辑应用真实位移。Godot 的 `show_authored_motion` 可在调用 `seek` 前开启，以预览可编辑工程的原始轨迹。

## Godot 4.8

从源码接入时，先在与 anchor-rust 平级的 anchor-godot 仓库中执行 `pwsh -File scripts/build-native.ps1`。将 `anchor-godot/addons/anchor/` 的内容和仓库根目录的 LICENSE 复制到游戏的 `addons/anchor/`。如需独立示例，可解压选择性构建的 Anchor-Godot.zip，导入 GodotPlayer/project.godot。左边播放工程，右边播放动作包。空格切换播放，R 反向，方向键逐帧，Home 归零。这个工程不依赖编辑器。可将 `addons/anchor` 整个复制到自己的项目，保留 anchor.gdextension 和 bin 下对应平台的动态库。工程和动作包都依赖 AnchorCore。JSON 在导出游戏时要作为非资源文件一并打包。

```gdscript
extends Node2D

var actor=preload("res://addons/anchor/playback/anchor_player.gd").new()

func _ready():
    actor.playing=false
    add_child(actor)
    actor.position=Vector2(360,260)
    actor.animation_event.connect(func(event): print(event))
    if actor.load_file("res://samples/lamp.anchor.json"):
        actor.play()
```

- 两种节点都支持 play(from_start)、pause、stop、seek(frame)、advance(seconds)、set_skin(title) 和 animation_finished 信号。传空字符串清除套装覆盖。loop 控制循环，speed 可为负。需要手动驱动时先 pause，再调用 advance，避免重复推进。
- 工程播放器另有 play_clip(title, fade_seconds)，切换时冻结当前显示姿势，混合锚点、旋转、缩放与透明度，过半切换贴图。可随时打断。未知名称返回 false，不改变当前动作。运行时调用 actor.view.rig 修改数据后请注意，下一次采样可能由轨道重写这些值。工程可由 Godot 兼容读取旧版 anchor=1，重新另存后再交给 Rust。
- 两种节点默认跟随宿主纹理过滤。需要与 Rust CPU 参考结果比较时，把节点的 texture_filter 设为 CanvasItem.TEXTURE_FILTER_NEAREST。

## Rust

在便携包根目录下执行，源码环境可用 `cargo run --manifest-path ../anchor-rust/Cargo.toml --release --locked --` 替代程序名。

```powershell
.\anchor-runtime.exe samples/lamp.anchor.json --list
.\anchor-runtime.exe samples/lamp.anchor.json frame.png 24
.\anchor-runtime.exe samples/lamp.motion.json loop.gif
.\anchor-runtime.exe samples/lamp.anchor.json crop.png 12.5 --size 640x480 --center 15,0 --height 460
```

第三个位置参数是帧号，第四个是套装名。--clip 指定工程片段，默认使用保存时的活动片段。未知套装在未定义它的层上沿用当前贴图。CLI 默认取景中心为原点、高度 512 个单位，PNG 默认输出 1024 方图，GIF 默认 512 方图。CLI 不自动套用编辑器的导出范围或音频设置。GIF 按累计时长分配百分之一秒的帧间隔，超过 100 fps 会拒绝。

将 anchor-rust 仓库作为 Cargo path 依赖，包名 `anchor-runtime`。Project::load 解析工程，Player::load 解析烘焙动作。下面的代码演示独立播放时钟。可让多个实例借用同一个只读动画。

```rust
use anchor_runtime::{Playback, Project, render_draws};

fn update(bytes: &[u8]) -> Result<(), String> {
    let project = Project::load(bytes)?;
    let mut clock = Playback::new(&project);
    for event in clock.play(true).events { println!("{event}"); }
    let tick = clock.tick(1.0 / 60.0)?;
    for name in tick.events {
        println!("{name}");
    }
    let draws = clock.sample(None);
    let _pixels = render_draws(draws, 640, 480, 1.0, [0.0, 0.0])?;
    Ok(())
}
```

实际游戏中在加载时建立工程和时钟，每次更新仅调用 tick 和 sample。Draw 提供顶点、UV、三角形、贴图和透明度，宿主可以用自己的 GPU 渲染。Project 另有 clips、select_clip 和 anchors。项目自定义插件无法由 Rust 直接执行，遇到启用的未知效果将返回错误，可先通过编辑器烘焙。

## 独立控制多片段工程

```rust
use anchor_runtime::{Mixer, Project};

fn start(bytes: &[u8]) -> Result<Mixer, String> {
    let mut actor = Mixer::new(Project::load(bytes)?);
    for event in actor.play_clip("idle", 0.0)?.events { println!("{event}"); }
    actor.tick(0.5)?;
    for event in actor.play_clip("run", 0.25)?.events { println!("{event}"); }
    actor.tick(1.0 / 60.0)?;
    let _draws = actor.sample(None);
    Ok(actor)
}
```

把 Mixer 保存在角色实例中。每帧用 tick 推进秒数并处理返回的事件，sample 返回绘制数据。pause、resume、seek 分别暂停、继续、按帧定位。speed 为负时倒放，looping=false 时保留终态。未知名称返回错误，当前动作不受影响。

## 通用样例

在空 Godot 4.8 项目中放入 addons/anchor，将 anchor-editor/examples/gallery 下的三个工程文件复制到 samples 目录。复制 examples/player 中的 gallery.gd 和 gallery.tscn 到项目根目录，运行 gallery.tscn。示例使用 1024 × 580 的视口。也可直接从编辑器仓库运行 examples/Gallery.cmd。

```gdscript
# 工程已加载。箱子设置 actor.loop = false，角色和旗帜保持循环。
func switch_to(title: String):
    if not actor.play_clip(title, 0.25):
        push_warning("Unknown clip: " + title)
```

切换时只派发目标片段事件。过渡从当前画面冻结的姿势开始，动态效果继续取目标片段时钟。已烘焙的单个动作包没有片段切换功能。

## 事件语义

正向重播或切换片段立即交付一次第 0 帧事件。继续播放和直接 seek 不触发事件。正向推进在 (旧帧, 新帧] 触发，倒放在 [新帧, 旧帧) 触发。跨多圈时按照经过顺序投递，循环边界正向先终点后起点，反向先起点后终点。Rust 的 tick 在暂停时不推进。单次跨过 65,536 个以上循环标记会拒绝该次推进，可以改为 seek 或将步长拆小。

非循环时动作包在末尾保留最后一个可见帧，工程可以采到作者在终点写入的额外姿势。相同整数帧的顶点对照与透明度验证方法见 QA.md。

## 跨运行时回归

在编辑器仓库运行 scripts/verify.ps1。独立 Godot 项目执行 gallery.tscn -- --trace，输出三个工程的参考轨迹。Godot 退出后，Rust 使用相同片段指令与每步 1/24 秒的步长通过同一核心计算。

```powershell
cargo run --manifest-path ../anchor-rust/Cargo.toml --release --locked --example transitions -- .local/GodotPlayer
```

对照 504 个采样。锚点和顶点偏差须小于 0.01 像素，透明度偏差小于 0.00001，帧号偏差小于 0.000001。事件顺序和播放状态须一致。另测两倍速倒放。旧格式读取见 tests/core/checks.gd。

## 运行时控制与导出

Godot 的 AnchorPlayer 和 Rust 的 Mixer 均支持按唯一名称设置目标、释放、查询挂点和临时覆盖贴图。先取样并混合动画，再在工程坐标中按权重插值到目标，然后求解。绝对锁定和旧式固定点拒绝直接控制，阻断只阻止反向牵引，显式目标优先于上游跟随。不可达时段长和限位会修正最终位置。同一刚性定位组上的冲突控制跳过该组。释放后重新取样，不累计上一帧控制量。贴图覆盖优先于皮肤和动画，清空覆盖即可恢复。

[制作与交付操作](DELIVERY.md) 说明批量导出、挂点、图层顺序和烘焙限制。

# 星际猫动作工程

在 anchor-editor 根目录运行，需先同步 anchor-godot 播放器。

```sh
godot --headless --path . --script res://examples/orbit/create.gd
godot --path . --script res://examples/orbit/roundtrip.gd
```

第一步基于内置猫生成 .local/Orbit.anchor.json。第二步在编辑器里打开、切换片段并另存 .local/Orbit.saved.anchor.json。完成后将另存结果放入独立的 anchor-orbit 游戏项目，路径为 art/Orbit.anchor.json。重新生成不会自动覆盖已手工编辑的游戏角色。

五段动画共用原画和锚点。跑步和行走步距按游戏速度反算，双段腿使用前屈解。combat 的 strike 事件对应第 7 帧，游戏读取右腕挂点定位攻击。更改动作速度时应同步检查游戏里的速度与接地时序。

跑步片段使用 40 fps 的 20 帧周期，左右脚落地和抬脚均在整数帧上。步行与跑步的支撑期分别占整个周期的 50% 和 35%。生成器使用髋到踝的实际距离做两段投影，并写入独立的脚踝轨道。生成时保留接地折点和事件，检查每个原始姿势中的肢段长度。

在片段菜单选择「精简关键帧…」可再次按位置和旋转容差精简当前片段，支持一步撤销。首尾、事件所在键、顺序键所在帧和非线性段边界保留。容差针对线性轨道的原始数值，经过约束求解后应再检查画面。

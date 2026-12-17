# 星际猫动作工程

在 anchor-editor 根目录运行，需先同步 anchor-godot 播放器。

```sh
godot --headless --path . --script res://examples/orbit/create.gd
godot --path . --script res://examples/orbit/roundtrip.gd
```

第一步基于内置猫生成 .local/Orbit.anchor.json。第二步在编辑器里打开、切换片段并另存 .local/Orbit.saved.anchor.json。完成后将另存结果放入独立的 anchor-orbit 游戏项目，路径为 art/Orbit.anchor.json。重新生成不会自动覆盖已手工编辑的游戏角色。

五段动画共用原画和锚点。跑步和行走步距按游戏速度反算，双段腿使用前屈解。combat 的 strike 事件对应第 7 帧，游戏读取右腕挂点定位攻击。更改动作速度时应同步检查游戏里的速度与接地时序。

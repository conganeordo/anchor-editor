# Anchor JSON 草案 1

UTF-8 JSON 对象。字段 anchor 为整数 1。坐标用 { "x": 0, "y": 0 } 表示，右和下为正，单位为画布像素。角度为弧度，顺时针为正。数组索引从零开始。

- mode 为 0 限制、1 联动、2 拉伸。cursor 为当前帧，范围 0 至 48。
- points 按索引保存共享锚点。p 为当前世界位置，fixed 为布尔值。
- layers 由后向前绘制。title 是名称，origin 是未旋转左上角，size 是显示尺寸，angle 为可选的初始旋转角，默认零。visible、soft、wind 分别控制可见、柔性和风力，wind 缺省为关闭。
- 图层的 ids 引用 points，local 与其一一对应，记录在 size 矩形内的未旋转局部位置。柔性层按顺序连接相邻点，刚性层连接所有点对，静止距离来自 local。assets 为 Base64 PNG 字符串数组，variant 是当前贴图索引。所有贴图共用 size 和 local。
- frames 每项有整数 frame 和 pose。pose.p 按 points 顺序记录位置，pose.v 按 layers 顺序记录贴图索引。每秒 24 帧，循环区间 [0,48)。两端以最近姿势填充，空轨使用当前姿势。位置线性插值，非拉伸模式随后投影距离约束。贴图使用前一关键帧值。
- rig.gd 为当前参考求解器。网格按 22 × 22 单元划分，柔性使用局部加权旋转拟合。风力在变形后按帧号和 UV 计算。stage.gd 负责纹理三角形绘制。

本草案尚未冻结，未承诺向后兼容或跨实现逐像素一致。

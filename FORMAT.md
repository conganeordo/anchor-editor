# Anchor 开放格式 · 0.9

MIT。采用 UTF-8 JSON，数组零基索引，坐标原点在角色中心，x 向右、y 向下，单位为画布像素。贴图均为无 data URI 前缀的 Base64 PNG。扩展字段允许忽略，未知主版本必须拒绝。Schema 描述结构，跨数组引用和字节长度由实现另行验证。

## 可编辑工程 .anchor.json

[JSON Schema · anchor=2](spec/project.schema.json)。顶层 current 是片段名，cursor 是浮点帧号。旧版 anchor=1 使用顶层 frames，读取时升级为 48 帧、24 fps 的主动画。序列化后的向量采用 {"x":0,"y":0}。

- points 存储世界位置 p、固定标志 fixed、可选名称 title、质量 mass 和变形权重 influence。后两项默认 1。rail 记录滑轨原点，axis 为顺时针角度。hinge 为 [起点索引,终点索引,最小角,最大角]，以传入方向到传出方向的有符号夹角计，直线为 0°。
- 点可带上游索引 parent（从 0 开始，省略为无上游），禁止自引用和环。布尔字段 follow 默认 true，block、locked 默认 false。locked 优先于姿势、位置轨道和求解，使用点的 p。独立位置目标以世界坐标给出，未指定目标的跟随点按上游位移平移一次。block 点允许继承和主动移动，但约束投影权重为零。存在 block 或 locked 的连通组禁止越界联动平移。旧 fixed 保留原语义。相对坐标由两点位置相减得到。
- layers 按从后至前绘制。title、origin、size、visible、soft、assets、variant、ids、local 为基础信息。origin 为未旋转左上角，angle 为弧度，零点层绕中心旋转，单点层绕锚点旋转，两个及以上的点决定图层方向，size 为贴图显示尺寸。ids 无重复地引用 points，等长 local 记录局部像素坐标。刚性层约束所有点对，柔性层约束相邻点对。mode 为 0 限制、1 联动、2 拉伸。固定点不参与距离分配，其余位移按质量倒数分摊。
- assets 为贴图数组，variant 为当前索引。可选的 asset_names 是与 assets 等长的非空字符串数组，用于编辑器内显示。调整贴图顺序时同步更新当前索引、各片段的姿势和 rest、独立换图轨以及套装。skins 从套装名映射至索引。opacity 默认 1，base_opacity 为没有独立透明度轨时的回退值。group、locked 仅用于编辑。自定义网格 coords 是归一化 UV 向量，tris 为按三元组排列的顶点索引，weights 与顶点一一对应，从 0 刚性到 1 柔性。protect 启用翻转保护。wind 和 effects 详见 [效果接口](EFFECTS.md)。
- clips 的 title 唯一，length 为终点帧，fps 为帧率，循环范围 [0,length)。frames 项有 frame 和 pose，pose.p 与 points 等长，pose.v 与 layers 等长。pose.curve 可选，未指定时使用线性插值。相邻姿势经当前出段曲线采样后投影距离和角度约束，贴图取左值，区间外用最近值。events 项为 t 和 name。guide 是可选的 Base64 MP3，可用于编辑预览和 MP4 音轨。rest 为可选的片段初始姿势，结构与 pose 相同。只有独立轨道而没有全身帧的片段，从 rest 还原，再计算每条轨道。旧文件缺此字段时使用打开文件时的姿势。
- 对象的 tracks 以片段名为键，内层按属性名映射到时间严格递增的数组。锚点 p、图层 opacity、turn（角度制旋转）、magnify（正倍率）和 variant 的样本有 t、value、curve。curve 为 linear、step 或两个纵向控制值 [a,b]，归一化时间 u 的插值因子为 3(1−u)²ua + 3(1−u)u²b + u³。也接受四元组 [x1,y1,x2,y2]。将时间映射到以 (0,0)、(x1,y1)、(x2,y2)、(1,1) 为控制点的三次曲线，在 x 轴反求参数后获取 y。控制值归一化为 0 到 1。variant 必须阶跃。先采样全身，再覆盖属性，若位置改变再次投影约束。求解时先保持独立轨道目标点，让邻点调整位置，再放开目标以消除约束冲突。不可达的目标仍会受到距离、关节和其他点影响。
- rig.gd 与 limb_solver.gd 是参考求解器。固定基点、单中间关节和叶端点组成的两段支链用余弦定理求精确目标，取合法弯曲区间内距离目标最近且延续原来弯曲方向的解。闭环和其他网络使用迭代投影。局部加权旋转拟合以静止图层为输入。对仅仿射变换的层只发出四个顶点。默认可变形网格为 22×22 单元。效果按堆栈顺序执行，最后混合刚性和柔性结果并按需检查翻转。

### 可选的导出构图

每片段可保存 render 字段。width 和 height 为输出像素，中心 (x,y) 和 view_height 使用世界空间单位。可视宽度为 view_height × width / height。范围为 [start, until)，until=0 代表片段末尾。audio 表示 MP4 是否嵌入参考音轨。烘焙动作只裁切时间范围，不裁切世界空间。文档读取器验证尺寸、总像素和范围。FFmpeg 进程在完成后通过 [Godot OS API](https://docs.godotengine.org/en/stable/classes/class_os.html#class-os-method-get-process-exit-code) 检查退出状态。

## 烘焙动作 .motion.json

[JSON Schema · anchor_motion=1](spec/motion.schema.json)。单片段，无项目依赖。name 是片段名，fps 为帧率，帧数取 frames 数组长度。events 与工程同义。layers 只包含可见图层，顺序为画家顺序。

每层 name 为名称，uv 为 [u,v] 数组，左上为 [0,0]，右下为 [1,1]。triangles 为三角形索引，images 为贴图数组，skins 为套装名到贴图索引映射。每帧按层提供同等数量的状态。每个状态的 xy 是 Base64 编码的小端 IEEE 754 float32 交错序列 x0,y0,x1,y1,…，解码长度必须等于 8 × UV 数量。位置为角色空间绝对坐标。variant 是贴图索引，opacity 范围 0 至 1。

时间换算为秒数乘 fps，对帧数取非负余数。顶点和透明度逐帧线性插值，最后一帧的下一帧为第 0 帧。贴图按当前整数帧阶跃，外部套装优先。用普通 source-over 合成，贴图 alpha 乘图层透明度。CPU 参考使用最近邻，Godot 跟随宿主过滤设置。参见 [Godot 与 Rust 集成](RUNTIME.md)。

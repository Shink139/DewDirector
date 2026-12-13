# 单角色播放说明

本功能在当前地图段内模拟一个角色。全局脚本仍是唯一编辑数据。播放时读取段内全局指令并保留原始索引，包括角色列表里没有的 pause。其他角色保持编辑预览状态。遇到未定位的跨图角色先等待 warp，在此之前没有可画的位置。

## 模块与接口

- actor_state.gd 的 trace 和 before 按半开区间计算状态。runtime 模式处理 Farmer 传送清帧，以及 NPC 的 showFrame 翻转差异。编辑模式沿用旧的静态预览。
- actor_player.gd 的 prepare 接收脚本模型、角色名、场景段、全局起点索引和贴图配置。负起点代表该段全部行动。每次 prepare 构造临时指令快照，保留同一 move 中选中角色的参数位置和末尾布尔值。没有持久化第二份行动表。
- advance(delta) 接收真实秒数，统一转换为倍率调整后的毫秒预算。在等待到期、转角和到达目标时拆分步长并消费剩余时间。motion 和 animation 相互独立。pose 输出脚底格左上角的浮点像素、帧、翻转、方向及可见性。stop 同时清除任务，restart 复用范围。完整事件预览由 [全局调度器](EVENTS.md) 推进多个实例的 tick_tasks。
- editor.gd 的 _process 推进时钟，map_view.gd 使用临时绘制状态，继续遵循 16×16 网格及左下格脚底定位。独立的末帧展示时间不计入模拟耗时。

## 1.6.15 校准

参考 [Dannode36 的 1.6 反编译仓库](https://github.com/Dannode36/StardewValleyDecompiled)、[事件格式 Wiki](https://stardewvalleywiki.com/Modding:Event_data)，并对照本机 Stardew Valley.dll 1.6.15.24356 的方法体。未将游戏源码或程序集打包。参数集中在 rules.gd。

| 行为 | 调用依据及预览规则 |
|---|---|
| 移动单位 | Event.getPositionAfterMove、UpdateBeforeNextCommand、Character.MovePosition、GameRunner 固定步进。原版一格 64 像素，编辑器一格 16 像素。按名义每秒 60 次更新换算，每秒编辑器像素为 speed × 60 × 16 / 64。默认 2 即每秒 30 像素，约 533.3 ms 一格。 |
| NPC 速度 | NPC 构造函数和 NPC.Halt 将 speed 设为 2。Event.DefaultCommands.Speed 直接赋值。移动到达时 Halt 后恢复 2。Wiki 所列默认 3 与本机方法不同。没有把所有 animate 都当作 Halt。 |
| Farmer 速度 | Event.InitializeEvent、Move、Farmer.setRunning、getMovementSpeed。事件步行基础值 2，speed farmer n 覆盖 farmerAddedSpeed，等效 2 + max(0, n - 2)，持续至再次设置。 |
| 行走 | Character.MovePosition、AnimatedSprite.AnimateUp/Right/Down/Left。普通 NPC 上右下左起始帧 8、4、0、12，每组连续四帧。名义间隔 175 − 25 × (speed − 2) ms，按无额外加速处理，最短一个模拟 tick。 |
| Farmer 行走 | Farmer.updateMovementAnimation 和 FarmerSprite.getAnimationFromIndex 的普通空手行走。上 13/12/14/12，右 7/6/8/6，下 1/0/2/0，左用右序列水平翻转，每帧 200 ms。使用既有合成贴图。 |
| 临时角色 | Event.DefaultCommands.AddTemporaryActor 使用传入的贴图尺寸建立 NPC 和 AnimatedSprite。默认按普通 NPC 处理，沿用贴图配置 dirs。可在角色配置中额外指定 walk_frames（上右下左四个帧号数组）、walk_ms（毫秒）、flip_left（布尔）。特殊布局需自行配置。 |
| move | Event.DefaultCommands.Move、Character.convertEventMotionCommandToMovement 和 Event.UpdateBeforeNextCommand。移动中按轴朝向，到达后按参数面向。末尾 true 允许后续指令并行，false 或省略则等待。move false 和 waitForAllStationary 在此仅等本角色。NPCController.update 属于另一类路径控制，本阶段未引入 advancedMove。 |
| warp、faceDirection、pause | Event.DefaultCommands 同名方法。warp 为绝对格，faceDirection 默认停 500 ms，末尾 true 立即继续。pause 单位为毫秒。支持数字和英文上下左右方向名。 |
| emote | Event.DefaultCommands.Emote、Character.doEmote 及表情更新逻辑。每个编号从该帧起连续读取四帧，间隔 250 ms。前后使用气泡帧 0–3 正放、倒放，名义间隔 20 ms。默认等待，true 立即继续。使用统一时钟，未模拟游戏 tick 取整及个别角色的自定义表情偏移。从中间播放不会恢复前序尚未结束的表情。 |
| animate、stopAnimation | Event.DefaultCommands.Animate、StopAnimation，AnimatedSprite.setCurrentAnimation、animateOnce。参数为角色名、水平翻转、循环、每帧毫秒、帧列表。动画不阻塞后续命令。NPC 停止时支持可选结束帧，Farmer 回到当前朝向。 |
| showFrame、ignoreMovementAnimation | Event.DefaultCommands.ShowFrame、IgnoreMovementAnimation。省略角色名的单帧指令作用于 Farmer，翻转参数仅在 Farmer 动态预览生效。忽略行走动画默认 true，false 恢复。 |

## 边界与近似

- 原版 move 预期单轴，Character 方法只先选第一个非零轴。编辑器按所选轴序生成两条命令。手写双轴指令显示提示并拆为先 X 后 Y 的两段预览，原文保持不变。
- 采用连续运动、精确落格和名义帧间隔。未复现包围盒提前判定、原版 warp 像素微调、逐 tick 舍入、即时指令间的一帧间隔或碰撞。忽略动画对 Farmer 的处理按编辑器统一冻结行走帧，特殊姿态、携带物、坐骑和自定义贴图可能不同。
- 从中间开始，先前异步移动按已经到达处理，持续动画从首帧重新计时。单角色重叠移动按顺序处理，warp 中止未完成的移动。非正 NPC 速度按默认值预览。旧式帧预览、动画覆盖及恢复仅近似。
- 脚本结束时若剩下未展示完的动画，最多补足首轮。最后姿势额外展示 250 ms（随倍率变化），然后复原或循环。暂停冻结全部任务。未知指令不消耗虚构时间，提示跳过。单角色模式不处理角色间同步、对话、镜头、完整特效、事件跳转、advancedMove 或寻路。

## 验证

在工程根目录用 Godot 4.6.3 运行以下脚本。后两套回归中的真实资源检查依赖本地配置。

    godot --headless --script res://tests/playback.gd
    godot --headless --script res://tests/actions.gd
    godot --headless --script res://tests/acceptance.gd

本次运行分别通过 78、24、163 项检查。另以 OpenGL 检查 1360×820 窗口的播放布局与移动中画面。未与游戏实机做逐帧并排计时。

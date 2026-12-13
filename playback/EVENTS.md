# 事件预览

## 操作

顶部控制栏的计数从事件头之后的第一条命令开始。重播重复上一次起点。单步会让当前命令运行到解除阻塞，再暂停。遇到手动对话，点击补全或翻页。对话等待时后台任务会推进，点击全局暂停会冻结全部任务。倍率作用于同一时钟。自动阅读额外等待为每页 500 ms 加上每字设定时间。

右键选中一个编辑气泡，点击「从所选播放」。运行中可单击气泡暂停并选择新起点。默认按事件镜头裁切，观察模式显示整图及镜头框。播放时原编辑视图和配置保留，独立预览层负责显示。编辑请先停止。日志保留至重播或切换事件，双击一条记录可定位。未支持的事件命令提示两秒后跳过，依赖这些命令的后续画面可能有偏差。不能借中途起播绕过未决分支。

## 实现和依据

参考 [Stardew Valley 1.6 反编译代码](https://github.com/Dannode36/StardewValleyDecompiled) 与 [事件指令文档](https://stardewvalleywiki.com/Modding:Event_data)。本机版本为 1.6.15.24356。未打包反编译代码、游戏程序集或原版 UI 贴图。

- event_player.gd 按 Event.UpdateBeforeNextCommand、CheckForNextCommand、tryEventCommand 和 DefaultCommands 建立 handlers 分发表。脚本快照沿用 event_script.gd 的分词和全局索引。pc 为调度位置，active 按原始指令索引归并各角色、镜头和画面任务。推进到最近任务边界后再消费剩余毫秒。每次起播按相同时钟无渲染推演，保留未完成的移动、动画、表情、镜头和遮罩。历史手动阅读时间在同一脚本会话中复用，无记录时按自动时长估计。推演有迭代上限。
- actor_player.gd 复用单角色的运动、行走帧和表情。Move 的末尾 true 允许后台执行，move false 和 waitForAllStationary 等待所有移动。重复移动目标沿用已有任务。支持 halt、warp、speed、faceDirection、showFrame、animate、stopAnimation、ignoreMovementAnimation、jump、emote、pause、precisePause。参考 Character.MovePosition、NPC.Halt、Farmer.getMovementSpeed、FarmerSprite.getAnimationFromIndex 和 AnimatedSprite 行走函数。默认速度 2，按 60 次更新每秒及 64 到 16 像素换算为每秒 30 编辑器像素。普通 NPC 默认帧间隔 175 ms，Farmer 200 ms。[校准与特殊帧](README.md)。
- camera.gd 参考 Viewport、GlobalFade、GlobalFadeToClear、Game1.panScreen 和 globalFadeToBlack。viewport 接受格坐标或角色、clamp、淡入参数和 unfreeze。viewport move 按原版像素每更新换算，异步移动指定毫秒。可用 pause 等待。支持 globalFade、globalFadeToClear、fade、fade unfade、远负坐标黑屏。changeLocation 和 changeToTemporaryMap 复用地图绑定，切换时携带事件角色，支持 addTemporaryActor 和 removeActor。restoreMap、returnToPreviousMap、waitForViewport 和 waitForViewportMove 属于编辑器预览扩展，不保证游戏识别。
- dialogue.gd 和 dialogue_box.gd 参考 Speak、Message、Game1.drawDialogueNoTyping、Dialogue.getPortraitIndex、DialogueBox.update、drawBox、drawPortrait 和 draw。speak 等待 500 ms 后按 30 ms/字显示，message 直接显示全文。支持 #$b#、#$e#、$h、$s、$u、$l、$a、$neutral 和数字表情。复用角色配置及 Portraits，按 64×64 取脸。LooseSprites/Cursors.png 的 (306,320,16,16) 用于底纹，(583,411,115,97) 用于肖像框，其余边框和翻页图标按区域绘制。通过 content_root 或搜索目录定位。支持本地 i18n 与 Strings 下的中文及默认 JSON。
- event_controls.gd 管理进度、日志、选中项、自动滚动、编辑锁和独立舞台，script_bubble.gd 复用气泡样式。map_view.gd 每帧按脚底坐标插入 Front 行，AlwaysFront 保持最上层。end 结束预览，end dialogue 预览结束台词。其他结束形式记录提示，跳过存档副作用。

## 已知边界

这是可视化预览。双轴移动按先 X 后 Y、跳跃按连续抛物线模拟。没有复制碰撞、像素舍入、完整寻路、逐帧指令间隔、地图进出回调、特殊地图镜头限位或全部淡入过渡。跨图时建议显式 warp 和 viewport。同时出场的角色 ID 需唯一，互斥子脚本可复用临时角色 ID。传送取消该角色的移动。对话使用系统中文字体、实测字宽与预览区域分页，换行、选项布局和缩放会有差异。@ 显示为 Farmer。事件指令选项支持交互，参见 [分支说明](BRANCHES.md)。NPC 文本内选项支持互动，仅在预览中累计好感变化与回答 ID。未模拟音乐音效、复杂临时图像、advancedMove 和特殊剧情。非关键指令记入日志，可能改变后续路线的未知命令暂停。未做游戏实机逐帧对照。

## 测试

在项目目录使用 Godot 4.6.3 运行 godot --rendering-driver opengl3 --audio-driver Dummy --script res://tests/event_player.gd。渲染断言依赖本机解包目录、Ryoji 配置和中文事件。覆盖并行动作、对话、分支、镜头、切图、步进、快进恢复、编辑隔离、缺失资源、长脚本滚动和两条真实事件。headless 运行跳过两个绘制区域断言。

本次 OpenGL 运行全局播放器 60 项检查通过。单角色播放 78、行动 24、Emote 27、编辑与导入导出 163、Front 深度 12 项通过，共 364 项。另通过两张地图加载和真实鼠标拖拽脚本。测试用 Mono 引擎副本缺少 .NET 程序集，实际项目与测试全部为 GDScript，未测试 C# 或导出后的独立程序。

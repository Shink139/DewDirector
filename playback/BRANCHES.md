# 事件选项与剧情分支

## 编辑

1. 在命令气泡中拖动黄色标记，点「插入对话」，勾选「添加选项」。正文填写问题，可留空。在下拉框选类型。普通选项不需要说话人，只有 splitSpeak 使用角色名。
2. 选「question + splitSpeak」后为每行填写回答与回复。预览按钮使用角色肖像和当前对话框。上下移动一行会一并移动对应回复。已有紧邻的 splitSpeak 可以从问题或回复气泡进入编辑。若回复与问题之间另有指令，请从回复气泡进入。不要在单条旧版回复里使用 ~。
3. quickQuestion 下每个回答可折叠。点击子气泡改一条指令，用上下箭头排序。可从气泡上的三角展开子脚本，也可在对话编辑窗口用「应用并预览此路线」。原版用 (break) 分隔每个回答的脚本，使用一个反斜线分隔子命令。JSON 文件里反斜线写成两个，编辑窗口只填各条命令，保存时由事件文件层编码。避免在子命令文本内嵌入保留分隔符。子脚本可接普通问题、再转入其他分支。原版按字面分割 (break)，不支持直接嵌入第二个有 (break) 的 quickQuestion。
4. 选「question forkN」后指定触发回答。使用「常用命令」另加 fork 或 switchEvent。可从同地点选择键，或在同一个数据块创建新的无头分支。新建按钮立即添加一条 end 草稿。点「应用并打开脚本」进入目标。主事件初始化音乐、镜头、角色，分支从第一条命令开始。预览无头脚本需从主事件的「路线…」进入。
5. **1.6.16+** 使用「常用命令」添加 label 和 goto。先建标签，再在 choose 中为回答选目的地。goto 可以定位并从现有标签中选取，条件组合直接编辑完整指令。标签区分大小写，避免重名。end 指向最后一条 end，choose 的 _ 或空字符串表示顺序执行。旧版 splitSpeak 的回复用 ~ 分隔，新版还可使用独立的带引号参数。
6. 目标版本读取工作区配置 的 target_version 字符串，默认 1.6.15。低版本使用新版指令有提示，保存或导出 JSON 前可检查警告并选择保留原文。不会自动改写版本。

## 预览与执行

- 「播放全部」总是等待实际回答。单击回答或按 ↑ ↓ 和回车确认。后台任务继续运行，全局暂停冻结时钟。问题为空时只显示回答。选项高亮取自 LooseSprites/Cursors.png 的 (375,357,3,3)，使用像素采样和系统中文字体。内容过长可滚动。
- 顶部「路线…」选择前置回答，起点可选主线、子指令或其他脚本。默认推演至终点并显示所选角色的路线。停止返回编辑。指定回答优先于上次记录。缺少前置答案时等待手选，无法到达目标时提示。遇到循环问题可沿用上次逐次回答的记录。手选记录和模拟条件仅保存在当前编辑会话。
- 「路线…」的条件框每行写一个邮件 ID、历史回答 ID 或完整游戏状态查询。用 ! 前缀指定不满足。TRUE、FALSE 可直接求值。其余查询按整条结果模拟，未知条件停止并提示。修改以后可点「只应用条件及回答」再开始播放。没有读取存档或实现完整查询引擎。
- 不指定路线时编辑地图仅推演至不确定的控制流入口。指定路线后，执行轨迹用于静态路径计算，角色位置、朝向、贴图、临时演员和镜头使用同一次模拟的终态。路径只画当前地图段。地图切换建议显式 warp。
- NPC Dialogue 的回答记录独立于事件层 question 的回答索引。节日脚本、翻译键脚本目标、游戏专用问题键和跨文件条件资产没有模拟。同地点相同键的多个条件版本需要先消除歧义。

## NPC 对话互动

全局事件播放器在 speak 台词及其译文中解析 $q、$r、$y、$p。出现回答时单击或用方向键和回车选择，手动模式下继续点击可读完 NPC 回复。再次遇到已回答的问题可根据历史 ID 读取旧对话。$p 根据本轮回答 ID 或「路线」里的模拟条件选词，无记录时走未命中分支。$y 的 * 可分隔多页回复。停止会清空本轮回答与模拟好感，中途起播可复用选择历史。不会改写 NPC 文本、事件原文或存档。

回复按角色配置中的 dialogue 文件、搜索目录中的角色对话、模组 Data/角色名_Dialogue.json、解包目录 Characters/Dialogue 下的中文和默认 JSON 查找。支持简单键值字典及无 When 的 Content Patcher EditData Entries，复用现有 i18n 翻译。没有完整执行模组加载顺序、条件补丁或节日特例。缺失回复时日志提示回复键并继续剧情。参考 Dialogue.parseDialogueString 和 chooseResponse。

新增 tests/npc_dialogue.gd。tests/event_player.gd 中的酒吧事件测试覆盖两次提问的四条中文回复、表情、剧情结束和中途恢复。

## 调度设计

branches.gd 仅为运行时快照分配地址。根脚本保留原索引，子指令包含脚本键、所属问题、回答索引、局部序号和正常后继。原文仍由 event_file.gd 和 event_script.gd 管理。question 记录零基回答，forkN 命中会翻转布尔变量，resetVariable 将其清零。splitSpeak 等待 500 ms，缺少对应回答时记录提示并跳过。quickQuestion 完成后回到后继指令。fork 和 switchEvent 替换执行位置并继承场景，不压入返回地址。含完整初始化头的替换目标会提示。goto 按顺序选择第一个满足条件的目标。执行进度使用已访问集合，后台任务沿用原地址。每个地址最多访问 128 次，单次预览最多派发 20000 条指令。

## 依据与验收

- [1.6 反编译仓库](https://github.com/Dannode36/StardewValleyDecompiled) 中 Event.DefaultCommands.Question、QuickQuestion、SplitSpeak、Fork、SwitchEvent、ResetVariable，Event.ParseCommands、answerDialogue、ReplaceAllCommands、Update 和 DialogueBox.draw、receiveLeftClick、鼠标悬停处理。
- [事件指令文档](https://stardewvalleywiki.com/Modding:Event_data) 和 [1.6.16 迁移文档](https://stardewvalleywiki.com/Modding:Migrate_to_Stardew_Valley_1.6.16)。本机版本 1.6.15.24356，新版按迁移文档预览，未用 1.6.16 客户端实测。
- 在项目根目录运行 godot --rendering-driver opengl3 --audio-driver Dummy --script res://tests/branches.gd。测试覆盖实际控件输入、回复与重排、两条互斥路线、嵌套问题、脚本替换、同名临时演员、条件与循环、子命令定位、进度、版本警告、保存和重新加载。

本次在 Godot 4.6.3 运行，分支 61、事件播放 60、角色行动 24、单角色播放 78、表情 27、文件和编辑 163、Front 12，共 425 项通过。另通过地图加载和鼠标拖拽测试。测试使用独立 Mono 引擎副本，启动有缺失 .NET 程序集提示，项目和测试使用 GDScript，未验证 C# 环境和独立导出程序。

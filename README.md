# DewDirector

Visual Event Editor for Stardew Valley · 0.1.0 Beta

DewDirector 是一个独立运行的《星露谷物语》剧情事件编辑器。写 Mod 时，如果你想让一个 NPC 走到玩家面前，停一下，说句话，再把镜头移到两人中间，可以直接在地图上安排这些动作，点播放看看效果。

这样就不用每改一个坐标，都进游戏重新触发一遍事件了。

## 先跑起来

- **Windows 版**　解压后双击 `DewDirector.exe`，同目录下的 `DewDirector.pck` 也要保留。
- **从源码运行**　用 Godot 4.6.3 导入仓库根目录的 `project.godot`，按 F5 运行。

首次启动时，选择解包后能看到 `Characters` 和 `Maps` 的文件夹。举个例子，如果地图放在 `Content/Maps`，就选 `Content`。换了文件夹，可以在右下角的「设置」里重新扫描。

仓库不包含游戏原版素材。如果手头只有 XNB 文件，可以参考 [星露谷 Wiki 的解包教程](https://stardewvalleywiki.com/Modding:Editing_XNB_files)。

## 试着改一段剧情

1. 打开事件 JSON，在左侧选一段剧情。支持原版事件字典和 Content Patcher 的 `EditData` 条目。
2. 在地图上拖动角色，脚下那一格就是他的起点。想让他在剧情中走过去，用「＋ 行动」添加移动，别直接拖走起点。
3. 选中对话气泡修改台词，拖动气泡调整顺序。可以单独看一个角色的动作，也可以播放整段剧情，检查镜头、表情和对话选项。
4. 第一次试用建议选「导出 JSON 副本」，方便和原文件对照。「保存工作区」可以留着下次接着编辑。

## 预览和游戏里会完全一样吗？

目前还做不到。比如，角色走路时，编辑器不会检查沿途有没有障碍物。遇到暂时无法播放的指令，编辑器会显示原文，再继续往下播。事件触发条件、Mod 自定义指令和最终演出效果，建议进游戏确认。

[详细使用指南](GUIDE.md) · [Windows 打包说明](RELEASE.md) · [星露谷事件指令表](https://stardewvalleywiki.com/Modding:Event_data)

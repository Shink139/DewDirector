# DewDirector

**简体中文** · [English](README.en.md)

Visual Event Editor for Stardew Valley

DewDirector 是面向《星露谷物语》1.6 Mod 作者的独立剧情事件编辑器。你可以在地图上安排角色走位和镜头移动，编辑对话与分支，并在导出事件脚本前预览整段剧情。

**当前版本**　0.1.0 Beta · Windows x64 · 简体中文 / English

[下载 Windows 版](https://github.com/Shink139/DewDirector/releases/tag/v0.1.0-beta) · [使用指南](GUIDE.md) · [构建说明](RELEASE.md)

## 已实现功能

| 模块 | 功能 |
| --- | --- |
| 事件管理 | 新建、导入和保存事件，支持原版事件 JSON 和 Content Patcher 的 `EditData` 条目，可导出 JSON 副本 |
| 地图 | 加载 TMX 地图及外部 TSX 图块集，缩放和平移视图，预览前景遮挡，在同一事件中切换地图 |
| 角色 | 添加原版 NPC、自定义 NPC 和临时角色，预览玩家角色，拖动调整站位，设置朝向和动画帧 |
| 动作 | 在地图上点选移动目标，设置先横向或先纵向移动，编辑转向、等待、表情和动画 |
| 镜头 | 设置初始位置、跟随玩家或定点取景，预览可视范围，按直线或分段路线平移 |
| 对话与分支 | 预览头像和台词，编辑对话选项及对应回复，选择不同剧情路线进行预览 |
| 脚本编辑 | 通过指令气泡插入、修改、删除和拖动排序，对照原始脚本查看改动 |
| 播放预览 | 单独播放角色动作，或从头、从指定指令播放整段事件，支持暂停、单步和调速 |
| 演出效果 | 预览淡入淡出、黑屏、闪屏、环境光、角色抖动和头顶文字等效果 |
| 工作区 | 保存和恢复编辑进度，管理地图与角色资源，切换界面语言，重新扫描资源目录 |

## 界面截图

<img width="684" height="404" alt="屏幕截图 2026-12-13 193445" src="https://github.com/user-attachments/assets/612a7cf5-3001-4b09-a0cd-43a6848da4d8" />

<img width="683" height="408" alt="image" src="https://github.com/user-attachments/assets/67a03937-0693-4adb-8484-7b73d256b3f5" />


## 安装与使用

1. 从 [Releases](https://github.com/Shink139/DewDirector/releases) 下载 `DewDirector-0.1.0-Beta-win64.zip`，解压后运行 `DewDirector.exe`。请将 `DewDirector.pck` 保留在同一目录。
2. 首次启动时选择解包后的游戏资源目录。目录下应能直接看到 `Characters` 和 `Maps` 等文件夹。发行包不含游戏素材，解包方法见 [星露谷 Wiki](https://stardewvalleywiki.com/Modding:Editing_XNB_files)。
3. 新建事件或导入已有的事件 JSON。拖动角色可以调整初始站位。要让角色在剧情中走动，选中角色后点击「＋ 行动」并设置移动目标。
4. 点击顶部的播放按钮预览剧情。编辑完成后，按 `Ctrl+S` 保存事件，或选择「导出 JSON 副本」保留原文件。

## 已知限制

- 预览不会模拟角色碰撞和自动避让。玩家外观、部分动画和镜头效果与游戏内可能存在差异。
- 编辑器不会执行 Content Patcher 的动态替换或 Mod 自定义逻辑。遇到暂不支持的指令，播放器会提示并跳过，脚本保留原文。
- 建议在游戏中检查事件触发条件、各条分支和最终演出效果。

## 从源码运行

使用 Godot 4.6.3 导入仓库根目录的 `project.godot`，按 F5 运行。Windows 导出步骤见 [构建说明](RELEASE.md)。

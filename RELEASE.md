# DewDirector 0.1.0 Beta — Windows x64

## 镜头平移更新

新增 camera_track.gd 与 tests/camera_pan.gd，更新 editor.gd、map_view.gd、playback/camera.gd、i18n/en.json 和资源包清单。复用事件快进与场景绘制。镜头移动采用 viewport move 和 pause，不写入额外的编辑器指令。

## 文件和职责

| 文件 | 内容 |
|---|---|
| preferences.gd | 首次启动、右下角设置、选择目录、扫描状态、语言与偏好持久化 |
| game_assets.gd | 后台检测文件、读取可用 NPC 清单、建立地图路径索引 |
| localization.gd、i18n/en.json | 中文源消息、英文对照、TranslationServer 注册 |
| editor.gd、farmer_sheet.gd、map_view.gd、map_loader.gd | 工作区与全局资产分离，外部 PNG、角色合成、图块集和缓存刷新 |
| playback/event_player.gd、playback/event_controls.gd | 未支持命令的两秒提示、倒计时、进度和日志 |
| playback/dialogue_box.gd、script_bubble.gd | 用户选项及脚本原文不使用界面自动翻译 |
| branch_editor.gd、emote_picker.gd、event_script.gd、event_file.gd、playback 下其他相关脚本 | 动态提示和校验信息本地化 |
| project.godot、export_presets.cfg、StartEditor.cmd、.gitignore | 语言回退、Windows 导出预设、通用启动脚本及本地资源排除 |
| tests/setup.gd、tests/pack.gd、tests/release_files.json、tests/audit_pck.py | 配置测试、白名单打包与逐项审计 |

## 用户数据与重置

Windows 用户解压后可直接启动 DewDirector.exe。DewDirector.pck 必须留在同一目录。StartEditor.cmd 仅用于开发。程序没有内置游戏资源。

新名称对应 %APPDATA%\Godot\app_userdata\DewDirector。首次启动不迁移开发阶段的配置。旧目录中的文件保留，可在编辑器中重新打开工作区。全局设置在 user://settings.cfg，自定义角色、地图索引和最近的工作区分别保存在 user://characters.cfg、user://map_library.cfg 和 user://last_workspace.json。原版路径索引和贴图缓存运行时重建，着色器缓存和日志在用户目录。主动另存的项目可包含手工配置的外部资源路径，分享前注意检查。

右下角「设置」中的「重置初始化配置」需要确认。确认后重写 settings.cfg，返回欢迎界面。已打开的事件在重新配置期间留在内存中，退出程序前请先保存。

## 构建与验证

使用 Godot 4.6.3 和匹配的 Windows 导出模板，在项目目录用 PowerShell 运行。每次构建使用新的暂存目录，防止本地文件名进入 UID 索引。Windows 的数值版本为 0.1.0.0，签名前通过 windows_version.py 写入带 Beta 的产品版本字符串和预发布标记。

```powershell
$stage = Join-Path $env:TEMP ("dew-" + [guid]::NewGuid())
New-Item -ItemType Directory -Force ../build | Out-Null
python tests/stage_release.py $stage
$exe = Join-Path (Resolve-Path ../build) "DewDirector.exe"
godot --headless --path $stage --export-release "Windows Desktop" $exe
python tests/windows_version.py
python tests/audit_pck.py ../build/DewDirector.pck --release
Compress-Archive -LiteralPath ../build/DewDirector.exe,../build/DewDirector.pck -DestinationPath ../DewDirector-0.1.0-Beta-win64.zip -Force
```

新增运行时文件时同步维护 tests/release_files.json 和 export_presets.cfg。开发用的 tests/pack.gd 输出源码 PCK，不能替换正式包。

本版 tests/setup.gd 通过 26 项检查。Windows Release 的 74 个 PCK 条目通过清单与摘要检查。在本机使用隔离的 APPDATA、LOCALAPPDATA 与仅含 Windows 系统目录的 PATH，解压后分别以空配置和有效配置启动，两次退出码均为 0。未在另一台全新系统上测试。

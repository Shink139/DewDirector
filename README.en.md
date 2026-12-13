# DewDirector

[简体中文](README.md) · **English**

Visual Event Editor for Stardew Valley

DewDirector is a standalone event editor for Stardew Valley 1.6 mod authors. Plan character movements and camera shots on a map, write dialogue with branching choices, and preview the scene before exporting your event script.

**Current version** 0.1.0 Beta · Windows x64 · English and Simplified Chinese

[Download for Windows](https://github.com/Shink139/DewDirector/releases/tag/v0.1.0-beta) · [User guide (Chinese)](GUIDE.md) · [Build instructions (Chinese)](RELEASE.md)

## Features

| Area | What you can do |
| --- | --- |
| Events | Create, import, and save events. Open vanilla event JSON files or Content Patcher `EditData` entries and export a separate JSON copy. |
| Maps | Load TMX maps with external TSX tilesets, pan and zoom, preview how foreground tiles cover characters, and switch maps within an event. |
| Characters | Add vanilla NPCs, custom NPCs, and temporary actors. Preview the farmer, drag characters into position, and set their facing direction and animation frame. |
| Actions | Click a destination on the map and choose whether to move horizontally or vertically first. Add turns, pauses, emotes, and animations. |
| Camera | Set the opening shot, follow the farmer, or frame a fixed location. Preview the visible area and pan in a straight line or in stages. |
| Dialogue and branches | Preview portraits and dialogue, edit choices and responses, and play through different paths. |
| Script editing | Add, edit, delete, and drag command bubbles to reorder them. Compare your changes with the original script. |
| Playback | Preview one character’s actions or play the full event from the beginning or a selected command. Pause, step through commands, or adjust playback speed. |
| Effects | Preview fades, black screens, flashes, ambient lighting, character shakes, and overhead text. |
| Workspace | Save and resume your work, manage maps and character assets, switch languages, and rescan the game asset folder. |

## Screenshots

<img width="684" height="404" alt="DewDirector editor screenshot 1" src="https://github.com/user-attachments/assets/612a7cf5-3001-4b09-a0cd-43a6848da4d8" />

<img width="683" height="408" alt="DewDirector editor screenshot 2" src="https://github.com/user-attachments/assets/67a03937-0693-4adb-8484-7b73d256b3f5" />

## Getting started

1. Download `DewDirector-0.1.0-Beta-win64.zip` from [Releases](https://github.com/Shink139/DewDirector/releases). Extract the archive and run `DewDirector.exe`. Keep `DewDirector.pck` in the same folder as the executable.
2. On first launch, select the folder containing your unpacked game assets. You should see `Characters` and `Maps` directly inside it. The download does not include game assets. See the [Stardew Valley Wiki](https://stardewvalleywiki.com/Modding:Editing_XNB_files) for unpacking instructions.
3. Create an event or import an existing event JSON file. Drag a character to set their starting position. To make them walk during the scene, select the character, click **+ Action**, and choose a destination.
4. Use the play button at the top of the editor to preview the scene. Press `Ctrl+S` to save the event or choose **Export JSON copy…** to keep the original file unchanged.

## Known limitations

- The preview does not simulate collisions or characters moving out of each other’s way. The farmer’s appearance, some animations, and camera effects may differ in the game.
- The editor does not resolve Content Patcher tokens or run custom mod logic. The player flags and skips unsupported commands while keeping them intact in the script.
- Test event triggers, each branch, and the final scene in the game.

## Running from source

Import `project.godot` from the repository root into Godot 4.6.3 and press F5. For Windows export instructions, see the [build guide (Chinese)](RELEASE.md).

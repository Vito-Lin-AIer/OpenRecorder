# OpenRecorder

OpenRecorder is an independent, clean-room macOS screen recorder. It is not a patch, crack, or redistribution of any proprietary recorder. The project uses public Apple frameworks and aims to provide comparable user-facing capabilities with all planned features available under an open-source license.

## 安装录屏工坊 v1.0.0

### 通过公开 npm 包安装（推荐）

在装有 Node.js 和 npm 的 Mac 上打开终端，运行以下命令。无需登录 GitHub 或 npm。

```sh
npx openrecorder-mac
```

安装器自动选择 Apple 芯片或 Intel 版本，校验安装包和应用签名，安装到 `~/Applications/OpenRecorder.app`。需要 macOS 13 或更高版本。

若要保留安装命令，先运行 `npm install -g openrecorder-mac`，再运行 `openrecorder-mac`。

[npm 公开主页（可分享）](https://www.npmjs.com/package/openrecorder-mac) · [下载 npm 1.0.0 安装包](https://registry.npmjs.org/openrecorder-mac/-/openrecorder-mac-1.0.0.tgz)

两个版本均为本地签名，未经 Apple 公证，macOS 可能会阻止首次打开。Intel 版已通过 Rosetta 启动测试，尚待 Intel 真机录制验证。

### 通过 GitHub 下载 DMG

以下 DMG、GitHub CLI、离线附件和 Homebrew 方式需要本私有仓库的读取权限。

- [Apple 芯片 Mac 下载 DMG](https://github.com/Vito-Lin-AIer/OpenRecorder/releases/download/v1.0.0/OpenRecorder-1.0.0-macOS-arm64.dmg)
- [Intel Mac 下载 DMG](https://github.com/Vito-Lin-AIer/OpenRecorder/releases/download/v1.0.0/OpenRecorder-1.0.0-macOS-x86_64.dmg)

### GitHub CLI 安装

首次使用 GitHub CLI 时，先运行 `gh auth login --hostname github.com` 并选择有仓库权限的账号。以下命令自动选择芯片版本，核对 DMG 的 SHA-256 和应用签名，安装到 `~/Applications`。

```zsh
gh release download v1.0.0 -R Vito-Lin-AIer/OpenRecorder -p install.zsh && zsh -f ./install.zsh
```

### 使用 GitHub 附件离线安装

浏览器登录 GitHub 后，[下载离线附件 openrecorder-macos-installer-1.0.0.tgz](https://github.com/Vito-Lin-AIer/OpenRecorder/releases/download/v1.0.0/openrecorder-macos-installer-1.0.0.tgz)。在下载目录中打开终端，使用 npm 7 或更新版本运行下列命令。此附件的安装命令为 `openrecorder-install`。

```zsh
npx --offline --yes --package="$PWD/openrecorder-macos-installer-1.0.0.tgz" -- openrecorder-install
```

需要保留安装命令时，可运行 `npm install -g ./openrecorder-macos-installer-1.0.0.tgz`，再执行 `openrecorder-install`。

### Homebrew Cask

使用 Homebrew 安装的 `gh` 登录 GitHub，并确保 Git 能读取本私有仓库。若 Git 尚未配置 GitHub 身份验证，可运行 `gh auth setup-git --hostname github.com`。此仓库同时提供 Homebrew Tap。

```zsh
brew tap vito-lin-aier/openrecorder https://github.com/Vito-Lin-AIer/OpenRecorder.git
brew trust --cask vito-lin-aier/openrecorder/openrecorder
brew install --cask vito-lin-aier/openrecorder/openrecorder
```

旧版 Homebrew 若没有 `brew trust` 命令，可跳过第二行。Homebrew 默认安装到 `/Applications`。

## Current slice

- Swift 6 / macOS 13+
- Full-screen, drag-selected region, and individual window recording through ScreenCaptureKit
- Shared preview/recording geometry with aspect-preserving, encoder-aligned output sizes
- Live display preview in the recorder workspace
- Screen capture to H.264 `.mov`
- Optional system audio capture to AAC
- Default microphone capture with acoustic echo cancellation (AEC) on macOS 13+. Selecting a specific microphone or disabling AEC uses ScreenCaptureKit on macOS 15+.
- Optional camera capture composited as a picture-in-picture overlay
- Draggable picture-in-picture preview with circle, rounded rectangle, and pill shapes
- Picture-in-picture size and position are preserved in the exported video through a frame compositor
- Output folder picker, defaulting to the Desktop
- Audio source modes: no audio, system playback, microphone, or both
- System playback follows the current macOS output route, including headphones and external speakers
- PNG screenshots of the selected display, region, or window (macOS 14+)
- Countdown and pause/resume controls
- Configurable global shortcuts with persistence and conflict messages
- Fixed-size, high-contrast floating camera menu that remains usable at 5% camera size
- GIF export from the latest recording
- Basic trimming and multi-file joining
- Persistent recent-recording history with Finder reveal
- Scheduled recordings with automatic stop duration
- Best-effort click and keystroke overlays while recording
- Drawing/annotation canvas overlay while recording
- 1080p 30/60 fps and 4K 30 fps presets
- Cursor visibility toggle
- Minimal SwiftUI recorder interface

## Build

```bash
swift build
swift test
zsh Scripts/build-app.sh
```

The executable needs Screen Recording permission when run. `Scripts/build-app.sh` creates a locally signed `.app` bundle; distribution signing and notarization are intentionally left to the maintainer.

The project intentionally implements public, user-visible recording workflows rather than copying proprietary source, assets, VIP checks, or private services from another application.

## Recording controls

Select Microphone or System + Microphone and leave the input on System Default to use AEC. The switch defaults to on and remembers your preference. For an external microphone, set it as the macOS default input first. Voice processing may lower system playback volume during capture.

Choose Full Screen, Region, or Window in the recording settings. Region mode supports dragging a rectangle on the selected display (release to confirm; Escape cancels). Window mode lists application names and titles; refresh after opening or closing windows. Capture scope is locked during a recording.

Open Shortcut Settings from the recording workspace or the app Settings menu. Defaults are Command-Shift-R (start/stop), P (pause/resume), O (show main window), C (camera), S (screenshot), and D (annotation). Modifier/key choices and enable switches are saved automatically. Duplicate bindings and system registration failures are shown inline. Camera appearance is locked while recording; its floating title bar remains draggable. Screenshots currently require the recorder to be idle. Annotation is available for display/region recording, not isolated-window recording.

The six shortcut action categories were verified from the original application's shipped Chinese HotkeySettingView localization. The key combinations above are OpenRecorder defaults, not asserted to match proprietary defaults. No original application code or assets are used.

## Verification (2026-11-09)

- 16 automated tests pass, including capture-region clamping, output aspect/even dimensions, shortcut conflicts and serialization, and synthetic PiP video export.
- UI-tested full-screen, region (320 x 240 points), and Xcode window recordings; outputs are H.264/AAC and decode successfully with original variable-frame-rate timestamps.
- UI-tested start/stop and pause/resume shortcuts, camera toggle/main-window actions, shape menu, and menu accessibility at 5% camera size.
- Global hotkeys register through Carbon without requesting Accessibility access. Background physical-key behavior is not established by the app-directed synthetic key events of this UI automation tool.
- Remaining distribution limits: local ad-hoc signing, arm64 build, no notarization. Multi-monitor hot-plug and all external camera/audio hardware combinations are not covered by this local test.

# OpenRecorder

**English** · [简体中文](./README.zh-CN.md) · [繁體中文](./README.zh-TW.md)

OpenRecorder is an MIT-licensed macOS screen recorder. Capture a full display, a selected region, or a single window. For tutorials, you can capture system audio and narration together, reduce speaker echo with acoustic echo cancellation (AEC), and add a picture-in-picture camera overlay. Recordings go to your Desktop by default.

## Installation

OpenRecorder supports Apple silicon and Intel Macs running macOS 13 or later. Both builds use local ad-hoc signatures and have yet to be notarized by Apple. macOS may block the first launch.

### Install from the public npm registry (recommended)

On a Mac with Node.js and npm installed, open Terminal and run the following command. You can use it without a GitHub or npm account.

```sh
npx openrecorder-mac
```

The installer selects the build for your Mac, verifies the disk image’s SHA-256 checksum and the app signature, then copies the app to `~/Applications/OpenRecorder.app`. To keep the installer command on your Mac, run `npm install -g openrecorder-mac` followed by `openrecorder-mac`.

[Public npm page](https://www.npmjs.com/package/openrecorder-mac)

### Install from GitHub

Choose a DMG, GitHub CLI, offline installer, or Homebrew. If prompted, sign in to GitHub.

#### DMG installers

Check the chip or processor under Apple menu → About This Mac. Open the matching DMG and drag OpenRecorder into Applications.

- [Apple silicon Mac (arm64)](https://github.com/Vito-Lin-AIer/OpenRecorder/releases/download/v1.0.1/OpenRecorder-1.0.1-macOS-arm64.dmg)
- [Intel Mac (x86_64)](https://github.com/Vito-Lin-AIer/OpenRecorder/releases/download/v1.0.1/OpenRecorder-1.0.1-macOS-x86_64.dmg)

#### GitHub CLI

Run `gh auth login --hostname github.com` to sign in with an account that has repository access. Run the following command in an empty directory. The script selects the build, verifies the files, and installs the app in `~/Applications`.

```zsh
gh release download v1.0.1 -R Vito-Lin-AIer/OpenRecorder -p install.zsh && zsh -f ./install.zsh
```

#### Offline installation from a GitHub release asset

Download [openrecorder-mac-1.0.1.tgz](https://github.com/Vito-Lin-AIer/OpenRecorder/releases/download/v1.0.1/openrecorder-mac-1.0.1.tgz). Open Terminal in the download directory and run the following command with npm 7 or later.

```zsh
npx --offline --yes --package="$PWD/openrecorder-mac-1.0.1.tgz" -- openrecorder-mac
```

To keep the offline installer command, run `npm install -g ./openrecorder-mac-1.0.1.tgz` followed by `openrecorder-mac`.

#### Homebrew Cask

This repository also serves as a Homebrew tap. Homebrew selects the DMG for your Mac.

```zsh
brew tap vito-lin-aier/openrecorder https://github.com/Vito-Lin-AIer/OpenRecorder.git
brew trust --cask vito-lin-aier/openrecorder/openrecorder
brew install --cask vito-lin-aier/openrecorder/openrecorder
```

Skip the second line on older Homebrew versions that lack `brew trust`. Homebrew installs the app in `/Applications` by default.

## Record your screen

1. Open OpenRecorder and grant Screen Recording permission when macOS asks. Grant microphone or camera access when using those features.
2. In Recording Settings (录制设置), select a display and choose Full Screen, Region, or Window. For a region, drag a rectangle and release to confirm, or press Esc to cancel. For a window, choose the app name and window title. Refresh the list after opening or closing windows.
3. Set the video quality, audio source, and output folder. Check the live preview and enable the camera overlay if needed.
4. Click Start Recording (开始录制). You can pause and resume while the capture area stays locked. Click Stop and Save (停止并保存), then choose Show in Finder (在访达中显示) under Recent Recordings (最近录制).

### Audio and acoustic echo cancellation

Audio Source (声音来源) offers four modes — silent, system audio, microphone, or both. System audio follows the current macOS output, including headphones and external speakers.

When narrating over speaker playback, select System Audio + Microphone (系统声音 + 麦克风) and leave the microphone on System Default (系统默认). **Acoustic echo cancellation (AEC) is on by default.** It reduces the speaker audio picked up by the microphone. OpenRecorder remembers your preference. Voice processing may lower system playback volume during recording.

AEC also works in microphone-only mode. To use an external microphone with AEC, select it under macOS System Settings → Sound → Input and keep System Default selected in OpenRecorder. Choosing a specific microphone in the app or disabling AEC requires macOS 15 or later.

### Capture and export

- **Video and audio.** The live preview and recording share the same framing. Output preserves the aspect ratio and uses encoder-aligned dimensions. Choose 720p, 1080p, 4K, or the display’s native resolution. The 1080p presets offer 30 or 60 fps and the 4K preset uses 30 fps. Recordings use H.264 video and AAC audio in a MOV file.
- **Picture in picture.** Choose a circle, rounded rectangle, or pill. Set the size and appearance before recording, then drag the floating title bar to move the camera. The export preserves the overlay’s size and movement. The high-contrast camera menu stays at a fixed size even with the overlay at 5%.
- **Presentation tools.** Show or hide the pointer and optionally highlight clicks and keystrokes. The annotation canvas works in full-screen and region modes. Click and keystroke capture depends on system permissions and the event source.
- **Scheduling and screenshots.** Use a countdown, schedule a start time, or set a duration for automatic stopping. On macOS 14 or later, save a PNG of the selected display, region, or window while the recorder is idle.
- **Video tools.** Trim the latest recording, export it as a GIF, or join multiple videos. Recent Recordings keeps a history with shortcuts to reveal files in Finder.

## Default shortcuts

Open Shortcut Settings (快捷键设置) in the recording workspace or the app’s Settings menu. OpenRecorder saves keys, modifiers, and enabled states automatically and flags duplicate bindings and system registration failures.

| Action | Shortcut |
| --- | --- |
| Start or stop recording | ⌘ ⇧ R |
| Pause or resume | ⌘ ⇧ P |
| Show the main window | ⌘ ⇧ O |
| Toggle the camera | ⌘ ⇧ C |
| Take a screenshot | ⌘ ⇧ S |
| Show or hide the annotation canvas | ⌘ ⇧ D |

## Build from source

With Swift 6 and the macOS SDK installed, run these commands from the project root.

```bash
swift build
swift test
zsh Scripts/build-app.sh
```

The build script creates a locally signed `.build/OpenRecorder.app` and installs it at `~/Applications/OpenRecorder.app`. The maintainer handles distribution signing and Apple notarization separately.

OpenRecorder is an independent, clean-room implementation using public Apple frameworks including SwiftUI and ScreenCaptureKit. The original application’s shipped Chinese `HotkeySettingView` localization informed the six shortcut action categories. OpenRecorder defines its own key combinations and uses independently developed code and assets.

## Verification

- On December 24, 2026, all 19 automated tests passed. Coverage included capture-region bounds, aspect ratio and even output dimensions, shortcut conflicts and serialization, AEC input selection, audio timestamps, and picture-in-picture export.
- On November 9, 2026, UI tests covered full-screen, 320 × 240 point region, and Xcode window recordings. H.264 video and AAC audio decoded successfully with variable-frame-rate timing preserved. Tests also covered recording and pause shortcuts, camera and main-window actions, shape selection, and menu usability at 5% overlay size.
- Global shortcuts register through Carbon without requiring Accessibility access. Simulated key events covered in-app actions. Physical key events in the background, multi-monitor hot-plugging, and some external audio and camera combinations still need testing. The Intel build launched under Rosetta 2. Recording on Intel hardware remains unverified.

## Contributing

To help test OpenRecorder, try a short recording on an Intel Mac, switch audio devices during capture, or compare echo cancellation with speakers and headphones. Include your macOS version, hardware, steps, and what you heard or saw. Reports in English, Simplified Chinese, and Traditional Chinese are welcome.

[Report a bug or suggest a feature](https://github.com/Vito-Lin-AIer/OpenRecorder/issues/new/choose) · [Contribution guide](./CONTRIBUTING.md)

## License

[MIT License](./LICENSE) · Copyright © 2026 Vito-Lin-AIer and OpenRecorder contributors.

# OpenRecorder for macOS

**English** · [简体中文](#简体中文) · [繁體中文](#繁體中文)

OpenRecorder captures a display, region, or window with optional system audio, microphone echo cancellation, and picture-in-picture camera video. Requires macOS 13 or later.

```sh
npx openrecorder-mac
```

The installer selects the bundled Apple silicon or Intel DMG, checks its SHA-256 and app signature, and installs to `~/Applications/OpenRecorder.app`. To choose another directory, use `npx openrecorder-mac --dest /path/to/folder`. If a different build already exists at the destination, the installer stops. To uninstall, quit the app and move it to the Trash.

For a permanent installer command, run `npm install -g openrecorder-mac` and then `openrecorder-mac`. Remove the command with `npm uninstall -g openrecorder-mac`.

Select System Audio + Microphone and keep the microphone on System Default to reduce speaker echo. The app is locally signed and has yet to be notarized by Apple. macOS may block first launch. The Intel build has been launch-tested under Rosetta 2.

[English guide](https://github.com/Vito-Lin-AIer/OpenRecorder#readme) · [Report an issue](https://github.com/Vito-Lin-AIer/OpenRecorder/issues)

## 简体中文

录屏工坊支持全屏、区域和窗口录制，可同时录制系统声音、麦克风和摄像头画中画。需要 macOS 13 或更高版本。在终端运行 `npx openrecorder-mac`，安装器会自动选择 Apple 芯片或 Intel 版本，并将应用安装到 `~/Applications/OpenRecorder.app`。

录制讲解时，选择「系统声音 + 麦克风」，将麦克风设为「系统默认」即可使用回声消除。应用使用本地签名，未经 Apple 公证，macOS 可能会阻止首次打开。

[简体中文使用说明](https://github.com/Vito-Lin-AIer/OpenRecorder/blob/main/README.zh-CN.md)

## 繁體中文

錄屏工坊支援全螢幕、區域與視窗錄影，可同時錄製系統音訊、麥克風與相機子母畫面。需要 macOS 13 或以上版本。在終端機執行 `npx openrecorder-mac`，安裝程式會自動選擇 Apple 晶片或 Intel 版本，並安裝到 `~/Applications/OpenRecorder.app`。

錄製旁白時，選擇「系統聲音 + 麥克風」，將麥克風設為「系統預設」即可使用回音消除。程式採用本機簽署，未經 Apple 公證，macOS 可能會阻擋首次開啟。

[繁體中文使用說明](https://github.com/Vito-Lin-AIer/OpenRecorder/blob/main/README.zh-TW.md)

## License

MIT © 2026 Vito-Lin-AIer and OpenRecorder contributors. See the included `LICENSE` file.

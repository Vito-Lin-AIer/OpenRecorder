# 录屏工坊 · OpenRecorder

[English](./README.md) · **简体中文** · [繁體中文](./README.zh-TW.md)

录屏工坊是一款采用 MIT 许可证的 macOS 开源录屏工具，可录制整个屏幕、选定区域或单个窗口。录制教程时，可以同时收录系统声音和麦克风讲解，开启回声消除（AEC），并在画面中叠加摄像头。录制文件默认保存在本机桌面。

## 安装

支持 macOS 13 及以上版本，提供 Apple 芯片和 Intel 两种版本。应用采用本地签名，未经 Apple 公证，macOS 可能会阻止首次打开。

### 通过公开 npm 包安装（推荐）

在装有 Node.js 和 npm 的 Mac 上打开终端，运行以下命令。无需登录 GitHub 或 npm。

```sh
npx openrecorder-mac
```

安装器会自动选择对应芯片的版本，核对磁盘镜像的 SHA-256 和应用签名，再将应用复制到 `~/Applications/OpenRecorder.app`。若要保留安装命令，先运行 `npm install -g openrecorder-mac`，再运行 `openrecorder-mac`。

[npm 公开主页（可分享）](https://www.npmjs.com/package/openrecorder-mac)

### 通过 GitHub 安装

可选择 DMG、GitHub CLI、离线安装包或 Homebrew。若 GitHub 提示登录，请按页面指引进行。

#### DMG 安装包

在苹果菜单的「关于本机」中查看芯片或处理器，下载对应的 DMG。双击打开后，将 OpenRecorder 拖到「应用程序」文件夹。

- [Apple 芯片 Mac（arm64）](https://github.com/Vito-Lin-AIer/OpenRecorder/releases/download/v1.0.1/OpenRecorder-1.0.1-macOS-arm64.dmg)
- [Intel Mac（x86_64）](https://github.com/Vito-Lin-AIer/OpenRecorder/releases/download/v1.0.1/OpenRecorder-1.0.1-macOS-x86_64.dmg)

#### GitHub CLI

首次使用时，运行 `gh auth login --hostname github.com` 登录有仓库权限的账号。在空目录运行以下命令，脚本会自动选择版本、校验文件并安装到 `~/Applications`。

```zsh
gh release download v1.0.1 -R Vito-Lin-AIer/OpenRecorder -p install.zsh && zsh -f ./install.zsh
```

#### 使用 GitHub 附件离线安装

下载 [openrecorder-mac-1.0.1.tgz](https://github.com/Vito-Lin-AIer/OpenRecorder/releases/download/v1.0.1/openrecorder-mac-1.0.1.tgz)。在下载目录打开终端，使用 npm 7 或更新版本运行以下命令。

```zsh
npx --offline --yes --package="$PWD/openrecorder-mac-1.0.1.tgz" -- openrecorder-mac
```

若要保留离线安装命令，先运行 `npm install -g ./openrecorder-mac-1.0.1.tgz`，再执行 `openrecorder-mac`。

#### Homebrew Cask

此仓库同时提供 Homebrew Tap，Homebrew 会根据芯片选择对应的 DMG。

```zsh
brew tap vito-lin-aier/openrecorder https://github.com/Vito-Lin-AIer/OpenRecorder.git
brew trust --cask vito-lin-aier/openrecorder/openrecorder
brew install --cask vito-lin-aier/openrecorder/openrecorder
```

旧版 Homebrew 若没有 `brew trust` 命令，可跳过第二行。Homebrew 默认安装到 `/Applications`。

## 开始录制

1. 打开录屏工坊，按系统提示授予屏幕录制权限。使用麦克风或摄像头时，再授予对应权限。
2. 在「录制设置」选择屏幕和录制范围。区域录制时拖出矩形，松开鼠标确认，按 Esc 取消。窗口录制时按应用名称和窗口标题选择目标。打开或关闭窗口后可刷新列表。
3. 选择清晰度、声音来源和保存位置。在实时预览中确认画面，按需开启摄像头画中画。
4. 点击「开始录制」。录制期间可以暂停和继续，录制范围会锁定。点击「停止并保存」后，可在「最近录制」中选择「在访达中显示」。

### 声音与回声消除

「声音来源」支持不录声音、系统声音、麦克风、系统声音 + 麦克风。系统声音跟随 macOS 当前输出设备，包括耳机和外接扬声器。

使用扬声器外放并录制讲解时，选择「系统声音 + 麦克风」，将麦克风设为「系统默认」。**回声消除（AEC）默认开启**，可以减少麦克风重复录入的外放声。应用会记住开关状态。启用语音处理后，系统播放音量可能降低。

仅录麦克风时也可使用 AEC。若要配合外接麦克风使用，请先在 macOS「系统设置 → 声音 → 输入」中选中该设备，应用内仍选「系统默认」。在应用内指定麦克风或关闭 AEC 需要 macOS 15 或更高版本。

### 画面与导出

- **画质与格式**　预览与录制使用相同的取景范围，输出保持宽高比并对齐编码尺寸。支持 720p、1080p、4K 和原始分辨率，其中 1080p 可选 30 或 60 fps，4K 为 30 fps。视频保存为 H.264 MOV，音频使用 AAC。
- **摄像头画中画**　可选择圆形、圆角矩形或胶囊形。录制前调整大小和外观，录制中拖动浮窗标题栏即可移动位置。导出时保留大小和移动轨迹。画中画缩至 5% 时仍可使用固定大小的高对比度菜单。
- **演示辅助**　可显示或隐藏鼠标指针，按需显示点击和按键提示。全屏和区域录制支持画板标注。点击和按键提示的捕获效果取决于系统权限及事件来源。
- **定时与截图**　支持录制倒计时、预约开始和按时长自动停止。macOS 14 及以上版本可在录制空闲时将所选屏幕、区域或窗口保存为 PNG。
- **视频工具**　可裁剪最近的录制、导出 GIF 或拼接多个视频。应用保存最近录制记录，便于在访达中定位文件。

## 默认快捷键

在录制工作区或应用设置中打开「快捷键设置」。应用会自动保存按键、修饰键和启用状态，并提示重复绑定或系统注册失败。

| 操作 | 快捷键 |
| --- | --- |
| 开始或停止录制 | ⌘ ⇧ R |
| 暂停或继续 | ⌘ ⇧ P |
| 显示主窗口 | ⌘ ⇧ O |
| 打开或关闭摄像头 | ⌘ ⇧ C |
| 截屏 | ⌘ ⇧ S |
| 显示或关闭画板 | ⌘ ⇧ D |

## 从源码构建

使用 Swift 6 和 macOS SDK，在项目根目录执行以下命令。

```bash
swift build
swift test
zsh Scripts/build-app.sh
```

构建脚本生成本地签名的 `.build/OpenRecorder.app`，并安装到 `~/Applications/OpenRecorder.app`。发行签名和 Apple 公证由维护者另行处理。

OpenRecorder 使用 SwiftUI、ScreenCaptureKit 等 Apple 公开框架独立实现。六类快捷键操作参考了原应用随附的中文 `HotkeySettingView` 本地化文本，默认按键组合由 OpenRecorder 自行设定。代码和资源均独立制作。

## 验证记录

- 2026-12-24，19 项自动化测试通过，涵盖录制区域边界、输出比例与偶数尺寸、快捷键冲突与序列化、AEC 输入选择、音频时间戳及画中画导出。
- 2026-11-09，完成全屏、320 × 240 点区域和 Xcode 窗口录制测试。H.264 和 AAC 可正常解码，保留可变帧率时间戳。还检查了录制与暂停快捷键、摄像头和主窗口操作、形状菜单及 5% 画中画下的菜单可用性。
- 全局快捷键通过 Carbon 注册，无需辅助功能权限。已有模拟按键测试覆盖应用内操作，后台实体按键、多显示器热插拔及部分外接音视频设备组合仍待验证。Intel 版已通过 Rosetta 2 启动测试，尚待 Intel 真机录制验证。

## 参与贡献

欢迎用 Intel Mac 试录一段视频、在录制过程中切换音频设备，或对比外放和耳机下的回声消除效果。反馈时请写明 macOS 版本、设备型号、复现步骤和实际听到或看到的现象。可使用英文、简体中文或繁体中文。

[报告问题或建议功能](https://github.com/Vito-Lin-AIer/OpenRecorder/issues/new/choose) · [贡献指南](./CONTRIBUTING.md)

## 许可证

[MIT 许可证](./LICENSE) · 版权所有 © 2026 Vito-Lin-AIer 和 OpenRecorder 贡献者。

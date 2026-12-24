# 錄屏工坊 · OpenRecorder

[English](./README.md) · [简体中文](./README.zh-CN.md) · **繁體中文**

錄屏工坊是一款採用 MIT 授權的 macOS 開放原始碼螢幕錄影工具。你可以錄製整個螢幕、指定區域或單一視窗。錄製教學影片時，可同時收錄系統音訊與麥克風旁白、開啟回音消除（AEC），並加上相機子母畫面。影片預設儲存在本機桌面。

## 安裝

支援 macOS 13 或以上版本，提供 Apple 晶片與 Intel 兩種版本。兩者皆採用本機簽署，尚未經過 Apple 公證，macOS 可能會阻擋首次開啟。

### 從公開的 npm 套件庫安裝（建議）

在已安裝 Node.js 和 npm 的 Mac 上打開「終端機」，執行下列指令。無須登入 GitHub 或 npm。

```sh
npx openrecorder-mac
```

安裝程式會根據晶片自動選擇版本，驗證磁碟映像檔的 SHA-256 與應用程式簽章，再將程式複製到 `~/Applications/OpenRecorder.app`。若想保留安裝指令，先執行 `npm install -g openrecorder-mac`，再執行 `openrecorder-mac`。

[npm 公開頁面（可分享）](https://www.npmjs.com/package/openrecorder-mac)

### 從 GitHub 安裝

可選擇 DMG、GitHub CLI、離線安裝套件或 Homebrew。若 GitHub 提示登入，請依頁面指示操作。

#### DMG 磁碟映像檔

在蘋果選單的「關於這台 Mac」查看晶片或處理器，下載對應的 DMG。按兩下開啟後，將 OpenRecorder 拖到「應用程式」檔案夾。

- [Apple 晶片 Mac（arm64）](https://github.com/Vito-Lin-AIer/OpenRecorder/releases/download/v1.0.1/OpenRecorder-1.0.1-macOS-arm64.dmg)
- [Intel Mac（x86_64）](https://github.com/Vito-Lin-AIer/OpenRecorder/releases/download/v1.0.1/OpenRecorder-1.0.1-macOS-x86_64.dmg)

#### GitHub CLI

首次使用時，執行 `gh auth login --hostname github.com`，登入可存取此儲存庫的帳號。在空白目錄執行下列指令，安裝程式會自動選擇版本、驗證檔案並安裝到 `~/Applications`。

```zsh
gh release download v1.0.1 -R Vito-Lin-AIer/OpenRecorder -p install.zsh && zsh -f ./install.zsh
```

#### 使用 GitHub 附件離線安裝

下載 [openrecorder-mac-1.0.1.tgz](https://github.com/Vito-Lin-AIer/OpenRecorder/releases/download/v1.0.1/openrecorder-mac-1.0.1.tgz)。在下載目錄打開「終端機」，使用 npm 7 或更新版本執行下列指令。

```zsh
npx --offline --yes --package="$PWD/openrecorder-mac-1.0.1.tgz" -- openrecorder-mac
```

若想保留離線安裝指令，先執行 `npm install -g ./openrecorder-mac-1.0.1.tgz`，再執行 `openrecorder-mac`。

#### Homebrew Cask

此儲存庫也提供 Homebrew Tap，Homebrew 會根據晶片選擇對應的 DMG。

```zsh
brew tap vito-lin-aier/openrecorder https://github.com/Vito-Lin-AIer/OpenRecorder.git
brew trust --cask vito-lin-aier/openrecorder/openrecorder
brew install --cask vito-lin-aier/openrecorder/openrecorder
```

若舊版 Homebrew 沒有 `brew trust` 指令，可略過第二行。Homebrew 預設安裝到 `/Applications`。

## 開始錄影

1. 開啟錄屏工坊，依照系統提示授予螢幕錄製權限。使用麥克風或相機時，再授予對應的權限。
2. 在錄製設定中選擇螢幕和錄製範圍。錄製區域時，拖曳滑鼠框選範圍，放開滑鼠確認，按 Esc 取消。錄製視窗時，依應用程式名稱和視窗標題選取目標。開啟或關閉視窗後，可重新整理清單。
3. 選擇畫質、音訊來源與儲存位置。在即時預覽中確認畫面，視需要開啟相機子母畫面。
4. 按一下「開始錄製」。錄製期間可暫停及繼續，錄製範圍會鎖定。按一下「停止並儲存」後，可在最近的錄製紀錄中選擇在 Finder 顯示檔案。

### 音訊與回音消除

可選擇不錄音、系統音訊、麥克風或同時錄製兩者。系統音訊會跟隨 macOS 目前的輸出裝置，包括耳機與外接揚聲器。

使用揚聲器播放音訊並錄製旁白時，請選擇「系統聲音 + 麥克風」，將麥克風設為「系統預設」。**回音消除（AEC）預設開啟**，能減少麥克風重複收錄的揚聲器聲音。程式會記住你的設定。啟用語音處理後，系統播放音量可能會降低。

只錄製麥克風時也能使用 AEC。若要使用外接麥克風，請先在 macOS「系統設定 → 聲音 → 輸入」中選取裝置，程式內仍選「系統預設」。在程式內指定麥克風或關閉 AEC 需要 macOS 15 或以上版本。

### 畫面與輸出

- **畫質與格式**　預覽和錄影採用相同的取景範圍，輸出時會保留長寬比，並依編碼需求調整尺寸。支援 720p、1080p、4K 與原始解析度。1080p 可選 30 或 60 fps，4K 為 30 fps。影片採用 MOV 格式、H.264 視訊及 AAC 音訊。
- **相機子母畫面**　可選圓形、圓角矩形或膠囊形。錄影前調整大小與外觀，錄影中可拖曳浮動視窗的標題列移動位置。輸出時會保留大小與移動軌跡。即使子母畫面縮小至 5%，仍可使用固定大小的高對比選單。
- **簡報輔助**　可顯示或隱藏滑鼠指標，也能顯示點按與按鍵提示。全螢幕和區域錄影支援畫板標註。點按及按鍵提示的擷取效果取決於系統權限與事件來源。
- **排程與截圖**　支援倒數計時、預約錄影和自動停止。macOS 14 或以上版本可在未錄影時，將選取的螢幕、區域或視窗儲存為 PNG。
- **影片工具**　可裁剪最近錄製的影片、輸出 GIF 或合併多部影片。程式會保留最近的錄影紀錄，方便在 Finder 中找到檔案。

## 預設快速鍵

在錄影工作區或應用程式設定中開啟快速鍵設定。程式會自動儲存按鍵、變更鍵和啟用狀態，並在快速鍵重複或系統註冊失敗時顯示提示。

| 操作 | 快速鍵 |
| --- | --- |
| 開始或停止錄影 | ⌘ ⇧ R |
| 暫停或繼續 | ⌘ ⇧ P |
| 顯示主視窗 | ⌘ ⇧ O |
| 開啟或關閉相機 | ⌘ ⇧ C |
| 擷取螢幕畫面 | ⌘ ⇧ S |
| 顯示或關閉畫板 | ⌘ ⇧ D |

## 從原始碼建置

安裝 Swift 6 與 macOS SDK 後，在專案根目錄執行下列指令。

```bash
swift build
swift test
zsh Scripts/build-app.sh
```

建置指令稿會產生經本機簽署的 `.build/OpenRecorder.app`，並安裝到 `~/Applications/OpenRecorder.app`。發行簽署與 Apple 公證由維護者另行處理。

OpenRecorder 採用 SwiftUI、ScreenCaptureKit 等 Apple 公開框架獨立開發。六類快速鍵操作參考了原應用程式隨附的 `HotkeySettingView` 簡體中文文字，預設組合鍵由 OpenRecorder 自行設定。程式碼與資源均獨立製作。

## 驗證紀錄

- 2026-12-24，19 項自動化測試全部通過，涵蓋錄影區域邊界、輸出比例與偶數尺寸、快速鍵衝突與序列化、AEC 輸入選擇、音訊時間戳記及子母畫面輸出。
- 2026-11-09，完成全螢幕、320 × 240 點區域與 Xcode 視窗錄影測試。H.264 視訊與 AAC 音訊可正常解碼，並保留可變影格率的時間戳記。也測試了錄影與暫停快速鍵、相機與主視窗操作、形狀選單及 5% 子母畫面下的選單可用性。
- 全域快速鍵透過 Carbon 註冊，無須輔助使用權限。模擬按鍵測試涵蓋應用程式內的操作，背景實體按鍵、多螢幕熱插拔及部分外接影音裝置組合仍待驗證。Intel 版已通過 Rosetta 2 啟動測試，仍待 Intel 實機錄影驗證。

## 參與貢獻

歡迎使用 Intel Mac 試錄一段影片、在錄影時切換音訊裝置，或比較揚聲器與耳機的回音消除效果。回報時請提供 macOS 版本、裝置型號、重現步驟和實際聽到或看到的現象。可使用英文、簡體中文或繁體中文。

[回報問題或建議功能](https://github.com/Vito-Lin-AIer/OpenRecorder/issues/new/choose) · [貢獻指南](./CONTRIBUTING.md)

## 授權條款

[MIT 授權條款](./LICENSE) · 著作權所有 © 2026 Vito-Lin-AIer 與 OpenRecorder 貢獻者。

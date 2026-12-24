# Contributing to OpenRecorder

We welcome reports, fixes, and documentation in English, 简体中文, and 繁體中文. Start with the [recording guide](./README.md), [简体中文说明](./README.zh-CN.md), or [繁體中文說明](./README.zh-TW.md).

## Reproduce a problem

Search [existing issues](https://github.com/Vito-Lin-AIer/OpenRecorder/issues) for the same symptom. If you can reproduce it, add your Mac chip, macOS and OpenRecorder versions, capture mode, and exact steps. For audio issues, include the input and output devices, the audio mode, and whether AEC was on. Use a test window and remove personal details from shared screenshots and logs.

Useful tests include recording on Intel hardware, connecting a second display, and switching between speakers and headphones. For echo reports, repeat a short recording at the same volume with AEC on and off. Describe which voice or playback was missing, duplicated, or distorted.

## Propose a change

1. Fork the repository and create a branch from `main`. For a larger feature, open an issue first to discuss the expected user experience.
2. Use Swift 6 and the macOS SDK. Run `swift build` and `swift test` from the project root. To test the app bundle, run `zsh Scripts/build-app.sh`. This replaces the local OpenRecorder build at `~/Applications/OpenRecorder.app`.
3. Keep the change focused. For a bug fix, include a regression test when practical. For capture changes, report your hardware and how you checked the exported file. Keep the English and Chinese guides in sync when changing user-facing behavior.
4. Open a pull request against `main` with the issue link, the change, and the test results. Include only assets and code you have permission to distribute under the [MIT License](./LICENSE).

## 简体中文

欢迎直接用中文提交问题和修复。请先搜索已有问题，再写明软件版本、macOS 版本、芯片、录制模式、复现步骤及预期和实际结果。音频问题请补充麦克风、输出设备和 AEC 状态。请用测试画面复现，并去掉截图或日志中的个人信息。

从 `main` 创建分支，运行 `swift build` 和 `swift test`。提交拉取请求时说明改动、测试环境及结果。录制相关改动请检查导出文件。贡献内容须可按 [MIT 许可证](./LICENSE) 分发。

## 繁體中文

歡迎以繁體中文回報問題或提交修正。請先搜尋現有議題，再提供軟體版本、macOS 版本、晶片、錄影模式、重現步驟、預期與實際結果。若與音訊有關，請附上麥克風、輸出裝置和 AEC 設定。請使用測試畫面，並移除截圖或記錄中的個人資訊。

從 `main` 建立分支，執行 `swift build` 和 `swift test`。提出合併請求時，請說明變更、測試環境與結果。錄影相關變更請檢查輸出檔案。貢獻內容須可依 [MIT 授權條款](./LICENSE) 散布。

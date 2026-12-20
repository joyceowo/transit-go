# P1 離線驗收紀錄

2026-12-20 在 Windows 執行。測試使用 Replay、本機 Demo 或記憶體中的假回應。表內數字只計本次受測程序的正式 TDX 嘗試，不含其他裝置、其他服務或帳號歷史用量。計數來自應用程式稽核與隔離測試，未登入 TDX 核對帳單。

|工作|結果|資料|Token|非預期連線|
|---|---|---:|---:|---:|
|Flutter 完整測試|179 通過，28 份稽核，含下列 Widget 與 Golden|0|0|0|
|首頁 Widget|320×640、360×800、412×915、768×1024，各測明暗、1/1.3/1.6/2 倍字級、S01–S20，共 640 組。S01、S17 加驗 64 組橫向|0|0|0|
|Golden|S01 明色、S16 暗色，390×844|0|0|0|
|Debug Replay|面板切換、暫停、快轉、2 秒延遲、斷線、429 及恢復|0|0|0|
|Android Debug 第一輪|100 次 Hot Reload、52 次 Hot Restart 確認後停止回應，未確認的操作不計|0|0|0|
|Android Debug 第二輪|34 次後停止回應，重開測試模擬器前的啟動失敗未計入|0|0|0|
|Android Debug 第三輪|追加 14 次 Hot Restart，三輪累計 100 次|0|0|0|
|待機|模擬時鐘 24 小時通過。首次 Android 觀測心跳中斷，臺灣時間 22:25 重新開始，僅列已觀測區間|0|0|0|
|後端離線檢查|104 行 PASS，含 20 次本機 Demo 請求|0|0|0|
|後端壓測|2 個本機節點、隔離 Redis、4,528 次請求，模擬上游共 5 次|0|0|0|

Flutter 靜態分析通過。第一輪全套測試發現排程補查被冷卻擋下、表單未保存自選終點，修正後重跑全套。前兩輪 Android 重載及長時間待機使用本輪較早的 Replay 建置。第三輪使用修正後版本。重載只計入 Flutter 回報成功的操作，完整重啟還要收到新的 Replay 查詢稽核。APK 另以無效網域編譯正式模式，只檢查 x86_64 的 AOT 測試字串和 APK 重播資產，沒有安裝或啟動這個版本。

## 刷新和重試策略

- 即時行程使用相同路線條件的可搭班次，逐次依當前時間驗證，最長保留 5 分鐘。指定時間與空結果保留 60 秒。即時到站與告警仍獨立更新。需要後續班次才點選查詢。
- 接力首頁及附近站牌在前景依等車狀態每 30 或 60 秒更新，倒數在手機計算。閒置 3 分鐘暫停，手動選擇且 5 分鐘內發車的班次除外。背景暫停一般輪詢，90 秒標為延遲，恢復前景按資料年齡補查。轉乘剩餘 3 分鐘內縮短檢查間隔。
- 同帳號的檔案或 Redis 共用授權冷卻。授權遭 400、401、403 拒絕時從 1 分鐘倍增至 32 分鐘，冷卻後持鎖複驗。資料 401 最多換一次 Token。資料 403、5xx 與網路異常從 5 秒倍增至 160 秒。上游要求更長等待時遵守 Retry-After。另驗 429、有效 Token 沿用與過期換發。
- 壓測含冷啟動 128 次合併成 1 次模擬讀取、暖快取 4,000 次無上游、雙節點 256 次共 4 次模擬讀取、16 次按預期回傳 429，以及限流後仍能從快取供應 128 次。沒有使用正式服務壓測。

## 重跑方式與限制

在專案根目錄執行。壓測使用本機已有的 redis:7-alpine。Golden 使用 Windows NotoSansTC-VF.ttf 或環境變數 P1_TC_FONT 指定的同版字型，缺少字型會跳過，驗收時應檢查跳過數。

~~~powershell
.\scripts\test-p0-offline.ps1
.\scripts\test-p1-pressure.ps1
Push-Location mobile
flutter analyze --no-pub lib test tool
flutter test --no-pub --concurrency=1 -r expanded
Pop-Location
python scripts/test-p1-reloads.py emulator-5560
~~~

Android 待機測試使用獨立 .dev 套件。在 mobile 使用 `flutter run --release --no-pub --dart-define=DATA_MODE=replay --dart-define=STANDBY_AUDIT=true -d emulator-5554` 啟動並保持執行。從根目錄另開 PowerShell 觀測，每 2 分鐘記錄一次，各台須為相同程序且有新心跳。程序重建、計數非零或中斷超過 4 分鐘均不通過。24 小時以報告最後狀態 pass 為準。

~~~powershell
.\scripts\observe-p1-standby.ps1 -Device emulator-5554 -Report .\standby.jsonl
# 五台均啟動上述 Replay 套件後，依實際裝置編號執行
.\scripts\observe-p1-standby.ps1 -Device emulator-5554,emulator-5556,emulator-5558,emulator-5560,emulator-5562 -Minutes 10 -Report .\parallel.jsonl
~~~

本機同時使用兩台 Android 模擬器，分別做待機及重載。記憶體不足以再加三台。明色測 Android、暗色測 iOS 的 Flutter 平台設定，S19 模擬定位拒絕。Windows 無法執行原生 iOS 模擬器。五台並行、原生雙平台權限差異及完整 24 小時實測仍待確認。

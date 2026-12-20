# P0、P1 離線複驗

2026-12-20，Windows。使用合成資料與本機模擬上游。所有連線計數僅涵蓋受測程序，未讀取 TDX 憑證或查詢正式服務。

## Android 14 原生入口

使用獨立的 P1Offline 模擬器與 `tw.greenway.greenway.replayguard`，原有 emulator-5554 的待機程序持續執行。測試包在 Android 合併 Manifest 時移除 INTERNET，啟動時再檢查套件、模式與權限。Flutter Debug 的 VM Service 因此無法綁定本機通訊埠，啟動日誌會有 socket bind 錯誤。兩輪均確認 App 繪出首幀並產生 Replay 稽核。

|入口|通知與定位未授權|通知與定位已授權|
|---|---|---|
|啟動|Replay，首幀完成|Replay，首幀完成|
|站牌更新|offline，fetched=0|offline，fetched=0|
|離線同步|週期工作 725 未排入，測試工作 726 觸發後略過|同左|
|轉乘追蹤|服務啟動後停止，沒有常駐通知|同左|
|乘車與末班提醒|均未發出|系統通知清單包含 718、724|
|正式資料 / Token / 非預期連線|0 / 0 / 0|0 / 0 / 0|

測試直接呼叫 StopWidget.onUpdate 並使用合成站牌與測試 ID。OfflineJob 由系統 JobScheduler 觸發，TransferMonitor 由測試包啟動，乘車提醒排程五秒後到期，末班提醒使用已到提醒時間的合成班次。定位只驗證套件授權狀態。未驗桌面實際釘選、真實 GPS、深度休眠、自然 12 小時排程、精準鬧鐘或原生 iOS。測試後已移除專用套件並關閉 P1Offline。

### 重跑原生測試

只在專用 Android 14 模擬器操作。建置後用 aapt 的 dump badging 核對套件名稱與 INTERNET 已移除。用 adb 啟動，保留前景至少 20 秒，確認 ReplayGuard、TransitWidget、TransitOffline、TransitTransfer 與 Flutter 的 TransitAudit。第二輪只對專用套件開啟通知與模擬定位權限後重啟。每輪應出現 ReplayGuard PASS 與上表對應的事件。

~~~powershell
Set-Location mobile
flutter build apk --debug --no-pub --target-platform android-x64 --dart-define=DATA_MODE=replay -t tool/replay_guard.dart
~~~

## Flutter 與後端

原始矩陣把 Android 與明色、iOS 與暗色綁在一起。現在 4 種尺寸、2 個主題、4 種字級、20 個情境在兩種 Flutter 平台設定各跑一次，並對每個組合切換橫向。直向核對情境內容、主題、字級與錯誤，橫向核對方向與渲染例外。這是 1,280 組直向與 1,280 組橫向檢查，像素比對另有 S01、S16 兩張。S19 以模擬定位遭拒測試，iOS 設定不等同原生模擬器。

初次執行時工作區 S07 JSON 與產生檔不同步，重播一致性檢查失敗。同步後重跑 p1_refresh_test.dart 六項通過。本次不提交該情境編輯，另以 Git 暫存版本匯出 mobile 與 docs 的測試 CSV，在獨立目錄執行下列命令。

~~~powershell
flutter pub get --offline
flutter analyze --no-pub lib test tool
flutter test --no-pub --concurrency=2 -r expanded
~~~

隔離版本靜態分析通過，Flutter 211 項通過，28 份稽核的三項計數均為 0。

後端以 scripts/test-p0-offline.ps1 跑完離線檢查與 20 筆 Demo 請求。scripts/test-p1-pressure.ps1 的兩個本機節點合計 4,528 筆請求，只讀取模擬上游 5 次，兩份稽核的三項計數都為 0。冷快取 P95 約 892 ms，高於另列的 800 ms 效能目標，當時 Flutter 測試也在同機執行。Flutter 結束後單獨再跑 4,528 筆，冷快取 P95 856.8 ms、暖快取 198.5 ms。兩節點三項稽核仍為 0，合併與限流行為通過。冷快取效能本次未達標，留待效能複驗。

## 待機判讀

使用 `python scripts/report-p1-standby.py <報告路徑>` 唯讀檢查。驗證同一裝置的程序、樣本時間、四分鐘內心跳、累積計數與終態。觀測程式仍在執行時顯示 monitoring。未滿 24 小時的短測即使有結束標記也只列為 short-run。測試包含合成的 24 小時成功、短測、監測中、心跳過期、中斷、採樣缺口、程序改變及三種非零計數。

首次監測因缺少心跳中斷。第二次自臺灣時間 12/20 22:25:57 開始。22:52 至 22:56 觀察到 journey 與 stops 的本機累積查詢數有變動，無法僅依日誌認定整段無人操作。即使監測完成，零正式連線與全程閒置也須分別判讀。沒有修改執行中的監測程式或補填樣本。

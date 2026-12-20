# 搭搭虎離線開發手冊

## 日常開發

在 mobile 目錄啟動 Flutter 即可，不用先啟動 API、Docker 或設定憑證。資料模式由建置參數決定，切換時請重新執行，Hot Reload 不會改變建置旗標。

~~~powershell
flutter run
flutter run --dart-define=SCENARIO=S16
flutter run --dart-define=DATA_MODE=mock
flutter run --dart-define=DATA_MODE=cacheOnly --dart-define=BUS_FIRST=true
~~~

|模式|行為|
|---|---|
|replay（預設）|使用 assets/replay/v1.json、既有 Demo 行程產生器與模擬時鐘。缺少情境、資料損壞或未支援的端點會回報錯誤。|
|mock|使用內建示範資料，適合注入自訂查詢。|
|cacheOnly|只讀開發版曾取得的公開公車或軌道看板，沿用原始時間。缺少資料、來源時間無效或超過 90 秒就拒絕提供即時建議。個人行程不做持久化快取。|
|live|只在明確指定的即時驗收或正式建置使用。App 呼叫自家後端，由後端取得 TDX 授權。|

Android 一般開發包使用 .dev，Live 開發及快取回看共用 .devlive，正式簽署的商店版本保留原 ID。iOS Debug／Profile 的 Runner、Widget 與 App Group 使用 .dev，需在 Apple 開發環境配置對應的佈建描述檔。原生連線亦須 DATA_MODE=live。舊版 App 及其他測試包有各自的排程，離線版不會修改或停止它們。網路地圖、系統地理編碼及外部連結仍可能使用非 TDX 網路服務。

## 情境與時間

Debug Replay 在頂端的實驗圖示開啟離線測試面板，可調整模擬時鐘、延遲兩秒、斷線或 429，並查看資料與授權計數。套用後回到接力首頁。面板只會切換本機情境。

更新 assets/replay/v1.json 後，請在 mobile 執行 `dart tool/record_replay.dart --generate`，並一起提交 lib/replay_catalog.dart。正式 Live 建置會移除重播資料，原始 JSON 不放入 Flutter assets。詳見 [P1 驗收紀錄](p1-offline.md)。

|代碼|依序對應|
|---|---|
|S01–S05|上班、回家、1 分鐘到站、5 分鐘到站、15 分鐘到站|
|S06–S10|剛離站、多路線、公車轉捷運、捷運轉公車、末班將發|
|S11–S15|無末班車、低地板公車、異常替代班次、額度用完、斷網|
|S16–S20|過期、長站名、首次使用、定位拒絕、大量班次|

情境主要用於接力首頁。S19 請點「從目前位置出發」。預設模擬臺灣時間 08:00，S10 從 23:57 起算。測試可注入 ReplayClock，呼叫 pause、advance、reset、resume。切換測試後將 replayClock 還原為 null。正式及快取模式沿用真實時間。示範行程不可作為乘車依據。

## 錄製與去識別化

優先編寫合成資料。若有獲准保存的本機看板 JSON，在 mobile 執行以下命令。請將原始資料放在專案以外。工具只讀檔案，不會啟動網路錄製。

~~~powershell
dart run tool/record_replay.dart R01 <已核准的本機看板檔案路徑>
flutter run --dart-define=SCENARIO=R01
~~~

僅匯入 stops 內非負且在一天內的 etaSeconds，轉為分鐘排序後取最多 80 筆，套用至合成路線。使用未占用的 R 加兩位數字。檢視 JSON 差異後再提交。不得加入原始網址、Token、住址、座標或其他個人欄位。

## 驗收與診斷

在 Windows 根目錄執行以下指令，需先完成 .NET restore 與 Flutter 依賴安裝。

~~~powershell
./scripts/test-p0-offline.ps1
cd mobile
flutter analyze --no-pub lib test tool
flutter test --no-pub -r expanded
~~~

腳本啟動獨立隨機埠的 Demo 程序，跑完後只停止該程序。以本機模擬上游進行壓測。Flutter 的 TransitAudit 統計往自家交通後端的請求，App 不持有 TDX Token。後端 /health 的 outbound 分別計數 TDX 資料、授權和意外連線。兩者均須 data=0、tokens=0、unexpected=0。測試防護本身時使用獨立計數器及記憶體處理器，不得送出真實封包。這些統計只涵蓋受測程序。

## 僅限明確要求的 Live 驗收

需使用有效的開發憑證，依根目錄 README 設定 User Secrets。另開終端機在 mobile 執行第二行。使用者未要求即時驗收時不要執行。

~~~powershell
dotnet run --project backend/Transport.Api --launch-profile http -- --Provider=Tdx
flutter run --dart-define=DATA_MODE=live
~~~

本機啟動腳本必須明確傳入 -Tdx 才開啟正式來源。部署若使用環境變數，要同時設定 TRANSIT_LIVE=1 及 Provider=Tdx。Test、Testing 環境禁止 Live。商店版另須指定 HTTPS API_BASE。結束即時驗收後停止該服務並切回預設建置。

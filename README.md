# GreenWay 雙北綠行

**[開發待辦與驗收紀錄](TODO.md)** · 每次開發後在這裡更新完成項目、待辦和驗證結果。

[開發規格](docs/開發規格.md) · [順搭手機畫面總覽](mobile-overview-v2.html) · [Flutter v2 逐頁對照](docs/UI-v2對照.md) · [原始規格](sa.txt) · [HTTP 請求範例](backend/Transport.Api/Transport.Api.http)

第九階段最小可執行版。[68 畫面進度](docs/畫面進度.md) · [轉乘行程](previews/v5-trip.png) · [步行路徑](previews/v5-walk.png) · [選點畫面](previews/point-picker.png)。以下指令在 PowerShell 執行，起始位置為本目錄。

## 即時看板

- 開啟「即時」後，允許定位即可查附近的雙北公車、北捷及臺鐵。預設範圍為直線 500 公尺，可選 300、500、1000 或 2000 公尺。前景每 30 秒沿用同一座標更新班次，移動後按「重新定位」。拒絕授權也能手選地點、查個別路線或看收藏。離線預覽預設模擬臺北車站。
- 手機與後端需一起更新。手機以 `POST /api/v1/stops/board` 傳送 `lat`、`lng`、`radius`，後端依站點距離篩選，每市最多查最近 40 條公車路線。資料不完整時會顯示提示。
- 「路線」的公車清單不要求定位。線上選取路線後可展開各方向的沿途站牌，點站牌會切換至該站的即時看板。
- 在「公車」看板開啟路線選擇器，可搜尋 TDX 的臺北市、新北市路線，再選方向並開啟[公車車輛位置](previews/v9-vehicles.png)。點車牌聚焦，再點一次恢復全部。底圖需網路。正式模式從 TDX 的 RealTimeByFrequency 讀取 GPS，後端按路線快取 15 秒。
- 「捷運」開啟月臺與車廂擁擠度，可從 TDX 北捷車站清單搜尋站名或站碼。車廂與月臺各自顯示資料及狀態。示範版的數值標為「示範資料」。
- 兩頁在前景每 30 秒重查，也可手動更新。隱藏超過 90 秒的資料。線上公車需要下方 TDX 設定，手機內建示範無需 API。

### 擁擠度資料介面

高運量及文湖線車廂擁擠度需申請北捷 API 會員。月臺人流是另一套監測資料，對外提供情形需向北捷確認。申請方式及驗收進度見[北捷擁擠度資料](docs/trtc-crowding.md)。

本版可分開讀取授權資料供應端寫入的快照。分別設定 `Crowding__CarriageSnapshotPath` 及 `Crowding__PlatformSnapshotPath` 為版控外 UTF-8 JSON 檔案絕對路徑。使用原子替換更新，可避免讀到半份檔案。原有 `Crowding__SnapshotPath` 仍可作為未單獨設定之資料類型的來源。任一快照已設定時，另一項缺資料會顯示狀態，即使公車使用 Demo。

~~~json
[{"stationId":"BL12","destination":"頂埔","platform":"2","platformLevel":null,"cars":[1,2,3,4,null,2],"updatedAt":"2026-12-14T08:00:00+08:00"}]
~~~

範例採專案格式。站碼使用 TDX 北捷站碼，時間使用各來源的原始觀測時間並附時區。每份快照依站碼、方向與月臺保留最新一筆。車廂依序最多六節，1 至 4 依序表示舒適、普通、略多、人多。月臺寫入獲授權且確認定義後的 `platformLevel`，其 `cars` 填空陣列。未知值填 null。

## 路網圖與通勤

在「路網圖」開啟「整合路網 · 捷運、輕軌與公車」。選擇淡海兩支線、安坑或機捷普通車 A1–A9，點起迄站搜尋站名或站碼。試查 A9 林口到 K01 雙城，展開各段查看新北產業園區與十四張兩次轉乘。下方公車捷徑可將起訖點帶回規劃頁。離線站序的機捷範圍到林口，機場航廈及三系統的線上交通資料可從「官方班表與票價」查詢。見[資料範圍](docs/metro-sources.md)。

在「路網」開啟「捷運選站與無障礙改道」，點起訖站選站，展開區間查看站序，點車站查看電梯或坡道。可排除轉乘站或查停機公告重算。[資料與限制](docs/metro-sources.md)說明票價與改道依據。在「我的通勤」開啟上班時間、TPASS 與離線時刻表，手填首末班後可看倒數。Android 小工具由使用者自行確認加入桌面。

## Pixel 10 Pro 示範版

1. 在「規劃」分頁按「搜尋路線」，再選「轉乘示範 · 公車 → 捷運」，點步行段，再按「查詢實際步行路徑」。這會將該段座標交給會記錄請求的 [FOSSGIS](https://routing.openstreetmap.de/about.html)。綠線表示步道路網，虛線僅示意兩端。返回步行頁可看轉向。室內、樓梯、臨時封路及無障礙通行請以現場為準。
2. 回到行程詳情，按「開始乘車」及「已上車，開始提醒」。允許通知才會有 Android 系統提示。示範時按一次「下一站」即可查看轉乘通知。
3. 按「已下車，前往轉乘」，再次確認上車。第二段按三次「下一站」查看下車提醒，再按「我已下車」及「確認抵達目的地」。返回鍵可以暫離，已排定的時刻提醒仍保留。按「結束行程」才會清除進度與提醒。
4. 正式公車可選 GPS。Android 允許通知後，切到其他 APP 時以常駐通知持續比對站點。退出進度頁、到站或結束即停止定位。無時刻的公車沒有備援鬧鐘，請留意車內廣播。
5. 有時刻的行程可在上車前點「設定精確提醒（選用）」。未允許精確鬧鐘時，使用可能延遲的一般提醒。Android 系統通知仍需使用者同意。強制停止、停用通知或省電限制可能中斷提醒。
6. 暫離後按首頁右上角乘車圖示繼續。六小時內重新開啟會自動復原最後一趟，重新核對站點後再繼續。暫存包含行程、起訖座標、車站及校正時間，未保存 GPS 移動軌跡。確認抵達或結束會刪除，過期紀錄在下次啟動時清除。
7. 從「捷運示範線」進入「出口與電梯」，點「查詢停機與維修」，或手動排除現場停用的出口。台北車站可切換 M2／M4，台北101／世貿可切換 3／5 號出口。畫面提供候選出口，未驗證全程連通。公告由[臺北市資料大平臺](https://data.taipei/dataset/detail?id=d884a9c6-f86c-4854-8da7-e6516ddbe612)提供，另參照[北捷電梯預排保養](https://data.taipei/dataset/detail?id=4f8b6fcd-5508-48fd-9b2f-98308ad1b0c4)，今日預排採整日保守排除。查詢不傳送使用者座標。

開啟「順搭」，從「規劃」搜尋路線，點「捷運示範線」後選「路線總覽」或「出口與電梯」。時間軸上的步行段可看步行地圖，乘車段可展開站序。搜尋結果往下滑到「直達公車 · 站序示範」可查看逐站詳情。示範資料不可用於搭乘，底圖需連網。

這次安裝 x86_64 AOT release，沿用本機開發簽章，尚不可上架。右上角雲朵可切換到已啟動的 API，預設連線位址為模擬器的 10.0.2.2:5146。正式行程的步行導航按鈕會將該段座標交給 Google 地圖。一般建置現已預設離線 Replay。重建本次模擬器版本可執行以下指令。

~~~powershell
cd mobile
flutter build apk --release --split-per-abi --target-platform android-x64 --dart-define=PREVIEW_FIRST=true --build-number=4005
~~~

後端在 MaaS 各段及即時直達候選增加 `waypoints`，每個節點含 `name`、`lat`、`lng`、`kind`。舊後端需重新建置。乘車依站序繪製，MaaS 中途站可含 scheduled 時刻。設施資料取自北捷[台北車站](https://web.metro.taipei/pages2026/WebStation/051)及[台北101／世貿](https://web.metro.taipei/pages2026/WebStation/100)，不提供即時停機判定。

## 選擇位置與常用站牌

1. 點路線規劃的起點或終點。輸入文字可直接篩選熱門樞紐，按放大鏡才將查詢交給手機系統的地址服務。選取結果前可點地圖圖示查看位置。
2. 「目前位置」只要求前景單次定位。確認精度與座標後點選結果。拒絕或定位失敗時可改用車站、地址或地圖。
3. 「地圖選點」可拖曳、縮放或點按地圖，確認中央圖釘後套用。圖磚與系統地址服務可能需要網路，即使交通資料採離線示範也一樣。
4. 在「我的通勤」點住家或公司設定位置，點方向圖示從目前起點規劃，點叉號移除。自訂地點僅在手動收藏路線或設定捷徑時寫入裝置偏好，屬一般本機儲存。移除捷徑不會刪除另存的路線。
5. 在即時看板選公車及方向，輸入站名篩選，再按星號。從「我的通勤」的收藏站牌可重新開啟對應路線。示範站序與正式站序可能不同。

正式路線查詢會將座標交給後端與 TDX，地址文字會以起點、終點代稱。地圖服務會收到可視範圍的圖磚請求。開發用 HTTP 僅供本機測試，正式環境須使用 HTTPS。

## 在本機試跑

修改 UI 直接在 mobile 執行 `flutter run`，預設重播 S01，不需 API 或憑證。資料模式與零連線驗收見[離線開發手冊](docs/offline-development.md)。如需單獨測試本機 Demo 後端，可執行下列指令。

~~~powershell
dotnet restore GreenWay.sln
dotnet run --project backend/Transport.Api --launch-profile http
~~~

瀏覽 [服務設定](http://localhost:5146/health) 及 [307 看板](http://localhost:5146/api/v1/bus/Taipei/307)。第二個終端機啟動 Android 模擬器後執行：

~~~powershell
cd mobile
flutter pub get
flutter devices
flutter run
~~~

手機預設離線重播，僅明確指定 Live 才會向交通後端查詢。示範資料不可作搭乘依據。

| 試用情境 | 建議操作 |
|---|---|
| 235 | 選西盛 → 西門，或到公車看板選 235 |
| 939 | 選臺北大學正門 → 市政府，可在看板切換方向與子路線 |
| 307 | 選臺北車站 → 南京復興 |
| MaaS | Tdx 模式下選西盛 → 台北101／世貿，指定明早出發，點「查看行程」展開分段 |
| 收藏 | 起訖欄下按星號，到「我的通勤」查看收藏及調整步速 |

時間選單使用臺北時區，已過的鐘點視為隔日。路網圖只繪製主要站點示意。Demo API 提供示範候選和站序，指定時間及真實規劃需 Tdx。

- Live 模式的 Android 模擬器預設連到 http://10.0.2.2:5146 。Android 的明文 HTTP 僅在 debug 設定開放。
- Android USB 偵錯實機可在電腦執行 `adb reverse tcp:5146 tcp:5146`，再於 mobile 執行 `flutter run --dart-define=API_BASE=http://127.0.0.1:5146`。
- iOS 需 macOS 與 Xcode。使用裝置可存取的 HTTPS 網址設定 API_BASE。網址不含 /api/v1。勿將開發伺服器直接對外公開。

## 即時看板

Flutter 的即時看板可查雙北公車、北捷與臺鐵。北捷預設列出當次有資料的車站，也可從 TDX 清單選指定站。路線及車站選擇器的「更新清單」會更新可選項目，並標示上次成功更新時間。清單有效期為公車 6 小時、軌道 24 小時，重新開啟選擇器時會檢查是否需要更新。到站時間可從看板重新整理。離線預覽使用內建清單。

| API | 用途 |
|---|---|
| GET /api/v1/rail/TRTC/ALL | 北捷當次有資料的站點及方向 |
| GET /api/v1/rail/TRTC/BL12 | 板南線臺北車站，與 ALL 共用上游快照 |
| GET /api/v1/rail/TRA/1000 | 臺鐵臺北站表定發車、誤點分鐘與可用月台 |

## TDX 交通資料實測

停止 Demo 服務後，在專案根目錄設定本專案自己的 User Secrets。將下方占位字換成個人憑證，請勿將值寫入程式碼、環境範例或版控。可改由安全管道注入 Tdx__ClientId、Tdx__ClientSecret 兩個環境變數。

~~~powershell
dotnet user-secrets set Tdx:ClientId "<client-id>" --project backend/Transport.Api
dotnet user-secrets set Tdx:ClientSecret "<client-secret>" --project backend/Transport.Api
dotnet run --project backend/Transport.Api --launch-profile http -- --Provider=Tdx
~~~

手機端可執行 `flutter run --dart-define=DATA_MODE=live --dart-define=BUS_FIRST=true` 直接開啟看板。記憶體模式先查詢路線才會載入站點，PostGIS 可直接使用已匯入的站點。下列請求會使用 TDX 額度。

~~~powershell
$base = "http://localhost:5146/api/v1"
$board = Invoke-RestMethod "$base/bus/Taipei/307"
$board.stops | Group-Object status
Invoke-RestMethod "$base/stops/nearby?lat=25.047&lng=121.517&radius=500"
~~~

- 預設沒有背景輪詢。需要時在啟動前設定 `$env:RefreshEnabled = "true"`，會持續用量至路線閒置三分鐘。切回 Demo 先停止服務，再執行 `$env:Provider = "Demo"`、`$env:RefreshEnabled = "false"`，重新啟動。
- 未提供 TDX 憑證時 Tdx 模式拒絕啟動。現在出發時，realtime-board 以 TDX 雙北公車路線清單和雙向站序找出符合步行範圍的直達路線，再批次查詢預估到站並合併 MaaS 表定計畫。完整行程時間、轉乘與可用票價由 MaaS 提供。Demo 不會寫入正式站點表。
- 本次授權僅用於少量測試。先前專案的憑證沒有複製到這個專案，也沒有儲存至手機。

API 啟動後，在另一個終端機從專案根目錄執行：

~~~powershell
dotnet run --project backend/Transport.Checks -- --tdx-live http://localhost:5146
~~~

驗收先確認後端使用 Tdx，再依序檢查 307 到站、307 公車定位、北捷、臺鐵臺北站與隔日早上西盛到台北 101／世貿的 MaaS 路線。各項間隔 12 秒，以降低連續請求觸發限流的機會。退出碼 0 表示全部取得可用資料，1 表示後端模式、請求或上游狀態異常，2 表示請求成功但目前資料不足，可在營運時段複驗。驗收只列結果與筆數。上游 HTTP 失敗時，後端紀錄標明來自授權或資料端點及其狀態碼。

### 官方班表、票價與營運快訊

- 「規劃 → 官方班表與票價」可查北捷各站平日、週末與國定假日班表、臺鐵各站指定營運日的表定班次，以及 TDX 雙北公車路線的起站發車時間與班距。北捷國定假日班表由使用者選擇。
- 同頁可選淡海輕軌、安坑輕軌和機場捷運，查全日班表、即時班次、首末班及站間單程全票。兩條輕軌從官方車站班表整理各方向的首末班，機場捷運使用官方首末班資料。即時資料會檢查營運方的來源時間。見[三系統正式資料驗收](docs/regional-rail-live.md)。
- 票價提供北捷與臺鐵站間單程全票。臺鐵按上游車種、艙等及里程顯示。公車提供各子路線現金及電子票證的每段全票與上游提供的緩衝區。
- 「營運快訊」分開查詢北捷、臺鐵、臺北市與新北市公車的 TDX 通阻，顯示發布時間範圍、受影響範圍及公告有提供的官方連結。資料來源異常會顯示重新查詢，成功取得空清單會顯示目前無公告。
- TDX 班表為線上查詢。自訂離線首末班由「離線時刻表與末班車」管理。其他運具、票種及自動改接仍由各自的資料與功能範圍決定。

API 請求範例見 [Transport.Api.http](backend/Transport.Api/Transport.Api.http)。資料來源為 [TDX 線上 API 說明](https://tdx.transportdata.tw/api-service/swagger/) 與 [臺鐵每日班表](https://data.gov.tw/en/datasets/161162)。

### 即時轉乘與改接

- 開啟線上行程的「開始乘車」。上一段距下車約 10 分鐘內，或進入轉乘頁後，App 前景會更新判斷。以行程進度估算下車時間，加上轉乘步行與至少 1 分鐘上車緩衝。走到上車處可按「已到上車處」更新估算。
- 臺鐵在車次、車站和表定時刻一致時可套用即時誤點。北捷與目前看板支援的 307、235、939 公車可用同方向近期 ETA，畫面會標明資料來源。缺少可靠即時資料時使用表定時刻。
- 趕不上時自動從轉乘點向 TDX MaaS 查詢表定替代路線。也可在下車後按「已錯過這班」。候選會排除原班次並檢查步行與上車緩衝，使用者按「採用」後更新後續路段並保存進度。改接的即時停靠及可搭乘狀況請依現場確認。

## PostgreSQL、PostGIS 與 Redis

### Windows 快速啟動

本機已安裝 Docker Desktop 和 WSL 2 並通過整合測試。於專案根目錄使用 PowerShell 執行：

~~~powershell
.\scripts\start-local.ps1 -CheckOnly
~~~

### 更新站點

本機已完成首次匯入。需要重新同步時，先設定本專案專用的 TDX 憑證，再執行下列指令。會呼叫兩市公車、北捷及臺鐵共四個資料端點，另需授權請求。

~~~powershell
.\scripts\start-local.ps1 -Tdx -ImportStops -CheckOnly
~~~

四個來源均有有效資料後才整批寫入，依 UID 新增或更新，保留既有方向欄位。不會自動刪除來源中已消失的站點。臺鐵限看板支援的 7 站。完成後可用 `.\scripts\start-local.ps1 -Tdx` 啟動服務。

腳本會在缺少 .env 時產生隨機密碼、確認本機 Docker 連線、啟動引擎、等待容器就緒並執行資料庫與快取測試。只想驗證 Compose 語法可使用 -ConfigOnly。去掉 -CheckOnly 可在檢查後啟動 Demo API。已設定本專案 User Secrets 時可改用 -Tdx 讓真實公車站點寫入 PostGIS。腳本結束後容器仍保留，使用 docker compose stop 停止。

### 手動啟動

需要可執行 Linux 容器的 Docker Compose。第一次啟動前在根目錄建立不納入版控的 .env，內容為 `POSTGRES_PASSWORD=自行產生的隨機英數密碼`。以下範例讀取此單行設定，服務只開放本機埠。

~~~powershell
docker compose up -d --wait
$password = ((Get-Content .env | Where-Object { $_ -like "POSTGRES_PASSWORD=*" }) -split "=",2)[1]
$env:ConnectionStrings__Postgres = "Host=127.0.0.1;Port=55432;Database=greenway;Username=greenway;Password=$password"
$env:ConnectionStrings__Redis = "127.0.0.1:56379,abortConnect=false"
dotnet run --project backend/Transport.Checks -- --infrastructure
~~~

同一終端機啟動 Tdx 模式以使用 PostGIS，查詢公車後再檢查附近站點。Demo 一律使用記憶體示範站點。初始化 SQL 僅在新資料卷自動執行，已有資料卷請依序手動套用 database 目錄的 SQL。檢查工具以交易回滾測試站，並刪除自己建立的 Redis 測試鍵。使用 `docker compose stop` 可停機保留資料。

## 可重現的離線檢查

~~~powershell
dotnet build GreenWay.sln
dotnet run --project backend/Transport.Checks
cd mobile
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
~~~

產物位於 `mobile/build/app/outputs/flutter-apk/app-debug.apk`。這是偵錯版，尚未完成正式簽章與發布設定。

## 2026-12-10 驗證紀錄

| 項目 | 結果 |
|---|---|
| .NET 編譯 | 0 個警告、0 個錯誤 |
| 後端測試 | 第五階段離線檢查及 MaaS 回應重播通過，容器整合紀錄見 [TODO.md](TODO.md) |
| Demo HTTP | 兩個候選，共 24 與 34 分鐘。無效緯度回 400 |
| TDX 307 | 原始回應 4 組站序、254 筆到站。另一輪 API 實測精確篩選後 128 筆站序，其中 116 筆可顯示預估、12 筆無預估。臺北車站測點 500 m 內 3 站，連續要求命中相同快照 |
| 軌道看板 | 北捷官方回應涵蓋站點會變動，指定站可能沒有資料。臺鐵臺北站一次實測回傳 2 筆，過期資料已隱藏誤點 |
| Flutter | 第六階段靜態分析無問題，21 項測試通過，Pixel 10 Pro 模擬器安裝成功 |
| Docker | PostGIS、Redis 均為 healthy。已驗證空間查詢、站點批次寫入、Redis TTL 與 API 重啟後快照重用 |
| 尚未驗證 | iOS 編譯與雙平台實機、交通準點率、MaaS 全運具實地驗證、完整雙北路網、效能與額度 |

交通數據為單次觀測，站序、到站原始列及可用預估各自代表不同統計單位。不可作為準點率或供應完整度。



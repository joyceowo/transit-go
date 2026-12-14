# 淡海輕軌、安坑輕軌與機場捷運

在「規劃 → 官方班表與票價」選擇路線。車站可用官方站名或站碼搜尋，票價可選起迄站。即時班次、首末班及全日班表各有查詢頁籤。

| 系統 | TDX 代碼 | 車站 | 即時班次 | 首末班 |
| --- | --- | --- | --- | --- |
| 淡海輕軌 | `NTDLRT` | 14 筆 | `LiveBoard` | 依 `StationTimeTable` 的營運日及各方向班表整理 |
| 安坑輕軌 | `NTALRT` | 9 筆 | `LiveBoard` | 依 `StationTimeTable` 的營運日及各方向班表整理 |
| 機場捷運 | `TYMC` | 22 筆 | `LiveBoard` | `FirstLastTimetable` |

三條路線的站名及票價分別來自 `Station` 和 `ODFare`。App 顯示成人單程全票。機捷按上游提供的車種代碼標示，代碼未區分車種時顯示「機場捷運」。跨午夜的末班按照同一營運日處理。[TDX 捷運 API](https://tdx.transportdata.tw/api-service/swagger/basic/268fc230-2e04-471b-a728-a726167c1cfc) · [新北捷運搭乘時刻表](https://www.ntmetro.com.tw/basic/?mode=detail&node=460) · [桃園捷運票價與時刻表](https://www.tymetro.com.tw/tymetro-new/tw/_pages/travel-guide/timetable-search.html)

即時班次以營運方的 `SrcUpdateTime` 判定資料時效，欄位缺漏時使用 TDX 提供的 `UpdateTime`。只顯示 90 秒內、狀態正常且仍有效的 ETA。淡海與安坑可從 App 開啟營運方的即時頁面。[淡海官方即時動態](https://trainstatus.ntmetro.com.tw/roadmap/danhai.php) · [安坑官方即時動態](https://trainstatus.ntmetro.com.tw/roadmap/ankeng.php)

機場捷運 `TYMC/LiveBoard` 的營運時段實測資料以分鐘遞減。後端只對 `TYMC` 將 `EstimateTime` 轉為秒，再扣除來源時間至查詢時間的經過秒數。兩條輕軌仍以秒處理。

## 2026-12-14 正式資料驗收

| 查詢案例 | 首末班 | 單程全票 | 正式即時班次 |
| --- | --- | --- | --- |
| 淡海 V01 紅樹林 → V26 淡水漁人碼頭 | 往淡水漁人碼頭 06:24–23:55，往崁頂 06:14–次日 00:31 | NT$30 | TDX 有看板列，營運方來源時間仍為 2026-10-07，篩除後無有效倒數 |
| 安坑 K09 十四張 → K01 雙城 | 往雙城 06:12–次日 00:14 | NT$25 | TDX 有看板列，營運方來源時間仍為 2026-10-07，篩除後無有效倒數 |
| 機捷 A1 台北車站 → A13 機場第二航廈 | 往第二航廈 05:30–23:00、06:08–23:38，另有往老街溪及環北 | NT$160 | 凌晨營運前查詢，A1 的 TDX 看板回傳空清單 |

測試已覆蓋三個系統的查詢入口、跨午夜首末班、機捷方向與車種，以及 TDX 接收時間較新但營運方時間已過期的班次。以已推送版本加上本次改動執行，37 項 Flutter 測試與靜態分析通過，後端回歸測試通過。

正式全日班表抽查 V01 共 132 筆、K09 共 88 筆、A1 共 144 筆。筆數依選站、方向及營運日變動。

Pixel 10 Pro 驗收使用 Android API 37.1、1280 × 2856 的模擬器與連接正式 TDX 的本機驗證版。逐一查詢三條路線的首末班、票價與即時班次，共核對九個畫面。首末班與票價均顯示上表資料，三個即時頁均顯示目前沒有有效班次。現場到站倒數尚待取得有效即時資料後驗證。

| 系統 | Pixel 10 Pro 截圖 |
| --- | --- |
| 淡海輕軌 | [首末班](../previews/regional-rail/NTDLRT-first-last.png) · [票價](../previews/regional-rail/NTDLRT-fare.png) · [即時班次](../previews/regional-rail/NTDLRT-live.png) |
| 安坑輕軌 | [首末班](../previews/regional-rail/NTALRT-first-last.png) · [票價](../previews/regional-rail/NTALRT-fare.png) · [即時班次](../previews/regional-rail/NTALRT-live.png) |
| 機場捷運 | [首末班](../previews/regional-rail/TYMC-first-last.png) · [票價](../previews/regional-rail/TYMC-fare.png) · [即時班次](../previews/regional-rail/TYMC-live.png) |

## 2026-12-14 日間營運複驗

臺灣時間 11:58 至 11:59 直接用正式 TDX 憑證查詢各系統的全線 `LiveBoard`。兩條輕軌在第二次查詢時的來源時間及抽驗倒數都相同，TDX 接收時間持續更新。

| 系統 | 正式回應與來源時間 |
| --- | --- |
| 淡海輕軌 | 共 28 筆，最新來源仍為 2026-10-07 11:09:12。V01 紅樹林兩次均為往紅樹林 108、往崁頂 0，V09 與 V26 的來源也過期。 |
| 安坑輕軌 | 共 18 筆，最新來源仍為 2026-10-07 11:09:13。K09 十四張兩次均為往雙城 0、往十四張 468，K06 與 K01 的來源也過期。 |
| 機場捷運 | 首輪共 197 筆，最新來源為 2026-12-14 11:58:02。下一分鐘 11:59:02 發出的 A1 往第二航廈資料由 7、22、37 變為 6、21、36，間隔為 15 分鐘，顯示這個來源的值以分鐘計。 |

[TDX 即時看板 API](https://tdx.transportdata.tw/api-service/swagger/basic/268fc230-2e04-471b-a728-a726167c1cfc#/Metro/MetroApi_LiveBoard_2103) · [新北捷運輕軌營運時間](https://www.ntmetro.com.tw/basic/?mode=detail&node=35) · [桃園捷運 A1 時刻](https://www.tymetro.com.tw/tymetro-new/tw/_pages/travel-guide/timetable.php)

Pixel 10 Pro 使用版本 `12009` 連線到套用修正的本機 TDX 後端。以下皆為臺灣時間。

| Pixel 驗收站 | 正式資料與畫面核對 | 截圖 |
| --- | --- | --- |
| 機捷 A1 台北車站 | 12:01 顯示往第二航廈約 4 分鐘、往老街溪約 11 分鐘。同一來源快照的後端回應為 225 秒、645 秒。 | [A1 倒數](../previews/regional-rail/daytime-TYMC-A1.png) |
| 機捷 A13 機場第二航廈 | 12:02 顯示往台北車站約 2 分鐘、往老街溪約 13 分鐘。後端回應為 77 秒、737 秒。 | [A13 倒數](../previews/regional-rail/daytime-TYMC-A13.png) |
| 淡海 V01 紅樹林 | 12:01 後端回傳空清單，Pixel 顯示沒有有效的即時班次。 | [V01 空狀態](../previews/regional-rail/daytime-NTDLRT-V01.png) |
| 安坑 K09 十四張 | 12:02 後端回傳空清單，Pixel 顯示沒有有效的即時班次。 | [K09 空狀態](../previews/regional-rail/daytime-NTALRT-K09.png) |

後端回歸測試通過，涵蓋機捷的分鐘轉秒、扣除來源延遲、排除超出範圍的值，以及過期來源不因 TDX 接收時間較新而通過。

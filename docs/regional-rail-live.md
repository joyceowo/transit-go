# 淡海輕軌、安坑輕軌與機場捷運

在「規劃 → 官方班表與票價」選擇路線。車站可用官方站名或站碼搜尋，票價可選起迄站。即時班次、首末班及全日班表各有查詢頁籤。

| 系統 | TDX 代碼 | 車站 | 即時班次 | 首末班 |
| --- | --- | --- | --- | --- |
| 淡海輕軌 | `NTDLRT` | 14 筆 | `LiveBoard` | 依 `StationTimeTable` 的營運日及各方向班表整理 |
| 安坑輕軌 | `NTALRT` | 9 筆 | `LiveBoard` | 依 `StationTimeTable` 的營運日及各方向班表整理 |
| 機場捷運 | `TYMC` | 22 筆 | `LiveBoard` | `FirstLastTimetable` |

三條路線的站名及票價分別來自 `Station` 和 `ODFare`。App 顯示成人單程全票。機捷按上游提供的車種代碼標示，代碼未區分車種時顯示「機場捷運」。跨午夜的末班按照同一營運日處理。[TDX 捷運 API](https://tdx.transportdata.tw/api-service/swagger/basic/268fc230-2e04-471b-a728-a726167c1cfc) · [新北捷運搭乘時刻表](https://www.ntmetro.com.tw/basic/?mode=detail&node=460) · [桃園捷運票價與時刻表](https://www.tymetro.com.tw/tymetro-new/tw/_pages/travel-guide/timetable-search.html)

即時班次以營運方的 `SrcUpdateTime` 判定資料時效，欄位缺漏時使用 TDX 提供的 `UpdateTime`。只顯示 90 秒內、狀態正常且仍有效的 ETA。淡海與安坑可從 App 開啟營運方的即時頁面。[淡海官方即時動態](https://trainstatus.ntmetro.com.tw/roadmap/danhai.php) · [安坑官方即時動態](https://trainstatus.ntmetro.com.tw/roadmap/ankeng.php)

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

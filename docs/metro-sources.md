# 捷運離線資料與改道

2026-12-11 匯入臺北市資料大平臺的臺北大眾捷運股份有限公司公開資料，依[政府資料開放授權條款第 1 版](https://data.gov.tw/license)標示來源。資料經正規化與重組，規劃結果由 GreenWay 計算。

- [車站無障礙設施](https://data.taipei/dataset/detail?id=3c799405-4e44-40dd-b747-daed09e88cdb) 提供 119 個站名、站碼、電梯與輪椅坡道合併欄、詢問處、無障礙閘門、輪椅停放區。保留原文，統一幸福站異體字。台北車站及台北101／世貿沿用前期核對的出口。共用出入口視為一處，紅樹林停車場專用出口不列入替代。
- [相鄰站行駛及停靠時間](https://data.taipei/dataset/detail?id=513e97fe-6a98-4a0d-b7dc-11122c8638d4) 依 12 組運行區間建立雙向邊，含支線、區間車與環狀線。反向沿用正向估時，未串接實際時刻、候車及出站轉乘。以車站和列車區間為搜尋狀態，每次換車加 300 秒。排除站仍可通過，不安排上下車或轉乘。
- [捷運系統票價](https://data.taipei/dataset/detail?id=4acb4911-0360-4063-808d-fcee629508b3) 按站名折疊同站轉乘識別碼，核對重複票價一致。119 × 119 含對角線，介面拒絕同站查詢。顯示一般全票，不含優惠。
- 使用者觸發後才查詢[異常公告](https://data.taipei/dataset/detail?id=d884a9c6-f86c-4854-8da7-e6516ddbe612)與[預排保養](https://data.taipei/dataset/detail?id=4f8b6fcd-5508-48fd-9b2f-98308ad1b0c4)。當日保養保守排除整日。異常站避開轉乘，起訖站若無可辨識的其他出口或停機位置不明，提示換站。結果不保證設備可用，缺少跨樓層連通資料及現場驗證。
- 夜間公車使用[212夜](https://ebus.gov.taipei/EBus/VsSimpleMap?rid=16132)和[265夜](https://ebus.gov.taipei/EBus/VsSimpleMap?gb=1&routeid=0100026540)官方頁確認當日資訊。

## 步行排序與出入口偏好

「最少步行」使用 `LEAST_WALK`，比較本次取得的候選行程。MaaS 加總起點、轉乘和終點各段步行距離。即時直達公車使用起訖點到站牌的直線距離，未計入繞路與站內移動。若另選出口，原行程的距離與時間不會自動重算。

「優先使用電梯／手扶梯」由手機獨立儲存。主排序相同時優先列出已比對到合適出入口的行程，也會提供其他出入口建議。此偏好不會啟用 API 的嚴格條件 `needElevator`，不排除設備不明的行程，也不保證全程無障礙。

2026-12-14 以 `python scripts/import-metro-exits.py` 整理臺北大眾捷運股份有限公司車站資訊頁的出入口型式，按 119 個站名合併。可查閱[台北車站](https://web.metro.taipei/pages2026/WebStation/051)和[台北101/世貿](https://web.metro.taipei/pages2026/WebStation/100)的原始標示。電梯須同時符合出口圖示與無障礙設施清單。手扶梯只推薦標示雙向的出口，排除單向與依時段調整的設備。清單未反映即時停機、營業時間或出口至月臺之間的完整動線。

## 第八階段跨系統站序

依[新北捷運淡海輕軌車站](https://www.ntmetro.com.tw/basic/?mode=detail&node=451)、[淡海共線範圍](https://www.ntmetro.com.tw/basic/?node=10005)、[安坑輕軌車站](https://www.ntmetro.com.tw/basic/?node=10137)與[桃園捷運乘車指南](https://www.tymetro.com.tw/tymetro-new/tw/_pages/travel-guide/road.html)手動整理於 `mobile/lib/regional.dart`。淡海兩支線共用 V01–V09，安坑涵蓋 K01–K09，機捷只收錄 A1–A9 普通車，包含通往林口途中的 A7、A8，不含機場航廈。營運變更時須人工核對並重新建置。

跨系統以同名站銜接，每段相鄰站計 1，換車另加 4，以較少停站與轉乘為優先。此分數不換算時間。未驗證站外步行、無障礙動線、直達車、班次及跨系統票價。307、235、939 只按既有示意樞紐提供起訖查詢捷徑，規劃結果不限該公車。北捷原有時間、全票和電梯改道仍使用獨立資料。

淡海輕軌、安坑輕軌及機場捷運的線上車站、班次、首末班和單程全票可在「官方班表與票價」查詢，涵蓋 TDX 車站目錄。見[正式資料來源與驗收](regional-rail-live.md)。

## 更新方式

在專案根目錄執行 PowerShell 7 的 `./scripts/import-metro.ps1 -Download`。省略參數可重用 mobile/build 中的來源快取。原檔為 JSON 及 Big5 CSV。資料規模、站名或票價不一致時應先檢查來源格式，勿略過檢核。產物為 mobile/lib/metro_data.dart，隨 APK 出貨。於 mobile 執行 `dart format lib/metro_data.dart`、`flutter test test/metro_test.dart`。更新資料須重新建置。

# 搭搭虎 V11 Flutter 對照與離線驗收

[設計參考](../mobile-overview-v11.html)　[首頁](../mobile/test/goldens/relay_S01.png)　[深色延遲狀態](../mobile/test/goldens/relay_S16.png)　[整合路網](../mobile/test/goldens/network.png)

## Android 模擬器逐頁比對

[開啟 116 組並排與疊圖](v11-android/index.html)　[設計原圖](v11-android/design)　[Android 截圖](v11-android/android)

**本輪重截 112 個 Flutter 情境，與 59672df 相比有 90 張像素變動。Android Replay 的 20 組主路徑均通過，尚未達成 116 頁視覺一致。** 第 51–53、101 頁沿用上版系統截圖。對照頁可按編號、流程、差異或截圖是否變動篩選，左右鍵換頁。

| 主要差異 | 畫面數 | 原因及仍需處理的部分 |
| --- | ---: | --- |
| 樣式或內容 | 59 | Flutter 字型、圖示與安全區和網頁設計稿不同。搜尋保留資料來源與票價缺漏提示，班次依 Replay 呈現。 |
| 版面 | 36 | 仍有可調整的 App 排版，例如 29 的其他路線面板、46、49–50 的乘車提醒位置、76–77 的全頁站牌搜尋。部分差異來自功能尚未整合，例如 97、115 的全域通知設定。 |
| 資料或圖資 | 17 | 33–40、59、65 缺街道或站內通道圖資，71 缺直達及普通車別，93–94 缺跨運具末班資料。離線情境不會自動連線補資料。 |
| 系統版型 | 4 | Android 控制通知外框、狀態列和桌面工具可用尺寸。可調整 App 提供的內容，無法保證在不同系統上和設計稿等像素呈現。 |

### 本輪介面調整

- [首頁](v11-android/index.html#1)將行程詳情併入轉乘狀態列，讓三段行程和兩個底部操作在 390 × 844 首屏可見。說明頁以顏色區分三種轉乘狀態。
- [搜尋結果](v11-android/index.html#14)先顯示排序與起訖時間。[即時看板](v11-android/index.html#3)縮短篩選區，公車以站序線排列到站時間，捷運雙向並排，臺鐵將表定時刻移到列首。大字或窄螢幕保留直排模式。
- [我的](v11-android/index.html#5)將收藏移至常用項目上方，有當日釘選出門提醒時才顯示提醒時間。目標抵達時間本身無法推算出門倒數。收藏分成接力、車站兩類，未提供獨立路線收藏。最近搜尋有紀錄時可選用。
- [TPASS](v11-android/index.html#91)加入車資和天數滑桿、每月費用比較與回本進度，仍可直接輸入數字。試算使用每日來回車資，未連接實際刷卡紀錄。[步速](v11-android/index.html#98)改用底部面板，依三種支援速度換算步行時間。未選行程時無法提供實際轉乘緩衝，因此顯示範例距離。
- 分類依主要可見差異，每張只計一次。92、98、111 從版面歸到樣式或內容，仍保留差異說明。像素變動包含時間、文字和間距，不能當作已完成頁數。

### 驗收範圍

設計稿取自 V11 網頁的 390 × 844 手機區域。Android API 37 x86_64 專用模擬器使用 Replay、飛航模式並關閉 Wi-Fi。Flutter 截圖不含系統狀態列、鍵盤與原生地圖圖層。比對時以 Lanczos 將系統圖縮至稿件大小，計算 RGB 任一色頻相差超過 32 的像素比例。此比例不作為通過門檻。

每組從首頁以合成資料、指定時鐘和預設偏好測試一條路徑。第 8 組實際點擊[系統轉乘通知](v11-android/flow8.png)並確認恢復進度。下列三張獨立通知返回圖及桌面小工具驗收沿用上版紀錄，本輪未重測這些情境。[下車提醒](v11-android/returned51.png)、[接不上班次](v11-android/returned52.png)、[資料中斷](v11-android/returned53.png)。未涵蓋所有分支、首次安裝冷啟動、實機背景定位、iOS 裝置或 Live。

| 流程 | 結果 | 從首頁開始的實測操作 |
| --- | --- | --- |
| [1 我的接力](v11-android/index.html#1) | 通過 | 返程 → 常用行程 → 行程詳情 → 返回 |
| [2 首次使用](v11-android/index.html#6) | 通過 | 什麼是接力？ → 返回 → 即時 → 略過 → 規劃 → 搜尋路線 |
| [3 規劃與搜尋](v11-android/index.html#2) | 通過 | 規劃 → 搜尋路線 → 最少轉乘 → 最少步行 → 最省錢 → 最快抵達 → 三段接力示範 · 公車 → 臺鐵 → 捷運 |
| [4 行程詳情](v11-android/index.html#27) | 通過 | 行程詳情 → 其他路線 → 選擇路線 |
| [5 全程地圖](v11-android/index.html#33) | 通過 | 行程詳情 → 路線總覽 → 開始分步導引 → 下一步 × 6 → 回到總覽 → 返回 |
| [6 步行與出口](v11-android/index.html#37) | 通過 | 行程詳情 → 路線總覽 → 開始分步導引 → 下一步 × 6 → 無障礙動線 → 一般動線 → 回到總覽 → 返回 |
| [7 候車與乘車](v11-android/index.html#41) | 通過 | 開始導引 → 已上車，開始提醒 → 略過 → 下一站 → 已下車，前往轉乘 → 已上車，開始提醒 → 略過 → 下一站 → 已下車，前往轉乘 → 已上車，開始提醒 → 略過 → 下一站 → 我已下車 → 確認抵達目的地 → 返回首頁 |
| [8 鎖定畫面](v11-android/index.html#51) | 通過 | 開始導引 → 已上車，開始提醒 → 下一站 → 下一站 → 返回 → 鎖定通知回到乘車進度 → 結束行程 |
| [9 轉乘判斷](v11-android/index.html#54) | 通過 | 開始導引 → 已上車，開始提醒 → 略過 → 下一站 → 已下車，前往轉乘 → 採用 → 已上車，開始提醒 → 略過 → 下一站 → 已下車，前往轉乘 → 已上車，開始提醒 → 略過 → 下一站 → 我已下車 → 確認抵達目的地 → 返回首頁 |
| [10 抵達摘要](v11-android/index.html#60) | 通過 | 開始導引 → 已上車，開始提醒 → 略過 → 下一站 → 已下車，前往轉乘 → 已上車，開始提醒 → 略過 → 下一站 → 已下車，前往轉乘 → 已上車，開始提醒 → 略過 → 下一站 → 我已下車 → 確認抵達目的地 → 返回首頁 |
| [11 即時看板](v11-android/index.html#3) | 通過 | 即時 → 公車 → 307 · 臺北車站 → 收藏站牌 → 我的 → 我的收藏 |
| [12 公車動態](v11-android/index.html#62) | 通過 | 即時 → 公車 → 307 · 臺北車站 → 返程 → 去程 → 公車車輛位置 → 返回 |
| [13 捷運與輕軌](v11-android/index.html#67) | 通過 | 即時 → 捷運 → 捷運 · 臺北車站 → 月臺與車廂擁擠度 → 返回 → 月臺發車時刻表 → 返回 |
| [14 臺鐵班次](v11-android/index.html#73) | 通過 | 即時 → 臺鐵 → 臺鐵 · 臺北車站 → 南下 → 北上 → 臺鐵班次時刻 → 返回 |
| [15 路網與票價](v11-android/index.html#4) | 通過 | 路線 → 搜尋站名或站號 → 台北車站 → 設為起點 → 選擇終點 → 市政府 → 查看沿途站點、班次與轉乘 → 返回 → 清除起訖 |
| [16 我的行程](v11-android/index.html#5) | 通過 | 我的 → 設定目標抵達時間 → 不設定抵達時間 → 目標抵達時間 → 儲存 → 返回 |
| [17 快訊與收藏](v11-android/index.html#89) | 通過 | 我的 → 我的收藏 → 規劃路線 → 收藏起訖點 → 我的 → 我的收藏 |
| [18 月票試算](v11-android/index.html#91) | 通過 | 我的 → TPASS 月票試算 → 本月累計 → 月票試算 → 返回 |
| [19 末班車](v11-android/index.html#93) | 通過 | 我的 → 離線時刻表與末班車 → 212夜 → 全日班表 → 返回 → 返回 |
| [20 偏好與離線](v11-android/index.html#97) | 通過 | 我的 → 偏好設定 → 步行速度 → 快速 90 → 返回 → 離線資料管理 → 規劃 → 搜尋路線 |

最終回歸執行 `scripts/test-p0-offline.ps1`、`flutter analyze --no-pub lib test tool`、`flutter test --no-pub --reporter expanded`。P0 的 20 次本機請求通過，靜態分析無問題，Flutter 223 項通過。P0、Flutter 30 份 TransitAudit 與 Android 截圖和流程批次的資料、Token、非預期連線嘗試均為 0。已核對 116 組圖片及像素統計，另以一般 Replay 入口重新建置 Debug APK。

### 重跑方式

在 mobile 目錄以 `dart tool/prepare_v11.dart` 從當前原始碼產生隔離入口。其內只允許 Android Debug Replay。使用 `flutter build apk --debug --no-pub --split-per-abi --target-platform android-x64 --dart-define=DATA_MODE=replay -t build/v11/main.dart` 建置。僅在專用離線模擬器安裝此版本，開啟通知權限。下列為其中一批的示例，請指定該專用裝置的序號。

```powershell
adb -s $serial shell 'run-as tw.greenway.greenway.dev sh -c "mkdir -p code_cache/v11 && cd code_cache/v11 && echo 201,202,203,204,205 > list && echo waiting > done"'
adb -s $serial shell am start -S -n tw.greenway.greenway.dev/tw.greenway.greenway.MainActivity --ez enable-software-rendering true --ez enable-impeller false
adb -s $serial shell run-as tw.greenway.greenway.dev cat code_cache/v11/done
adb -s $serial shell run-as tw.greenway.greenway.dev cat code_cache/v11/errors.log
adb -s $serial shell run-as tw.greenway.greenway.dev cat code_cache/v11/checks
```

等待 done 成為 JSON，確認三項計數為 0、errors.log 為空、checks 包含指定流程。201–220 對應流程，208 須單獨啟動，出現 8 WAIT 時鎖定並喚醒裝置，展開通知，點擊搭搭虎通知，待 checks 出現 8 PASS。截圖使用 1–116 的逗號分隔編號，建議每批不超過 32 個。檔案位於 code_cache/v11。51、52、53 及 101 各自單獨啟動，手動展開鎖定通知或將小工具加入桌面，再用 ADB 擷取。完成後以相同指令移除 `-t build/v11/main.dart` 參數重新建置一般 Replay APK。

## 先前七階段變更與驗證範圍

1. 共用介面沿用搭搭虎主色與深色主題，統一分段選擇器、五個導覽入口和標題。系統字級及無障礙設定仍由 Flutter 處理。
2. 起訖使用地點資料與常用起點／終點標籤。保留原儲存鍵供舊資料使用。指定抵達時間優先於行程目標，分享前可預覽時間。
3. 首頁保留延遲和停駛狀態。搜尋結果可調整時間。臺鐵看板依已知方向顯示篩選，資料不明時保留全部。我的行程保留常用地點、快訊、收藏、月票及末班車工具。
4. [路網操作](../mobile/lib/rail_map.dart)與[繪圖](../mobile/lib/network_diagram.dart)共用站點，支援縮放、拖曳、篩選、站碼、起訖互換與班次入口。164 個唯一站點涵蓋既有資料中的捷運、輕軌與部分臺鐵。八方向座標只供顯示。票價沿用既有資料，缺少票價時標示待查。
5. [行程操作](../mobile/lib/trip_actions.dart)提供整趟比較，使用者確認後才套用。調整單段保留在該段。導引使用既有轉乘評估、進度與提醒。步行卡支援三段高度。
6. 偏好內可調整步行速度，離線資料原位展開。Android 桌面工具採中性抵達文字。原生通知的排程和權限沿用原流程。
7. 執行下列離線回歸，保留未驗證項目供裝置驗收。

| 項目 | 結果 |
|---|---|
| `scripts/test-p0-offline.ps1` | 20 次本機 Demo 請求通過。資料、Token、非預期對外連線各 0 |
| `flutter analyze --no-pub lib test` | 通過 |
| `flutter test --no-pub --reporter expanded` | 218 項通過。29 筆 TransitAudit 的 data、tokens、unexpected 均為 0 |
| 首頁情境矩陣 | Android／iOS 的 Flutter 目標平台、4 種尺寸、亮暗色、4 種文字倍率、直橫向，使用 S01–S20 Replay。此矩陣針對首頁 |
| 畫面基準 | 390 × 844 首頁亮色、深色延遲及路網全圖。重跑需安裝 Noto Sans TC 及 Flutter SDK 的 Material Icons |
| Android | x86_64 Replay Debug S01、S07 建置成功。S01 模擬器安裝後首次啟動指令逾時，隨後可操作首頁、路網、台北車站與 BL12 看板。S07 補正班次筆數後因裝置空間不足未能覆蓋安裝，改以 Flutter 重新驗證 |

### Android 模擬器 S01

| 首頁 | 路網 | 選取轉乘站 |
|---|---|---|
| ![首頁](v11-replay/home.png) | ![全圖](v11-replay/network.png) | ![台北車站](v11-replay/station.png) |

## 驗收邊界

未啟用 Live。未驗證真實到站準確度、iOS 原生建置、實機 GPS、原生分享目的端、通知前背景切換及鎖屏冷啟動、桌面小工具更新。離線情境不含的班表或票價仍需由既有資料來源供應。後續模擬器比對請見頁首。

## 20 組操作流程與 116 個情境

編號及名稱保留設計稿索引，例如 22 在 App 顯示為「返程」。同一畫面可含多種狀態。以下列出維護位置與相關測試，測試以流程為單位，部分只涵蓋底層邏輯。Dart 檔位於 `mobile/lib`，原生檔位於 Android 或 iOS 專案。

### 1. 我的接力

- 01 首頁 · 我的接力　`relay_home.dart`、`main.dart`、`screens.dart`
- 09 空白首頁 · 尚未建立接力　`screens.dart`、`relay_home.dart`
- 22 回家捷徑　`relay_home.dart`、`places.dart`、`main.dart`
- 96 停駛 · 颱風日首頁　`service_notices.dart`、`relay_home.dart`、`main.dart`
- 103 深色 · 我的接力　`relay_home.dart`、`main.dart`

相關測試　[p1_matrix](../mobile/test/p1_matrix_test.dart)、[p1_golden](../mobile/test/p1_golden_test.dart)、[relay_stops](../mobile/test/relay_stops_test.dart)

### 2. 首次使用

- 06 新手引導 · 什麼是接力　`main.dart`、`screens.dart`
- 07 定位授權　`places.dart`、`main.dart`
- 08 通知授權　`journey_pin.dart`、`ride.dart`、`commute_tools.dart`

相關測試　[startup_plugins](../mobile/test/startup_plugins_test.dart)、[places](../mobile/test/places_test.dart)

### 3. 規劃與搜尋

- 02 路線規劃　`main.dart`、`places.dart`、`screens.dart`
- 10 起點與定位　`main.dart`、`places.dart`、`rail_atlas.dart`
- 11 選擇目的地　`places.dart`、`stop_search.dart`
- 12 出發與抵達時間　`main.dart`
- 13 運具與無障礙偏好　`journey_ui.dart`、`journey_preferences.dart`、`main.dart`
- 14 搜尋結果 · 最快抵達　`main.dart`、`screens.dart`
- 15 搜尋結果 · 少轉乘　`journey_preferences.dart`、`main.dart`、`screens.dart`
- 16 路線規劃 · 最少步行　`journey_preferences.dart`、`journey_ui.dart`、`main.dart`
- 17 搜尋結果 · 最省錢　`journey_preferences.dart`、`screens.dart`、`main.dart`
- 18 指定時間出發　`main.dart`
- 19 最晚抵達時間　`main.dart`、`journey_detail.dart`、`journey_options.dart`
- 20 僅公車方案　`journey_ui.dart`、`main.dart`
- 21 僅軌道 · 趕車評估　`journey_ui.dart`、`screens.dart`、`journey_options.dart`
- 23 替代路線　`main.dart`、`journey_options.dart`、`relay_home.dart`
- 24 查無路線 · 放寬條件　`main.dart`
- 25 即時資料中斷 · 保留表定　`main.dart`、`screens.dart`
- 26 定位關閉　`places.dart`、`main.dart`
- 110 深色 · 搜尋結果　`main.dart`、`screens.dart`

相關測試　[journey_preferences](../mobile/test/journey_preferences_test.dart)、[places](../mobile/test/places_test.dart)、[journey_ui](../mobile/test/journey_ui_test.dart)

### 4. 行程詳情

- 27 接力詳情 · 三段時間軸　`journey_detail.dart`、`trip_actions.dart`
- 28 直達詳情 · 步行與站序　`journey_detail.dart`、`guidance.dart`
- 29 其他路線 · 完整行程　`journey_options.dart`、`journey_detail.dart`、`ride.dart`、`trip_actions.dart`
- 30 接不上警示 · 改接方案　`journey_options.dart`、`journey_detail.dart`
- 31 釘選到首頁　`journey_pin.dart`
- 32 收藏行程　`main.dart`、`screens.dart`、`journey_pin.dart`
- 104 深色 · 接力詳情　`journey_detail.dart`、`journey_ui.dart`
- 106 深色 · 接不上警示　`journey_options.dart`

相關測試　[journey_detail](../mobile/test/journey_detail_test.dart)、[recovery](../mobile/test/recovery_test.dart)

### 5. 全程地圖

- 33 全程總覽 · 五個步驟　`route_guide.dart`、`guide_diagram.dart`
- 34 乘車路段 · 展開站序　`route_guide.dart`、`journey_detail.dart`
- 35 站內轉乘 · 下一班車　`route_guide.dart`
- 36 路線總覽地圖　`guidance.dart`、`route_guide.dart`、`journey_detail.dart`

相關測試　[guidance](../mobile/test/guidance_test.dart)

### 6. 步行與出口

- 37 步行導引　`walk.dart`、`route_guide.dart`
- 38 步行地圖　`walk.dart`、`guidance.dart`
- 39 出口與電梯　`guidance.dart`、`metro.dart`、`lifts.dart`
- 40 無障礙動線　`metro.dart`、`regional.dart`、`journey_preferences.dart`
- 59 已下車 · 最後一段步行　`ride.dart`、`walk.dart`

相關測試　[guidance](../mobile/test/guidance_test.dart)、[regional_access](../mobile/test/regional_access_test.dart)

### 7. 候車與乘車

- 41 候車中 · 第 1 段　`ride.dart`
- 42 候車中 · 下一段需快步　`ride.dart`、`journey_options.dart`、`relay_home.dart`
- 43 行駛中 · 剩餘站數　`ride.dart`
- 44 缺少時刻 · 手動校正　`ride.dart`
- 45 乘車進度 · 預估到站　`ride.dart`
- 46 前一站提醒　`ride.dart`
- 47 乘車中 · 接不上警示　`ride.dart`、`journey_detail.dart`
- 48 導引中 · 即時資料中斷　`ride.dart`、`main.dart`
- 49 轉乘通知　`ride.dart`
- 50 下車通知　`ride.dart`
- 102 夜間 · 前一站提醒　`ride.dart`、`transit_ui.dart`
- 107 深色 · 乘車中接不上　`ride.dart`、`journey_detail.dart`
- 109 深色 · 候車中　`ride.dart`、`main.dart`

相關測試　[ride](../mobile/test/ride_test.dart)、[guidance](../mobile/test/guidance_test.dart)

### 8. 鎖定畫面

- 51 下車通知 · 鎖定畫面　`ride.dart`、`MainActivity.kt`、`AppDelegate.swift`
- 52 鎖定畫面 · 接不上通知　`ride.dart`、`TransferMonitor.kt`、`MainActivity.kt`、`AppDelegate.swift`
- 53 鎖定畫面 · 資料中斷通知　`ride.dart`、`TransferMonitor.kt`、`AppDelegate.swift`

相關測試　[ride](../mobile/test/ride_test.dart)、[startup_plugins](../mobile/test/startup_plugins_test.dart)

### 9. 轉乘判斷

- 54 轉乘導引 · 接得上　`ride.dart`
- 55 轉乘導引 · 需快步　`ride.dart`、`journey_options.dart`
- 56 接不上 · 改搭下一班　`ride.dart`、`journey_options.dart`
- 57 轉乘導引 · 沒趕上　`ride.dart`、`journey_detail.dart`
- 58 轉乘導引 · 即時資料中斷　`ride.dart`
- 108 深色 · 需快步　`ride.dart`、`transit_ui.dart`

相關測試　[recovery](../mobile/test/recovery_test.dart)、[journey_detail](../mobile/test/journey_detail_test.dart)

### 10. 抵達摘要

- 60 抵達目的地　`ride.dart`
- 61 抵達目的地 · 晚到　`ride.dart`、`journey_options.dart`

相關測試　[ride](../mobile/test/ride_test.dart)、[v11](../mobile/test/v11_test.dart)

### 11. 即時看板

- 03 即時看板　`main.dart`、`transit_directory.dart`
- 66 捷運與輕軌　`main.dart`、`transit_directory.dart`、`rail_atlas.dart`、`official_transit.dart`
- 76 站牌搜尋　`stop_search.dart`、`transit_directory.dart`、`rail_atlas.dart`
- 77 查無站點　`stop_search.dart`、`transit_directory.dart`、`main.dart`
- 83 資料延遲　`main.dart`、`live_details.dart`
- 111 深色 · 即時看板　`main.dart`、`transit_ui.dart`

相關測試　[nearby](../mobile/test/nearby_test.dart)、[live_details](../mobile/test/live_details_test.dart)、[p1_refresh](../mobile/test/p1_refresh_test.dart)

### 12. 公車動態

- 62 公車站牌　`main.dart`、`stop_search.dart`
- 63 公車去程　`main.dart`、`screens.dart`
- 64 公車返程　`main.dart`、`live_details.dart`
- 65 車輛位置　`live_details.dart`、`main.dart`
- 95 夜間公車　`station_timetable.dart`、`main.dart`
- 112 深色 · 公車站序　`main.dart`、`live_details.dart`

相關測試　[live_details](../mobile/test/live_details_test.dart)、[relay_stops](../mobile/test/relay_stops_test.dart)

### 13. 捷運與輕軌

- 67 捷運車站　`main.dart`、`live_details.dart`
- 68 月台與車廂擁擠度　`live_details.dart`
- 69 月台發車時刻表　`station_timetable.dart`、`transit_ui.dart`
- 70 淡海輕軌　`regional.dart`、`official_transit.dart`、`rail_atlas.dart`
- 71 機場捷運　`regional.dart`、`official_transit.dart`、`rail_atlas.dart`
- 72 安坑輕軌　`regional.dart`、`rail_atlas.dart`
- 105 深色 · 車站資訊　`main.dart`、`live_details.dart`、`transit_ui.dart`
- 113 深色 · 時刻表　`station_timetable.dart`、`transit_ui.dart`、`main.dart`

相關測試　[metro](../mobile/test/metro_test.dart)、[regional](../mobile/test/regional_test.dart)、[stage_review](../mobile/test/stage_review_test.dart)

### 14. 臺鐵班次

- 73 臺鐵車站　`main.dart`、`station_timetable.dart`、`transit_ui.dart`
- 74 臺鐵南下時刻　`station_timetable.dart`
- 75 臺鐵北上時刻　`station_timetable.dart`
- 114 深色 · 臺鐵車站　`main.dart`、`station_timetable.dart`、`transit_ui.dart`

相關測試　[station_timetable](../mobile/test/station_timetable_test.dart)、[v11](../mobile/test/v11_test.dart)

### 15. 路網與票價

- 04 整合路網圖　`screens.dart`、`network_diagram.dart`、`rail_atlas.dart`、`rail_layout.dart`、`rail_map.dart`
- 78 公車路線查詢　`screens.dart`、`transit_directory.dart`
- 79 路線選站清單　`screens.dart`、`rail_atlas.dart`、`regional.dart`
- 80 路網選站 · 設為起點　`network_diagram.dart`、`rail_atlas.dart`、`regional.dart`
- 81 票價與首末班車　`screens.dart`、`metro.dart`、`regional.dart`、`official_transit.dart`
- 82 站間查詢結果　`regional.dart`、`official_transit.dart`、`metro.dart`

相關測試　[regional](../mobile/test/regional_test.dart)、[stage_review](../mobile/test/stage_review_test.dart)、[v11](../mobile/test/v11_test.dart)

### 16. 我的行程

- 05 我的　`screens.dart`、`main.dart`、`commute_tools.dart`
- 84 目標抵達時間　`commute_tools.dart`、`journey_detail.dart`、`journey_pin.dart`、`screens.dart`、`trip_actions.dart`
- 85 設定常用地點　`places.dart`、`screens.dart`、`main.dart`
- 86 設定常用起點　`places.dart`
- 87 設定常用終點　`places.dart`、`screens.dart`、`journey_detail.dart`
- 116 深色行程看板　`screens.dart`、`commute_tools.dart`、`main.dart`

相關測試　[places](../mobile/test/places_test.dart)、[journey_detail](../mobile/test/journey_detail_test.dart)

### 17. 快訊與收藏

- 89 收藏清單　`screens.dart`、`journey_pin.dart`
- 90 尚無收藏　`screens.dart`、`main.dart`
- 88 營運快訊與改道　`service_notices.dart`、`main.dart`、`regional.dart`

相關測試　[transit_directory](../mobile/test/transit_directory_test.dart)、[journey_preferences](../mobile/test/journey_preferences_test.dart)

### 18. 月票試算

- 91 TPASS 月票試算　`commute_tools.dart`
- 92 月票已回本　`commute_tools.dart`

相關測試　[last_service](../mobile/test/last_service_test.dart)

### 19. 末班車

- 93 末班車倒數 · 夜間深色　`commute_tools.dart`、`station_timetable.dart`
- 94 錯過末班車 · 夜間公車　`station_timetable.dart`

相關測試　[last_service](../mobile/test/last_service_test.dart)、[stage13](../mobile/test/stage13_test.dart)

### 20. 偏好與離線

- 97 偏好設定　`screens.dart`、`commute_tools.dart`
- 98 步行速度　`screens.dart`、`journey_options.dart`
- 99 離線資料管理　`screens.dart`、`downloads.dart`
- 100 離線時刻表　`downloads.dart`、`station_timetable.dart`、`commute_tools.dart`
- 101 桌面小工具　`main.dart`、`commute_tools.dart`、`WorkWidget.kt`、`StopWidget.swift`
- 115 深色 · 偏好設定　`screens.dart`、`main.dart`

相關測試　[download_pack](../mobile/test/download_pack_test.dart)、[journey_detail](../mobile/test/journey_detail_test.dart)、[stage14](../mobile/test/stage14_test.dart)

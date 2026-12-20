# 搭搭虎 V11 Flutter 對照與離線驗收

[設計參考](../mobile-overview-v11.html)　[首頁](../mobile/test/goldens/relay_S01.png)　[深色延遲狀態](../mobile/test/goldens/relay_S16.png)　[整合路網](../mobile/test/goldens/network.png)

## Android 模擬器逐頁比對

[開啟 116 組並排與疊圖](v11-android/index.html)　[設計原圖](v11-android/design)　[Android 截圖](v11-android/android)

**結論為截圖齊全，視覺仍有差異。** 頁面可依流程或編號篩選，左右鍵換頁。每頁附差異說明。下方七階段表格為先前基準，本節為後續驗收。

- 設計稿使用本機瀏覽器逐一切換 V11 情境，截取 390 × 844 的手機範圍。
- Android API 37 x86_64 專用模擬器採 Replay，112 個情境以實際 Flutter Widget 建構並從繪製邊界以 390 × 844 擷取。系統狀態列、鍵盤、原生地圖圖層及系統導覽列不在此範圍。51–53 與 101 使用 ADB 擷取 780 × 1688 的系統畫面。鎖定畫面預設只呈現圖示，已展開通知面板。桌面工具驗證單一尺寸。
- 依組別抽測下列操作。測試入口可直接載入路段、時間、通知、權限與資料狀態，操作從該狀態開始。19 組在裝置以 Flutter 指標事件點擊並核對狀態，鎖定通知另以 Android 操作。未涵蓋每一種狀態間的連續轉場，未測冷啟動、實機背景定位、iOS 或 Live。
- 保留 Replay 日期、地點、車次與可用資料。顯著差異包括 07–08 權限說明、33–40 及 59 步行地圖、70–72 區域軌道、85–90 常用地點與快訊收藏、93–94 末班方案及原生元件。離線圖只畫提供的座標，無道路導航能力。未以設計稿中的示例數值替代缺少的即時欄位。
- 第一輪夜間公車點擊誤開同名外部網址，Chrome 停在首次設定。App 計數未涵蓋此 Android Intent，此輪離線驗收判定失敗。後續已在非 Live 模式隱藏外部公車查詢並統一攔截外部連結，開啟飛航模式、關閉 Wi-Fi 後重跑關鍵操作。最終 P0、Flutter 測試與模擬器批次各自的資料／Token／非預期連線計數均為 0。未啟用 Live 或讀取 TDX 憑證。

| 流程 | 驗收操作 | 畫面 |
|---|---|---|
| 1 我的接力 | 首頁點返程，核對方向 | [01](v11-android/android/1.png) [09](v11-android/android/9.png) [22](v11-android/android/22.png) [96](v11-android/android/96.png) [103](v11-android/android/103.png) |
| 2 首次使用 | 定位授權點略過，確認返回 | [06](v11-android/android/6.png) [07](v11-android/android/7.png) [08](v11-android/android/8.png) |
| 3 規劃與搜尋 | 搜尋後改為最少步行 | [02](v11-android/android/2.png) [10](v11-android/android/10.png) [11](v11-android/android/11.png) [12](v11-android/android/12.png) [13](v11-android/android/13.png) [14](v11-android/android/14.png) [15](v11-android/android/15.png) [16](v11-android/android/16.png) [17](v11-android/android/17.png) [18](v11-android/android/18.png) [19](v11-android/android/19.png) [20](v11-android/android/20.png) [21](v11-android/android/21.png) [23](v11-android/android/23.png) [24](v11-android/android/24.png) [25](v11-android/android/25.png) [26](v11-android/android/26.png) [110](v11-android/android/110.png) |
| 4 行程詳情 | 從詳情打開其他路線 | [27](v11-android/android/27.png) [28](v11-android/android/28.png) [29](v11-android/android/29.png) [30](v11-android/android/30.png) [31](v11-android/android/31.png) [32](v11-android/android/32.png) [104](v11-android/android/104.png) [106](v11-android/android/106.png) |
| 5 全程地圖 | 從乘車步驟前進到站內轉乘 | [33](v11-android/android/33.png) [34](v11-android/android/34.png) [35](v11-android/android/35.png) [36](v11-android/android/36.png) |
| 6 步行與出口 | 切換無障礙動線 | [37](v11-android/android/37.png) [38](v11-android/android/38.png) [39](v11-android/android/39.png) [40](v11-android/android/40.png) [59](v11-android/android/59.png) |
| 7 候車與乘車 | 手動前進一站並核對進度 | [41](v11-android/android/41.png) [42](v11-android/android/42.png) [43](v11-android/android/43.png) [44](v11-android/android/44.png) [45](v11-android/android/45.png) [46](v11-android/android/46.png) [47](v11-android/android/47.png) [48](v11-android/android/48.png) [49](v11-android/android/49.png) [50](v11-android/android/50.png) [102](v11-android/android/102.png) [107](v11-android/android/107.png) [109](v11-android/android/109.png) |
| 8 鎖定畫面 | 展開通知，點開 [下車](v11-android/returned51.png)、[接不上](v11-android/returned52.png)、[中斷](v11-android/returned53.png) 後回到乘車進度 | [51](v11-android/android/51.png) [52](v11-android/android/52.png) [53](v11-android/android/53.png) |
| 9 轉乘判斷 | 選擇改搭，核對保留已完成段及新班次 | [54](v11-android/android/54.png) [55](v11-android/android/55.png) [56](v11-android/android/56.png) [57](v11-android/android/57.png) [58](v11-android/android/58.png) [108](v11-android/android/108.png) |
| 10 抵達摘要 | 抵達後返回首頁 | [60](v11-android/android/60.png) [61](v11-android/android/61.png) |
| 11 即時看板 | 附近看板篩選捷運 | [03](v11-android/android/3.png) [66](v11-android/android/66.png) [76](v11-android/android/76.png) [77](v11-android/android/77.png) [83](v11-android/android/83.png) [111](v11-android/android/111.png) |
| 12 公車動態 | 公車切至返程 | [62](v11-android/android/62.png) [63](v11-android/android/63.png) [64](v11-android/android/64.png) [65](v11-android/android/65.png) [95](v11-android/android/95.png) [112](v11-android/android/112.png) |
| 13 捷運與輕軌 | 從車站進入月臺擁擠度 | [67](v11-android/android/67.png) [68](v11-android/android/68.png) [69](v11-android/android/69.png) [70](v11-android/android/70.png) [71](v11-android/android/71.png) [72](v11-android/android/72.png) [105](v11-android/android/105.png) [113](v11-android/android/113.png) |
| 14 臺鐵班次 | 切換南下及北上 | [73](v11-android/android/73.png) [74](v11-android/android/74.png) [75](v11-android/android/75.png) [114](v11-android/android/114.png) |
| 15 路網與票價 | 從路網切換至票價 | [04](v11-android/android/4.png) [78](v11-android/android/78.png) [79](v11-android/android/79.png) [80](v11-android/android/80.png) [81](v11-android/android/81.png) [82](v11-android/android/82.png) |
| 16 我的行程 | 從我的開啟目標時間並取消 | [05](v11-android/android/5.png) [84](v11-android/android/84.png) [85](v11-android/android/85.png) [86](v11-android/android/86.png) [87](v11-android/android/87.png) [116](v11-android/android/116.png) |
| 17 快訊與收藏 | 進入收藏並檢查空清單 | [89](v11-android/android/89.png) [90](v11-android/android/90.png) [88](v11-android/android/88.png) |
| 18 月票試算 | 試算切換本月累計 | [91](v11-android/android/91.png) [92](v11-android/android/92.png) |
| 19 末班車 | 末班後進入 212 夜班表 | [93](v11-android/android/93.png) [94](v11-android/android/94.png) |
| 20 偏好與離線 | 展開步行速度偏好 | [97](v11-android/android/97.png) [98](v11-android/android/98.png) [99](v11-android/android/99.png) [100](v11-android/android/100.png) [101](v11-android/android/101.png) [115](v11-android/android/115.png) |

最終回歸執行 `scripts/test-p0-offline.ps1`、`flutter analyze --no-pub lib test tool`、`flutter test --no-pub --reporter expanded`。P0 的 20 次本機請求通過，靜態分析無問題，Flutter 223 項通過，30 份 TransitAudit 均為零。已用瀏覽器逐一解碼對照頁的 232 張圖，確認 116 個編號、20 個流程及疊圖切換可用。Android 再以一般 Replay 入口建置，未將驗收入口放入正式 App。

### 重跑方式

在 mobile 目錄以 `dart tool/prepare_v11.dart` 從當前原始碼產生隔離入口。其內只允許 Android Debug Replay。使用 `flutter build apk --debug --no-pub --split-per-abi --target-platform android-x64 --dart-define=DATA_MODE=replay -t build/v11/main.dart` 建置。僅在專用離線模擬器安裝此版本，開啟通知權限。下列為其中一批的示例，請指定該專用裝置的序號。

```powershell
adb -s $serial shell 'run-as tw.greenway.greenway.dev sh -c "mkdir -p code_cache/v11 && cd code_cache/v11 && echo 201,202,203,204,205 > list && echo waiting > done"'
adb -s $serial shell am start -S -n tw.greenway.greenway.dev/tw.greenway.greenway.MainActivity --ez enable-software-rendering true --ez enable-impeller false
adb -s $serial shell run-as tw.greenway.greenway.dev cat code_cache/v11/done
adb -s $serial shell run-as tw.greenway.greenway.dev cat code_cache/v11/errors.log
adb -s $serial shell run-as tw.greenway.greenway.dev cat code_cache/v11/checks
```

等待 done 成為 JSON，確認三項計數為 0、errors.log 為空、checks 包含指定流程。201–220 對應流程，208 改由系統操作。截圖使用 1–116 的逗號分隔編號，建議每批不超過 32 個。檔案位於 code_cache/v11。51、52、53 及 101 各自單獨啟動，手動展開鎖定通知或將小工具加入桌面，再用 ADB 擷取。完成後以相同指令移除 `-t build/v11/main.dart` 參數重新建置一般 Replay APK。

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

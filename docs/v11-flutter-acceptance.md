# 搭搭虎 V11 Flutter 對照與離線驗收

[設計參考](../mobile-overview-v11.html)　[首頁](../mobile/test/goldens/relay_S01.png)　[深色延遲狀態](../mobile/test/goldens/relay_S16.png)　[整合路網](../mobile/test/goldens/network.png)

## Android 模擬器逐頁比對

[開啟 116 組並排與疊圖](v11-android/index.html)　[設計原圖](v11-android/design)　[Android 截圖](v11-android/android)

**上版 36 個版面差異情境已全部調整並重截。仍有 16 頁主要差在版面，18 頁主要差在樣式或內容，2 頁主要差在資料。** 這 36 頁均未達到逐像素一致。對照頁的狀態選單可選「上版 36 頁版面差異」查看原始範圍，選「版面差異」可查看仍待調整的 16 頁。

本輪與 `a6d0317` 比較，共重截 69 頁，其中 69 張像素變動。其餘 47 頁沿用上版。全站 116 頁分類為樣式或內容 77、版面 16、資料或圖資 19、Android 系統版型 4。每頁只記錄最主要的差異，次要差異仍可能存在。

### 上版 36 頁逐頁記錄

點選編號開啟設計稿與模擬器畫面。最後一欄是同一張 V11 設計稿對上版、本版的像素差異。20 頁降低、1 頁持平、15 頁增加。分頁、位置或文字改變都會影響數字，請搭配並排與疊圖檢查。22 改用規劃頁的回家捷徑，76–77 在看板上載入搜尋面板，81 切至票價分頁。這些頁面的變動也包含情境修正。

| 逐頁比對 | 主要差異 | 本輪修改 | 未一致原因與未完成項目 | 對稿像素差異 |
| --- | --- | --- | --- | ---: |
| [05 我的](v11-android/index.html#5) | 樣式或內容 | 目標時間和常用起訖整合為頂部卡，常用區補上月票及離線摘要。 | 此情境只設定 09:00 抵達，沒有出門排程。保留目標標籤、編輯及移除操作，不能把目標當成建議出發時間。 | 16.3% → 14.5% |
| [06 新手引導 · 什麼是接力](v11-android/index.html#6) | 樣式或內容 | 引導頁改用虎圖、兩段乘車範例、三色轉乘提示與固定底部按鈕。 | 這是可從首頁重看的說明，保留返回操作。範例未重現稿件完整的編號時間軸。 | 32.1% → 24.4% |
| [08 通知授權](v11-android/index.html#8) | 版面 | 授權前分列通知樣式、出門、前一站與錯過轉乘的說明。 | 系統授權、行程預設和個別釘選分開管理。此頁沒有四個獨立開關，避免把授權動作當作排程設定。 | 18.4% → 18.8% |
| [22 回家捷徑](v11-android/index.html#22) | 樣式或內容 | 在規劃頁新增回家捷徑，交換常用地點後直接顯示起訖、推薦數及結果。 | 由已設定的常用終點返回起點，未讀取即時定位。Replay 候選與 V11 班次不同，保留時間及偏好控制。 | 34.9% → 17.7% |
| [23 替代路線](v11-android/index.html#23) | 樣式或內容 | 排除特定運具後顯示起訖、推薦數與重新規劃提示。 | 此情境排除了公車，只剩可用的軌道候選。保留排除原因，未補入稿件的公車方案。 | 15.8% → 16.9% |
| [29 其他路線 · 完整行程](v11-android/index.html#29) | 樣式或內容 | 其他路線改為全頁列表，抵達時間放大，每張卡都有滿寬選擇鍵與分享操作。 | 卡片按可用方案排序，與目標的時間差取代稿件標籤，保留每筆的分享入口。 | 44.3% → 34.6% |
| [32 收藏行程](v11-android/index.html#32) | 版面 | 已收藏直達行程使用星號文字、起訖時刻與票價摘要，地圖入口移到時間軸之後。 | 收藏仍只保存起訖，詳情共用行程時間軸與調整工具，未另做稿件的精簡收藏時間軸。 | 25.6% → 22.7% |
| [46 前一站提醒](v11-android/index.html#46) | 版面 | 前一站提醒固定於頂部，可收起，接近下車時縮短車段摘要。 | 依預估剩餘時間切換摘要，保留通知未開啟及轉乘資訊，站序仍在其下。 | 44.9% → 27.9% |
| [49 轉乘通知](v11-android/index.html#49) | 版面 | 轉乘通知移至進度上方，顯示下車站及接續車次。 | 通知不遮擋下車、校正與轉乘操作，未採稿件覆蓋行程的浮層。 | 40.4% → 35.7% |
| [50 下車通知](v11-android/index.html#50) | 版面 | 末段下車提醒固定於頁首，顯示目的站及關閉操作。 | 未移除站序、手動校正及通知權限提示，頁面比稿件多出進度資訊。 | 33.9% → 29.4% |
| [62 公車站牌](v11-android/index.html#62) | 資料 | 切換公車後縮成單列地點查詢卡，下面直接顯示公車站牌。 | 附近查詢只回傳兩筆 307 範例，無法列出同一站的所有路線和下一班。仍是附近結果，並非單一站牌群組。 | 14.2% → 13.7% |
| [66 捷運與輕軌](v11-android/index.html#66) | 資料 | 捷運篩選下以地點搜尋卡和捷運與輕軌標題呈現附近班次。 | 附近資料只有捷運方向，缺少輕軌站點，無法列出稿件的混合站點清單。 | 14.4% → 14.3% |
| [67 捷運車站](v11-android/index.html#67) | 版面 | 雙方向到站卡下方將擁擠度、時刻與官方班表入口集中在車站資訊卡。 | 看板與全線選站共用運具切換。缺少同站跨運具的對應班次，沒有下方轉乘清單。 | 20.5% → 19.5% |
| [69 月台發車時刻表](v11-android/index.html#69) | 樣式或內容 | 站名放入標題列，縮短日期、假日及首末班區，表格以色塊標出小時及最近一班。 | 班表只支援營運日及假日選擇。分鐘密度由單一方向的 Replay 班次決定。 | 16.3% → 20.5% |
| [73 臺鐵車站](v11-android/index.html#73) | 版面 | 臺鐵方向切換下加入時刻、車次與方向、狀態欄頭，整合車站資訊入口。 | 保留全部方向和查站功能，只有兩筆示範列車，未建立稿件下方的站外轉乘區。 | 16.2% → 16.1% |
| [74 臺鐵南下時刻](v11-android/index.html#74) | 樣式或內容 | 南下時刻改為方向分段按鈕和連續表格，右側標示班次狀態。 | 班表沒有即時誤點與票種資格，顯示表定和月臺缺漏，無法啟用票種篩選。 | 19.0% → 19.8% |
| [75 臺鐵北上時刻](v11-android/index.html#75) | 樣式或內容 | 北上使用相同的方向切換和分欄時刻表，保留跨日與停駛資訊。 | 來源只有部分北上車次，無可靠的準點或 TPASS 適用資訊，保留表定標示。 | 19.4% → 19.1% |
| [76 站牌搜尋](v11-android/index.html#76) | 版面 | 搜尋改用底部面板，搜尋框與關閉鍵置於青色標頭。 | 目前是雙北公車站名目錄，查詢結果含站序與方向，沒有跨運具篩選或即時 ETA。 | 35.7% → 39.7% |
| [77 查無站點](v11-android/index.html#77) | 樣式或內容 | 空結果改在站名搜尋面板顯示關鍵字、搜尋圖示和替代站名。 | 未取得定位時無法直接列出附近站牌，保留可重新查詢的建議站名。 | 31.5% → 35.1% |
| [81 票價與首末班車](v11-android/index.html#81) | 樣式或內容 | 票價分頁同時保留路線圖例、起訖交換與票價摘要，選定終點以主色顯示。 | 本機路網可算站數和票價，首末班須另查指定方向與日期。地圖縮放及圖例密度仍不同。 | 21.7% → 26.6% |
| [84 目標抵達時間](v11-android/index.html#84) | 版面 | 目標抵達時間改用行程設定標頭、時間滾輪、說明與滿寬儲存鍵。 | 全域抵達目標沒有指定路線，週期與通知需在個別行程釘選。尚未把兩種設定整合成同一面板。 | 68.9% → 55.1% |
| [85 設定常用地點](v11-android/index.html#85) | 版面 | 編輯地點加入兩端座標圖、另一端名稱及編輯欄。 | 離線只繪起訖連線，沒有道路地圖。一次編輯一端，沒有在此頁直接建立接力。 | 66.4% → 30.2% |
| [86 設定常用起點](v11-android/index.html#86) | 樣式或內容 | 常用起點面板加入目前選擇、定位主按鈕和分組車站卡。 | 使用既有地點搜尋器，保留地址查詢和地圖選點，清單依本機樞紐排列。 | 26.8% → 27.4% |
| [87 設定常用終點](v11-android/index.html#87) | 樣式或內容 | 常用終點同樣顯示目前選擇、位置操作及常用車站群組。 | 地點名稱和順序取自已設定的終點與本機清單，沒有設計稿的完整地址建議。 | 26.9% → 27.5% |
| [88 營運快訊與改道](v11-android/index.html#88) | 版面 | 快訊與收藏可相互切換，預覽快訊有分類篩選和對應的查看操作。 | 示範僅有轉乘、資料中斷及停駛案例。正式公告依來源篩選，無法從這些案例推算所有正常路線及改道班次。 | 20.4% → 24.6% |
| [89 收藏清單](v11-android/index.html#89) | 版面 | 加入快訊與收藏切換、收藏計數及常用接力標題。 | 只保存了單一起訖，站牌在另一分頁。沒有獨立路線收藏、逐筆班次及抵達時間。 | 16.1% → 15.2% |
| [90 尚無收藏](v11-android/index.html#90) | 樣式或內容 | 空收藏改為雙層切換、置中提示、規劃及最近搜尋入口。 | 資料模型只有接力與站牌。沒有搜尋紀錄時會說明需先規劃，不會填入範例紀錄。 | 10.8% → 13.7% |
| [91 TPASS 月票試算](v11-android/index.html#91) | 版面 | 縮短試算欄位、增加金額與天數單位，底部固定完成操作。 | 現有試算按每日來回總車資計算，保留精確輸入與自動儲存，無法產生逐段抵扣明細。 | 22.2% → 19.5% |
| [97 偏好設定](v11-android/index.html#97) | 樣式或內容 | 新增轉乘緩衝、無障礙偏好、前一站與轉乘失敗通知，依接力、通知、顯示分組。 | 出門提醒依釘選日設定，末班提醒依離線班表設定。字級由 Android 管理，沒有新增無效的全域開關。 | 10.3% → 14.4% |
| [99 離線資料管理](v11-android/index.html#99) | 樣式或內容 | 離線資料管理改為可關閉的底部面板，分列容量、已下載與內建資料。 | 容量是班表快取估算，未提供整包地圖下載或全量同步，不能呈現稿件中的下載進度。 | 39.7% → 33.2% |
| [102 夜間 · 前一站提醒](v11-android/index.html#102) | 版面 | 深色下車提醒固定於頁首並使用深色警示底。 | 此測試為末段提醒，保留系統通知狀態、推算位置及站序。警示高度與 V11 窄條不同。 | 37.7% → 38.0% |
| [105 深色 · 車站資訊](v11-android/index.html#105) | 版面 | 深色捷運看板將站務操作合併為一張車站資訊卡。 | 雙向班次可並排，但班表、擁擠度需另查，未提供同站轉乘即時資訊。 | 18.7% → 17.8% |
| [113 深色 · 時刻表](v11-android/index.html#113) | 樣式或內容 | 深色時刻表縮短表頭，以深淺色欄位分隔小時和發車分鐘。 | 採用實際可選的營運日、假日與方向條件，示範班距與稿件不同。 | 20.5% → 20.2% |
| [114 深色 · 臺鐵車站](v11-android/index.html#114) | 版面 | 深色臺鐵看板新增分欄標題與整合的車站資訊卡。 | 保留全部方向及站別切換，沒有可驗證的轉乘清單，班次密度不同。 | 15.5% → 15.8% |
| [115 深色 · 偏好設定](v11-android/index.html#115) | 樣式或內容 | 深色偏好頁與亮色共用緩衝、無障礙、通知、顯示設定。 | 出門和末班通知沿用各行程設定，沒有獨立全域排程。字體大小交由系統控制。 | 13.0% → 13.6% |
| [116 深色行程看板](v11-android/index.html#116) | 樣式或內容 | 深色行程看板把時間、常用地點與常用功能集中排列。 | 沒有今日出門提醒資料，顯示抵達目標。未取得轉乘班次時不產生建議出發倒數。 | 29.6% → 29.6% |

### 驗收範圍

設計稿取自 V11 網頁的 390 × 844 手機區域。Android API 37 x86_64 專用模擬器使用 Replay、飛航模式並關閉 Wi-Fi。Flutter 截圖不含系統狀態列、鍵盤與原生地圖圖層。比對時以 Lanczos 將系統圖縮至稿件大小，計算 RGB 任一色頻相差超過 32 的像素比例。此比例不作為通過門檻。

每組從首頁以合成資料、指定時鐘和預設偏好測試一條路徑。第 8 組實際點擊[系統轉乘通知](v11-android/flow8.png)並確認恢復進度。通知截圖頂端日期由模擬器顯示，與 Replay 情境時鐘不同。下列三張獨立通知返回圖及桌面小工具驗收沿用上版紀錄，本輪未重測這些情境。[下車提醒](v11-android/returned51.png)、[接不上班次](v11-android/returned52.png)、[資料中斷](v11-android/returned53.png)。未涵蓋所有分支、首次安裝冷啟動、實機背景定位、iOS 裝置或 Live。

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
| [20 偏好與離線](v11-android/index.html#97) | 通過 | 我的 → 偏好設定 → 步行速度 → 快速 90 → 返回 → 離線資料管理 → 關閉 → 規劃 → 搜尋路線 |

最終回歸執行 `scripts/test-p0-offline.ps1`、`flutter analyze --no-pub lib test tool`、`flutter test --no-pub --reporter expanded`。P0 的 20 次本機請求通過，靜態分析無問題，Flutter 224 項通過。P0、Flutter 30 份 TransitAudit 與 Android 截圖和流程批次的資料、Token、非預期連線嘗試均為 0。已核對 116 組圖片及像素統計，另以一般 Replay 入口重新建置 Debug APK。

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

# 搭搭虎 V11 Flutter 對照與離線驗收

[設計參考](../mobile-overview-v11.html)　[首頁](../mobile/test/goldens/relay_S01.png)　[深色延遲狀態](../mobile/test/goldens/relay_S16.png)　[整合路網](../mobile/test/goldens/network.png)

## Android 模擬器逐頁比對

[開啟 116 組並排與疊圖](v11-android/index.html)　[設計原圖](v11-android/design)　[Android 截圖](v11-android/android)

本輪以 `2127d67` 為基準。優先調整共用開關、面板、字級和時刻表，再複查 73、85、114 三頁版面及 105 深色車站資訊。**四頁的像素差異均下降，仍未逐像素一致。** 共重拍 24 頁，其中 22 頁截圖有變化。按一位小數計算，16 頁下降、8 頁持平、0 頁增加。其餘 92 頁沿用上版截圖。

### 樣式與內容分類

每頁以主要差異歸類，仍可能存在次要的差異。樣式指字級、色彩、間距與元件外觀，內容指文案、示範行程或狀態。版面看主要區塊分組與順序，缺少來源資料的畫面歸入資料或圖資。分類依逐頁檢視判斷，像素比例僅供參考。

| 主要差異 | 頁數 |
| --- | ---: |
| 樣式差異 | 44 |
| 內容差異 | 46 |
| 版面差異 | 0 |
| 資料或圖資差異 | 22 |
| 系統版型 | 4 |

本輪重拍的樣式頁仍有細節差異。另有 21 個樣式頁尚未逐頁調整，依上版差異比例由高到低排列。

| 上版畫面 | 尚待調整的樣式及原因 |
| --- | --- |
| [107 深色 · 乘車中接不上](v11-android/index.html#107) | 深色乘車卡占用較多高度，接不上警示在站名卡下方，與稿件上方紅色警示及緊湊站序不同。 |
| [29 其他路線 · 完整行程](v11-android/index.html#29) | 方案卡加入分享與車種標籤，出發及抵達時間並列後，行高和按鈕位置與稿件不同。 |
| [43 行駛中 · 剩餘站數](v11-android/index.html#43) | 上車狀態與下一站分兩行，通知和轉乘提醒各占一列，站序起點較低。 |
| [54 轉乘導引 · 接得上](v11-android/index.html#54) | 可接續提示與倒數各用一張卡，倒數置中，未採稿件左右並排的時間與緩衝欄。 |
| [116 深色行程看板](v11-android/index.html#116) | 深色首頁卡顯示目標時間，內含可編輯起訖點，無建議出門倒數時卡片色彩與資訊密度不同。 |
| [108 深色 · 需快步](v11-android/index.html#108) | 深色轉乘提示採橫列，分數另放倒數卡，與稿件突出橘色倒數的處理不同。 |
| [25 即時資料中斷 · 保留表定](v11-android/index.html#25) | 警示保留在結果上方，卡片仍列實際候選摘要與車種標記，無法對齊稿件的單一詳細方案。 |
| [42 候車中 · 下一段需快步](v11-android/index.html#42) | 快步警示、示範提示及倒數分區顯示，倒數字級和下方步行提示位置不同。 |
| [81 票價與首末班車](v11-android/index.html#81) | 路網依本機資料繪製，圖例與票價查詢並存，圖例高度和底部控制列位置仍有差異。 |
| [49 轉乘通知](v11-android/index.html#49) | 通知改用應用程式內提示，保留手動校正及下車操作，通知卡片高度和字級與稿件不同。 |
| [50 下車通知](v11-android/index.html#50) | 下車提示保留手動確認及通知設定，底部操作和稿件的單一通知預覽不同。 |
| [06 新手引導 · 什麼是接力](v11-android/index.html#6) | 虎圖置於說明區，兩段範例用運具圖示表示，尚未採用稿件的直向編號連線。 |
| [46 前一站提醒](v11-android/index.html#46) | 保留通知未啟用提示與手動下一站操作，提醒卡高度及時間軸間距與稿件不同。 |
| [104 深色 · 接力詳情](v11-android/index.html#104) | 深色詳情保留段內調整與轉乘提示，時間軸左側欄寬及每段之間的留白不同。 |
| [80 路網選站 · 設為起點](v11-android/index.html#80) | 選站後保留查詢條件與起訖操作，選站面板高度和路網縮放範圍不同。 |
| [04 整合路網圖](v11-android/index.html#4) | 路網全圖依畫面大小縮放，使用本機路網座標，車站標記大小與圖例密度不同。 |
| [64 公車返程](v11-android/index.html#64) | 返程站序保留查詢與車輛位置操作，站序線較短，圖示和文字間距與稿件不同。 |
| [102 夜間 · 前一站提醒](v11-android/index.html#102) | 深色末段提示保留下一站校正，提醒列和目的站卡的留白不同。 |
| [63 公車去程](v11-android/index.html#63) | 保留方向、車輛位置與站名搜尋操作，站序列的起始位置和左側圖示不同。 |
| [112 深色 · 公車站序](v11-android/index.html#112) | 深色查詢控制列與方向選擇分開，站序卡片上方操作較多，可見站數較少。 |
| [91 TPASS 月票試算](v11-android/index.html#91) | 月票金額和用量可以編輯，輸入框、滑桿與比較區的高度及留白和稿件不同。 |

### 指定四頁逐頁說明

73 和 114 的車次表、站點操作、可轉乘區已依稿件順序排列，主要差異轉為樣式。85 已有示意圖、兩端地點、距離摘要與接力入口，主要差異轉為圖資及可用行程。這些變更不代表所有功能或版面細節均已完成。

| 畫面 | 主要差異 | 上版 → 本輪 | 本輪修改或複查 | 尚未一致的原因 |
| --- | --- | --- | --- | --- |
| [73 臺鐵車站](v11-android/index.html#73) | 樣式差異 | 13.7% → **12.0%** | 臺鐵改為四欄車次表，班表入口移至右上。新增以車站為起點的接力規劃、出口與月台面板，官方班表移至更多選單。 | 保留全部方向與底部導覽。規劃可帶入車站，尚未綁定車次。出口取自同站捷運設施，無法推算臺鐵大廳各門位置。 |
| [85 設定常用地點](v11-android/index.html#85) | 資料或圖資差異 | 26.6% → **14.6%** | 調整面板高度與遮罩，離線圖示加入格線、圖釘。加大起訖卡並提供可點選的接力規劃摘要。 | 格線僅為示意，兩點依座標定位。離線沒有道路與鄰近站牌結果，需建立接力後才會查詢班次，另保留獨立儲存。 |
| [114 深色 · 臺鐵車站](v11-android/index.html#114) | 樣式差異 | 15.1% → **13.8%** | 深色車次表對齊分隔線，準點與延誤分色。同步提供車站接力規劃、出口與月台。 | 深色選取色與底部導覽仍不同。可切換同站捷運線，未提供轉乘倒數、臺鐵大廳門位與指定車次接力。 |
| [105 深色 · 車站資訊](v11-android/index.html#105) | 樣式差異 | 15.4% → **14.7%** | 站名移至頂欄，依本機站碼切換捷運線，雙向到站放大，補上出口與月台。 | 只有本機可對應的捷運線和轉乘站。缺少同站公車預估與稿件的第三條路線，保留官方班表與底部導覽。 |

73、114 的 Android Replay 對照情境改用 [S07 五班合成列車](../mobile/assets/replay/v1.json)，取代原本兩班範例。班次、延誤和月台僅供測試，比例同時反映樣式及測試資料變化。105 上次由 15.3% 增至 15.4%，本次降至 14.7%。

### 其他重拍畫面

| 畫面 | 主要差異 | 上版 → 本輪 | 本輪修改或複查 | 尚未一致的原因 |
| --- | --- | --- | --- | --- |
| [07 定位授權](v11-android/index.html#7) | 樣式差異 | 16.1% → **15.2%** | 共用示意圖格線，複查定位與步行線條。 | 示意道路為本機繪製，定位點與步行路線不同，保留略過及隱私說明。 |
| [08 通知授權](v11-android/index.html#8) | 樣式差異 | 16.5% → **16.5%** | 複查開關與面板在偏好設定變更後的顯示。 | 授權頁改成滿寬雙行標題、通知預覽和三個可保存的提醒開關。末班車要先有離線班表才可設定。此處只說明入口，保留隱私說明。變更預設不會改寫當前乘車或既有釘選。 |
| [10 起點與定位](v11-android/index.html#10) | 樣式差異 | 33.4% → **23.0%** | 調整選擇面板的背景遮罩與上層頁面對比。 | 起點採底部面板，地點清單依可用資料呈現。 |
| [11 選擇目的地](v11-android/index.html#11) | 樣式差異 | 34.3% → **23.9%** | 調整選擇面板的背景遮罩與上層頁面對比。 | 已輸入關鍵字，結果與交通分類樣式不同。 |
| [12 出發與抵達時間](v11-android/index.html#12) | 樣式差異 | 30.1% → **16.6%** | 補上日期與時間摘要、15／30 分鐘快捷鍵與取消操作。 | 保留 Flutter 時分滾輪，依現在時間推算今天或明天。未提供任意日期或未確認的首末班捷徑。 |
| [13 運具與無障礙偏好](v11-android/index.html#13) | 樣式差異 | 20.3% → **19.4%** | 運具面板加入分類標題，統一白底、遮罩與偏好開關。 | 保留電梯推薦和步行計算說明，文字折行、按鈕和選項高度與稿件不同。 |
| [26 定位關閉](v11-android/index.html#26) | 樣式差異 | 36.0% → **35.7%** | 調整選擇面板的背景遮罩與上層頁面對比。 | 關閉定位後可繼續輸入地點，錯誤提示在面板內。 |
| [31 釘選到首頁](v11-android/index.html#31) | 樣式差異 | 30.9% → **30.8%** | 複查開關與面板在偏好設定變更後的顯示。 | 釘選面板保留週期、目標與提醒。 |
| [67 捷運車站](v11-android/index.html#67) | 樣式差異 | 17.5% → **15.9%** | 淺色捷運站同步調整頂欄、路線標籤、雙向班次與出口資訊。 | 可切換的路線依站碼決定，沒有同站公車步行距離與到站資料。 |
| [69 月台發車時刻表](v11-android/index.html#69) | 樣式差異 | 19.3% → **16.9%** | 縮窄淺色小時欄，突顯下一班所在時段並放寬分鐘區。 | 時刻表按離線班次分組，保留日期、首末班資訊與方向控制，分鐘數少於稿件。 |
| [74 臺鐵南下時刻](v11-android/index.html#74) | 樣式差異 | 19.6% → **19.6%** | 放大開車時間並改為高對比文字，車種、方向和狀態分欄。 | 依表定班次顯示方向，無即時觀測就保留表定標示，不能推定準點。 |
| [75 臺鐵北上時刻](v11-android/index.html#75) | 樣式差異 | 18.9% → **18.9%** | 放大開車時間並改為高對比文字，車種、方向和狀態分欄。 | 依表定班次顯示方向，無即時觀測就保留表定標示，不能推定準點。 |
| [84 目標抵達時間](v11-android/index.html#84) | 樣式差異 | 32.5% → **32.5%** | 複查開關與面板在偏好設定變更後的顯示。 | 從「我的」時間卡直接開啟行程設定，點時間展開滾輪，可選重複日、提早到站分鐘及出門提醒。抵達目標和首段公車緩衝是共用偏好，重複日和出門提醒只套用至新釘選。未指定班次前沒有可靠的推算出門時間。 |
| [86 設定常用起點](v11-android/index.html#86) | 樣式差異 | 16.0% → **16.0%** | 調整選擇面板的背景遮罩與上層頁面對比。 | 常用起點改為淺色頁首、目前選擇與地址欄，移除重複捷徑。現有地點可從定位、選圖或站名指定。Replay 未載入住址，使用交通樞紐而非門牌建議。 |
| [87 設定常用終點](v11-android/index.html#87) | 樣式差異 | 16.0% → **16.0%** | 調整選擇面板的背景遮罩與上層頁面對比。 | 常用終點使用同一選點面板，先列目前終點，再列搜尋和常用車站。測試終點是台北101／世貿，和設計地址不同，地圖選點與定位保留兩個操作。 |
| [97 偏好設定](v11-android/index.html#97) | 樣式差異 | 12.7% → **12.5%** | 調整偏好開關的軌道色、拇指與外框。 | 開關順序與說明依實際偏好項目排列，系統文字與行距不同。 |
| [98 步行速度](v11-android/index.html#98) | 樣式差異 | 44.4% → **24.4%** | 放大每分鐘步速數字、縮小單位，強調已選速度並調整遮罩。 | 提供三種規劃速度，以範例距離換算步行時間。缺少稿件指定行程的轉乘餘裕。 |
| [99 離線資料管理](v11-android/index.html#99) | 樣式差異 | 33.2% → **15.6%** | 調整遮罩與標頭，統一資料卡片，標示內建項目，容量按 UTF-8 位元組計算。 | 本機快取與下載項目依裝置狀態顯示，沒有進行中的下載，未模擬進度。 |
| [113 深色 · 時刻表](v11-android/index.html#113) | 樣式差異 | 17.6% → **17.6%** | 深色時刻表複查後沿用原小時欄寬與底色。 | 縮窄時欄會增加深色版差異，保留原行距與底色，時刻資料和控制列仍不同。 |
| [115 深色 · 偏好設定](v11-android/index.html#115) | 樣式差異 | 12.2% → **12.2%** | 調整偏好開關的軌道色、拇指與外框。 | 開關順序與說明依實際偏好項目排列，系統文字與行距不同。 |

### 修改紀錄篩選

下拉選單保留「修改紀錄」及「目前差異」。各次只收錄相對前次截圖有像素變化的頁面，同一頁可出現在不同輪次。選取輪次會顯示當時的比例，並排、疊圖與五類差異均採最新版。

| 輪次 | 版本 | 截圖變化頁數 |
| --- | --- | ---: |
| 第一次修改 | 59672df | 22 |
| 第二次修改 | a6d0317 | 90 |
| 第三次修改 | c342512 | 69 |
| 第四次修改 | 317630b | 36 |
| 第五次修改 | 2127d67 | 16 |
| 第六次修改 | 本輪 | 22 |

### 提醒與設定

授權頁的三個開關修改新行程預設，略過系統授權不會撤銷已選的偏好。新釘選未設定偏好時，出門和前一站提醒預設開啟，接不上時立即通知依偏好頁預設關閉。已釘選者沿用各自的設定。目標時間頁的星期和出門提醒按儲存才生效，選取星期本身不會排程。

### 驗收範圍

設計稿取自 V11 網頁的 390 × 844 手機區域。Android API 37 x86_64 專用模擬器使用 Replay、飛航模式並關閉 Wi-Fi。Flutter 截圖不含系統狀態列、鍵盤與原生地圖圖層。比對時以 Lanczos 將系統圖縮至稿件大小，計算 RGB 任一色頻相差超過 32 的像素比例。此比例不作為通過門檻。

每組從首頁以合成資料、指定時鐘和預設偏好測試一條路徑。20 組流程分批執行，後續調整重跑受影響的路徑。第 8 組實際點擊[系統轉乘通知](v11-android/flow8.png)並確認恢復進度。通知截圖顯示模擬器系統時間。下列三張獨立通知返回圖及桌面小工具驗收沿用上版紀錄，本輪未重測這些情境。[下車提醒](v11-android/returned51.png)、[接不上班次](v11-android/returned52.png)、[資料中斷](v11-android/returned53.png)。未涵蓋所有分支、首次安裝冷啟動、實機背景定位、iOS 裝置或 Live。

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

最終回歸執行 `scripts/test-p0-offline.ps1`、`flutter analyze --no-pub lib test tool`、`flutter test --no-pub --reporter expanded`。P0 的 20 次本機請求通過，靜態分析無問題，Flutter 226 項通過，涵蓋時間設定與取消、出口與月台面板及跨線切換。P0、Flutter 30 份 TransitAudit 與 Android 截圖和流程批次的資料、Token、非預期連線嘗試均為 0。已核對 116 組圖片及像素統計，另以一般 Replay 入口重新建置 Debug APK。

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

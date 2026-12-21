# 搭搭虎 V11 Flutter 對照與離線驗收

[設計參考](../mobile-overview-v11.html)　[首頁](../mobile/test/goldens/relay_S01.png)　[深色延遲狀態](../mobile/test/goldens/relay_S16.png)　[整合路網](../mobile/test/goldens/network.png)

## Android 模擬器逐頁比對

[開啟 116 組並排與疊圖](v11-android/index.html)　[設計原圖](v11-android/design)　[Android 截圖](v11-android/android)

本輪以 `a8cff28` 為基準，先調整上輪未逐頁處理的 21 頁，再處理另外 23 個樣式頁及 4 個 Android 系統頁。**共重拍 48 頁，36 頁下降、9 頁持平、3 頁增加。** 其餘 68 頁沿用前次對照圖。本輪沒有畫面達到逐像素相同。

| 複查範圍 | 對 V11 的像素差異變化 |
| --- | --- |
| 優先 21 頁 | 17 頁下降、2 頁持平、2 頁增加 |
| 其餘 23 頁 | 15 頁下降、7 頁持平、1 頁增加 |
| 樣式合計 44 頁 | 32 頁下降、9 頁持平、3 頁增加 |
| 系統版型 4 頁 | 4 頁下降、0 頁持平、0 頁增加 |

### 像素差異增加的畫面

[46 前一站提醒](v11-android/index.html#46)（+0.3 個百分點）、[25 即時資料中斷 · 保留表定](v11-android/index.html#25)（+0.2 個百分點）、[87 設定常用終點](v11-android/index.html#87)（+0.1 個百分點）。數字按一位小數比較。變化包含字級、文字換行、控制項位置和內容，差異持平的畫面也可能有像素變動。分頁表列出保留的操作與未一致原因。

46 將段次併入提醒後，轉乘狀態和時間軸上移，與 V11 的提醒卡高度仍不同。25 強化過期警示，保留其他可用的候選。87 保留已選位置和地圖按鈕。這三頁仍需比對字重與垂直間距。

### 優先調整的 21 頁

| 畫面 | 主要差異 | 上版 → 本輪 | 本輪修改或複查 | 尚未一致的原因 |
| --- | --- | --- | --- | --- |
| [107 深色 · 乘車中接不上](v11-android/index.html#107) | 樣式差異 | 49.4% → **42.1%** | 將接不上警示移至乘車卡上方，縮小卡片留白與分隔線間距。 | 保留未啟用通知提示、示範狀態與手動校正。行駛中不能直接改搭尚未確認可用的班次。 |
| [29 其他路線 · 完整行程](v11-android/index.html#29) | 樣式差異 | 34.6% → **33.1%** | 調整方案卡間距與抵達時間的行高。 | 依實際可用方案排列，每張卡保留分享與選擇操作。車種、抵達時間與說明長度會改變卡高。 |
| [43 行駛中 · 剩餘站數](v11-android/index.html#43) | 樣式差異 | 34.2% → **32.8%** | 縮小乘車卡內距，放大下車站名，壓低分隔線高度。 | 進度以示範班次推算，另有通知權限和接續警示，站序仍比稿件低。 |
| [54 轉乘導引 · 接得上](v11-android/index.html#54) | 樣式差異 | 31.4% → **30.6%** | 強化下一段倒數字級，調整進度列留白。 | 候車倒數和步行資料分開，依當下步行時間與緩衝估算，未合併成稿件的雙欄。 |
| [116 深色行程看板](v11-android/index.html#116) | 樣式差異 | 29.6% → **21.2%** | 加上行程看板標題，以深青色摘要卡和大字時間區隔常用地點。 | 未設定今日出門提醒，顯示目標抵達時間。兩端地點可以直接編輯，卡片比稿件高。 |
| [108 深色 · 需快步](v11-android/index.html#108) | 樣式差異 | 27.9% → **26.0%** | 將緊迫轉乘倒數移至進度列下方，改用橘色大字並簡化邊框。 | 保留步行時間與上車確認，倒數依測試時鐘推算，分鐘數及位置有別。 |
| [25 即時資料中斷 · 保留表定](v11-android/index.html#25) | 樣式差異 | 26.0% → **26.2%** | 為延遲警示加入離線圖示，將過期行程的更新提示加粗上色。 | 保留可用候選與排序操作，無法只列設計中的單一路線。 |
| [42 候車中 · 下一段需快步](v11-android/index.html#42) | 樣式差異 | 25.9% → **25.8%** | 將緩衝不足兩分鐘的倒數放大，與一般候車狀態區隔。 | 警示與示範標記保留，倒數和班次取自 Replay，沒有稿件完整的逐站候車資料。 |
| [81 票價與首末班車](v11-android/index.html#81) | 樣式差異 | 25.7% → **25.5%** | 車站搜尋改為靠左的圓角輸入外觀，縮小縮放按鈕和圖例間距。 | 本機路網與票價操作共用空間，仍需保留查詢起訖、方向和日期。 |
| [49 轉乘通知](v11-android/index.html#49) | 樣式差異 | 25.5% → **19.3%** | 轉乘通知預覽加上提醒圖示、圓角與較淡陰影。 | App 內仍可手動切換下一站和確認下車，無法只保留通知預覽。 |
| [50 下車通知](v11-android/index.html#50) | 樣式差異 | 25.4% → **23.6%** | 下車提醒同步調整圖示、卡片圓角、陰影與文字對齊。 | 示範在松山車站下車，保留手動下車確認以免依推估時間直接結束。 |
| [06 新手引導 · 什麼是接力](v11-android/index.html#6) | 樣式差異 | 24.4% → **23.8%** | 用兩色編號圓點標出公車和臺鐵的接續順序。 | 保留可重看、略過與返回的引導頁，未將編號連成一條時間軸。 |
| [46 前一站提醒](v11-android/index.html#46) | 樣式差異 | 23.6% → **23.9%** | 放大提醒站名，將段次併入提醒副標，讓轉乘狀態靠近提醒。 | 時間取自上車後經過的分鐘數，另保留通知狀態、下一站與下車校正。 |
| [104 深色 · 接力詳情](v11-android/index.html#104) | 樣式差異 | 22.5% → **22.5%** | 放大深色行程摘要的抵達、全程與票價數字。 | 保留路線總覽與各段的調整入口，實際站名及步行時間會改變時間軸高度。 |
| [80 路網選站 · 設為起點](v11-android/index.html#80) | 樣式差異 | 21.9% → **21.9%** | 縮小選站標題和班次標籤，調整搜尋與縮放操作。 | 站碼與可查班次依本機路網決定，選站位置及放大範圍不固定。 |
| [04 整合路網圖](v11-android/index.html#4) | 樣式差異 | 21.3% → **20.9%** | 搜尋入口改成白底圓角、文字靠左，減少圖例上下留白。 | 本機向量路網按可用區域縮放，不能逐點沿用稿件中的站名位置。 |
| [64 公車返程](v11-android/index.html#64) | 樣式差異 | 21.0% → **19.2%** | 返程路線移到頂欄，方向標在副標，站牌搜尋改為緊湊欄位。 | 保留車輛位置、班表和收藏操作，返程站序由方向資料決定。 |
| [102 夜間 · 前一站提醒](v11-android/index.html#102) | 樣式差異 | 20.8% → **19.6%** | 調整下車站字級和車段間距，深色下車按鈕改為深青底白字。 | 末段提供通知狀態和手動校正，示範到站時間與站數不同。 |
| [63 公車去程](v11-android/index.html#63) | 樣式差異 | 20.2% → **19.4%** | 將去程路線、方向與資料來源整合到頂欄，縮短搜尋欄。 | 仍保留切換運具和車輛位置入口。離線沒有連續車輛定位。 |
| [112 深色 · 公車站序](v11-android/index.html#112) | 樣式差異 | 19.2% → **16.4%** | 深色公車使用相同頂欄和緊湊搜尋欄，增加可見站序空間。 | 保留去返程、車輛查詢和收藏，車輛即時位置不直接畫在離線時間軸上。 |
| [91 TPASS 月票試算](v11-android/index.html#91) | 樣式差異 | 18.4% → **17.6%** | 放大試算節省金額，分開數字與回本天數的層級。 | 月票價格、每日車資和搭乘日數可編輯，金額按實際輸入計算。 |

### 另外 23 個樣式頁

| 畫面 | 主要差異 | 上版 → 本輪 | 本輪修改或複查 | 尚未一致的原因 |
| --- | --- | --- | --- | --- |
| [07 定位授權](v11-android/index.html#7) | 樣式差異 | 15.2% → **15.0%** | 調整上方定位示意圖高度，讓定位用途與授權區更靠近圖例。 | 地圖是離線繪製的示意，路口和定位點不同。保留隱私說明與略過入口。 |
| [08 通知授權](v11-android/index.html#8) | 樣式差異 | 16.5% → **16.5%** | 在提醒預覽中加粗範例標籤並使用主色。 | 保留三個獨立提醒偏好和系統授權入口，通知說明與稿件的範例文字不同。 |
| [10 起點與定位](v11-android/index.html#10) | 樣式差異 | 23.0% → **20.1%** | 縮短起點面板及搜尋欄，讓背景與面板的交界下移。 | 面板保留定位、地圖選點和已儲存捷徑，沒有逐站距離與鄰近路線結果。 |
| [11 選擇目的地](v11-android/index.html#11) | 樣式差異 | 23.9% → **21.6%** | 目的地搜尋改用緊湊欄位與較低面板。 | 搜尋依本機站名及輸入字串篩選，缺少稿件完整分類和距離排序。 |
| [12 出發與抵達時間](v11-android/index.html#12) | 樣式差異 | 16.6% → **16.6%** | 時間摘要改用等寬數字，減少切換分鐘時的寬度變化。 | 使用 Flutter 時分滾輪和相對時間快捷鍵，沒有任意日期或未核實的首末班捷徑。 |
| [13 運具與無障礙偏好](v11-android/index.html#13) | 樣式差異 | 19.4% → **19.3%** | 加強電梯偏好標題的字重，縮小標題與說明之間的字級差。 | 保留實際的步行計算與電梯說明，字數和行高不同。 |
| [26 定位關閉](v11-android/index.html#26) | 樣式差異 | 35.7% → **24.0%** | 定位失敗時擴展面板至可用高度，搜尋仍可使用。 | 設定捷徑由裝置權限狀態決定，保留手動定位及地圖選點，無定位時不能顯示附近距離。 |
| [31 釘選到首頁](v11-android/index.html#31) | 樣式差異 | 30.8% → **25.7%** | 壓縮提醒設定列，加強目標時間字重和對比，微調遮罩。 | 需要保留目標、重複日和提醒時間編輯功能，依開關狀態展開不同欄位。 |
| [67 捷運車站](v11-android/index.html#67) | 樣式差異 | 15.9% → **15.3%** | 將目前捷運線以深青底白字標示，放大雙向到站倒數。 | 可切換路線由本機站碼決定，缺少同站公車即時班次與步行距離。 |
| [69 月台發車時刻表](v11-android/index.html#69) | 樣式差異 | 16.9% → **16.9%** | 微調分鐘間距，讓發車分鐘和小時欄更易區分。 | 回放僅有部分班次，無法產生完整尖離峰分鐘表，保留日期與方向資訊。 |
| [73 臺鐵車站](v11-android/index.html#73) | 樣式差異 | 12.0% → **12.0%** | 縮小車次列的狀態字級，統一方向選取按鈕對比。 | 保留全部方向、底部導覽及車站接力規劃，無法綁定特定列車或提供臺鐵大廳門位。 |
| [74 臺鐵南下時刻](v11-android/index.html#74) | 樣式差異 | 19.6% → **19.5%** | 南下時刻表使用等寬數字並微調開車時間字級。 | 實際欄位依表定班次呈現，缺乏即時觀測時不標示準點。 |
| [75 臺鐵北上時刻](v11-android/index.html#75) | 樣式差異 | 18.9% → **18.9%** | 北上時刻套用相同數字格式和對齊方式。 | 回放班次、目的地與時刻不同，未提供即時延誤與完整票種標籤。 |
| [84 目標抵達時間](v11-android/index.html#84) | 樣式差異 | 32.5% → **25.3%** | 調整時間設定遮罩並加大目標時間，改用等寬數字。 | 保留星期、提醒與儲存的實際設定，點時間才展開滾輪。 |
| [86 設定常用起點](v11-android/index.html#86) | 樣式差異 | 16.0% → **16.0%** | 強化起點目前選擇的文字與地圖入口圖示。 | 預設起點採用本機座標標籤，未取得街道門牌與鄰近站牌距離。 |
| [87 設定常用終點](v11-android/index.html#87) | 樣式差異 | 16.0% → **16.1%** | 同步調整終點目前選擇的字重與地圖圖示。 | 標籤與設計範例不同，保留目前位置及手動地圖選點操作。 |
| [97 偏好設定](v11-android/index.html#97) | 樣式差異 | 12.5% → **12.1%** | 調整步行速度列高度，改善速度數字與文字對齊。 | 設定項目依可用功能排列，有額外的提醒與顯示說明。 |
| [98 步行速度](v11-android/index.html#98) | 樣式差異 | 24.4% → **23.4%** | 放大每分鐘步行距離，分開數字與單位的視覺層級。 | 以固定距離示範步行時間，缺少設計指定行程的轉乘緩衝資料。 |
| [99 離線資料管理](v11-android/index.html#99) | 樣式差異 | 15.6% → **15.1%** | 微調離線資料面板高度，使標頭與容量卡更接近設計。 | 容量與下載項目來自本機狀態，無進行中的工作就不顯示下載進度。 |
| [105 深色 · 車站資訊](v11-android/index.html#105) | 樣式差異 | 14.7% → **14.2%** | 深色捷運線標籤使用主色與白字，放大到站分鐘。 | 只有本機可對應的捷運線和轉乘站，沒有稿件中的第三條路線及公車預估。 |
| [113 深色 · 時刻表](v11-android/index.html#113) | 樣式差異 | 17.6% → **17.6%** | 深色月台表同步微調分鐘間距。 | 資料筆數少於稿件，日期、方向及夜間時刻顯示依實際班表。 |
| [114 深色 · 臺鐵車站](v11-android/index.html#114) | 樣式差異 | 13.8% → **12.7%** | 深色方向按鈕改為青底白字，縮小表格狀態字級。 | 保留全部方向和底部導覽，轉乘取自本機站碼，缺少指定車次接力。 |
| [115 深色 · 偏好設定](v11-android/index.html#115) | 樣式差異 | 12.2% → **11.6%** | 深色步行速度列加高，讓主標、說明和數值對齊。 | 保留各項設定的說明與實際開關狀態，顯示項目及行距不同。 |

### Android 系統版型

| 畫面 | 主要差異 | 上版 → 本輪 | 本輪修改或複查 | 尚未一致的原因 |
| --- | --- | --- | --- | --- |
| [51 下車通知 · 鎖定畫面](v11-android/index.html#51) | 系統版型 | 99.0% → **91.7%** | Android 下車通知加入乘車進度副標及「查看乘車進度」動作，實測返回下車提醒。 | 由 Android 通知欄顯示，保留私人通知設定。系統控制時鐘、背景、卡片和折疊，無法指定鎖定畫面的進度條位置。 |
| [52 鎖定畫面 · 接不上通知](v11-android/index.html#52) | 系統版型 | 99.0% → **90.3%** | 接不上通知加入返回乘車進度動作，實測返回接續風險及替代班次。 | 改搭須先確認下車與候選班次有效，通知不直接採用替代方案。按鈕排列由 Android 控制。 |
| [53 鎖定畫面 · 資料中斷通知](v11-android/index.html#53) | 系統版型 | 99.1% → **88.3%** | 資料中斷通知加入乘車進度副標與返回入口，實測可見表定估算提示。 | 通知顯示於系統通知欄，離線不自行重新連線。更新與行程處理留在 App 內。 |
| [101 桌面小工具](v11-android/index.html#101) | 系統版型 | 83.1% → **73.5%** | 實際釘選 4 × 2 桌面小工具，使用白色圓角底、分列車段、右對齊時間與乘車狀態。 | 只比對行程摘要元件，無法指定桌布、格線或同時配置其他小工具。內容源自行程快照，未補造其他即時資訊。 |

通知採用 Android 原生通知和私人可見性，展開後可點「查看乘車進度」。51–53 在飛航模式的模擬器通知欄擷取，另驗證通知返回行程狀態。未驗證密碼鎖定後各廠牌的顯示。101 使用系統啟動器實際釘選，未更換桌布或移除其他桌面項目。原生截圖比較整張螢幕，背景、系統時鐘及通知欄也在計算範圍內，數字不只反映 App 元件。

### 修改紀錄篩選

選單分為「修改紀錄」與「目前差異」。依主要差異統計，樣式 44、內容 46、版面 0、資料或圖資 22、系統版型 4。已處理的頁面仍保留尚可見的差異類別。第七次修改收錄 48 張與上版像素不同的畫面，歷史輪次顯示當時的比例，對照圖片和分類使用最新版。

| 輪次 | 版本 | 截圖變化頁數 |
| --- | --- | ---: |
| 第一次修改 | 59672df | 22 |
| 第二次修改 | a6d0317 | 90 |
| 第三次修改 | c342512 | 69 |
| 第四次修改 | 317630b | 36 |
| 第五次修改 | 2127d67 | 16 |
| 第六次修改 | a8cff28 | 22 |
| 第七次修改 | 本輪 | 48 |

### 提醒與設定

授權頁的三個開關修改新行程預設，略過系統授權不會撤銷已選的偏好。新釘選未設定偏好時，出門和前一站提醒預設開啟，接不上時立即通知依偏好頁預設關閉。已釘選者沿用各自的設定。目標時間頁的星期和出門提醒按儲存才生效，選取星期本身不會排程。

### 驗收範圍

設計稿取自 V11 網頁的 390 × 844 手機區域。Android API 37 x86_64 專用模擬器使用 Replay、飛航模式並關閉 Wi-Fi。Flutter 截圖不含系統狀態列、鍵盤與原生地圖圖層。比對時以 Lanczos 將系統圖縮至稿件大小，計算 RGB 任一色頻相差超過 32 的像素比例。此比例不作為通過門檻。

每組從首頁以合成資料、指定時鐘和預設偏好測試一條路徑。20 組流程分批執行，後續調整重跑受影響的路徑。第 8 組實際點擊[系統轉乘通知](v11-android/flow8.png)並確認恢復進度。通知截圖顯示模擬器系統時間。本輪點擊三種原生通知並核對返回畫面，分別為[下車提醒](v11-android/returned51.png)、[接不上班次](v11-android/returned52.png)、[資料中斷](v11-android/returned53.png)。未涵蓋所有分支、首次安裝冷啟動、實機背景定位、iOS 裝置或 Live。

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

最終回歸執行 `scripts/test-p0-offline.ps1`、`flutter analyze --no-pub lib test tool`、`flutter test --no-pub --reporter expanded`。P0 的 20 次本機請求通過，靜態分析無問題，Flutter 226 項通過，涵蓋公車路線頂欄、通知及乘車校正。已檢視搜尋欄、圖例與縮放按鈕的變化並更新路網圖像素基準。P0、Flutter 30 份 TransitAudit 與 Android 截圖和流程批次的資料、Token、非預期連線嘗試均為 0。已核對 116 組圖片及像素統計，另以一般 Replay 入口重新建置 Debug APK。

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

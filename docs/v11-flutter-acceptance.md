# 搭搭虎 V11 Flutter 對照與離線驗收

[設計參考](../mobile-overview-v11.html)　[首頁](../mobile/test/goldens/relay_S01.png)　[深色延遲狀態](../mobile/test/goldens/relay_S16.png)　[整合路網](../mobile/test/goldens/network.png)

## Android 模擬器逐頁比對

[開啟 116 組並排與疊圖](v11-android/index.html)　[設計原圖](v11-android/design)　[Android 截圖](v11-android/android)

本輪以 `3082db5` 為基準，從第 4 頁檢查 44 個樣式頁，另核對 5 個共用元件頁。**共重拍 49 頁，44 頁下降、2 頁持平、3 頁增加。** 其餘 67 頁沿用上版截圖。未達逐像素相同的畫面保留差異分類。

| 複查範圍 | 對 V11 的像素差異變化 |
| --- | --- |
| 樣式 44 頁 | 39 頁下降、2 頁持平、3 頁增加 |
| 共用元件 5 頁 | 5 頁下降、0 頁持平、0 頁增加 |

### 像素差異增加的畫面

[113 深色 · 時刻表](v11-android/index.html#113)（+1.1 個百分點）、[114 深色 · 臺鐵車站](v11-android/index.html#114)（+0.7 個百分點）、[115 深色 · 偏好設定](v11-android/index.html#115)（+0.1 個百分點）。數字按一位小數比較。變化包含字級、文字換行、控制項位置和內容，差異持平的畫面也可能有像素變動。分頁表列出保留的操作與未一致原因。

### 第 4 頁路網驗收

先對照標題、等寬四分頁、搜尋列、地圖可用空間、三個控制鍵、三欄圖例與底部導覽，再檢查站名和線條。390 × 844 的 Flutter 測試檢查四個分頁的中心間距、前三個圖例同列、第四個回到左欄及工具入口。窄螢幕或放大字體保留重新分欄能力。整頁比例包括系統列，不能單靠比率判定版面完成。

以 390 × 844 比對圖的頂端為第 0 列，分區列出與 V11 的差異像素占比。區塊包含留白與邊界。

| 區域（像素列） | 上版 | 本輪 |
| --- | ---: | ---: |
| 頂欄 0–93 | 20.2% | 3.6% |
| 分頁及搜尋 94–214 | 16.6% | 7.1% |
| 路網上段 215–479 | 23.5% | 12.1% |
| 路網下段及圖例 480–754 | 23.9% | 13.2% |
| 底部導覽 755–843 | 10.0% | 9.6% |

| 畫面 | 主要差異 | 上版 → 本輪 | 本輪修改或複查 | 尚未一致的原因 |
| --- | --- | --- | --- | --- |
| [04 整合路網圖](v11-android/index.html#4) | 樣式差異 | 20.9% → **10.5%** | 四個等寬分頁鋪滿搜尋列上方，補回搜尋、定位和全圖鍵。依 V11 路徑重繪五個導覽圖示並重排站名，圖例固定三欄，工具移到右下角。 | Android 截圖沒有設計稿的 iOS 狀態列和手勢條。字形、線條接點與站名基線仍有細差。右下多保留工具選單，以便開啟完整站序與區域路網。 |

### 其餘 43 個樣式頁

| 畫面 | 主要差異 | 上版 → 本輪 | 本輪修改或複查 | 尚未一致的原因 |
| --- | --- | --- | --- | --- |
| [06 新手引導 · 什麼是接力](v11-android/index.html#6) | 樣式差異 | 23.8% → **21.4%** | 調整品牌標題、公車與臺鐵範例、緩衝標籤和三種結果的底色。 | 引導仍有返回鍵和獨立的交通段落，缺少串起兩段的虛線，站點圖示及文字間距也仍可調整。 |
| [07 定位授權](v11-android/index.html#7) | 樣式差異 | 15.0% → **12.3%** | 調整定位插圖比例，加入站點、步行距離及定位路徑。 | 插圖是本機向量繪製，街廓和定位點輪廓不同。保留隱私說明入口。 |
| [08 通知授權](v11-android/index.html#8) | 樣式差異 | 16.5% → **15.4%** | 改用下車與轉乘範例，補上接不上班次的提醒說明。 | 開關讀取真實偏好，未啟用的通知不可畫成已開啟。仍有系統權限與隱私入口。 |
| [10 起點與定位](v11-android/index.html#10) | 樣式差異 | 20.1% → **18.3%** | 將白底搜尋框移入青色標題區，捷徑集中到白底卡片。 | 定位與地圖仍是按鈕，附近站點未依距離排列。離線情境未提供目前位置和附近站距。 |
| [11 選擇目的地](v11-android/index.html#11) | 樣式差異 | 21.6% → **18.4%** | 搜尋字串和目的地標題合併於頂欄，強化結果的站名字重。 | 本機僅有符合關鍵字的樞紐，還缺分類籤和站距。上方仍保留定位與選圖操作。 |
| [12 出發與抵達時間](v11-android/index.html#12) | 樣式差異 | 16.6% → **16.2%** | 改成三個等寬時間分頁，對齊時間摘要與滾輪邊界。 | 選擇器使用時、分滾輪和相對時間，未提供跨日期欄及首末班捷徑。 |
| [13 運具與無障礙偏好](v11-android/index.html#13) | 樣式差異 | 19.3% → **19.2%** | 調整運具選項內縮、開關上下間距與套用按鈕高度。 | 運具篩選仍按公車或軌道限制，偏好說明、電梯選項和稿件的換乘排序不同。 |
| [25 即時資料中斷 · 保留表定](v11-android/index.html#25) | 樣式差異 | 15.9% → **14.3%** | 調整排序列，表定備援卡加入出發、抵達、車程三欄、上下車站和詳情按鈕。 | 依回放的上下車時間計算車程。保留示範資料標示、票價與更新控制，卡片欄位尚未完全對齊。 |
| [26 定位關閉](v11-android/index.html#26) | 樣式差異 | 24.0% → **19.9%** | 定位失敗時搜尋欄也放入青色標題區，調整捷徑與站名間距。 | 開啟設定依裝置權限決定，已將警告移到按鈕上方，仍保留手動定位與選圖列。未取得位置時不填入附近距離。 |
| [29 其他路線 · 完整行程](v11-android/index.html#29) | 樣式差異 | 33.1% → **21.1%** | 加高雙行標題，抵達時間旁改放時間差標籤和分享圖示。 | 方案由回放路線排序，班次、票價與抵達時間不同，選擇和分享仍可操作。 |
| [31 釘選到首頁](v11-android/index.html#31) | 樣式差異 | 25.7% → **24.3%** | 釘選名稱改為緊湊輸入框，調整下方設定列留白。 | 目標時間可單獨清除，當前星期與提醒狀態取自本機設定，面板高度會改變。 |
| [42 候車中 · 下一段需快步](v11-android/index.html#42) | 樣式差異 | 25.8% → **23.5%** | 調整導引標題和發車倒數的大小。 | 回放沒有完整候車站序，仍顯示示範警語、步行段和上車確認。警示與倒數的順序仍有差異。 |
| [43 行駛中 · 剩餘站數](v11-android/index.html#43) | 樣式差異 | 32.8% → **28.5%** | 把行駛中站名卡提前，分隔剩餘站數和預估時間。 | 站名按目前行程決定。保留通知權限與轉乘緩衝提示，站序卡仍較低。 |
| [46 前一站提醒](v11-android/index.html#46) | 樣式差異 | 23.7% → **23.6%** | 強化前一站提醒層級，檢查站序和下一段資訊。 | 保留手動下一站與確認下車，沒有用稿件的分享操作取代。預估時間依示範行程內插。 |
| [49 轉乘通知](v11-android/index.html#49) | 樣式差異 | 19.3% → **16.1%** | 加強轉乘通知標題與留白，核對下方進度卡。 | 彈出的是可收起的 App 內通知，含權限狀態與手動下車操作，與稿件覆蓋進度卡的方式不同。 |
| [50 下車通知](v11-android/index.html#50) | 樣式差異 | 23.6% → **20.5%** | 調整下車通知正文邊距與標題字重。 | 到站以回放車站為準，保留關閉、繼續及手動下車，未隱藏底部操作。 |
| [54 轉乘導引 · 接得上](v11-android/index.html#54) | 樣式差異 | 30.6% → **28.5%** | 調整轉乘標題和發車分鐘字級。 | 轉乘候車仍按步行、緩衝、發車時間分卡呈現，尚未整合為稿件的站點主卡及雙欄。 |
| [63 公車去程](v11-android/index.html#63) | 樣式差異 | 19.4% → **16.4%** | 去返程改為等寬內縮分頁，移除和頂欄選單重複的運具列。 | 保留車輛位置、站牌搜尋和收藏，站序下移。307 的回放資料沒有稿中 123 的逐車定位。 |
| [64 公車返程](v11-android/index.html#64) | 樣式差異 | 19.2% → **17.1%** | 返程分頁使用同一套選取底色與頂欄階層。 | 返程站數和抵達時間由 307 示範資料提供，搜尋及車輛入口仍占用站序上方空間。 |
| [67 捷運車站](v11-android/index.html#67) | 樣式差異 | 15.3% → **14.6%** | 調整車站標題字級、字重與頂欄高度。 | 本機站碼只對應兩條捷運線，缺少第三線及附近公車資料。操作清單長度也不同。 |
| [69 月台發車時刻表](v11-android/index.html#69) | 樣式差異 | 16.9% → **16.1%** | 縮小時刻列上下留白，增加小時底色與下一班的對比。 | 離線班次稀疏，無法補成尖離峰完整分鐘表，日期和方向仍在表格上方。 |
| [73 臺鐵車站](v11-android/index.html#73) | 樣式差異 | 12.0% → **12.0%** | 加強車站主標題，全部、南下與北上使用等寬分頁。 | 仍需全部方向查詢，故為三欄。演示站是臺北，保留底部切換及車站接力入口。 |
| [74 臺鐵南下時刻](v11-android/index.html#74) | 樣式差異 | 19.5% → **16.7%** | 南下時刻改用內縮選項，統一頂欄與方向列。 | 保留服務日與方向設定，沒有實際延誤資料時只顯示表定，缺少車種篩選列。 |
| [75 臺鐵北上時刻](v11-android/index.html#75) | 樣式差異 | 18.9% → **16.6%** | 同步北上時刻的方向分頁及標題間距。 | 北上車次和時刻由本機資料決定，未補入未提供的票種、準點或延誤。 |
| [80 路網選站 · 設為起點](v11-android/index.html#80) | 樣式差異 | 21.9% → **14.9%** | 選站後沿用新版頂欄、定位和三個縮放控制鍵，保留起訖按鈕。 | 多條轉乘線依站碼分列班次入口，選站放大範圍隨可用空間計算，周邊站點分布不同。 |
| [81 票價與首末班車](v11-android/index.html#81) | 樣式差異 | 25.5% → **15.9%** | 票價頁同步三欄圖例、搜尋列、放大縮小及還原全圖。 | 查詢結果另有路線和清除起訖操作，票價列高度會改變路網可用範圍。 |
| [84 目標抵達時間](v11-android/index.html#84) | 樣式差異 | 25.3% → **23.3%** | 壓縮行程設定標題，調整目標時間與星期區塊起始位置。 | 時分滾輪點擊時間才出現。提醒時間、出門開關和說明依實際設定顯示。 |
| [86 設定常用起點](v11-android/index.html#86) | 樣式差異 | 13.9% → **13.4%** | 調整常用起點的表單邊距、搜尋底色與車站字重。 | 保留地圖選點與實際儲存的起點，地址與名稱編輯仍分開操作。 |
| [87 設定常用終點](v11-android/index.html#87) | 樣式差異 | 13.9% → **13.4%** | 調整終點搜尋與套用按鈕間距，對齊常用站列。 | 回放儲存的名稱與稿件有別，搜尋框保留地址查詢功能，沒有預填尚未查證的地址。 |
| [91 TPASS 月票試算](v11-android/index.html#91) | 樣式差異 | 17.6% → **17.3%** | 月票試算與本月累計改用等寬切換列，加高標題。 | 月票價格、每日車資和日數均可輸入，結果依這些欄位計算，表單比稿件長。 |
| [97 偏好設定](v11-android/index.html#97) | 樣式差異 | 12.1% → **11.6%** | 調整偏好設定的標題高度、左距與字重。 | 設定仍按可用功能分組，提醒說明、深色模式和系統字體入口與稿件不同。 |
| [98 步行速度](v11-android/index.html#98) | 樣式差異 | 23.4% → **14.7%** | 強化步速與單位層級，以兩個轉乘步行距離顯示時間影響。 | 此頁是全域設定，沒有選取特定班次，不顯示未計算的剩餘轉乘緩衝。 |
| [99 離線資料管理](v11-android/index.html#99) | 樣式差異 | 15.1% → **13.3%** | 將已用容量改成主要數字，班表份數移到進度條下方。 | 只顯示實際快取和可用的下載項目，沒有任務就不會出現進行中的下載。 |
| [102 夜間 · 前一站提醒](v11-android/index.html#102) | 樣式差異 | 19.6% → **17.8%** | 收窄夜間提醒列並加大站名卡內的分隔間距。 | 回放站數和預估時間不同，仍保留手動校正與提醒權限說明。 |
| [104 深色 · 接力詳情](v11-android/index.html#104) | 樣式差異 | 22.5% → **22.4%** | 複查深色詳情的時間軸與共用按鈕，沒有另改詳情頁結構。 | 頂部仍有路線總覽操作，行程各段可調整，站名及步行資訊改變時間軸密度。 |
| [105 深色 · 車站資訊](v11-android/index.html#105) | 樣式差異 | 14.2% → **14.2%** | 深色捷運站同步調整主標題高度與字重。 | 僅顯示可對應的捷運線和站碼，缺少第三條線和站外公車預報。 |
| [107 深色 · 乘車中接不上](v11-android/index.html#107) | 樣式差異 | 42.1% → **26.3%** | 接不上且有中途站時，改用逐站時間軸取代大型站名卡。 | 保留未啟用通知警語和手動校正，候補班次位置低於稿件，仍需確認下車再轉乘。 |
| [108 深色 · 需快步](v11-android/index.html#108) | 樣式差異 | 26.0% → **22.9%** | 加強快步狀態倒數數字，調整頂欄。 | 分鐘依測試時鐘及班次計算，仍分開呈現步行與轉乘資訊，未合併成設計的逐步清單。 |
| [112 深色 · 公車站序](v11-android/index.html#112) | 樣式差異 | 16.4% → **14.2%** | 深色公車去返程改為等寬選項，移除重複運具列。 | 保留站牌搜尋、車輛入口與收藏，回放未提供逐車定位，站序點位有別。 |
| [113 深色 · 時刻表](v11-android/index.html#113) | 樣式差異 | 17.6% → **18.7%** | 縮小深色發車時刻列的垂直留白和分鐘間距。第 480–754 列差異由 12.3% 增至 15.5%。 | 回放每小時僅有少量分鐘，日期、方向與資料來源處理占用上方空間。 |
| [114 深色 · 臺鐵車站](v11-android/index.html#114) | 樣式差異 | 12.7% → **13.4%** | 深色臺鐵頁調整標題與方向選項，表頭重新對齊。第 94–214 列差異由 12.7% 增至 19.4%。 | 保留全部方向和底部導覽，車站轉乘清單、指定車次接力和稿件不同。 |
| [115 深色 · 偏好設定](v11-android/index.html#115) | 樣式差異 | 11.6% → **11.7%** | 偏好設定深色版同步調整標題和左側留白。第 480–754 列提醒區差異由 12.7% 增至 13.3%。 | 實際提醒開關讀取本機設定，說明和項目數不同，設定組距仍有差距。 |
| [116 深色行程看板](v11-android/index.html#116) | 樣式差異 | 21.2% → **18.2%** | 加高「我的」頂欄並更新底部圖示，核對看板區塊。 | 沒有今日出門提醒時顯示目標時間。常用地點可直接編輯，頂欄品牌、卡片高度和設計仍有別。 |

### 共用元件

| 畫面 | 主要差異 | 上版 → 本輪 | 本輪修改或複查 | 尚未一致的原因 |
| --- | --- | --- | --- | --- |
| [70 淡海輕軌](v11-android/index.html#70) | 資料或圖資差異 | 30.2% → **30.0%** | 複查共用分頁及導覽列在淡海輕軌的呈現。 | 方向、月臺與站序合併在示範面板，沒有完整班距、路線色帶或即時車輛。 |
| [71 機場捷運](v11-android/index.html#71) | 資料或圖資差異 | 30.3% → **30.1%** | 檢查機場捷運方向卡與新版導覽圖示。 | 離線資料缺直達和普通車別，沒有分開顯示兩種班次。 |
| [72 安坑輕軌](v11-android/index.html#72) | 資料或圖資差異 | 29.8% → **29.7%** | 核對安坑輕軌站序及底部導覽。 | 示範資料只涵蓋部分班次，線色、方向卡與完整站序的排列仍不同。 |
| [78 公車路線查詢](v11-android/index.html#78) | 內容差異 | 14.6% → **11.5%** | 公車查詢共用等寬分頁及新版導覽列。 | 依目錄顯示編號和起訖，沒有各路線的即時到站數字。 |
| [79 路線選站清單](v11-android/index.html#79) | 內容差異 | 18.9% → **16.2%** | 選站清單與路網共用分頁和底部圖示。 | 站碼、雙向服務名稱及搜尋、換線操作占用高度，首屏可見站數不同。 |

### 修改紀錄篩選

選單分為「修改紀錄」與「目前差異」。依主要差異統計，樣式 44、內容 46、版面 0、資料或圖資 22、系統版型 4。已處理的頁面仍保留尚可見的差異類別。第九次修改收錄 49 張與上版像素不同的畫面，歷史輪次顯示當時的比例，對照圖片和分類使用最新版。

| 輪次 | 版本 | 截圖變化頁數 |
| --- | --- | ---: |
| 第一次修改 | 59672df | 22 |
| 第二次修改 | a6d0317 | 90 |
| 第三次修改 | c342512 | 69 |
| 第四次修改 | 317630b | 36 |
| 第五次修改 | 2127d67 | 16 |
| 第六次修改 | a8cff28 | 22 |
| 第七次修改 | 0ab3b31 | 48 |
| 第八次修改 | 3082db5 | 50 |
| 第九次修改 | 本輪 | 49 |

### 提醒與設定

授權頁的三個開關修改新行程預設，略過系統授權不會撤銷已選的偏好。新釘選未設定偏好時，出門和前一站提醒預設開啟，接不上時立即通知依偏好頁預設關閉。已釘選者沿用各自的設定。目標時間頁的星期和出門提醒按儲存才生效，選取星期本身不會排程。

### 驗收範圍

設計稿取自 V11 網頁的 390 × 844 手機區域。Android API 37 x86_64 專用模擬器使用 Replay、飛航模式並關閉 Wi-Fi。Flutter 截圖不含系統狀態列、鍵盤與原生地圖圖層。比對時以 Lanczos 將系統圖縮至稿件大小，計算 RGB 任一色頻相差超過 32 的像素比例。此比例不作為通過門檻。

每組從首頁以合成資料、指定時鐘和預設偏好測試一條路徑。第 15 組初測發現鍵盤改變可用空間時，第二次選站可能遺失搜尋條件。搜尋字串改由整個選站面板保存，重測可依序選取台北車站和市政府。20 組流程分批執行，後續調整重跑受影響的路徑。第 8 組初測未成功點到通知，重新展開通知欄後實際點擊[系統轉乘通知](v11-android/flow8.png)並確認恢復進度。通知截圖顯示模擬器系統時間。以下三張通知返回圖沿用第七次驗收，分別為[下車提醒](v11-android/returned51.png)、[接不上班次](v11-android/returned52.png)、[資料中斷](v11-android/returned53.png)。未涵蓋所有分支、首次安裝冷啟動、實機背景定位、iOS 裝置或 Live。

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

最終回歸執行 `scripts/test-p0-offline.ps1`、`flutter analyze --no-pub lib test tool`、`flutter test --no-pub --reporter expanded`。P0 的 20 次本機請求通過，靜態分析無問題，Flutter 227 項通過，涵蓋公車路線頂欄、通知及乘車校正。更新路網與接力首頁像素基準，加入分頁、圖例、表定車程和上下車站檢查。P0、Flutter 30 份 TransitAudit 與 Android 截圖和流程批次的資料、Token、非預期連線嘗試均為 0。已核對 116 組圖片及像素統計，另以一般 Replay 入口重新建置 Debug APK。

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

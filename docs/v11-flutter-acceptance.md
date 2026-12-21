# 搭搭虎 V11 Flutter 對照與離線驗收

[設計參考](../mobile-overview-v11.html)　[首頁](../mobile/test/goldens/relay_S01.png)　[深色延遲狀態](../mobile/test/goldens/relay_S16.png)　[整合路網](../mobile/test/goldens/network.png)

## Android 模擬器逐頁比對

[開啟 116 組並排與疊圖](v11-android/index.html)　[設計原圖](v11-android/design)　[Android 截圖](v11-android/android)

本輪以 `0ab3b31` 為基準，逐頁核對 46 個內容差異及上輪像素差異增加的第 25、46、87 頁。另檢查共用選點元件的第 86 頁。**共重拍 50 頁，35 頁下降、2 頁持平、13 頁增加。** 其餘 66 頁沿用上版截圖。未達逐像素相同的畫面保留差異分類。

| 複查範圍 | 對 V11 的像素差異變化 |
| --- | --- |
| 內容 46 頁 | 31 頁下降、2 頁持平、13 頁增加 |
| 上輪增加 3 頁 | 3 頁下降、0 頁持平、0 頁增加 |
| 共用選點 1 頁 | 1 頁下降、0 頁持平、0 頁增加 |

### 像素差異增加的畫面

[103 深色 · 我的接力](v11-android/index.html#103)（+5.1 個百分點）、[27 接力詳情 · 三段時間軸](v11-android/index.html#27)（+3.3 個百分點）、[109 深色 · 候車中](v11-android/index.html#109)（+2.2 個百分點）、[05 我的](v11-android/index.html#5)（+2.1 個百分點）、[01 首頁 · 我的接力](v11-android/index.html#1)（+1.2 個百分點）、[60 抵達目的地](v11-android/index.html#60)（+0.9 個百分點）、[68 月台與車廂擁擠度](v11-android/index.html#68)（+0.6 個百分點）、[82 站間查詢結果](v11-android/index.html#82)（+0.6 個百分點）、[90 尚無收藏](v11-android/index.html#90)（+0.5 個百分點）、[79 路線選站清單](v11-android/index.html#79)（+0.2 個百分點）、[92 月票已回本](v11-android/index.html#92)（+0.2 個百分點）、[78 公車路線查詢](v11-android/index.html#78)（+0.1 個百分點）、[28 直達詳情 · 步行與站序](v11-android/index.html#28)（+0.1 個百分點）。數字按一位小數比較。變化包含字級、文字換行、控制項位置和內容，差異持平的畫面也可能有像素變動。逐頁表列出保留的操作與未一致原因。

第 103 頁的深色首頁與第 27 頁詳情顯示較短的首段緩衝。08:15 出門，走 2 分鐘後距 08:18 發車只剩 1 分鐘，依現行規則顯示橘色警示。第 109 頁新增到站與轉乘時間，深色卡片的高度和位置也隨之改變。

### 上輪像素差異增加的 3 頁

| 畫面 | 主要差異 | 上版 → 本輪 | 本輪修改或複查 | 尚未一致的原因 |
| --- | --- | --- | --- | --- |
| [25 即時資料中斷 · 保留表定](v11-android/index.html#25) | 樣式差異 | 26.2% → **15.9%** | 改用即時資料中斷的表定情境，移除誤用的規劃逾時提示，只列可用捷運方案。 | 顯示完整起訖行程含步行，稿件只列車上時間。示範標示與更新控制仍可見。 |
| [46 前一站提醒](v11-android/index.html#46) | 樣式差異 | 23.9% → **23.7%** | 改為公車 123 往汐止火車站，標明仁愛路口、剩 2 分與 08:31 轉乘。 | 中間站分鐘依區間時間內插。未取得通知權限時保留頁內提醒與手動校正。 |
| [87 設定常用終點](v11-android/index.html#87) | 樣式差異 | 16.1% → **13.9%** | 修正淺色標題對比，加入使用松仁路的確認按鈕，定位改列在下方。 | 常用終點由本機偏好帶入，地點名稱與地址透過選點和重新命名分別編輯。 |

### 共用選點

| 畫面 | 主要差異 | 上版 → 本輪 | 本輪修改或複查 | 尚未一致的原因 |
| --- | --- | --- | --- | --- |
| [86 設定常用起點](v11-android/index.html#86) | 樣式差異 | 16.0% → **13.9%** | 帶入大同路，增加整列確認按鈕，將定位與地圖分開。 | 常用起點和終點共用搜尋欄、目前選點與地圖按鈕，保留操作入口。 |

### 46 個內容差異

第 1、5、27、30、41、46–48、55–58、60、61、86、87、103、106、109 頁共用 S07 合成接力或其常用地點。第 44、45 頁另用綠 3 合成站序。這些情境用於重現設計狀態，沒有查詢真實班次。搜尋卡的緩衝、抵達與轉乘資訊由行程推算，未提供的票價與即時資訊不以設計稿數值代填。

| 畫面 | 主要差異 | 上版 → 本輪 | 本輪修改或複查 | 尚未一致的原因 |
| --- | --- | --- | --- | --- |
| [01 首頁 · 我的接力](v11-android/index.html#1) | 內容差異 | 27.4% → **28.6%** | 合成大同路到松仁路的三段接力，抵達改為 08:57，總程 42 分。 | 08:15 出門、步行 2 分、08:18 搭公車，首段只餘 1 分。保留需快步判斷，無即時定位時顯示表定。 |
| [02 路線規劃](v11-android/index.html#2) | 內容差異 | 25.9% → **25.7%** | 加入兩筆最近搜尋，說明再次搜尋會沿用目前偏好。 | 最近搜尋只記起訖點，沒有前次時刻。仍保留地圖選點及電梯偏好。 |
| [03 即時看板](v11-android/index.html#3) | 內容差異 | 19.1% → **17.6%** | 附近站點依距離列出運具、方向、距離及合成班次。 | 合成清單限四筆，沒有設計中的完整汐止站牌與第二班預報。 |
| [05 我的](v11-android/index.html#5) | 內容差異 | 14.5% → **16.6%** | 套用大同路、松仁路與 08:15 出門提醒，補上營運快訊說明。 | 顯示使用者設定的提醒時間，收藏及離線班表數量依本機儲存內容。 |
| [09 空白首頁 · 尚未建立接力](v11-android/index.html#9) | 內容差異 | 20.2% → **15.9%** | 空白首頁增加地址或站名提示、附近到站入口和接力說明。 | 入口先儲存常用地點，保留「找出我的接力」及逐一選點操作。 |
| [14 搜尋結果 · 最快抵達](v11-android/index.html#14) | 內容差異 | 26.0% → **24.4%** | 搜尋標題加入時間、運具與方案數，最快抵達首班改為 08:15–08:39，顯示淡水信義線、上車緩衝和 TPASS。 | 其他候選由合成行程排序，沒有稿中全部五條路線。 |
| [15 搜尋結果 · 少轉乘](v11-android/index.html#15) | 內容差異 | 25.3% → **24.1%** | 少轉乘卡片列出直達、票價、步行距離與表定發車。 | 同為直達的班次按實際抵達排序，公車時間與稿件不同。 |
| [16 路線規劃 · 最少步行](v11-android/index.html#16) | 內容差異 | 17.0% → **16.3%** | 最少步行保留兩端距離及站數，表定方案另列緩衝。 | 合成直達車只有直線距離，無核實的動態到站時間。 |
| [17 搜尋結果 · 最省錢](v11-android/index.html#17) | 內容差異 | 26.1% → **24.0%** | 最省錢首列顯示 15 元公車，補入首段緩衝和票種。 | 未提供票價的候選不推算折扣，合成 307 的站序和車程與稿件不同。 |
| [18 指定時間出發](v11-android/index.html#18) | 內容差異 | 25.3% → **24.5%** | 保留 08:40 出發條件，列出各方案的首班時刻或距發車分鐘。 | 指定出發沿用合成班距，沒有稿中 08:46 發車的獨立時刻表。 |
| [19 最晚抵達時間](v11-android/index.html#19) | 內容差異 | 25.8% → **25.1%** | 將 09:00 前抵達及方案數放入摘要，列出各行程起訖時間。 | Replay 由目標時間回推行程，無法重現各線不同的早到分鐘。 |
| [20 僅公車方案](v11-android/index.html#20) | 內容差異 | 25.6% → **19.5%** | 僅公車結果加入運具摘要及首班緩衝。 | 保留可查站序的公車與表定公車兩種資料，沒有稿中第二條 22 路。 |
| [21 僅軌道 · 趕車評估](v11-android/index.html#21) | 內容差異 | 25.6% → **20.5%** | 軌道篩選說明包含轉乘步行，顯示首段能否趕上的評估。 | 目前起訖點只有一條符合的合成軌道方案，無其餘轉乘組合。 |
| [22 回家捷徑](v11-android/index.html#22) | 內容差異 | 17.7% → **16.1%** | 回家捷徑顯示反向起訖點與精簡的時間、運具控制列。 | 反向起訖點採已儲存地點，不會以未授權定位取代起點。 |
| [23 替代路線](v11-android/index.html#23) | 內容差異 | 16.6% → **14.7%** | 保留排除公車提示，軌道替代方案顯示票價和緩衝。 | 排除公車後僅餘一條符合的軌道方案，沒有補入不符篩選的路線。 |
| [24 查無路線 · 放寬條件](v11-android/index.html#24) | 內容差異 | 27.2% → **23.6%** | 指定時間且僅公車時，空結果明示「這個時段查無公車路線」。 | 仍保留調整搜尋條件入口，讓使用者可更改其他限制。 |
| [27 接力詳情 · 三段時間軸](v11-android/index.html#27) | 內容差異 | 24.4% → **27.7%** | 三段時間軸改用大同路、汐止、南港、市政府與松仁路，對齊各段表定時間。 | 首段可用緩衝只有 1 分，保留需快步提醒與調整班次操作。 |
| [28 直達詳情 · 步行與站序](v11-android/index.html#28) | 內容差異 | 21.6% → **21.7%** | 直達詳情的沿途站點加入站數，與展開站序一致。 | 合成站序只有兩站車程，缺少即時到站和完整步行路徑。 |
| [30 接不上警示 · 改接方案](v11-android/index.html#30) | 內容差異 | 44.3% → **43.5%** | 改用汐止轉乘的 1142 車次與公車 668 直達替代方案。 | 保留可選清單及分享操作，替代車程由合成班次計算，沒有未驗證的快走保證。 |
| [32 收藏行程](v11-android/index.html#32) | 內容差異 | 18.6% → **15.6%** | 收藏行程更新為 08:15–08:39，補上行程操作說明。 | 目前收藏以起訖點為單位，釘選與提醒需另外設定，保留獨立入口。 |
| [41 候車中 · 第 1 段](v11-android/index.html#41) | 內容差異 | 19.5% → **19.5%** | 候車改為 08:18 汐止區公所上車，倒數 3 分，補入到站和轉乘時刻。 | 示範沒有車輛位置，顯示各段起訖與步行，不畫未核實的進站軌跡。 |
| [44 缺少時刻 · 手動校正](v11-android/index.html#44) | 內容差異 | 38.6% → **28.0%** | 改為綠 3 手動校正情境，刪除班次時刻，列出實踐路口及大坪林下車站。 | 缺少時刻時不能推估車程，需保留手動操作和未啟用通知提示。 |
| [45 乘車進度 · 預估到站](v11-android/index.html#45) | 內容差異 | 39.0% → **29.3%** | 用同一條綠 3 重現進度復原，顯示剩 2 站及預估 3 分。 | 依上車時間推算，未開啟系統通知，不能顯示已開啟背景提醒。 |
| [47 乘車中 · 接不上警示](v11-android/index.html#47) | 內容差異 | 39.4% → **36.6%** | 明列趕不上的 08:31 區間車 1142，並顯示 08:43 替代班次。 | 先保留乘車中狀態，確認下車前不能直接切換搭乘中的車次。 |
| [48 導引中 · 即時資料中斷](v11-android/index.html#48) | 內容差異 | 40.7% → **38.8%** | 標明資料中斷、表定推估、汐止下車與轉乘車次。 | 缺乏即時回報，需保留廣播核對和手動校正提示。 |
| [55 轉乘導引 · 需快步](v11-android/index.html#55) | 內容差異 | 21.7% → **20.1%** | 需快步狀態顯示剩餘緩衝 1 分及 08:31 發車。 | 合成時鐘 08:27，扣除轉乘步行 3 分後剩 1 分。倒數列出實際剩餘的 4 分鐘。 |
| [56 接不上 · 改搭下一班](v11-android/index.html#56) | 內容差異 | 16.5% → **15.8%** | 顯示接不上的班次時間、下班發車倒數和抵達時間。 | 替代方案來自可接續的合成鐵路班次，沒有稿中的 817 接駁車。 |
| [57 轉乘導引 · 沒趕上](v11-android/index.html#57) | 內容差異 | 18.6% → **17.8%** | 錯過 08:31 班車時改列 08:43 區間快 4012，倒數 11 分。 | 後續行程按完整三段表定時間順延，預估抵達 09:09，未自動換車。 |
| [58 轉乘導引 · 即時資料中斷](v11-android/index.html#58) | 內容差異 | 19.6% → **19.5%** | 中斷時標示依時刻表推估，列出汐止到南港和發車倒數。 | 未核實月台與閘口，保留步行導引入口及現場看板提示。 |
| [60 抵達目的地](v11-android/index.html#60) | 內容差異 | 20.6% → **21.5%** | 08:56 抵達松仁路，顯示早 4 分及各段表定起訖時間。 | 完成時間由使用者確認，沒有實際扣款和每段實際準點紀錄。 |
| [61 抵達目的地 · 晚到](v11-android/index.html#61) | 內容差異 | 20.0% → **18.7%** | 把 09:07 抵達放進主標，列出晚 7 分、轉乘次數與各段時間。 | 無法僅從最後抵達時間判定是哪一段延誤，不顯示推測的誤點原因。 |
| [68 月台與車廂擁擠度](v11-android/index.html#68) | 內容差異 | 24.5% → **25.1%** | 月臺資料移到車廂前，補充車廂編號順序。 | 合成資料只有 BL12，沒有淡水信義線兩方向與可信的列車行進朝向。 |
| [77 查無站點](v11-android/index.html#77) | 內容差異 | 27.1% → **26.9%** | 採用未命中站名「台北轉站」，說明可調整關鍵字再搜尋。 | 推薦項目取自本機站名，未提供模糊搜尋排名與問題站點回報服務。 |
| [78 公車路線查詢](v11-android/index.html#78) | 內容差異 | 14.5% → **14.6%** | 輸入 30 搜尋，顯示合成路線編號、起迄站和清單入口。 | 路線目錄不含各車到站預報，只列實際符合搜尋的路線。 |
| [79 路線選站清單](v11-android/index.html#79) | 內容差異 | 18.7% → **18.9%** | 板南線摘要加入兩端站名和站數，縮減選站列高度。 | 保留雙向服務名稱、站碼、換線按鈕與搜尋欄，可見站數較少。 |
| [82 站間查詢結果](v11-android/index.html#82) | 內容差異 | 25.5% → **26.1%** | 站間結果將 20 元標為單程全票。 | 離線路網提供站數與轉乘次數，沒有足夠資料推算優惠票種、首末班及下一班時間。 |
| [83 資料延遲](v11-android/index.html#83) | 內容差異 | 21.8% → **19.5%** | 模擬四分鐘前的看板，提示倒數暫停並提供重新整理。 | 延遲狀態隱藏過期的到站分鐘，避免以舊值引導搭車。 |
| [88 營運快訊與改道](v11-android/index.html#88) | 內容差異 | 21.5% → **21.5%** | 快訊說明補上公車誤點後的可改搭班次與中斷時的表定依據。 | 示範只含接不上、資料中斷與停駛案例，無實際改道公告或訂閱紀錄。 |
| [90 尚無收藏](v11-android/index.html#90) | 內容差異 | 10.9% → **11.4%** | 空收藏說明補上快速查看接力與點星號的操作。 | 收藏只保存起訖點，無訂閱服務。保留規劃路線及最近搜尋入口。 |
| [92 月票已回本](v11-android/index.html#92) | 內容差異 | 28.2% → **28.4%** | 累計金額改為 1380 元，月票 1200 元，直接列出已回本及省下 180 元。 | 已搭乘金額與預估往返天數分頁填寫，沒有把預估節省當成已省金額。 |
| [95 夜間公車](v11-android/index.html#95) | 內容差異 | 14.6% → **13.1%** | 夜間公車 212 的四站到站預估改為 2、5、8、11 分。 | 沿用合成站序，沒有設計稿的完整南港方向站名和車輛定位。 |
| [103 深色 · 我的接力](v11-android/index.html#103) | 內容差異 | 27.9% → **33.0%** | 深色首頁同步 08:57 抵達、三段班次與松仁路目的地。 | 首段步行後只有 1 分緩衝，深色模式同樣保留橘色警示。 |
| [106 深色 · 接不上警示](v11-android/index.html#106) | 內容差異 | 32.8% → **32.2%** | 深色改接頁顯示 123 誤點、1142 接不上與 668 直達方案。 | 只列出可驗證的替代班次，保留選擇、確認及分享操作。 |
| [109 深色 · 候車中](v11-android/index.html#109) | 內容差異 | 24.4% → **26.6%** | 深色候車改為首段公車 123 倒數 3 分，明列下一段緩衝。 | 沒有即時車輛軌跡，使用表定倒數及步行與後續班次清單。 |
| [110 深色 · 搜尋結果](v11-android/index.html#110) | 內容差異 | 23.6% → **23.0%** | 深色搜尋首列改為 08:15–08:39，加入緩衝、表定發車和 TPASS。 | 沿用合成路線與實際車資欄位，候選班次和稿件不同。 |
| [111 深色 · 即時看板](v11-android/index.html#111) | 內容差異 | 18.7% → **17.4%** | 深色看板補入運具、方向、距離與合成到站預報。 | 附近站點只提供四筆範例，沒有第二班與跨線完整預報。 |

### 修改紀錄篩選

選單分為「修改紀錄」與「目前差異」。依主要差異統計，樣式 44、內容 46、版面 0、資料或圖資 22、系統版型 4。已處理的頁面仍保留尚可見的差異類別。第八次修改收錄 50 張與上版像素不同的畫面，歷史輪次顯示當時的比例，對照圖片和分類使用最新版。

| 輪次 | 版本 | 截圖變化頁數 |
| --- | --- | ---: |
| 第一次修改 | 59672df | 22 |
| 第二次修改 | a6d0317 | 90 |
| 第三次修改 | c342512 | 69 |
| 第四次修改 | 317630b | 36 |
| 第五次修改 | 2127d67 | 16 |
| 第六次修改 | a8cff28 | 22 |
| 第七次修改 | 0ab3b31 | 48 |
| 第八次修改 | 本輪 | 50 |

### 提醒與設定

授權頁的三個開關修改新行程預設，略過系統授權不會撤銷已選的偏好。新釘選未設定偏好時，出門和前一站提醒預設開啟，接不上時立即通知依偏好頁預設關閉。已釘選者沿用各自的設定。目標時間頁的星期和出門提醒按儲存才生效，選取星期本身不會排程。

### 驗收範圍

設計稿取自 V11 網頁的 390 × 844 手機區域。Android API 37 x86_64 專用模擬器使用 Replay、飛航模式並關閉 Wi-Fi。Flutter 截圖不含系統狀態列、鍵盤與原生地圖圖層。比對時以 Lanczos 將系統圖縮至稿件大小，計算 RGB 任一色頻相差超過 32 的像素比例。此比例不作為通過門檻。

每組從首頁以合成資料、指定時鐘和預設偏好測試一條路徑。20 組流程分批執行，後續調整重跑受影響的路徑。第 8 組實際點擊[系統轉乘通知](v11-android/flow8.png)並確認恢復進度。通知截圖顯示模擬器系統時間。以下三張通知返回圖沿用第七次驗收，分別為[下車提醒](v11-android/returned51.png)、[接不上班次](v11-android/returned52.png)、[資料中斷](v11-android/returned53.png)。未涵蓋所有分支、首次安裝冷啟動、實機背景定位、iOS 裝置或 Live。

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

最終回歸執行 `scripts/test-p0-offline.ps1`、`flutter analyze --no-pub lib test tool`、`flutter test --no-pub --reporter expanded`。P0 的 20 次本機請求通過，靜態分析無問題，Flutter 227 項通過，涵蓋公車路線頂欄、通知及乘車校正。新增搜尋卡的步行緩衝、票價與資料過期測試。P0、Flutter 30 份 TransitAudit 與 Android 截圖和流程批次的資料、Token、非預期連線嘗試均為 0。已核對 116 組圖片及像素統計，另以一般 Replay 入口重新建置 Debug APK。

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

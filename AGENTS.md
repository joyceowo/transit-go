# 搭搭虎開發與測試

- UI 修改、模擬器及自動驗收使用 Replay 或 Mock。只讀既有站牌資料可用 CacheOnly。一般開發不啟動 Live、不讀取 TDX 憑證、不將真實服務用於壓測。
- 缺少情境時，在 mobile/assets/replay/v1.json 新增合成案例或匯入經允許且去識別化的資料，並在 mobile 執行 dart tool/record_replay.dart --generate 同步情境。缺檔、過期或解析錯誤必須在本機顯示原因，不可自動回退到 Live。
- Flutter、原生 Widget、提醒、啟動與背景工作都要遵守相同模式。新增交通連線須經統一查詢入口與稽核，避免繞過測試攔截。
- 僅在使用者明確要求即時交通驗收時，依 docs/offline-development.md 分別啟用 App 與 API 的 Live 模式。完成後停止本次啟動的 Live 服務。
- 執行 scripts/test-p0-offline.ps1 及 mobile 內的 flutter test --no-pub。報告資料、Token、非預期連線嘗試，任一非零即視為離線驗收失敗。清楚標示未執行的平台與限制。

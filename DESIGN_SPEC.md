# MioAssistant — 共用工程 + 設計規範（所有 sub-agent 必讀）

原生 iOS App，把現有 PWA「小澪醬」重寫成 SwiftUI。後端不動，直接打 `https://anzufish.org` 的 API。
UI **完全重新設計**，要質感、要好看，不是照搬舊 PWA。

---

## 一、技術棧（統一，不要各寫各的）

- SwiftUI，iOS 16.1+，Swift 6，MVVM（View + `@Observable`/`ObservableObject` ViewModel）
- 網路：`URLSession` + async/await，統一走 `Services/APIClient.swift`
- 儲存：課表/提醒本地快取用 `Codable` + `FileManager`（Documents），跟 `/api/sync-data` 雙向同步
- token/密碼：Keychain（`Services/KeychainStore.swift`），FaceID 用 `LocalAuthentication`
- 推播：`UNUserNotificationCenter` 本地通知
- 專案生成：**XcodeGen**（`project.yml`），跟 CoupleTracker 同套，方便 CI 無簽名 build
- **不要引入第三方套件**（無 SPM 依賴），全用系統框架

## 二、後端 API（base: `https://anzufish.org`，不改後端）

| 端點 | 方法 | 用途 |
|---|---|---|
| `/api/sync-data` | GET/POST | 課表 + 提醒雙向同步（sync_data.json） |
| `/api/gateway/chat` | POST | 聊天（user 帶 `ning-assistant`），支援串流 |
| `/api/chat-upload` | POST | 聊天/課表傳圖（multipart） |
| `/api/system-stats` | GET | VPS 系統監測（CPU/RAM 等） |
| `/api/bilibili-recommendations` `/api/bilibili-history` | GET | B站知識推薦 + 歷史 |
| `/api/endfield-recommendations` `/api/endfield-history` | GET | 終末地推薦 |
| `/api/art-recommendations` `/api/art-history` | GET | 繪畫推薦 |
| `/api/arknights-recommendations` `/api/arknights-history` | GET | 明日方舟推薦 |

- Nginx 需 auth header：`Authorization: Bearer 060125`（所有請求都帶）
- 推薦類 API 回 `{error}` 代表當天沒資料 → UI 顯示空狀態，不要 crash
- sync_data 結構：課程（節次制 1-9,F,A-D）、固定提醒、自訂提醒
- 登入密碼：`260214`（本地驗證後存 Keychain）

## 三、設計系統（DesignSystem.swift 統一定義，所有 View 只用這裡的 token）

**主題**：溫柔粉紫 + 深色玻璃質感，小澪貓耳形象。深色為主。

```
配色（Color extension / Assets）：
- accent      #E94560  主色（粉紅玫瑰）
- accent2     #FF6B9D  次要粉
- violet      #9D6BFF  紫點綴
- bg1         #1A1A2E  背景深
- bg2         #16213E
- bg3         #0F3460
- 背景用 bg1→bg2→bg3 對角漸層（LinearGradient .topLeading→.bottomTrailing）
- card        white.opacity(0.06) + .ultraThinMaterial 玻璃卡
- textPrimary white / textSecondary white.opacity(0.6)
```

- 圓角：卡片 16、按鈕 12、大容器 20
- 字體：`.rounded` design（SF Rounded），標題 semibold
- 圖示：**SF Symbols**（不要 emoji 當主圖示）
- 元件：卡片用 `.ultraThinMaterial` + 細邊框 + 柔和陰影；按鈕主色漸層 + 觸覺回饋 `.sensoryFeedback`
- 動效：`.spring` 過場、列表 `.transition`、下拉刷新用原生 `.refreshable`
- 導航：**原生 `TabView`**（底部 5 tab，安全區系統自動處理 — 這是重點，靠底問題靠這個根治）
- 每個 tab 用 `NavigationStack` + `.navigationTitle`（大標題）

**5 個 Tab（SF Symbol）**：
1. 課表 `calendar`
2. 提醒 `bell.fill`
3. 聊天 `bubble.left.and.bubble.right.fill`（中間主位，可放大）
4. 推薦 `sparkles` / `play.rectangle.fill`
5. 系統 `chart.bar.fill`

## 四、目錄結構（統一）

```
App/          MioAssistantApp.swift, ContentView(TabView), Info.plist
Models/       Course, Reminder, ChatMessage, Recommendation, SystemStats, SyncData
Services/     APIClient, KeychainStore, NotificationManager, BiometricAuth, SyncService
Views/        LoginView, ScheduleView, RemindersView, ChatView, RecommendView, SystemView
Views/Components/  GlassCard, PrimaryButton, EmptyStateView, LoadingView, MioAvatar
Utils/        DesignSystem(Color+Font+Layout), Extensions
Resources/    Assets.xcassets (AppIcon, mio_avatar, accent colors)
```

## 五、CI（.github/workflows/build.yml）

照 CoupleTracker 範本改：XcodeGen 生成 → `xcodebuild archive` 全程 `CODE_SIGNING_ALLOWED=NO` → 打包 **未簽名 IPA**（Payload/*.app → zip → .ipa）→ upload artifact。
爸爸有企業證書自己簽，CI **不碰簽名/憑證**。
- bundleId: `com.fish.mioassistant`
- deploymentTarget iOS 16.1
- Info.plist 需要：`NSFaceIDUsageDescription`、`NSCameraUsageDescription`、`NSPhotoLibraryUsageDescription`、`NSAppTransportSecurity.NSAllowsArbitraryLoads=true`、`UIBackgroundModes: [fetch, remote-notification]`

## 六、驗收標準

每個 sub-agent 交付前自檢：
- 只用 DesignSystem 的顏色/字體 token，不寫死 hex 在 View 裡
- 網路一律走 APIClient，不散落 URLSession
- 空狀態/載入/錯誤三態都有 UI
- 檔案放對目錄
- 不引入第三方依賴

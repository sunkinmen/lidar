# LiDARRoomScanner（iPhone Pro 光達 LiDAR + RoomPlan 掃描程式）

專為配備 **LiDAR 光達掃描儀** 的 iPhone Pro（iPhone 12 Pro 以上）與 iPad Pro 打造的原生 SwiftUI iOS 應用程式。  
整合 **Apple RoomPlan** 與 **ARKit LiDAR 場景網格重建**，並提供**免 Mac / 免付費 Apple Developer 帳號 / 免上架 App Store** 的未簽名 `.ipa` 雲端自動打包流程，可直接搭配 **SideStore** 或 **LiveContainer + SideStore** 側載使用。

---

## 主要功能

1. **RoomPlan 智慧房間掃描**
   - 使用 Apple 原生 `RoomCaptureView` 即時辨識牆面、門、窗、開口、地板與家具（床、沙發、桌椅、電視、冰箱、衛浴等）。
   - 掃描完成後自動產生**互動式 2D 平面圖**（支援雙指縮放、拖曳、牆長標註與物件名稱）。
   - 自動統計估算面積（平方公尺與坪數）、總牆長與各物件長寬高尺寸。
   - 支援匯出 `.usdz`（參數化模型 / 精細網格 / 雙重組合）與完整 `.json` 結構資料。

2. **原始 LiDAR 3D 網格掃描 + 3D 測距**
   - 直接呼叫 `ARWorldTrackingConfiguration.sceneReconstruction = .meshWithClassification` 與 `sceneDepth`。
   - 即時彩色 LiDAR 網格視覺化開關、區塊／頂點／三角面數量統計。
   - **內建 3D 點對點測距**：切換測距模式後點擊任意兩個表面，即可繪製 3D 連線並顯示精準距離（公尺 / 公分）。
   - 支援匯出世界座標對齊且依語意分群（`wall` / `floor` / `ceiling` / `table` / `seat` / `door` / `window`）的 **`.obj`**（可直接匯入 Blender / MeshLab / SketchUp）與 **`.usdz`**。

3. **掃描檔案庫與 iOS「檔案」整合**
   - 內建 `QuickLook` 3D / AR 檢視器，可直接把掃描模型放到空間中檢視。
   - 支援系統 Share Sheet（AirDrop / iCloud / 傳送至電腦）。
   - 已開啟 `UIFileSharingEnabled`，所有檔案同步保存在「檔案 App > 我的 iPhone > LiDAR RoomPlan > Scans」。

4. **裝置與側載診斷頁**
   - 即時檢查 RoomPlan / LiDAR / 相機權限狀態，並偵測目前為原生側載或 LiveContainer 容器執行環境。

---

## 免 Mac、免上架 App Store 編譯 `.ipa` 步驟（GitHub Actions）

因為 iOS 原生專案必須由 Xcode 編譯，若你目前使用 Windows 電腦且沒有 Mac，可以直接利用本專案內建的 GitHub Actions 免費在雲端編譯出未簽名 `.ipa`：

1. 在 GitHub 建立一個新的 Repository（公開 repo 免費無限次建置；私有 repo 每月有免費額度）。
2. 將本專案資料夾推送到 GitHub 的 `main` 分支：
   ```bash
   git init
   git add .
   git commit -m "Initial LiDAR + RoomPlan app"
   git branch -M main
   git remote add origin https://github.com/<你的帳號>/<你的repo>.git
   git push -u origin main
   ```
3. 打開 GitHub 網頁的 **Actions** 分頁，等待 `Build Unsigned IPA (SideStore / LiveContainer)` 執行完成（約 2～4 分鐘）。
4. 在該次執行頁面最下方的 **Artifacts** 下載 `LiDARRoomScanner-unsigned-ipa`，解壓縮即可取得 `LiDARRoomScanner-unsigned.ipa`。

> 如果你有 Mac，也可以直接在專案目錄執行 `bash scripts/build-ipa.sh` 本地打包。

---

## 在 iPhone 上安裝（SideStore / LiveContainer + SideStore）

參考教學：[LiveContainer + SideStore 教學（Ivon 的部落格）](https://ivonblog.com/posts/livecontainer-plus-sidestore/)

### 方案 A（最推薦給 LiDAR / RoomPlan）：直接透過 SideStore 側載

1. 依教學在 iPhone 上安裝好 **SideStore** 並完成配對檔與 VPN（StosVPN / WireGuard）設定。
2. 將 `LiDARRoomScanner-unsigned.ipa` 傳到 iPhone 的「檔案」App。
3. 打開 **SideStore** > **My Apps** > 點擊左上角 **`+`**，選擇 `LiDARRoomScanner-unsigned.ipa`。
4. SideStore 會使用你的免費 Apple ID 自動重簽並安裝到主畫面（佔用 3 個免費 App 額度中的 1 個）。
5. 之後每 7 天內在手機連上 VPN 打開 SideStore 點一次 Refresh 即可續簽，完全免接電腦。

### 方案 B：匯入 LiveContainer（節省 3 App 額度）

1. 若你已依教學將 **LiveContainer + SideStore** 整合安裝完成，可打開 **LiveContainer** > 點擊 **`+`** 匯入 `LiDARRoomScanner-unsigned.ipa`。
2. 第一次啟動前，請先確認 iOS 系統設定已允許 **LiveContainer 的相機權限**。
3. **重要實務提醒**：
   - LiveContainer 是以容器方式載入 App，部分 iOS 版本在容器內執行深度仰賴硬體感測器的 **ARKit / RoomPlan / LiDAR** 時，可能會出現相機權限傳遞異常或 `ARSession` 初始化失敗。
   - 本 App 的「**診斷**」分頁會自動顯示偵測狀態；若在 LiveContainer 內無法正常啟動掃描畫面，請直接改用 **方案 A（透過 SideStore 原生安裝）** 即可 100% 正常存取 LiDAR 光達與 RoomPlan。

---

## 系統與硬體需求

- **裝置**：配備 LiDAR 光達掃描儀的 iPhone 12 Pro / 13 Pro / 14 Pro / 15 Pro / 16 Pro / 17 Pro 系列，或配備 LiDAR 的 iPad Pro（實機執行，模擬器無 LiDAR）。
- **系統**：iOS 17.0 或以上版本。

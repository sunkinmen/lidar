import AVFoundation
import SwiftUI
import UIKit

struct DiagnosticsView: View {
    @State private var info = DeviceDiagnostics.collect()

    var body: some View {
        NavigationStack {
            List {
                Section("光達與 AR 硬體支援") {
                    statusRow(title: "RoomPlan API", supported: info.supportsRoomPlan)
                    statusRow(title: "LiDAR 語意網格重建", supported: info.supportsLiDARMesh)
                    statusRow(title: "LiDAR 場景深度 (SceneDepth)", supported: info.supportsSceneDepth)
                }

                Section("權限與裝置資訊") {
                    LabeledContent("裝置類型", value: info.deviceModel)
                    LabeledContent("系統版本", value: info.systemVersion)
                    LabeledContent("相機權限", value: info.cameraStatusText)

                    if info.cameraAuthStatus == .notDetermined {
                        Button("立即請求相機權限") {
                            AVCaptureDevice.requestAccess(for: .video) { _ in
                                DispatchQueue.main.async {
                                    info = DeviceDiagnostics.collect()
                                }
                            }
                        }
                    } else if info.cameraAuthStatus == .denied {
                        Button("前往系統設定開啟相機權限") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                    }
                }

                Section("側載與執行環境偵測") {
                    LabeledContent("Bundle ID", value: info.bundleIdentifier)
                    LabeledContent("執行模式", value: info.isLikelyRunningInContainer ? "偵測到容器環境 (LiveContainer)" : "標準原生安裝 (SideStore / Xcode)")

                    if info.isLikelyRunningInContainer {
                        Text("目前正在 LiveContainer 容器中執行。若遇到相機黑畫面、ARKit 無法啟動或 RoomPlan 閃退，建議改以 SideStore 直接簽名安裝此 IPA 到主畫面，可確保完整存取 LiDAR 硬體與 ARSession。")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    } else {
                        Text("目前以原生 App 模式執行，可獲得最完整的 LiDAR 光達與 RoomPlan 效能。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("無 App Store 側載說明（SideStore / LiveContainer）") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("1. 免付費帳號側載（推薦）")
                            .font(.subheadline.bold())
                        Text("使用 GitHub Actions（macos-latest）自動編譯未簽名 .ipa，接著透過 SideStore 直接在手機上簽名安裝，並利用 WireGuard / StosVPN 免電腦每 7 天自動重簽。")
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Text("2. 搭配 LiveContainer + SideStore")
                            .font(.subheadline.bold())
                            .padding(.top, 4)
                        Text("若免費帳號的 3 個 App 額度已滿，可將 IPA 匯入 LiveContainer 嘗試執行；但因 ARKit 與 RoomPlan 深度依賴底層相機權限與感測器通道，如容器內受限，請優先留一個 SideStore 額度給本程式。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("裝置與側載診斷")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        info = DeviceDiagnostics.collect()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .onAppear {
                info = DeviceDiagnostics.collect()
            }
        }
    }

    private func statusRow(title: String, supported: Bool) -> some View {
        HStack {
            Text(title)
            Spacer()
            Label(
                supported ? "支援" : "不支援",
                systemImage: supported ? "checkmark.circle.fill" : "xmark.circle.fill"
            )
            .font(.subheadline.weight(.medium))
            .foregroundStyle(supported ? .green : .red)
        }
    }
}

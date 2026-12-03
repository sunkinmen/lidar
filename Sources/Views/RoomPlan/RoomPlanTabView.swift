import RoomPlan
import SwiftUI

struct RoomPlanTabView: View {
    @ObservedObject var scanStore: ScanStore
    @StateObject private var controller = RoomCaptureController()
    @State private var hasStarted = false
    @State private var showingResultSheet = false

    private var isSupported: Bool {
        RoomCaptureSession.isSupported
    }

    var body: some View {
        NavigationStack {
            Group {
                if !isSupported {
                    unsupportedView
                } else if !hasStarted {
                    welcomeView
                } else {
                    activeScanView
                }
            }
            .navigationTitle("RoomPlan 掃描")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(hasStarted ? .hidden : .visible, for: .navigationBar)
            .sheet(isPresented: $showingResultSheet) {
                if let room = controller.capturedRoom {
                    RoomResultView(room: room, scanStore: scanStore) {
                        showingResultSheet = false
                        controller.reset()
                        controller.startSession()
                    }
                }
            }
            .onChange(of: controller.capturedRoom != nil) { _, hasRoom in
                if hasRoom {
                    showingResultSheet = true
                }
            }
        }
    }

    private var welcomeView: some View {
        ScrollView {
            VStack(spacing: 22) {
                Image(systemName: "cube.transparent.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(.tint)
                    .padding(.top, 24)

                VStack(spacing: 8) {
                    Text("iPhone Pro LiDAR + RoomPlan")
                        .font(.title2.bold())
                    Text("自動辨識牆面、門窗、地板與家具尺寸，即時產生 2D 平面圖與 3D USDZ 模型。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                VStack(alignment: .leading, spacing: 12) {
                    tipRow(icon: "figure.walk", text: "緩慢走動並平順掃過每面牆、角落、門窗與家具。")
                    tipRow(icon: "lightbulb.fill", text: "保持室內光線充足，避免過度靠近鏡面或全黑牆壁。")
                    tipRow(icon: "square.and.arrow.up", text: "掃描完成後可匯出 .usdz (3D/AR) 與 .json 尺寸資料。")
                }
                .padding()
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                Button {
                    hasStarted = true
                } label: {
                    Label("開始 RoomPlan 空間掃描", systemImage: "viewfinder")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
        }
    }

    private var activeScanView: some View {
        ZStack {
            RoomCaptureContainer(controller: controller)
                .ignoresSafeArea()

            VStack {
                HStack {
                    Button {
                        controller.reset()
                        hasStarted = false
                    } label: {
                        Label("返回", systemImage: "chevron.left")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())
                    }

                    Spacer()

                    statusPill
                }
                .padding(.horizontal)
                .padding(.top, 12)

                if let errorMessage = controller.errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.white)
                        .padding(10)
                        .background(Color.red.opacity(0.85))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .padding(.horizontal)
                }

                Spacer()

                bottomControls
                    .padding(.bottom, 26)
                    .padding(.horizontal)
            }
        }
    }

    private var statusPill: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(controller.isScanning ? Color.green : (controller.isProcessing ? Color.orange : Color.blue))
                .frame(width: 8, height: 8)
            Text(
                controller.isScanning ? "掃描中" :
                    (controller.isProcessing ? "正在重建模型..." : "掃描完成")
            )
            .font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
    }

    private var bottomControls: some View {
        HStack(spacing: 14) {
            if controller.isScanning {
                Button {
                    controller.stopSession()
                } label: {
                    Label("完成掃描", systemImage: "checkmark.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
            } else if controller.isProcessing {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("正在計算 3D 結構與家具辨識...")
                        .font(.subheadline.weight(.medium))
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
            } else if controller.capturedRoom != nil {
                Button {
                    controller.reset()
                    controller.startSession()
                } label: {
                    Label("重掃", systemImage: "arrow.counterclockwise")
                        .padding(.vertical, 12)
                        .padding(.horizontal, 16)
                }
                .buttonStyle(.bordered)
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                Button {
                    showingResultSheet = true
                } label: {
                    Label("檢視平面圖與匯出", systemImage: "map.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button {
                    controller.startSession()
                } label: {
                    Label("重新開始掃描", systemImage: "viewfinder")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private var unsupportedView: some View {
        ContentUnavailableView(
            "此裝置不支援 LiDAR / RoomPlan",
            systemImage: "exclamationmark.triangle",
            description: Text("RoomPlan 需要配備 LiDAR 光達掃描儀的 iPhone Pro（12 Pro 以上）或 iPad Pro，且需在實機上執行。")
        )
    }

    private func tipRow(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(.tint)
                .frame(width: 22)
            Text(text)
                .font(.subheadline)
        }
    }
}

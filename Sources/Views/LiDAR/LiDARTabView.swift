import ARKit
import SwiftUI

struct LiDARTabView: View {
    @ObservedObject var scanStore: ScanStore
    @StateObject private var controller = LiDARScannerController()

    @State private var isActive = false
    @State private var isExporting = false
    @State private var exportError: String?
    @State private var exportedRecord: ScanRecord?
    @State private var showingQuickLook = false
    @State private var showingShareSheet = false

    private var isSupported: Bool {
        ARWorldTrackingConfiguration.supportsSceneReconstruction(.meshWithClassification)
    }

    var body: some View {
        NavigationStack {
            Group {
                if !isSupported {
                    ContentUnavailableView(
                        "此裝置不支援 LiDAR 網格掃描",
                        systemImage: "point.3.connected.trianglepath.dotted",
                        description: Text("需要配備 LiDAR 光達的 iPhone Pro（12 Pro 以上）或 iPad Pro 才能進行即時 3D 網格重建。")
                    )
                } else if !isActive {
                    introView
                } else {
                    liveScannerView
                }
            }
            .navigationTitle("LiDAR 網格")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(isActive ? .hidden : .visible, for: .navigationBar)
            .sheet(isPresented: $showingQuickLook) {
                if let record = exportedRecord {
                    QuickLookPreview(url: record.primaryPreviewURL)
                }
            }
            .sheet(isPresented: $showingShareSheet) {
                if let record = exportedRecord {
                    ShareSheet(activityItems: record.fileURLs)
                }
            }
        }
    }

    private var introView: some View {
        ScrollView {
            VStack(spacing: 22) {
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.system(size: 62))
                    .foregroundStyle(.teal)
                    .padding(.top, 24)

                VStack(spacing: 8) {
                    Text("原始 LiDAR 3D 網格與即時測距")
                        .font(.title2.bold())
                    Text("直接取用 ARKit 光達深度與語意網格分類，匯出世界座標 .OBJ（Blender / MeshLab）與 .USDZ。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                VStack(alignment: .leading, spacing: 12) {
                    featureRow(icon: "grid", text: "即時顯示彩色 LiDAR 三角網格覆蓋層。")
                    featureRow(icon: "ruler", text: "內建 3D 點對點測距模式，點擊表面兩點即顯示精準距離。")
                    featureRow(icon: "doc.zipper", text: "支援匯出依語意分類分群（牆/地板/桌面等）的 .OBJ 與 .USDZ。")
                }
                .padding()
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                Button {
                    isActive = true
                } label: {
                    Label("開啟 LiDAR 網格掃描器", systemImage: "camera.metering.matrix")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .tint(.teal)
            }
            .padding()
        }
    }

    private var liveScannerView: some View {
        ZStack {
            LiDARARViewContainer(controller: controller)
                .ignoresSafeArea()

            VStack(spacing: 10) {
                // Top toolbar
                HStack {
                    Button {
                        controller.pauseSession()
                        isActive = false
                    } label: {
                        Label("返回", systemImage: "chevron.left")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())
                    }

                    Spacer()

                    Button {
                        controller.showMeshOverlay.toggle()
                    } label: {
                        Label(
                            controller.showMeshOverlay ? "網格：開" : "網格：關",
                            systemImage: controller.showMeshOverlay ? "eye.fill" : "eye.slash"
                        )
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                    }

                    Button {
                        controller.startSession(reset: true)
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.subheadline.weight(.semibold))
                            .padding(9)
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("重設掃描")
                }
                .padding(.horizontal)
                .padding(.top, 12)

                // Mesh statistics HUD
                HStack(spacing: 14) {
                    statChip(label: "區塊", value: "\(controller.stats.anchorCount)")
                    statChip(label: "頂點", value: formatCompact(controller.stats.vertexCount))
                    statChip(label: "三角面", value: formatCompact(controller.stats.faceCount))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())

                // Measurement banner
                if controller.isMeasureMode {
                    VStack(spacing: 4) {
                        if let meters = controller.measuredDistanceMeters {
                            Text(String(format: "距離：%.3f m（%.1f cm）", meters, meters * 100))
                                .font(.headline.monospacedDigit())
                        } else if controller.measurementPointsCount == 1 {
                            Text("已放置起點，請點擊終點位置")
                                .font(.subheadline.weight(.medium))
                        } else {
                            Text("測距模式：請點擊畫面中兩個表面位置")
                                .font(.subheadline.weight(.medium))
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.yellow.opacity(0.88))
                    .foregroundStyle(.black)
                    .clipShape(Capsule())
                }

                if let msg = controller.statusMessage ?? exportError {
                    Text(msg)
                        .font(.caption)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.red.opacity(0.85))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .padding(.horizontal)
                }

                Spacer()

                // Exported quick actions
                if exportedRecord != nil {
                    HStack(spacing: 10) {
                        Button {
                            showingQuickLook = true
                        } label: {
                            Label("預覽 3D", systemImage: "arkit")
                                .font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.teal)

                        Button {
                            showingShareSheet = true
                        } label: {
                            Label("分享 OBJ / USDZ", systemImage: "square.and.arrow.up")
                                .font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .background(.ultraThinMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }

                // Bottom action bar
                HStack(spacing: 12) {
                    Button {
                        controller.isMeasureMode.toggle()
                        if !controller.isMeasureMode {
                            controller.clearMeasurements()
                        }
                    } label: {
                        Label(
                            controller.isMeasureMode ? "結束測距" : "3D 測距",
                            systemImage: "ruler"
                        )
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(controller.isMeasureMode ? Color.yellow : Color.clear)
                        .foregroundStyle(controller.isMeasureMode ? .black : .primary)
                        .background(.ultraThinMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    if controller.isMeasureMode && controller.measurementPointsCount > 0 {
                        Button {
                            controller.clearMeasurements()
                        } label: {
                            Image(systemName: "trash")
                                .padding(12)
                                .background(.ultraThinMaterial)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }

                    Button {
                        exportMesh()
                    } label: {
                        HStack {
                            if isExporting {
                                ProgressView()
                                    .tint(.white)
                                Text("匯出中...")
                            } else {
                                Label("匯出 OBJ + USDZ", systemImage: "square.and.arrow.down.fill")
                            }
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.teal)
                    .disabled(isExporting || controller.stats.anchorCount == 0)
                }
                .padding(.horizontal)
                .padding(.bottom, 26)
            }
        }
    }

    private func exportMesh() {
        let anchors = controller.currentMeshAnchors()
        guard !anchors.isEmpty else {
            exportError = LiDARExportError.noMeshAnchors.localizedDescription
            return
        }

        isExporting = true
        exportError = nil

        let formatter = DateFormatter()
        formatter.dateFormat = "MM/dd HH:mm"
        let displayName = "LiDAR 網格 \(formatter.string(from: Date()))"

        Task {
            do {
                let (folderName, folderURL) = try scanStore.createScanFolder(prefix: "LiDARMesh")
                let objName = "lidar_mesh.obj"
                let usdzName = "lidar_mesh.usdz"
                let statsName = "mesh_stats.json"

                let objURL = folderURL.appendingPathComponent(objName)
                let usdzURL = folderURL.appendingPathComponent(usdzName)
                let statsURL = folderURL.appendingPathComponent(statsName)

                let fullStats = try await Task.detached(priority: .userInitiated) {
                    let computedStats = LiDARMeshExporter.computeStats(from: anchors)
                    try LiDARMeshExporter.exportOBJ(anchors: anchors, to: objURL)
                    try LiDARMeshExporter.exportUSDZ(anchors: anchors, to: usdzURL)

                    let encoder = JSONEncoder()
                    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                    let statsData = try encoder.encode(computedStats)
                    try statsData.write(to: statsURL, options: .atomic)
                    return computedStats
                }.value

                let record = ScanRecord(
                    id: UUID(),
                    name: displayName,
                    kind: .lidarMesh,
                    createdAt: Date(),
                    folderName: folderName,
                    primaryPreviewFile: usdzName,
                    files: [usdzName, objName, statsName],
                    summaryText: fullStats.summaryLine
                )
                try scanStore.saveRecord(record)
                exportedRecord = record
            } catch {
                exportError = error.localizedDescription
            }
            isExporting = false
        }
    }

    private func statChip(label: String, value: String) -> some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.caption.bold().monospacedDigit())
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func featureRow(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(.teal)
                .frame(width: 22)
            Text(text)
                .font(.subheadline)
        }
    }

    private func formatCompact(_ value: Int) -> String {
        if value >= 1_000_000 {
            return String(format: "%.1fM", Double(value) / 1_000_000.0)
        } else if value >= 1_000 {
            return String(format: "%.1fk", Double(value) / 1_000.0)
        }
        return "\(value)"
    }
}

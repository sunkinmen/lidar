import RoomPlan
import SwiftUI

struct RoomResultView: View {
    let room: CapturedRoom
    @ObservedObject var scanStore: ScanStore
    var onRescan: () -> Void

    enum ExportOptionChoice: String, CaseIterable, Identifiable {
        case parametric = "參數化模型"
        case mesh = "精細網格"
        case all = "完整組合"

        var id: String { rawValue }

        var usdOption: CapturedRoom.USDExportOptions {
            switch self {
            case .parametric: return .parametric
            case .mesh: return .mesh
            case .all: return [.parametric, .mesh]
            }
        }

        var subtitle: String {
            switch self {
            case .parametric: return "檔案小、牆面與門窗乾淨，適合 CAD / 室內設計"
            case .mesh: return "保留 LiDAR 表面三角網格細節"
            case .all: return "同時包含參數化結構與網格資料"
            }
        }
    }

    @State private var scanName: String = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM/dd HH:mm"
        return "房間掃描 \(formatter.string(from: Date()))"
    }()
    @State private var selectedExportOption: ExportOptionChoice = .parametric
    @State private var savedRecord: ScanRecord?
    @State private var exportError: String?
    @State private var isExporting = false
    @State private var showingQuickLook = false
    @State private var showingShareSheet = false

    private let analysis: (summary: RoomSummary, floorPlan: FloorPlanGeometry)

    init(room: CapturedRoom, scanStore: ScanStore, onRescan: @escaping () -> Void) {
        self.room = room
        self.scanStore = scanStore
        self.onRescan = onRescan
        self.analysis = RoomSummary.analyze(room)
    }

    var body: some View {
        NavigationStack {
            List {
                Section("2D 平面圖預覽（可雙指縮放與拖曳）") {
                    FloorPlan2DView(geometry: analysis.floorPlan)
                        .listRowInsets(EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10))
                }

                Section("空間尺寸摘要") {
                    LabeledContent("估算面積", value: String(
                        format: "%.2f m²（約 %.2f 坪）",
                        analysis.summary.estimatedFloorAreaSqMeters,
                        analysis.summary.estimatedFloorAreaPing
                    ))
                    LabeledContent("外框範圍", value: String(
                        format: "%.2f × %.2f m",
                        analysis.summary.boundingWidthMeters,
                        analysis.summary.boundingDepthMeters
                    ))
                    LabeledContent("總牆面長度", value: String(format: "%.2f m", analysis.summary.totalWallLengthMeters))
                    LabeledContent("結構元件", value: "牆 \(analysis.summary.wallCount)・門 \(analysis.summary.doorCount)・窗 \(analysis.summary.windowCount)・開口 \(analysis.summary.openingCount)")
                }

                if !analysis.summary.objects.isEmpty {
                    Section("辨識到的物件（\(analysis.summary.objects.count) 項）") {
                        ForEach(analysis.summary.objects) { obj in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(obj.localizedCategory)
                                        .font(.headline)
                                    Text("寬 × 深 × 高：\(obj.dimensionsText)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("信心 \(obj.confidence)")
                                    .font(.caption2)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.accentColor.opacity(0.14))
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }

                Section("匯出 3D 模型與資料") {
                    TextField("掃描名稱", text: $scanName)

                    Picker("USDZ 匯出格式", selection: $selectedExportOption) {
                        ForEach(ExportOptionChoice.allCases) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(selectedExportOption.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button {
                        exportAndSave()
                    } label: {
                        HStack {
                            Spacer()
                            if isExporting {
                                ProgressView()
                                    .padding(.trailing, 6)
                                Text("正在匯出 USDZ + JSON...")
                            } else {
                                Label(
                                    savedRecord == nil ? "儲存到檔案庫（USDZ + JSON）" : "以目前格式重新匯出",
                                    systemImage: "square.and.arrow.down.fill"
                                )
                                .fontWeight(.semibold)
                            }
                            Spacer()
                        }
                    }
                    .disabled(isExporting)

                    if let exportError {
                        Text(exportError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }

                    if let record = savedRecord {
                        HStack(spacing: 12) {
                            Button {
                                showingQuickLook = true
                            } label: {
                                Label("3D / AR 預覽", systemImage: "arkit")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)

                            Button {
                                showingShareSheet = true
                            } label: {
                                Label("分享檔案", systemImage: "square.and.arrow.up")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }
                        .padding(.vertical, 4)

                        Text("已儲存（\(record.formattedFileSize)），也可在「檔案」App 的「我的 iPhone > LiDAR RoomPlan > Scans」直接存取。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("RoomPlan 掃描結果")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("重新掃描") {
                        onRescan()
                    }
                }
            }
            .sheet(isPresented: $showingQuickLook) {
                if let record = savedRecord {
                    QuickLookPreview(url: record.primaryPreviewURL)
                }
            }
            .sheet(isPresented: $showingShareSheet) {
                if let record = savedRecord {
                    ShareSheet(activityItems: record.fileURLs)
                }
            }
        }
    }

    private func exportAndSave() {
        isExporting = true
        exportError = nil

        let option = selectedExportOption.usdOption
        let trimmedName = scanName.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmedName.isEmpty ? "房間掃描" : trimmedName
        let summary = analysis.summary

        Task {
            do {
                let (folderName, folderURL) = try scanStore.createScanFolder(prefix: "RoomPlan")
                let usdzName = "room.usdz"
                let rawJSONName = "captured_room_raw.json"
                let summaryJSONName = "room_summary.json"

                let usdzURL = folderURL.appendingPathComponent(usdzName)
                let rawJSONURL = folderURL.appendingPathComponent(rawJSONName)
                let summaryJSONURL = folderURL.appendingPathComponent(summaryJSONName)

                try room.export(to: usdzURL, exportOptions: option)

                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                let rawRoomData = try encoder.encode(room)
                try rawRoomData.write(to: rawJSONURL, options: .atomic)

                let summaryData = try encoder.encode(summary)
                try summaryData.write(to: summaryJSONURL, options: .atomic)

                let record = ScanRecord(
                    id: UUID(),
                    name: finalName,
                    kind: .roomPlan,
                    createdAt: Date(),
                    folderName: folderName,
                    primaryPreviewFile: usdzName,
                    files: [usdzName, summaryJSONName, rawJSONName],
                    summaryText: summary.shortSummaryLine
                )
                try scanStore.saveRecord(record)
                savedRecord = record
            } catch {
                exportError = "匯出失敗：\(error.localizedDescription)"
            }
            isExporting = false
        }
    }
}

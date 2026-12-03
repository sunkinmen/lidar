import SwiftUI

struct ScanLibraryView: View {
    @ObservedObject var scanStore: ScanStore
    @State private var previewRecord: ScanRecord?
    @State private var shareRecord: ScanRecord?

    var body: some View {
        NavigationStack {
            Group {
                if scanStore.records.isEmpty {
                    ContentUnavailableView(
                        "尚無掃描紀錄",
                        systemImage: "folder.badge.questionmark",
                        description: Text("完成 RoomPlan 或 LiDAR 網格掃描並匯出後，模型與尺寸 JSON 會保存在這裡，並同步顯示在 iOS「檔案」App。")
                    )
                } else {
                    List {
                        ForEach(scanStore.records) { record in
                            recordRow(record)
                        }
                        .onDelete(perform: deleteRecords)
                    }
                    .refreshable {
                        scanStore.reload()
                    }
                }
            }
            .navigationTitle("掃描檔案庫")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        scanStore.reload()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .sheet(item: $previewRecord) { record in
                QuickLookPreview(url: record.primaryPreviewURL)
            }
            .sheet(item: $shareRecord) { record in
                ShareSheet(activityItems: record.fileURLs)
            }
        }
    }

    private func recordRow(_ record: ScanRecord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(record.kind.displayName, systemImage: record.kind.systemImage)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(record.kind.badgeColor.opacity(0.16))
                    .foregroundStyle(record.kind.badgeColor)
                    .clipShape(Capsule())

                Spacer()

                Text(record.formattedFileSize)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Text(record.name)
                .font(.headline)

            Text(record.summaryText)
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 6) {
                ForEach(record.files, id: \.self) { file in
                    let ext = URL(fileURLWithPath: file).pathExtension.uppercased()
                    Text(".\(ext)")
                        .font(.caption2.monospaced())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(.tertiarySystemFill))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                Spacer()
                Text(record.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Button {
                    previewRecord = record
                } label: {
                    Label("3D / AR 預覽", systemImage: "arkit")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button {
                    shareRecord = record
                } label: {
                    Label("分享 / 匯出", systemImage: "square.and.arrow.up")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.top, 2)
        }
        .padding(.vertical, 4)
    }

    private func deleteRecords(at offsets: IndexSet) {
        for index in offsets {
            scanStore.delete(scanStore.records[index])
        }
    }
}

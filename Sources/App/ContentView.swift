import SwiftUI

struct ContentView: View {
    @StateObject private var scanStore = ScanStore()

    var body: some View {
        TabView {
            RoomPlanTabView(scanStore: scanStore)
                .tabItem {
                    Label("RoomPlan", systemImage: "cube.transparent")
                }

            LiDARTabView(scanStore: scanStore)
                .tabItem {
                    Label("LiDAR 網格", systemImage: "point.3.connected.trianglepath.dotted")
                }

            ScanLibraryView(scanStore: scanStore)
                .tabItem {
                    Label("檔案庫", systemImage: "folder")
                }
                .badge(scanStore.records.count)

            DiagnosticsView()
                .tabItem {
                    Label("診斷", systemImage: "cpu")
                }
        }
    }
}

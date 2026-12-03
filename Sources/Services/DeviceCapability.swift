import ARKit
import AVFoundation
import Foundation
import RoomPlan
import UIKit

struct DeviceDiagnostics {
    let deviceModel: String
    let systemVersion: String
    let supportsRoomPlan: Bool
    let supportsLiDARMesh: Bool
    let supportsSceneDepth: Bool
    let cameraAuthStatus: AVAuthorizationStatus
    let bundleIdentifier: String
    let bundlePath: String
    let isLikelyRunningInContainer: Bool

    var cameraStatusText: String {
        switch cameraAuthStatus {
        case .authorized: return "已授權"
        case .notDetermined: return "尚未詢問"
        case .denied: return "已拒絕（請至系統設定開啟）"
        case .restricted: return "受系統限制"
        @unknown default: return "未知狀態"
        }
    }

    var isFullLiDARReady: Bool {
        supportsRoomPlan && supportsLiDARMesh
    }

    static func collect() -> DeviceDiagnostics {
        let bundleID = Bundle.main.bundleIdentifier ?? "unknown"
        let bundlePath = Bundle.main.bundlePath
        let isContainerized = bundlePath.localizedCaseInsensitiveContains("LiveContainer")
            || (bundleID != "com.local.lidarroom.scanner" && bundleID.localizedCaseInsensitiveContains("livecontainer"))

        return DeviceDiagnostics(
            deviceModel: UIDevice.current.model,
            systemVersion: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)",
            supportsRoomPlan: RoomCaptureSession.isSupported,
            supportsLiDARMesh: ARWorldTrackingConfiguration.supportsSceneReconstruction(.meshWithClassification),
            supportsSceneDepth: ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth),
            cameraAuthStatus: AVCaptureDevice.authorizationStatus(for: .video),
            bundleIdentifier: bundleID,
            bundlePath: bundlePath,
            isLikelyRunningInContainer: isContainerized
        )
    }
}

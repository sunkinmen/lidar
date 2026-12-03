import Foundation
import RoomPlan
import SwiftUI

@MainActor
final class RoomCaptureController: ObservableObject {
    @Published var isScanning = false
    @Published var isProcessing = false
    @Published var capturedRoom: CapturedRoom?
    @Published var errorMessage: String?

    weak var captureView: RoomCaptureView?

    func startSession() {
        guard RoomCaptureSession.isSupported else {
            errorMessage = "此裝置不支援 RoomPlan（需要配備 LiDAR 光達的 iPhone Pro / iPad Pro）。"
            return
        }
        errorMessage = nil
        capturedRoom = nil
        isProcessing = false
        isScanning = true
        var config = RoomCaptureSession.Configuration()
        config.isCoachingEnabled = true
        captureView?.captureSession.run(configuration: config)
    }

    func stopSession() {
        guard isScanning else { return }
        isScanning = false
        isProcessing = true
        captureView?.captureSession.stop()
    }

    func handleResult(_ room: CapturedRoom?, error: Error?) {
        isScanning = false
        isProcessing = false
        if let error {
            errorMessage = "掃描處理發生錯誤：\(error.localizedDescription)"
            return
        }
        capturedRoom = room
    }

    func reset() {
        captureView?.captureSession.stop()
        isScanning = false
        isProcessing = false
        capturedRoom = nil
        errorMessage = nil
    }
}

struct RoomCaptureContainer: UIViewRepresentable {
    @ObservedObject var controller: RoomCaptureController

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }

    func makeUIView(context: Context) -> RoomCaptureView {
        let view = RoomCaptureView(frame: .zero)
        view.delegate = context.coordinator
        DispatchQueue.main.async {
            controller.captureView = view
            if !controller.isScanning && controller.capturedRoom == nil {
                controller.startSession()
            }
        }
        return view
    }

    func updateUIView(_ uiView: RoomCaptureView, context: Context) {}

    static func dismantleUIView(_ uiView: RoomCaptureView, coordinator: Coordinator) {
        uiView.captureSession.stop()
    }

    final class Coordinator: NSObject, RoomCaptureViewDelegate {
        private let controller: RoomCaptureController

        init(controller: RoomCaptureController) {
            self.controller = controller
            super.init()
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) is not used for SwiftUI RoomCaptureContainer")
        }

        func encode(with coder: NSCoder) {}

        func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
            if let error {
                Task { @MainActor in
                    controller.handleResult(nil, error: error)
                }
                return false
            }
            return true
        }

        func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
            Task { @MainActor in
                controller.handleResult(processedResult, error: error)
            }
        }
    }
}

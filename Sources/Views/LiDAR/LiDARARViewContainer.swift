import ARKit
import Foundation
import RealityKit
import SwiftUI
import simd

@MainActor
final class LiDARScannerController: ObservableObject {
    @Published var showMeshOverlay = true {
        didSet { updateMeshOverlay() }
    }
    @Published var isMeasureMode = false
    @Published var stats = LiDARMeshStats(
        anchorCount: 0,
        vertexCount: 0,
        faceCount: 0,
        classificationCounts: [:]
    )
    @Published var measuredDistanceMeters: Float?
    @Published var measurementPointsCount = 0
    @Published var statusMessage: String?

    weak var arView: ARView?
    private var measurePoints: [SIMD3<Float>] = []
    private var measureAnchors: [AnchorEntity] = []
    private var lastStatsRefresh = Date.distantPast

    func startSession(reset: Bool = false) {
        guard let arView else { return }
        guard ARWorldTrackingConfiguration.supportsSceneReconstruction(.meshWithClassification) else {
            statusMessage = "此裝置不支援 LiDAR 場景網格重建。"
            return
        }

        let config = ARWorldTrackingConfiguration()
        config.sceneReconstruction = .meshWithClassification
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
            config.frameSemantics.insert(.sceneDepth)
        }
        config.planeDetection = [.horizontal, .vertical]

        if reset {
            clearMeasurements()
            arView.session.run(config, options: [.resetTracking, .removeExistingAnchors])
            stats = LiDARMeshStats(anchorCount: 0, vertexCount: 0, faceCount: 0, classificationCounts: [:])
        } else {
            arView.session.run(config)
        }
        updateMeshOverlay()
        statusMessage = nil
    }

    func pauseSession() {
        arView?.session.pause()
    }

    func updateMeshOverlay() {
        guard let arView else { return }
        if showMeshOverlay {
            arView.debugOptions.insert(.showSceneUnderstanding)
        } else {
            arView.debugOptions.remove(.showSceneUnderstanding)
        }
    }

    func refreshStatsThrottled(force: Bool = false) {
        let now = Date()
        guard force || now.timeIntervalSince(lastStatsRefresh) >= 0.6 else { return }
        lastStatsRefresh = now

        let anchors = currentMeshAnchors()
        var vertices = 0
        var faces = 0
        for anchor in anchors {
            vertices += anchor.geometry.vertices.count
            faces += anchor.geometry.faces.count
        }
        stats = LiDARMeshStats(
            anchorCount: anchors.count,
            vertexCount: vertices,
            faceCount: faces,
            classificationCounts: stats.classificationCounts
        )
    }

    func currentMeshAnchors() -> [ARMeshAnchor] {
        guard let frame = arView?.session.currentFrame else { return [] }
        return frame.anchors.compactMap { $0 as? ARMeshAnchor }
    }

    func handleTap(at point: CGPoint) {
        guard isMeasureMode, let arView else { return }

        guard let result = arView.raycast(from: point, allowing: .estimatedPlane, alignment: .any).first else {
            statusMessage = "未偵測到表面，請對準已掃描的物體或牆面再點擊。"
            return
        }
        statusMessage = nil

        let worldPos = SIMD3<Float>(
            result.worldTransform.columns.3.x,
            result.worldTransform.columns.3.y,
            result.worldTransform.columns.3.z
        )

        if measurePoints.count >= 2 {
            clearMeasurements()
        }

        measurePoints.append(worldPos)
        measurementPointsCount = measurePoints.count
        addPointMarker(at: worldPos, in: arView)

        if measurePoints.count == 2 {
            let p1 = measurePoints[0]
            let p2 = measurePoints[1]
            let dist = simd_distance(p1, p2)
            measuredDistanceMeters = dist
            addLineSegment(from: p1, to: p2, in: arView)
        }
    }

    func clearMeasurements() {
        guard let arView else {
            measurePoints.removeAll()
            measureAnchors.removeAll()
            measurementPointsCount = 0
            measuredDistanceMeters = nil
            return
        }
        for anchor in measureAnchors {
            arView.scene.removeAnchor(anchor)
        }
        measureAnchors.removeAll()
        measurePoints.removeAll()
        measurementPointsCount = 0
        measuredDistanceMeters = nil
    }

    private func addPointMarker(at position: SIMD3<Float>, in arView: ARView) {
        let sphere = ModelEntity(
            mesh: .generateSphere(radius: 0.012),
            materials: [SimpleMaterial(color: .systemCyan, isMetallic: false)]
        )
        let anchor = AnchorEntity(world: position)
        anchor.addChild(sphere)
        arView.scene.addAnchor(anchor)
        measureAnchors.append(anchor)
    }

    private func addLineSegment(from start: SIMD3<Float>, to end: SIMD3<Float>, in arView: ARView) {
        let vector = end - start
        let length = simd_length(vector)
        guard length > 0.001 else { return }

        let mid = (start + end) * 0.5
        // Use generateBox (iOS 13+) instead of generateCylinder (iOS 18+ only)
        let lineEntity = ModelEntity(
            mesh: .generateBox(size: SIMD3<Float>(0.005, length, 0.005)),
            materials: [SimpleMaterial(color: .systemYellow, isMetallic: false)]
        )
        let direction = simd_normalize(vector)
        lineEntity.orientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: direction)

        let anchor = AnchorEntity(world: mid)
        anchor.addChild(lineEntity)
        arView.scene.addAnchor(anchor)
        measureAnchors.append(anchor)
    }
}

struct LiDARARViewContainer: UIViewRepresentable {
    @ObservedObject var controller: LiDARScannerController

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero)
        arView.automaticallyConfigureSession = false
        arView.environment.sceneUnderstanding.options.insert(.occlusion)
        arView.session.delegate = context.coordinator

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.onTap(_:)))
        arView.addGestureRecognizer(tap)

        DispatchQueue.main.async {
            controller.arView = arView
            controller.startSession(reset: false)
        }
        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {}

    static func dismantleUIView(_ uiView: ARView, coordinator: Coordinator) {
        uiView.session.pause()
    }

    final class Coordinator: NSObject, ARSessionDelegate {
        private let controller: LiDARScannerController

        init(controller: LiDARScannerController) {
            self.controller = controller
            super.init()
        }

        @objc func onTap(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view else { return }
            let location = gesture.location(in: view)
            Task { @MainActor in
                controller.handleTap(at: location)
            }
        }

        func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
            if anchors.contains(where: { $0 is ARMeshAnchor }) {
                Task { @MainActor in
                    controller.refreshStatsThrottled()
                }
            }
        }

        func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
            if anchors.contains(where: { $0 is ARMeshAnchor }) {
                Task { @MainActor in
                    controller.refreshStatsThrottled()
                }
            }
        }

        func session(_ session: ARSession, didFailWithError error: Error) {
            Task { @MainActor in
                controller.statusMessage = "ARKit 錯誤：\(error.localizedDescription)"
            }
        }
    }
}

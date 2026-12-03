import ARKit
import Foundation
import MetalKit
import ModelIO
import SceneKit
import SceneKit.ModelIO
import simd

struct LiDARMeshStats: Codable {
    let anchorCount: Int
    let vertexCount: Int
    let faceCount: Int
    let classificationCounts: [String: Int]

    var summaryLine: String {
        "網格區塊 \(anchorCount)・頂點 \(vertexCount)・三角面 \(faceCount)"
    }
}

enum LiDARExportError: LocalizedError {
    case noMeshAnchors
    case metalDeviceUnavailable
    case exportFailed(String)

    var errorDescription: String? {
        switch self {
        case .noMeshAnchors:
            return "目前尚未掃描到任何 LiDAR 網格資料，請先緩慢移動鏡頭掃描周圍環境。"
        case .metalDeviceUnavailable:
            return "無法初始化 Metal GPU 裝置。"
        case .exportFailed(let reason):
            return "匯出失敗：\(reason)"
        }
    }
}

enum LiDARMeshExporter {

    static func computeStats(from anchors: [ARMeshAnchor]) -> LiDARMeshStats {
        var totalVertices = 0
        var totalFaces = 0
        var classCounts: [String: Int] = [:]

        for anchor in anchors {
            let geometry = anchor.geometry
            totalVertices += geometry.vertices.count
            totalFaces += geometry.faces.count

            if let classification = geometry.classification {
                let ptr = classification.buffer.contents()
                for i in 0..<classification.count {
                    let raw = ptr.advanced(by: classification.offset + classification.stride * i)
                        .assumingMemoryBound(to: UInt8.self).pointee
                    let cls = ARMeshClassification(rawValue: Int(raw)) ?? .none
                    let name = classificationName(cls)
                    classCounts[name, default: 0] += 1
                }
            }
        }

        return LiDARMeshStats(
            anchorCount: anchors.count,
            vertexCount: totalVertices,
            faceCount: totalFaces,
            classificationCounts: classCounts
        )
    }

    /// Exports world-space aligned OBJ grouped by ARMeshClassification for Blender / MeshLab / CloudCompare.
    static func exportOBJ(anchors: [ARMeshAnchor], to destinationURL: URL) throws {
        guard !anchors.isEmpty else { throw LiDARExportError.noMeshAnchors }

        var output = String()
        output.reserveCapacity(anchors.count * 32_768)
        output += "# Exported by LiDAR RoomPlan Scanner (iPhone Pro LiDAR)\n"
        output += "# Coordinate System: ARKit World Space (meters, Y-up)\n\n"

        var vertexOffset = 1 // OBJ indices are 1-based

        for (anchorIndex, anchor) in anchors.enumerated() {
            let geometry = anchor.geometry
            let transform = anchor.transform
            let vertices = geometry.vertices
            let normals = geometry.normals
            let faces = geometry.faces
            let classification = geometry.classification

            output += "o mesh_anchor_\(anchorIndex)\n"

            // Write world-space vertices
            let vBase = vertices.buffer.contents()
            for i in 0..<vertices.count {
                let localPos = vBase.advanced(by: vertices.offset + vertices.stride * i)
                    .assumingMemoryBound(to: SIMD3<Float>.self).pointee
                let worldPos = transform * SIMD4<Float>(localPos.x, localPos.y, localPos.z, 1.0)
                output += String(format: "v %.5f %.5f %.5f\n", worldPos.x, worldPos.y, worldPos.z)
            }

            // Write world-space normals
            let nBase = normals.buffer.contents()
            let normalMatrix = simd_float3x3(
                SIMD3<Float>(transform.columns.0.x, transform.columns.0.y, transform.columns.0.z),
                SIMD3<Float>(transform.columns.1.x, transform.columns.1.y, transform.columns.1.z),
                SIMD3<Float>(transform.columns.2.x, transform.columns.2.y, transform.columns.2.z)
            )
            for i in 0..<normals.count {
                let localN = nBase.advanced(by: normals.offset + normals.stride * i)
                    .assumingMemoryBound(to: SIMD3<Float>.self).pointee
                let worldN = simd_normalize(normalMatrix * localN)
                if worldN.x.isFinite && worldN.y.isFinite && worldN.z.isFinite {
                    output += String(format: "vn %.4f %.4f %.4f\n", worldN.x, worldN.y, worldN.z)
                } else {
                    output += "vn 0 1 0\n"
                }
            }

            // Write faces grouped by classification
            let fBase = faces.buffer.contents()
            let indicesPerFace = faces.indexCountPerPrimitive
            let bytesPerIndex = faces.bytesPerIndex
            var currentGroup = ""

            for faceIdx in 0..<faces.count {
                let groupName: String
                if let clsSource = classification, faceIdx < clsSource.count {
                    let raw = clsSource.buffer.contents()
                        .advanced(by: clsSource.offset + clsSource.stride * faceIdx)
                        .assumingMemoryBound(to: UInt8.self).pointee
                    let cls = ARMeshClassification(rawValue: Int(raw)) ?? .none
                    groupName = classificationOBJGroup(cls)
                } else {
                    groupName = "unclassified"
                }

                if groupName != currentGroup {
                    output += "g \(groupName)\n"
                    currentGroup = groupName
                }

                var faceIndices: [Int] = []
                faceIndices.reserveCapacity(indicesPerFace)

                for corner in 0..<indicesPerFace {
                    let byteOffset = (faceIdx * indicesPerFace + corner) * bytesPerIndex
                    let localIdx: Int
                    if bytesPerIndex == 4 {
                        localIdx = Int(fBase.advanced(by: byteOffset).assumingMemoryBound(to: UInt32.self).pointee)
                    } else {
                        localIdx = Int(fBase.advanced(by: byteOffset).assumingMemoryBound(to: UInt16.self).pointee)
                    }
                    faceIndices.append(localIdx + vertexOffset)
                }

                if faceIndices.count == 3 {
                    let a = faceIndices[0]
                    let b = faceIndices[1]
                    let c = faceIndices[2]
                    output += "f \(a)//\(a) \(b)//\(b) \(c)//\(c)\n"
                }
            }

            vertexOffset += vertices.count
        }

        try output.write(to: destinationURL, atomically: true, encoding: .utf8)
    }

    /// Exports world-space USDZ using ModelIO so iOS QuickLook can preview & place in AR.
    static func exportUSDZ(anchors: [ARMeshAnchor], to destinationURL: URL) throws {
        guard !anchors.isEmpty else { throw LiDARExportError.noMeshAnchors }
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw LiDARExportError.metalDeviceUnavailable
        }

        let allocator = MTKMeshBufferAllocator(device: device)
        let asset = MDLAsset(bufferAllocator: allocator)

        for anchor in anchors {
            let geometry = anchor.geometry
            let transform = anchor.transform
            let vertices = geometry.vertices
            let faces = geometry.faces

            guard vertices.count > 0, faces.count > 0 else { continue }

            // Pre-transform vertices to world space
            var worldVertices = [SIMD3<Float>]()
            worldVertices.reserveCapacity(vertices.count)
            let vBase = vertices.buffer.contents()
            for i in 0..<vertices.count {
                let localPos = vBase.advanced(by: vertices.offset + vertices.stride * i)
                    .assumingMemoryBound(to: SIMD3<Float>.self).pointee
                let worldPos = transform * SIMD4<Float>(localPos.x, localPos.y, localPos.z, 1.0)
                worldVertices.append(SIMD3<Float>(worldPos.x, worldPos.y, worldPos.z))
            }

            let vertexData = worldVertices.withUnsafeBytes { Data($0) }
            let vertexBuffer = allocator.newBuffer(with: vertexData, type: .vertex)

            let indexCount = faces.count * faces.indexCountPerPrimitive
            let indexDataLength = indexCount * faces.bytesPerIndex
            let indexData = Data(bytes: faces.buffer.contents(), count: indexDataLength)
            let indexBuffer = allocator.newBuffer(with: indexData, type: .index)

            let indexType: MDLIndexBitDepth = (faces.bytesPerIndex == 4) ? .uInt32 : .uInt16

            let scattering = MDLScatteringFunction()
            let material = MDLMaterial(name: "LiDARMeshMaterial", scatteringFunction: scattering)
            material.setProperty(MDLMaterialProperty(
                name: "baseColor",
                semantic: .baseColor,
                float3: SIMD3<Float>(0.22, 0.72, 0.88)
            ))
            material.setProperty(MDLMaterialProperty(
                name: "roughness",
                semantic: .roughness,
                float: 0.7
            ))

            let submesh = MDLSubmesh(
                indexBuffer: indexBuffer,
                indexCount: indexCount,
                indexType: indexType,
                geometryType: .triangles,
                material: material
            )

            let descriptor = MDLVertexDescriptor()
            descriptor.attributes[0] = MDLVertexAttribute(
                name: MDLVertexAttributePosition,
                format: .float3,
                offset: 0,
                bufferIndex: 0
            )
            descriptor.layouts[0] = MDLVertexBufferLayout(stride: MemoryLayout<SIMD3<Float>>.stride)

            let mdlMesh = MDLMesh(
                vertexBuffer: vertexBuffer,
                vertexCount: worldVertices.count,
                descriptor: descriptor,
                submeshes: [submesh]
            )
            mdlMesh.addNormals(withAttributeNamed: MDLVertexAttributeNormal, creaseThreshold: 0.5)
            asset.add(mdlMesh)
        }

        // Wrap MDLAsset in SCNScene because ModelIO cannot export .usdz directly on iOS,
        // whereas SceneKit natively writes .usdz archives for QuickLook & AR preview.
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            try FileManager.default.removeItem(at: destinationURL)
        }
        let scene = SCNScene(mdlAsset: asset)
        let success = scene.write(to: destinationURL, options: nil, delegate: nil, progressHandler: nil)
        guard success else {
            throw LiDARExportError.exportFailed("SceneKit 寫入 USDZ 失敗")
        }
    }

    static func classificationName(_ classification: ARMeshClassification) -> String {
        switch classification {
        case .wall: return "牆面"
        case .floor: return "地板"
        case .ceiling: return "天花板"
        case .table: return "桌面"
        case .seat: return "座椅"
        case .window: return "窗戶"
        case .door: return "門"
        case .none: return "未分類"
        @unknown default: return "其他"
        }
    }

    private static func classificationOBJGroup(_ classification: ARMeshClassification) -> String {
        switch classification {
        case .wall: return "wall"
        case .floor: return "floor"
        case .ceiling: return "ceiling"
        case .table: return "table"
        case .seat: return "seat"
        case .window: return "window"
        case .door: return "door"
        case .none: return "unclassified"
        @unknown default: return "other"
        }
    }
}

import Foundation
import RoomPlan
import simd

struct RoomObjectItem: Identifiable, Codable {
    let id: UUID
    let categoryKey: String
    let localizedCategory: String
    let widthMeters: Float
    let heightMeters: Float
    let depthMeters: Float
    let confidence: String

    var dimensionsText: String {
        String(format: "%.2f × %.2f × %.2f m", widthMeters, depthMeters, heightMeters)
    }
}

struct FloorPlanSegment: Identifiable {
    enum Kind {
        case wall
        case door
        case window
        case opening
    }

    let id: UUID
    let kind: Kind
    let start: SIMD2<Float>
    let end: SIMD2<Float>
    let lengthMeters: Float
}

struct FloorPlanObjectBox: Identifiable {
    let id: UUID
    let label: String
    let corners: [SIMD2<Float>]
    let center: SIMD2<Float>
}

struct FloorPlanGeometry {
    let segments: [FloorPlanSegment]
    let objects: [FloorPlanObjectBox]
    let minPoint: SIMD2<Float>
    let maxPoint: SIMD2<Float>

    var widthMeters: Float { max(maxPoint.x - minPoint.x, 0.5) }
    var depthMeters: Float { max(maxPoint.y - minPoint.y, 0.5) }
    var isEmpty: Bool { segments.isEmpty && objects.isEmpty }
}

struct RoomSummary: Codable {
    let wallCount: Int
    let doorCount: Int
    let windowCount: Int
    let openingCount: Int
    let floorCount: Int
    let objectCount: Int
    let totalWallLengthMeters: Float
    let estimatedFloorAreaSqMeters: Float
    let estimatedFloorAreaPing: Float
    let boundingWidthMeters: Float
    let boundingDepthMeters: Float
    let objects: [RoomObjectItem]

    var shortSummaryLine: String {
        String(
            format: "牆 %d・門 %d・窗 %d・物件 %d・約 %.1f m² (%.1f 坪)",
            wallCount, doorCount, windowCount, objectCount,
            estimatedFloorAreaSqMeters, estimatedFloorAreaPing
        )
    }

    static func analyze(_ room: CapturedRoom) -> (summary: RoomSummary, floorPlan: FloorPlanGeometry) {
        var segments: [FloorPlanSegment] = []
        var allPoints: [SIMD2<Float>] = []

        func appendSurface(_ surface: CapturedRoom.Surface, kind: FloorPlanSegment.Kind) {
            let center3 = SIMD3<Float>(
                surface.transform.columns.3.x,
                surface.transform.columns.3.y,
                surface.transform.columns.3.z
            )
            let axisX3 = SIMD3<Float>(
                surface.transform.columns.0.x,
                surface.transform.columns.0.y,
                surface.transform.columns.0.z
            )
            let centerXZ = SIMD2<Float>(center3.x, center3.z)
            var dirXZ = SIMD2<Float>(axisX3.x, axisX3.z)
            let dirLen = simd_length(dirXZ)
            if dirLen > 1e-4 {
                dirXZ /= dirLen
            } else {
                dirXZ = SIMD2<Float>(1, 0)
            }
            let halfLength = surface.dimensions.x * 0.5
            let start = centerXZ - dirXZ * halfLength
            let end = centerXZ + dirXZ * halfLength
            segments.append(FloorPlanSegment(
                id: surface.identifier,
                kind: kind,
                start: start,
                end: end,
                lengthMeters: surface.dimensions.x
            ))
            allPoints.append(start)
            allPoints.append(end)
        }

        room.walls.forEach { appendSurface($0, kind: .wall) }
        room.doors.forEach { appendSurface($0, kind: .door) }
        room.windows.forEach { appendSurface($0, kind: .window) }
        room.openings.forEach { appendSurface($0, kind: .opening) }

        var objectBoxes: [FloorPlanObjectBox] = []
        var objectItems: [RoomObjectItem] = []

        for obj in room.objects {
            let label = localizedObjectName(obj.category)
            objectItems.append(RoomObjectItem(
                id: obj.identifier,
                categoryKey: String(describing: obj.category),
                localizedCategory: label,
                widthMeters: obj.dimensions.x,
                heightMeters: obj.dimensions.y,
                depthMeters: obj.dimensions.z,
                confidence: confidenceLabel(obj.confidence)
            ))

            let centerXZ = SIMD2<Float>(obj.transform.columns.3.x, obj.transform.columns.3.z)
            var axisX = SIMD2<Float>(obj.transform.columns.0.x, obj.transform.columns.0.z)
            var axisZ = SIMD2<Float>(obj.transform.columns.2.x, obj.transform.columns.2.z)
            if simd_length(axisX) > 1e-4 { axisX = simd_normalize(axisX) } else { axisX = SIMD2<Float>(1, 0) }
            if simd_length(axisZ) > 1e-4 { axisZ = simd_normalize(axisZ) } else { axisZ = SIMD2<Float>(0, 1) }

            let hx = axisX * (obj.dimensions.x * 0.5)
            let hz = axisZ * (obj.dimensions.z * 0.5)
            let corners = [
                centerXZ - hx - hz,
                centerXZ + hx - hz,
                centerXZ + hx + hz,
                centerXZ - hx + hz
            ]
            allPoints.append(contentsOf: corners)
            objectBoxes.append(FloorPlanObjectBox(
                id: obj.identifier,
                label: label,
                corners: corners,
                center: centerXZ
            ))
        }

        let minX = allPoints.map(\.x).min() ?? 0
        let maxX = allPoints.map(\.x).max() ?? 0
        let minZ = allPoints.map(\.y).min() ?? 0
        let maxZ = allPoints.map(\.y).max() ?? 0
        let boundingWidth = max(maxX - minX, 0)
        let boundingDepth = max(maxZ - minZ, 0)

        let totalWallLength = room.walls.reduce(Float(0)) { $0 + $1.dimensions.x }

        // Estimate floor area from RoomPlan floor surfaces if available; otherwise bounding box fallback.
        let floorAreaFromFloors = room.floors.reduce(Float(0)) { acc, floor in
            acc + (floor.dimensions.x * floor.dimensions.y)
        }
        let estimatedArea = floorAreaFromFloors > 0.1
            ? floorAreaFromFloors
            : (boundingWidth * boundingDepth)
        let estimatedPing = estimatedArea * 0.3025

        let summary = RoomSummary(
            wallCount: room.walls.count,
            doorCount: room.doors.count,
            windowCount: room.windows.count,
            openingCount: room.openings.count,
            floorCount: room.floors.count,
            objectCount: room.objects.count,
            totalWallLengthMeters: totalWallLength,
            estimatedFloorAreaSqMeters: estimatedArea,
            estimatedFloorAreaPing: estimatedPing,
            boundingWidthMeters: boundingWidth,
            boundingDepthMeters: boundingDepth,
            objects: objectItems.sorted { $0.localizedCategory < $1.localizedCategory }
        )

        let floorPlan = FloorPlanGeometry(
            segments: segments,
            objects: objectBoxes,
            minPoint: SIMD2<Float>(minX, minZ),
            maxPoint: SIMD2<Float>(maxX, maxZ)
        )

        return (summary, floorPlan)
    }

    private static func confidenceLabel(_ confidence: CapturedRoom.Confidence) -> String {
        switch confidence {
        case .high: return "高"
        case .medium: return "中"
        case .low: return "低"
        @unknown default: return "未知"
        }
    }

    static func localizedObjectName(_ category: CapturedRoom.Object.Category) -> String {
        switch category {
        case .storage: return "收納櫃"
        case .refrigerator: return "冰箱"
        case .stove: return "爐具"
        case .bed: return "床"
        case .sink: return "洗手台"
        case .washerDryer: return "洗烘衣機"
        case .toilet: return "馬桶"
        case .bathtub: return "浴缸"
        case .oven: return "烤箱"
        case .dishwasher: return "洗碗機"
        case .table: return "桌子"
        case .sofa: return "沙發"
        case .chair: return "椅子"
        case .fireplace: return "壁爐"
        case .television: return "電視"
        case .stairs: return "樓梯"
        @unknown default: return "其他物件"
        }
    }
}

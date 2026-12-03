import SwiftUI
import simd

struct FloorPlan2DView: View {
    let geometry: FloorPlanGeometry

    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var showDimensionLabels = true
    @State private var showObjectLabels = true

    var body: some View {
        VStack(spacing: 10) {
            if geometry.isEmpty {
                ContentUnavailableView(
                    "無平面圖幾何資料",
                    systemImage: "square.dashed",
                    description: Text("此掃描未偵測到足夠的牆面或物件資訊。")
                )
            } else {
                ZStack(alignment: .bottomLeading) {
                    Canvas { context, size in
                        drawFloorPlan(in: &context, size: size)
                    }
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .gesture(
                        MagnificationGesture()
                            .onChanged { value in
                                scale = min(max(lastScale * value, 0.6), 4.0)
                            }
                            .onEnded { _ in
                                lastScale = scale
                            }
                    )
                    .simultaneousGesture(
                        DragGesture()
                            .onChanged { value in
                                offset = CGSize(
                                    width: lastOffset.width + value.translation.width,
                                    height: lastOffset.height + value.translation.height
                                )
                            }
                            .onEnded { _ in
                                lastOffset = offset
                            }
                    )

                    legendBar
                        .padding(10)
                }
                .frame(minHeight: 280, maxHeight: 380)

                HStack(spacing: 12) {
                    Toggle("牆長標註", isOn: $showDimensionLabels)
                        .toggleStyle(.button)
                        .font(.caption)

                    Toggle("物件名稱", isOn: $showObjectLabels)
                        .toggleStyle(.button)
                        .font(.caption)

                    Spacer()

                    Button("重設視角") {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            scale = 1.0
                            lastScale = 1.0
                            offset = .zero
                            lastOffset = .zero
                        }
                    }
                    .font(.caption)
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private var legendBar: some View {
        HStack(spacing: 10) {
            legendItem(color: .primary, text: "牆面")
            legendItem(color: .orange, text: "門")
            legendItem(color: .cyan, text: "窗")
            legendItem(color: .blue.opacity(0.6), text: "物件")
        }
        .font(.caption2)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial)
        .clipShape(Capsule())
    }

    private func legendItem(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text)
        }
    }

    private func drawFloorPlan(in context: inout GraphicsContext, size: CGSize) {
        let padding: CGFloat = 34
        let usableWidth = max(size.width - padding * 2, 10)
        let usableHeight = max(size.height - padding * 2, 10)

        let baseScaleX = usableWidth / CGFloat(geometry.widthMeters)
        let baseScaleY = usableHeight / CGFloat(geometry.depthMeters)
        let pixelsPerMeter = min(baseScaleX, baseScaleY) * scale

        let worldCenter = SIMD2<Float>(
            (geometry.minPoint.x + geometry.maxPoint.x) * 0.5,
            (geometry.minPoint.y + geometry.maxPoint.y) * 0.5
        )

        func toScreen(_ pt: SIMD2<Float>) -> CGPoint {
            let dx = CGFloat(pt.x - worldCenter.x) * pixelsPerMeter
            let dy = CGFloat(pt.y - worldCenter.y) * pixelsPerMeter
            return CGPoint(
                x: size.width * 0.5 + dx + offset.width,
                y: size.height * 0.5 + dy + offset.height
            )
        }

        // Draw subtle 1m background grid
        let gridStep = max(pixelsPerMeter, 18)
        var gridPath = Path()
        var gx = (size.width * 0.5 + offset.width).truncatingRemainder(dividingBy: gridStep)
        while gx < size.width {
            gridPath.move(to: CGPoint(x: gx, y: 0))
            gridPath.addLine(to: CGPoint(x: gx, y: size.height))
            gx += gridStep
        }
        var gy = (size.height * 0.5 + offset.height).truncatingRemainder(dividingBy: gridStep)
        while gy < size.height {
            gridPath.move(to: CGPoint(x: 0, y: gy))
            gridPath.addLine(to: CGPoint(x: size.width, y: gy))
            gy += gridStep
        }
        context.stroke(gridPath, with: .color(.gray.opacity(0.14)), lineWidth: 0.75)

        // Draw objects first
        for obj in geometry.objects {
            guard obj.corners.count == 4 else { continue }
            var path = Path()
            let screenCorners = obj.corners.map(toScreen)
            path.move(to: screenCorners[0])
            for pt in screenCorners.dropFirst() {
                path.addLine(to: pt)
            }
            path.closeSubpath()

            context.fill(path, with: .color(.blue.opacity(0.18)))
            context.stroke(path, with: .color(.blue.opacity(0.7)), lineWidth: 1.5)

            if showObjectLabels {
                let centerPt = toScreen(obj.center)
                context.draw(
                    Text(obj.label).font(.system(size: 10, weight: .medium)).foregroundColor(.blue),
                    at: centerPt
                )
            }
        }

        // Draw walls, openings, doors, windows
        for seg in geometry.segments {
            let p1 = toScreen(seg.start)
            let p2 = toScreen(seg.end)
            var path = Path()
            path.move(to: p1)
            path.addLine(to: p2)

            switch seg.kind {
            case .wall:
                context.stroke(
                    path,
                    with: .color(.primary),
                    style: StrokeStyle(lineWidth: 4.5, lineCap: .round)
                )
                if showDimensionLabels && seg.lengthMeters >= 0.45 {
                    let mid = CGPoint(x: (p1.x + p2.x) * 0.5, y: (p1.y + p2.y) * 0.5 - 10)
                    let text = String(format: "%.2fm", seg.lengthMeters)
                    context.draw(
                        Text(text).font(.system(size: 9, weight: .semibold)).foregroundColor(.secondary),
                        at: mid
                    )
                }
            case .door:
                context.stroke(
                    path,
                    with: .color(.orange),
                    style: StrokeStyle(lineWidth: 4.0, lineCap: .round)
                )
            case .window:
                context.stroke(
                    path,
                    with: .color(.cyan),
                    style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                )
            case .opening:
                context.stroke(
                    path,
                    with: .color(.gray),
                    style: StrokeStyle(lineWidth: 2.5, dash: [4, 4])
                )
            }
        }
    }
}

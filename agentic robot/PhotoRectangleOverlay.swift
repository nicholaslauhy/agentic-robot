import SwiftUI

enum PhotoRectangleCorner: String, CaseIterable, Identifiable {
    case topLeft, topRight, bottomLeft, bottomRight

    var id: Self { self }
    var isLeft: Bool { self == .topLeft || self == .bottomLeft }
    var isTop: Bool { self == .topLeft || self == .topRight }
    var title: String { (isTop ? "Top" : "Bottom") + (isLeft ? " left" : " right") + " corner" }

    func point(in rect: CGRect) -> CGPoint {
        CGPoint(x: isLeft ? rect.minX : rect.maxX, y: isTop ? rect.minY : rect.maxY)
    }
}

enum PhotoRectangleGeometry {
    static func move(_ box: CGRect, by offset: CGSize) -> CGRect {
        CGRect(x: clamp(box.minX + offset.width, from: 0, to: 1 - box.width),
               y: clamp(box.minY + offset.height, from: 0, to: 1 - box.height),
               width: box.width, height: box.height)
    }

    static func resize(_ box: CGRect, corner: PhotoRectangleCorner, by offset: CGSize,
                       minimumSize: CGSize) -> CGRect {
        let width = min(minimumSize.width, box.width)
        let height = min(minimumSize.height, box.height)
        let left = corner.isLeft ? clamp(box.minX + offset.width, from: 0, to: box.maxX - width) : box.minX
        let right = corner.isLeft ? box.maxX : clamp(box.maxX + offset.width, from: box.minX + width, to: 1)
        let top = corner.isTop ? clamp(box.minY + offset.height, from: 0, to: box.maxY - height) : box.minY
        let bottom = corner.isTop ? box.maxY : clamp(box.maxY + offset.height, from: box.minY + height, to: 1)
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    static func clamp(_ value: CGFloat, from minimum: CGFloat, to maximum: CGFloat) -> CGFloat {
        min(max(value, minimum), maximum)
    }
}

/// Draws and adjusts a single normalized rectangle over a photo. Reference boxes remain read-only.
struct BoundingBoxOverlayView: View {
    static let adjustmentHint = "Tap the box to show its handles. Drag a corner to resize or drag the box to move it. Swipe beside the photo to scroll."

    let image: UIImage
    @Binding var normalizedBBox: CGRect?
    let accentColor: Color
    var isInteractive: Bool
    var referenceBoxes: [DamageReferenceBox] = []
    var shadesOutsideBox = false

    var body: some View {
        GeometryReader { geometry in
            let imageRect = fittedImageRect(in: geometry.size)

            ZStack(alignment: .topLeading) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: imageRect.width, height: imageRect.height)
                    .position(x: imageRect.midX, y: imageRect.midY)
                    .allowsHitTesting(false)

                PhotoRectangleInteractionLayer(
                    normalizedBBox: $normalizedBBox, accentColor: accentColor,
                    isInteractive: isInteractive, referenceBoxes: referenceBoxes,
                    shadesOutsideBox: shadesOutsideBox, imageRect: imageRect, canvasSize: geometry.size,
                    minimumSize: CGSize(width: 1 / max(1, image.size.width), height: 1 / max(1, image.size.height))
                )
            }
        }
        .aspectRatio(image.size, contentMode: .fit)
    }

    private func fittedImageRect(in size: CGSize) -> CGRect {
        // Side gutters remain outside the draw gesture throughout the editor.
        let inset = isInteractive ? min(24, min(size.width, size.height) / 5) : 0
        let width = max(1, size.width - 2 * inset)
        let height = max(1, size.height - 2 * inset)
        let scale = min(width / image.size.width, height / image.size.height)
        let drawnImage = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        return CGRect(x: (size.width - drawnImage.width) / 2, y: (size.height - drawnImage.height) / 2,
                      width: drawnImage.width, height: drawnImage.height)
    }
}

private struct PhotoRectangleInteractionLayer: View {
    private enum DragOperation {
        case draw, move, resize
    }

    private struct DragPreview: Equatable {
        let bounds: CGRect?
        let operation: DragOperation
    }

    @Binding var normalizedBBox: CGRect?
    let accentColor: Color
    let isInteractive: Bool
    let referenceBoxes: [DamageReferenceBox]
    let shadesOutsideBox: Bool
    let imageRect: CGRect
    let canvasSize: CGSize
    let minimumSize: CGSize

    @Namespace private var canvasSpace
    @State private var boxSelected = false
    @GestureState private var dragPreview: DragPreview?

    var body: some View {
        let boxOnScreen = (dragPreview?.bounds ?? normalizedBBox).map(screenRect)

        // Keep the photo and persisted crop preview out of the per-frame drag updates.
        ZStack(alignment: .topLeading) {
            if isInteractive && normalizedBBox == nil {
                hitArea(imageRect).gesture(drawGesture)
            } else if isInteractive && boxSelected {
                hitArea(imageRect).onTapGesture { boxSelected = false }
            }

            if shadesOutsideBox, let boxOnScreen {
                Path { path in
                    path.addRect(imageRect)
                    path.addRect(boxOnScreen)
                }
                .fill(.black.opacity(0.28), style: FillStyle(eoFill: true))
                .allowsHitTesting(false)
            }

            ForEach(referenceBoxes) { box in
                let rect = screenRect(box.bounds)
                let outline = StrokeStyle(lineWidth: 2, dash: [6, 4])
                Rectangle()
                    .strokeBorder(.white, style: StrokeStyle(lineWidth: 4, dash: [6, 4]))
                    .overlay { Rectangle().strokeBorder(box.color, style: outline) }
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            if let boxOnScreen {
                Rectangle()
                    .strokeBorder(accentColor, lineWidth: 2.5)
                    .frame(width: boxOnScreen.width, height: boxOnScreen.height)
                    .offset(x: boxOnScreen.minX, y: boxOnScreen.minY)
                    .allowsHitTesting(false)

                if isInteractive, let savedBox = normalizedBBox {
                    if boxSelected {
                        selectionControls(for: savedBox, displayed: boxOnScreen)
                    } else {
                        Button {
                            boxSelected = true
                        } label: {
                            Color.clear
                                .frame(width: max(44, boxOnScreen.width), height: max(44, boxOnScreen.height))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .position(x: boxOnScreen.midX, y: boxOnScreen.midY)
                        .accessibilityLabel("Adjust box")
                        .accessibilityIdentifier("rectangle-edit-target")
                    }
                }
            }
        }
        .frame(width: canvasSize.width, height: canvasSize.height, alignment: .topLeading)
        .coordinateSpace(name: canvasSpace)
        .transaction {
            $0.animation = nil
            $0.disablesAnimations = true
        }
        .onChange(of: normalizedBBox) { _, box in
            if box == nil { boxSelected = false }
        }
    }

    private func selectionControls(for savedBox: CGRect, displayed rect: CGRect) -> some View {
        let horizontal = handleRange(rect.minX, rect.maxX, limit: canvasSize.width)
        let vertical = handleRange(rect.minY, rect.maxY, limit: canvasSize.height)
        let handleRect = CGRect(x: horizontal.lowerBound, y: vertical.lowerBound,
                                width: horizontal.upperBound - horizontal.lowerBound,
                                height: vertical.upperBound - vertical.lowerBound)
        let compact = rect.width < 44 || rect.height < 44
        let isMoving = dragPreview?.operation == .move
        let isResizing = dragPreview?.operation == .resize
        return ZStack(alignment: .topLeading) {
            ZStack {
                Color.clear
                if compact && !isResizing {
                    Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(accentColor)
                        .padding(5)
                        .background(.white, in: Circle())
                }
            }
            .frame(width: max(44, rect.width), height: max(44, rect.height))
            .contentShape(Rectangle())
            .highPriorityGesture(editGesture(.move) { PhotoRectangleGeometry.move(savedBox, by: $0) })
            .position(x: compact ? handleRect.midX : rect.midX, y: compact ? handleRect.midY : rect.midY)
            .accessibilityElement()
            .accessibilityLabel("Move box")
            .accessibilityIdentifier("rectangle-move-target")

            ForEach(PhotoRectangleCorner.allCases) { corner in
                let center = corner.point(in: handleRect)
                Path { path in
                    path.move(to: corner.point(in: rect))
                    path.addLine(to: center)
                }
                .stroke(accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                .opacity(isMoving ? 0 : 1)
                .allowsHitTesting(false)

                Circle()
                    .fill(.white)
                    .overlay { Circle().strokeBorder(accentColor, lineWidth: 2.5) }
                    .opacity(isMoving ? 0 : 1)
                    .frame(width: 15, height: 15)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .highPriorityGesture(editGesture(.resize) {
                        PhotoRectangleGeometry.resize(savedBox, corner: corner, by: $0, minimumSize: minimumSize)
                    })
                    .position(center)
                    .accessibilityElement()
                    .accessibilityLabel(corner.title)
                    .accessibilityIdentifier("rectangle-handle-\(corner.rawValue)")
            }
        }
    }

    /// Separate handle hit areas even when the marked damage is just a few pixels wide.
    private func handleRange(_ lower: CGFloat, _ upper: CGFloat, limit: CGFloat) -> ClosedRange<CGFloat> {
        let inset = min(22, limit / 4)
        let span = min(max(upper - lower, 64), limit - inset * 2)
        let start = PhotoRectangleGeometry.clamp((lower + upper - span) / 2,
                                                from: inset, to: limit - inset - span)
        return start...(start + span)
    }

    private func hitArea(_ rect: CGRect) -> some View {
        Color.clear.frame(width: rect.width, height: rect.height)
            .contentShape(Rectangle())
            .position(x: rect.midX, y: rect.midY)
    }

    private var drawGesture: some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(canvasSpace))
            .updating($dragPreview) { value, draft, _ in
                let next = DragPreview(bounds: drawnBox(value), operation: .draw)
                if draft != next { draft = next }
            }
            .onEnded { value in normalizedBBox = drawnBox(value) }
    }

    private func editGesture(_ operation: DragOperation, transform: @escaping (CGSize) -> CGRect) -> some Gesture {
        func offset(_ size: CGSize) -> CGSize {
            CGSize(width: size.width / imageRect.width, height: size.height / imageRect.height)
        }
        return DragGesture(minimumDistance: 0, coordinateSpace: .named(canvasSpace))
            .updating($dragPreview) { value, draft, _ in
                let next = DragPreview(bounds: transform(offset(value.translation)), operation: operation)
                if draft != next { draft = next }
            }
            .onEnded { value in
                let box = transform(offset(value.translation))
                guard box != normalizedBBox else { return }
                withTransaction(Transaction(animation: nil)) { normalizedBBox = box }
            }
    }

    private func drawnBox(_ gesture: DragGesture.Value) -> CGRect? {
        func point(_ location: CGPoint) -> CGPoint {
            CGPoint(x: PhotoRectangleGeometry.clamp((location.x - imageRect.minX) / imageRect.width, from: 0, to: 1),
                    y: PhotoRectangleGeometry.clamp((location.y - imageRect.minY) / imageRect.height, from: 0, to: 1))
        }
        let start = point(gesture.startLocation)
        let end = point(gesture.location)
        let rect = CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
                          width: abs(start.x - end.x), height: abs(start.y - end.y))
        return rect.width >= minimumSize.width && rect.height >= minimumSize.height ? rect : nil
    }

    private func screenRect(_ box: CGRect) -> CGRect {
        CGRect(x: imageRect.minX + box.minX * imageRect.width, y: imageRect.minY + box.minY * imageRect.height,
               width: box.width * imageRect.width, height: box.height * imageRect.height)
    }
}

struct ClearPhotoRectangleButton: View {
    var showsBackground = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Erase", systemImage: "eraser")
                .foregroundStyle(.red)
                .padding(.horizontal, showsBackground ? 12 : 0)
                .frame(minWidth: 44, minHeight: 44)
                .background(.red.opacity(showsBackground ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .tint(.red)
        .accessibilityLabel("Erase box")
        .accessibilityIdentifier("clear-photo-rectangle")
    }
}

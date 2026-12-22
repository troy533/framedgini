import SwiftUI
import UIKit

/// Interactive framing box: drag to move with rubber-band bounds, pinch or use corner
/// handles to resize, with optional aspect lock and square lock.
struct FramingOverlay: View {
    @Binding var rect: CGRect
    let viewSize: CGSize
    /// Allowed area in normalized top-left coordinates.
    let bounds: CGRect
    let lockAspect: Bool
    let squareLock: Bool
    let snapToCenter: Bool
    let showReticle: Bool
    let isInteractive: Bool
    let accent: Color

    @State private var boxStart: CGRect?
    @State private var cornerStart: CGRect?
    @State private var pinchStart: CGRect?

    private enum Corner {
        case topLeft, topRight, bottomLeft, bottomRight
    }

    var body: some View {
        let width = max(1, viewSize.width)
        let height = max(1, viewSize.height)
        let pixelRect = CGRect(
            x: rect.minX * width,
            y: rect.minY * height,
            width: rect.width * width,
            height: rect.height * height
        )

        ZStack(alignment: .topLeading) {
            FramingMask(cutout: pixelRect, cornerRadius: 20)
                .fill(Color.black.opacity(0.34), style: FillStyle(eoFill: true))
                .allowsHitTesting(false)

            if showReticle {
                Path { path in
                    for index in 1...2 {
                        let x = pixelRect.minX + pixelRect.width * CGFloat(index) / 3
                        path.move(to: CGPoint(x: x, y: pixelRect.minY))
                        path.addLine(to: CGPoint(x: x, y: pixelRect.maxY))
                        let y = pixelRect.minY + pixelRect.height * CGFloat(index) / 3
                        path.move(to: CGPoint(x: pixelRect.minX, y: y))
                        path.addLine(to: CGPoint(x: pixelRect.maxX, y: y))
                    }
                }
                .stroke(Color.white.opacity(0.32), lineWidth: 0.8)
                .allowsHitTesting(false)
            }

            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.95), lineWidth: 2)
                .frame(width: pixelRect.width, height: pixelRect.height)
                .position(x: pixelRect.midX, y: pixelRect.midY)
                .shadow(color: .black.opacity(0.4), radius: 6, y: 2)
                .allowsHitTesting(false)

            Color.clear
                .frame(width: pixelRect.width, height: pixelRect.height)
                .contentShape(Rectangle())
                .position(x: pixelRect.midX, y: pixelRect.midY)
                .gesture(dragGesture(size: viewSize))
                .simultaneousGesture(magnificationGesture(size: viewSize))
                .onTapGesture(count: 2) {
                    guard isInteractive else { return }
                    centerBox()
                }
                .allowsHitTesting(isInteractive)

            handle(.topLeft, at: CGPoint(x: pixelRect.minX, y: pixelRect.minY))
            handle(.topRight, at: CGPoint(x: pixelRect.maxX, y: pixelRect.minY))
            handle(.bottomLeft, at: CGPoint(x: pixelRect.minX, y: pixelRect.maxY))
            handle(.bottomRight, at: CGPoint(x: pixelRect.maxX, y: pixelRect.maxY))
        }
        .frame(width: viewSize.width, height: viewSize.height, alignment: .topLeading)
    }

    // MARK: - Handles

    private func handle(_ corner: Corner, at point: CGPoint) -> some View {
        ZStack {
            Circle()
                .fill(Color.white)
                .frame(width: 22, height: 22)
            Circle()
                .stroke(accent, lineWidth: 2.5)
                .frame(width: 22, height: 22)
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 8, weight: .black))
                .foregroundStyle(Color.black.opacity(0.78))
                .rotationEffect(.degrees(rotation(for: corner)))
        }
        .frame(width: 46, height: 46)
        .contentShape(Rectangle())
        .position(point)
        .gesture(cornerGesture(corner, size: viewSize))
        .shadow(color: .black.opacity(0.35), radius: 4, y: 1)
        .allowsHitTesting(isInteractive)
        .opacity(isInteractive ? 1 : 0.95)
    }

    private func rotation(for corner: Corner) -> Double {
        switch corner {
        case .topLeft: return 0
        case .topRight: return 90
        case .bottomRight: return 180
        case .bottomLeft: return 270
        }
    }

    // MARK: - Gestures

    private func dragGesture(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                guard isInteractive else { return }
                if boxStart == nil { boxStart = rect }
                guard let start = boxStart else { return }
                let dx = value.translation.width / max(1, size.width)
                let dy = value.translation.height / max(1, size.height)
                let maxX = max(bounds.minX, bounds.maxX - start.width)
                let maxY = max(bounds.minY, bounds.maxY - start.height)
                let newX = rubberBand(start.minX + dx, low: bounds.minX, high: maxX)
                let newY = rubberBand(start.minY + dy, low: bounds.minY, high: maxY)
                rect = CGRect(x: newX, y: newY, width: start.width, height: start.height)
            }
            .onEnded { _ in
                boxStart = nil
                guard isInteractive else { return }
                settle()
            }
    }

    private func magnificationGesture(size: CGSize) -> some Gesture {
        MagnificationGesture()
            .onChanged { value in
                guard isInteractive else { return }
                if pinchStart == nil { pinchStart = rect }
                guard let start = pinchStart else { return }
                let scale = CGFloat(value)
                let center = CGPoint(x: start.midX, y: start.midY)
                let minSize: CGFloat = 0.16
                let maxWidth = max(minSize, min(start.width * 6, bounds.width * 0.98))
                let maxHeight = max(minSize, min(start.height * 6, bounds.height * 0.98))
                let maxScale = min(maxWidth / start.width, maxHeight / start.height)
                let effective = max(0.2, min(scale, maxScale))

                var newWidth = start.width * effective
                var newHeight = start.height * effective
                if squareLock {
                    newHeight = newWidth * size.width / max(1, size.height)
                    let maxH = bounds.height * 0.98
                    if newHeight > maxH {
                        newHeight = maxH
                        newWidth = newHeight * size.height / max(1, size.width)
                    }
                } else if !lockAspect {
                    newWidth = max(minSize, newWidth)
                    newHeight = max(minSize, newHeight)
                }

                newWidth = min(newWidth, bounds.width)
                newHeight = min(newHeight, bounds.height)
                let x = max(bounds.minX, min(bounds.maxX - newWidth, center.x - newWidth / 2))
                let y = max(bounds.minY, min(bounds.maxY - newHeight, center.y - newHeight / 2))
                rect = CGRect(x: x, y: y, width: newWidth, height: newHeight)
            }
            .onEnded { _ in
                pinchStart = nil
                guard isInteractive else { return }
                settle()
            }
    }

    private func cornerGesture(_ corner: Corner, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard isInteractive else { return }
                if cornerStart == nil { cornerStart = rect }
                guard let start = cornerStart else { return }
                let dx = value.translation.width / max(1, size.width)
                let dy = value.translation.height / max(1, size.height)
                let minSize: CGFloat = 0.14

                var minX = start.minX
                var maxX = start.maxX
                var minY = start.minY
                var maxY = start.maxY

                switch corner {
                case .topLeft:
                    minX = min(max(bounds.minX, start.minX + dx), maxX - minSize)
                    minY = min(max(bounds.minY, start.minY + dy), maxY - minSize)
                case .topRight:
                    maxX = max(min(bounds.maxX, start.maxX + dx), minX + minSize)
                    minY = min(max(bounds.minY, start.minY + dy), maxY - minSize)
                case .bottomLeft:
                    minX = min(max(bounds.minX, start.minX + dx), maxX - minSize)
                    maxY = max(min(bounds.maxY, start.maxY + dy), minY + minSize)
                case .bottomRight:
                    maxX = max(min(bounds.maxX, start.maxX + dx), minX + minSize)
                    maxY = max(min(bounds.maxY, start.maxY + dy), minY + minSize)
                }

                var next = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)

                if squareLock || lockAspect {
                    let ratio: CGFloat
                    if squareLock {
                        ratio = size.width / max(1, size.height)
                    } else {
                        ratio = start.width / start.height
                    }
                    var width = next.width
                    var height = width / ratio
                    if height > next.height {
                        height = next.height
                        width = height * ratio
                    }
                    switch corner {
                    case .topLeft:
                        next = CGRect(x: start.maxX - width, y: start.maxY - height, width: width, height: height)
                    case .topRight:
                        next = CGRect(x: start.minX, y: start.maxY - height, width: width, height: height)
                    case .bottomLeft:
                        next = CGRect(x: start.maxX - width, y: start.minY, width: width, height: height)
                    case .bottomRight:
                        next = CGRect(x: start.minX, y: start.minY, width: width, height: height)
                    }
                    if next.minX < bounds.minX { next.origin.x = bounds.minX }
                    if next.minY < bounds.minY { next.origin.y = bounds.minY }
                    if next.maxX > bounds.maxX { next.origin.x = bounds.maxX - next.width }
                    if next.maxY > bounds.maxY { next.origin.y = bounds.maxY - next.height }
                }

                rect = next
            }
            .onEnded { _ in
                cornerStart = nil
                guard isInteractive else { return }
                settle()
            }
    }

    // MARK: - Helpers

    private func rubberBand(_ value: CGFloat, low: CGFloat, high: CGFloat) -> CGFloat {
        if value < low {
            let over = low - value
            return low - over * 0.18 / (1 + over * 3)
        }
        if value > high {
            let over = value - high
            return high + over * 0.18 / (1 + over * 3)
        }
        return value
    }

    private func settle() {
        var next = rect
        if snapToCenter {
            let centerX = bounds.midX
            let centerY = bounds.midY
            if abs(next.midX - centerX) < 0.035 {
                next.origin.x = centerX - next.width / 2
            }
            if abs(next.midY - centerY) < 0.035 {
                next.origin.y = centerY - next.height / 2
            }
        }
        next.origin.x = min(max(bounds.minX, next.minX), max(bounds.minX, bounds.maxX - next.width))
        next.origin.y = min(max(bounds.minY, next.minY), max(bounds.minY, bounds.maxY - next.height))
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            rect = next
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func centerBox() {
        let width = min(rect.width, bounds.width)
        let height = min(rect.height, bounds.height)
        let next = CGRect(
            x: bounds.midX - width / 2,
            y: bounds.midY - height / 2,
            width: width,
            height: height
        )
        withAnimation(.spring(response: 0.34, dampingFraction: 0.80)) {
            rect = next
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

/// Dims everything outside the rounded framing cutout (even-odd fill).
struct FramingMask: Shape {
    var cutout: CGRect
    var cornerRadius: CGFloat = 20

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect)
        path.addRoundedRect(in: cutout, cornerSize: CGSize(width: cornerRadius, height: cornerRadius))
        return path
    }
}

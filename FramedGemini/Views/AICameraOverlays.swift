import SwiftUI
import UIKit

/// Resizable yellow target box for the scan-to-frame flow.
/// Drag the box to move it, or drag the bottom-right handle to resize it.
/// The box stays until the user lets go or cancels.
struct TargetBoxOverlay: View {
    @Binding var rect: CGRect
    let aligned: Bool
    let accent: Color
    let onRelease: () -> Void

    @State private var boxStart: CGRect?
    @State private var cornerStart: CGRect?

    private enum Corner {
        case topLeft, topRight, bottomLeft, bottomRight
    }

    private let minSize: CGFloat = 0.14
    private let edgeInset: CGFloat = 0.03

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let h = max(1, geo.size.height)
            let pixel = CGRect(
                x: rect.minX * w,
                y: rect.minY * h,
                width: rect.width * w,
                height: rect.height * h
            )
            let centerPoint = CGPoint(x: w / 2, y: h / 2)
            let canvas = CGSize(width: w, height: h)

            ZStack(alignment: .topLeading) {
                FramingMask(cutout: pixel, cornerRadius: 14)
                    .fill(Color.black.opacity(0.30), style: FillStyle(eoFill: true))
                    .allowsHitTesting(false)

                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(accent, lineWidth: aligned ? 3.2 : 2.4)
                    .frame(width: pixel.width, height: pixel.height)
                    .position(x: pixel.midX, y: pixel.midY)
                    .shadow(color: .black.opacity(0.45), radius: 5, y: 1)
                    .allowsHitTesting(false)

                Color.clear
                    .frame(width: pixel.width, height: pixel.height)
                    .contentShape(Rectangle())
                    .position(x: pixel.midX, y: pixel.midY)
                    .gesture(moveGesture(size: canvas))

                cornerHandle(.bottomRight, at: CGPoint(x: pixel.maxX, y: pixel.maxY), size: canvas)

                CenterAimReticle(inside: aligned, accent: accent)
                    .frame(width: 64, height: 64)
                    .position(centerPoint)
            }
            .frame(width: w, height: h, alignment: .topLeading)
        }
        .ignoresSafeArea()
    }

    private func cornerHandle(_ corner: Corner, at point: CGPoint, size: CGSize) -> some View {
        ZStack {
            Circle()
                .fill(accent)
                .frame(width: 18, height: 18)
            Circle()
                .stroke(Color.white.opacity(0.95), lineWidth: 2)
                .frame(width: 18, height: 18)
        }
        .frame(width: 46, height: 46)
        .contentShape(Rectangle())
        .position(point)
        .gesture(cornerGesture(corner, size: size))
        .shadow(color: .black.opacity(0.35), radius: 4, y: 1)
    }

    private func moveGesture(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if boxStart == nil { boxStart = rect }
                guard let start = boxStart else { return }
                let dx = value.translation.width / max(1, size.width)
                let dy = value.translation.height / max(1, size.height)
                let low = edgeInset
                let high = 1 - edgeInset
                let x = min(max(low, start.minX + dx), max(low, high - start.width))
                let y = min(max(low, start.minY + dy), max(low, high - start.height))
                rect = CGRect(x: x, y: y, width: start.width, height: start.height)
            }
            .onEnded { _ in
                boxStart = nil
                onRelease()
            }
    }

    private func cornerGesture(_ corner: Corner, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if cornerStart == nil { cornerStart = rect }
                guard let start = cornerStart else { return }
                let dx = value.translation.width / max(1, size.width)
                let dy = value.translation.height / max(1, size.height)
                let low = edgeInset
                let high = 1 - edgeInset
                var minX = start.minX
                var maxX = start.maxX
                var minY = start.minY
                var maxY = start.maxY

                switch corner {
                case .topLeft:
                    minX = min(max(low, start.minX + dx), maxX - minSize)
                    minY = min(max(low, start.minY + dy), maxY - minSize)
                case .topRight:
                    maxX = max(min(high, start.maxX + dx), minX + minSize)
                    minY = min(max(low, start.minY + dy), maxY - minSize)
                case .bottomLeft:
                    minX = min(max(low, start.minX + dx), maxX - minSize)
                    maxY = max(min(high, start.maxY + dy), minY + minSize)
                case .bottomRight:
                    maxX = max(min(high, start.maxX + dx), minX + minSize)
                    maxY = max(min(high, start.maxY + dy), minY + minSize)
                }

                rect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
            }
            .onEnded { _ in
                cornerStart = nil
                onRelease()
            }
    }
}

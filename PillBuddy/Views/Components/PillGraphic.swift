import SwiftUI

/// A single two-tone capsule pill.
struct PillGraphic: View {
    var size: CGFloat = 40
    var color: Color = Theme.pink
    var secondary: Color = .white
    var angle: Angle = .degrees(-20)

    var body: some View {
        ZStack {
            Capsule().fill(secondary)
            Capsule()
                .fill(color)
                .mask(
                    HStack(spacing: 0) {
                        Rectangle()
                        Color.clear
                    }
                )
            Capsule()
                .strokeBorder(Theme.ink.opacity(0.12), lineWidth: max(1, size / 40))
            Ellipse()
                .fill(.white.opacity(0.55))
                .frame(width: size * 0.16, height: size * 0.08)
                .rotationEffect(.degrees(-25))
                .offset(x: -size * 0.32, y: -size * 0.13)
        }
        .frame(width: size, height: size * 0.5)
        .rotationEffect(angle)
        .shadow(color: Theme.ink.opacity(0.12), radius: size / 12, y: size / 20)
    }
}

/// A blister pack: 7 columns x N rows of tiny pills. `popped` marks the first pill as removed.
struct BlisterPack: View {
    var rows: Int = 4
    var popped: Int = 0
    var width: CGFloat = 170

    var body: some View {
        let cols = 7
        let cell = width / CGFloat(cols)
        VStack(spacing: 4) {
            ForEach(0..<rows, id: \.self) { r in
                HStack(spacing: 4) {
                    ForEach(0..<cols, id: \.self) { c in
                        let index = r * cols + c
                        ZStack {
                            Circle().fill(Theme.blush.opacity(0.9))
                            if index >= popped {
                                PillGraphic(size: cell * 0.62, angle: .degrees(-35))
                            } else {
                                Circle()
                                    .fill(Color(hex: 0xD7E6F2))
                                Circle()
                                    .strokeBorder(Color.white.opacity(0.9), lineWidth: 1.5)
                                Circle()
                                    .stroke(Theme.ink.opacity(0.18), lineWidth: 3)
                                    .blur(radius: 2)
                                    .padding(1)
                                    .clipShape(Circle())
                            }
                        }
                        .frame(width: cell - 4, height: cell - 4)
                    }
                }
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(hex: 0xEAF6FF))
                .shadow(color: Theme.ink.opacity(0.12), radius: 6, y: 3)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.white.opacity(0.9), lineWidth: 2)
        )
    }
}

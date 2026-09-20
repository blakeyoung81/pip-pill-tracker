import SwiftUI

/// The pink pill character. Width drives all proportions; aspect ratio is fixed.
struct PillMascot: View {
    enum Mood: Equatable {
        case happy, excited, worried, sick, wink, sleepy
    }

    var mood: Mood = .happy
    /// 0 = closed mouth, 1 = wide open.
    var mouthOpen: Double = 0

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = w * 0.55
            let faceX = w * 0.66
            let faceY = h * 0.44
            let eyeGap = w * 0.085
            let bodyTint: Color = mood == .sick ? Color(hex: 0xCDEFD8) : Color(hex: 0xFFF7F9)

            ZStack {
                Capsule().fill(bodyTint)
                Capsule()
                    .fill(Theme.gradient)
                    .mask(HStack(spacing: 0) { Rectangle(); Color.clear })
                Ellipse()
                    .fill(.white.opacity(0.5))
                    .frame(width: w * 0.16, height: h * 0.13)
                    .rotationEffect(.degrees(-30))
                    .position(x: w * 0.17, y: h * 0.27)
                Capsule().strokeBorder(Theme.ink.opacity(0.10), lineWidth: 2)

                // blush
                Ellipse()
                    .fill(Theme.pink.opacity(mood == .sick ? 0.15 : 0.35))
                    .frame(width: w * 0.09, height: h * 0.08)
                    .position(x: faceX - eyeGap * 1.75, y: faceY + h * 0.14)
                Ellipse()
                    .fill(Theme.pink.opacity(mood == .sick ? 0.15 : 0.35))
                    .frame(width: w * 0.09, height: h * 0.08)
                    .position(x: faceX + eyeGap * 1.75, y: faceY + h * 0.14)

                MascotEye(mood: mood, isLeft: true)
                    .frame(width: w * 0.12, height: w * 0.12)
                    .position(x: faceX - eyeGap, y: faceY)
                MascotEye(mood: mood, isLeft: false)
                    .frame(width: w * 0.12, height: w * 0.12)
                    .position(x: faceX + eyeGap, y: faceY)

                MascotMouth(mood: mood, open: mouthOpen)
                    .frame(width: w * 0.16, height: w * 0.11)
                    .position(x: faceX, y: faceY + h * 0.24)
            }
            .frame(width: w, height: h)
        }
        .aspectRatio(1 / 0.55, contentMode: .fit)
    }
}

struct MascotEye: View {
    let mood: PillMascot.Mood
    let isLeft: Bool

    var body: some View {
        GeometryReader { geo in
            let s = geo.size.width
            ZStack {
                switch mood {
                case .sick:
                    CrossShape()
                        .stroke(Theme.ink, style: StrokeStyle(lineWidth: s * 0.16, lineCap: .round))
                        .padding(s * 0.18)
                case .sleepy:
                    ArcShape(curve: -0.35)
                        .stroke(Theme.ink, style: StrokeStyle(lineWidth: s * 0.14, lineCap: .round))
                        .padding(.horizontal, s * 0.12)
                        .frame(height: s * 0.5)
                        .position(x: s / 2, y: s * 0.55)
                case .wink where !isLeft:
                    ArcShape(curve: 0.45)
                        .stroke(Theme.ink, style: StrokeStyle(lineWidth: s * 0.14, lineCap: .round))
                        .padding(.horizontal, s * 0.12)
                        .frame(height: s * 0.5)
                        .position(x: s / 2, y: s * 0.5)
                default:
                    Circle()
                        .fill(Theme.ink)
                        .frame(width: s * 0.5, height: s * 0.5)
                    Circle()
                        .fill(.white)
                        .frame(width: s * 0.16, height: s * 0.16)
                        .offset(x: -s * 0.08, y: -s * 0.1)
                    if mood == .worried {
                        Capsule()
                            .fill(Theme.ink)
                            .frame(width: s * 0.55, height: s * 0.1)
                            .rotationEffect(.degrees(isLeft ? -18 : 18))
                            .offset(y: -s * 0.4)
                    }
                }
            }
            .frame(width: s, height: s)
            .transaction { $0.animation = nil }
        }
    }
}

struct MascotMouth: View {
    let mood: PillMascot.Mood
    let open: Double

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                if open > 0.05 {
                    Ellipse()
                        .fill(Color(hex: 0x5A1F33))
                        .frame(width: w * 0.9, height: h * max(0.25, open))
                        .transition(.identity)
                    Ellipse()
                        .fill(Theme.hotPink)
                        .frame(width: w * 0.45, height: h * max(0.12, open * 0.4))
                        .offset(y: h * open * 0.3)
                        .transition(.identity)
                } else {
                    Group {
                    switch mood {
                    case .excited:
                        MouthDShape()
                            .fill(Color(hex: 0x5A1F33))
                            .frame(width: w, height: h * 0.9)
                            .overlay(alignment: .bottom) {
                                Ellipse()
                                    .fill(Theme.hotPink)
                                    .frame(width: w * 0.5, height: h * 0.35)
                                    .offset(y: -h * 0.05)
                            }
                            .clipShape(MouthDShape())
                    case .worried, .sick:
                        WavyShape()
                            .stroke(Theme.ink, style: StrokeStyle(lineWidth: max(2, w * 0.1), lineCap: .round))
                            .frame(width: w * 0.9, height: h * 0.4)
                    case .sleepy:
                        Circle()
                            .fill(Color(hex: 0x5A1F33))
                            .frame(width: w * 0.28, height: w * 0.28)
                    default:
                        ArcShape(curve: 0.5)
                            .stroke(Theme.ink, style: StrokeStyle(lineWidth: max(2, w * 0.1), lineCap: .round))
                            .frame(width: w * 0.85, height: h * 0.6)
                    }
                    }
                    .transition(.identity)
                    .transaction { $0.animation = nil }
                }
            }
            .frame(width: w, height: h)
        }
    }
}

// MARK: - Shapes

/// A quadratic arc across the width; positive curve bows downward (smile), negative bows upward.
struct ArcShape: Shape {
    var curve: Double
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.midY),
            control: CGPoint(x: rect.midX, y: rect.midY + rect.height * curve * 2)
        )
        return p
    }
}

struct WavyShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let segments = 3
        let step = rect.width / CGFloat(segments)
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        for i in 0..<segments {
            let x0 = rect.minX + step * CGFloat(i)
            let up = i % 2 == 0
            p.addQuadCurve(
                to: CGPoint(x: x0 + step, y: rect.midY),
                control: CGPoint(x: x0 + step / 2, y: up ? rect.minY : rect.maxY)
            )
        }
        return p
    }
}

struct CrossShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        return p
    }
}

/// Bottom half of an ellipse with a flat top: a big open grin.
struct MouthDShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.minY),
            control: CGPoint(x: rect.midX, y: rect.maxY * 2)
        )
        p.closeSubpath()
        return p
    }
}

#Preview("Moods") {
    VStack(spacing: 20) {
        PillMascot(mood: .happy).frame(width: 200)
        PillMascot(mood: .excited).frame(width: 200)
        PillMascot(mood: .happy, mouthOpen: 1).frame(width: 200)
        PillMascot(mood: .sick).frame(width: 200)
        PillMascot(mood: .worried).frame(width: 200)
        PillMascot(mood: .wink).frame(width: 200)
    }
    .padding()
    .background(Theme.softPink)
}

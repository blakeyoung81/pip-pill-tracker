import SwiftUI

/// Confetti that rains down from above the mascot every time `trigger` changes.
/// Pieces spawn just inside the card's top edge, in the two side thirds, so they frame the mascot instead of covering its face. Clip this view to the card.
struct ConfettiBurst: View {
    var trigger: Int
    /// When true, pieces spawn only on the right third (over the action button, away from labels).
    var rightOnly: Bool = false
    /// How many pieces, and how long they take to fall and fade.
    var count: Int = 36
    var duration: Double = 1.25

    private struct Particle: Identifiable {
        let id = UUID()
        let startX: CGFloat
        let startY: CGFloat
        let drift: CGFloat
        let fall: CGFloat
        let color: Color
        let size: CGFloat
        let spin: Double
        let delay: Double
    }

    @State private var particles: [Particle] = []
    @State private var falling = false

    private let palette: [Color] = [Theme.pink, Theme.hotPink, Theme.mint, Theme.sky, Theme.lavender, Theme.warning, Color(hex: 0xFFD166)]

    var body: some View {
        ZStack {
            ForEach(particles) { p in
                RoundedRectangle(cornerRadius: 2)
                    .fill(p.color)
                    .frame(width: p.size, height: p.size * 0.55)
                    .rotationEffect(.degrees(falling ? p.spin : 0))
                    .offset(
                        x: p.startX + (falling ? p.drift : 0),
                        y: p.startY + (falling ? p.fall : 0)
                    )
                    .opacity(falling ? 0 : 1)
                    .animation(.easeIn(duration: duration).delay(p.delay), value: falling)
            }
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) { _, _ in fire() }
    }

    private func fire() {
        let stretch = CGFloat(max(1, duration / 1.25))
        particles = (0..<count).map { i in
            Particle(
                startX: rightOnly ? CGFloat.random(in: 60...175) : (Bool.random() ? CGFloat.random(in: -170 ... -95) : CGFloat.random(in: 95...170)),
                startY: CGFloat.random(in: -150 ... -125),
                drift: CGFloat.random(in: -30...30),
                fall: CGFloat.random(in: 300...360) * stretch,
                color: palette[i % palette.count],
                size: CGFloat.random(in: 8...14),
                spin: Double.random(in: -420...420),
                delay: Double.random(in: 0...(0.25 * Double(stretch)))
            )
        }
        falling = false
        DispatchQueue.main.async { falling = true }
    }
}

import SwiftUI

// MARK: - Tablet art (the pill is a round tablet, not a capsule)

/// A round two-tone tablet: coloured rim, lighter face, score line and a gloss. Same flat style as PillGraphic.
struct TabletGraphic: View {
    var size: CGFloat = 20
    var color: Color = Theme.pink
    var secondary: Color = Color(hex: 0xFFB1C5)

    var body: some View {
        ZStack {
            Circle().fill(color)
            Circle()
                .fill(secondary)
                .frame(width: size * 0.7, height: size * 0.7)
                .offset(y: -size * 0.02)
            Capsule()
                .fill(color.opacity(0.45))
                .frame(width: size * 0.42, height: max(1, size * 0.07))
            Circle()
                .strokeBorder(Theme.ink.opacity(0.12), lineWidth: max(1, size / 26))
            Ellipse()
                .fill(.white.opacity(0.6))
                .frame(width: size * 0.3, height: size * 0.15)
                .rotationEffect(.degrees(-30))
                .offset(x: -size * 0.2, y: -size * 0.25)
        }
        .frame(width: size, height: size)
        .shadow(color: Theme.ink.opacity(0.12), radius: size / 14, y: size / 22)
    }
}

/// Geometry of a tablet blister, shared by the pack view and the animations that fly tablets in and out of it.
struct TabletPackLayout {
    var rows: Int = 4
    var cols: Int = 7
    var cell: CGFloat = 12
    var spacing: CGFloat = 3
    var padding: CGFloat = 6

    var width: CGFloat { CGFloat(cols) * cell + CGFloat(cols - 1) * spacing + padding * 2 }
    var height: CGFloat { CGFloat(rows) * cell + CGFloat(rows - 1) * spacing + padding * 2 }

    /// Centre of a cell relative to the pack's centre once the pack is tilted by `tilt` (rotationEffect convention).
    func cellOffset(_ index: Int, tilt: Angle) -> CGSize {
        let c = index % cols, r = index / cols
        let x = -width / 2 + padding + cell / 2 + CGFloat(c) * (cell + spacing)
        let y = -height / 2 + padding + cell / 2 + CGFloat(r) * (cell + spacing)
        let cs = CGFloat(cos(tilt.radians)), sn = CGFloat(sin(tilt.radians))
        return CGSize(width: x * cs - y * sn, height: x * sn + y * cs)
    }
}

/// A 28-day tablet blister. The last `placeboCount` cells are the placebo pills and are drawn in a different colour
/// on purpose, matching the pack grid's teaching callout: 7 for a 21 + 7 pack (the whole last row), 4 for a 24 + 4
/// pack (Yaz, Slynd), 0 for a pack where every pill is active (the classic mini pill). `popped` marks the first N
/// cells as taken.
struct TabletPack: View {
    static let placeboRim = Color(hex: 0xB9CBDD)
    static let placeboFace = Color(hex: 0xE4EEF7)

    var layout = TabletPackLayout()
    var popped: Int = 0
    var placeboCount: Int = 7

    init(layout: TabletPackLayout = TabletPackLayout(), popped: Int = 0, placeboCount: Int = 7) {
        self.layout = layout
        self.popped = popped
        self.placeboCount = max(0, min(placeboCount, layout.rows * layout.cols))
    }

    /// Backwards-compatible: `placeboRow` true greys the whole last row (7 on the standard pack), false greys nothing.
    init(layout: TabletPackLayout = TabletPackLayout(), popped: Int = 0, placeboRow: Bool) {
        self.init(layout: layout, popped: popped, placeboCount: placeboRow ? layout.cols : 0)
    }

    var body: some View {
        let total = layout.rows * layout.cols
        VStack(spacing: layout.spacing) {
            ForEach(0..<layout.rows, id: \.self) { r in
                HStack(spacing: layout.spacing) {
                    ForEach(0..<layout.cols, id: \.self) { c in
                        let index = r * layout.cols + c
                        let placebo = index >= total - placeboCount
                        ZStack {
                            Circle().fill(Theme.blush.opacity(0.9))
                            if index >= popped {
                                TabletGraphic(
                                    size: layout.cell * 0.82,
                                    color: placebo ? TabletPack.placeboRim : Theme.pink,
                                    secondary: placebo ? TabletPack.placeboFace : Color(hex: 0xFFB1C5)
                                )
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
                        .frame(width: layout.cell, height: layout.cell)
                    }
                }
            }
        }
        .padding(layout.padding)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(hex: 0xEAF6FF))
                .shadow(color: Theme.ink.opacity(0.12), radius: 6, y: 3)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.9), lineWidth: 2)
        )
    }
}

// MARK: - Lesson 1 / oral-contraceptive hero: one tablet goes in the mouth

struct OnePillAnimation: View {
    /// How many of the blister's last cells are placebo (grey): 7 for a 21 + 7 pack, 4 for 24 + 4, 0 for none.
    var placeboCount: Int
    /// The combined pill's mechanism beat pairs the steady level with a paused egg; the progestin-only pill reads
    /// "steady level" alone, without the egg.
    var egg: Bool

    private let mascotWidth: CGFloat = 230
    private let mascotY: CGFloat = -22
    private let pack = TabletPackLayout()
    private let packCentre = CGSize(width: -112, height: 82)
    private let tilt: Angle = .degrees(-8)
    private let tabletSize: CGFloat = 30

    // 0 rest in its cell · 1 pops straight up · 2 arcs across under the chin · 3 just under the mouth · 4 into the
    // mouth · 5 swallow · 6 the hormone line climbs to a flat plateau · 7 STEADY tag (and the egg's pause badge)
    // 8 excited + check · 9 wink (hold) · 10 check and mechanism fade · 11 hidden reset (the tablet returns to its
    // cell while invisible, then phase 0 slowly fades it back in).
    private let hold = 9, out = 10, reset = 11

    /// Backwards-compatible: `placeboRow` true is the 21 + 7 combined pill (grey last row, egg); false is the classic
    /// mini pill (every cell active, no egg).
    init(placeboRow: Bool = true) {
        self.placeboCount = placeboRow ? 7 : 0
        self.egg = placeboRow
    }

    init(placeboCount: Int, egg: Bool = true) {
        self.placeboCount = placeboCount
        self.egg = egg
    }

    var body: some View {
        HeroLoop([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11], rest: 9) { phase in
            scene(phase)
        } pacing: { phase in
            switch phase {
            case 0: return .easeOut(duration: 0.8).delay(0.3)
            case 1: return .spring(duration: 0.4, bounce: 0.35).delay(0.5)
            case 2: return .easeInOut(duration: 0.45).delay(0.1)
            case 3: return .easeInOut(duration: 0.45)
            case 4: return .easeIn(duration: 0.35).delay(0.05)
            case 5: return .easeIn(duration: 0.25)
            case 6: return .easeInOut(duration: 1.1).delay(0.3)
            case 7: return .spring(duration: 0.45, bounce: 0.4).delay(0.3)
            case 8: return .spring(duration: 0.5, bounce: 0.4).delay(0.9)
            case 9: return .easeInOut(duration: 0.4).delay(0.5)
            case 10: return .easeInOut(duration: 0.6).delay(0.9)
            default: return .linear(duration: 0.01)
            }
        }
    }

    @ViewBuilder
    private func scene(_ phase: Int) -> some View {
        let s = phase == out ? hold : (phase == reset ? 0 : phase)
        let tabletVisible: Double = (phase == reset || s >= 5) ? 0 : 1
        let mechanism: Double = (s >= 6 && phase != out) ? 1 : 0
        let steady = s >= 7

        ZStack {
            PillMascot(
                mood: s == 8 ? .excited : (s == hold ? .wink : .happy),
                mouthOpen: (s == 3 || s == 4) ? 1 : 0
            )
            .frame(width: mascotWidth)
            .offset(y: mascotY)
            .scaleEffect(s == 8 ? 1.06 : 1)

            TabletPack(layout: pack, popped: 1, placeboCount: placeboCount)
                .rotationEffect(tilt)
                .offset(packCentre)

            TabletGraphic(size: tabletSize)
                .rotationEffect(tabletAngle(shown: s))
                .scaleEffect(tabletScale(shown: s))
                .opacity(tabletVisible)
                .offset(tabletOffset(shown: s))

            // the mechanism, below the chin once the tablet is down: the hormone level climbs and then holds steady…
            HormoneLevelPlate(drawn: s >= 6 ? 1 : 0, steady: steady)
                .opacity(mechanism)
                .offset(x: egg ? 20 : 40, y: 88)

            // …so, on the combined pill, the egg stays on pause
            if egg {
                EggPaused(paused: steady)
                    .opacity(mechanism)
                    .offset(x: 120, y: 86)
            }

            // the check pops in and, at the end, shrinks and fades exactly where it sits (the scale is applied before
            // the offset, so it never slides towards the stage's centre and behind Pip's head on its way out)
            let checkShown = phase == 8 || phase == hold
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 44, weight: .bold))
                .foregroundStyle(Theme.mint)
                .background(Circle().fill(.white).padding(4))
                .scaleEffect(checkShown ? 1 : 0.4)
                .opacity(checkShown ? 1 : 0)
                .offset(x: 120, y: -88)
        }
    }

    /// Straight up out of its cell, then one arc towards the mouth: across under the chin (clear of the pack's
    /// near corner, never down to its far one), a beat just under the mouth, and up into it. The mouth sits at
    /// (+0.16w, +0.10w) from the mascot's centre; the body's underside is at y ≈ 41.
    private func tabletOffset(shown s: Int) -> CGSize {
        let cell = pack.cellOffset(0, tilt: tilt)
        let home = CGSize(width: packCentre.width + cell.width, height: packCentre.height + cell.height)
        let mouth = CGSize(width: mascotWidth * 0.16, height: mascotY + mascotWidth * 0.10 + 4)
        switch s {
        case 0: return home
        case 1: return CGSize(width: home.width, height: home.height - 46)
        case 2: return CGSize(width: -40, height: 58)
        case 3: return CGSize(width: mouth.width - 8, height: 56)
        case 4: return mouth
        default: return CGSize(width: mouth.width, height: mouth.height - 2)
        }
    }

    private func tabletScale(shown s: Int) -> CGFloat {
        switch s {
        case 0: return 11 / tabletSize
        case 1: return 1
        case 2: return 0.85
        case 3: return 0.8
        case 4: return 0.6
        default: return 0.05
        }
    }

    private func tabletAngle(shown s: Int) -> Angle {
        switch s {
        case 0: return .degrees(0)
        case 1: return .degrees(-30)
        case 2: return .degrees(20)
        case 3: return .degrees(60)
        default: return .degrees(100)
        }
    }
}

/// A small white instrument for the mechanism beat: a hormone-level line that climbs from the baseline and then runs
/// flat, with a STEADY tag once it has. A micro-caption names what the line measures, so STEADY has its noun.
/// `drawn` 0…1 draws the line on.
struct HormoneLevelPlate: View {
    var drawn: CGFloat
    var steady: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.white)
                .shadow(color: Theme.ink.opacity(0.12), radius: 8, y: 4)
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.ink.opacity(0.08), lineWidth: 2)
            Text("HORMONE LEVEL")
                .font(.system(size: 7.5, weight: .black, design: .rounded))
                .tracking(0.6)
                .foregroundStyle(Theme.deepPink.opacity(0.8))
                .frame(width: 104, alignment: .leading)
                .offset(y: -21)
            Capsule()
                .fill(Theme.blush)
                .frame(width: 96, height: 2)
                .offset(y: 18)
            LevelLineShape()
                .trim(from: 0, to: drawn)
                .stroke(Theme.deepPink, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                .frame(width: 96, height: 24)
                .offset(y: 6)
            Text("STEADY")
                .font(.system(size: 9.5, weight: .black, design: .rounded))
                .foregroundStyle(Theme.mint)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(Theme.mint.opacity(0.16)))
                .scaleEffect(steady ? 1 : 0.5)
                .opacity(steady ? 1 : 0)
                .offset(x: 24, y: 9)
        }
        .frame(width: 122, height: 62)
    }
}

/// The level line: a rise from the bottom-left corner into a flat plateau along the top edge.
struct LevelLineShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addCurve(
            to: CGPoint(x: rect.minX + w * 0.45, y: rect.minY),
            control1: CGPoint(x: rect.minX + w * 0.22, y: rect.maxY),
            control2: CGPoint(x: rect.minX + w * 0.2, y: rect.minY)
        )
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return p
    }
}

/// A tiny egg on a soft follicle ring. A drawn pause badge appears once the level is steady: no egg is released.
struct EggPaused: View {
    var paused: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(Theme.blush.opacity(0.85))
                .frame(width: 48, height: 48)
            Circle()
                .strokeBorder(Color.white.opacity(0.9), lineWidth: 2)
                .frame(width: 48, height: 48)
            EggShape()
                .fill(LinearGradient(colors: [Color(hex: 0xFFF7EA), Color(hex: 0xFFD9A6)], startPoint: .top, endPoint: .bottom))
                .frame(width: 26, height: 32)
            EggShape()
                .stroke(Theme.ink.opacity(0.12), lineWidth: 1.5)
                .frame(width: 26, height: 32)
            Ellipse()
                .fill(.white.opacity(0.7))
                .frame(width: 8, height: 4)
                .rotationEffect(.degrees(-30))
                .offset(x: -5, y: -8)
            ZStack {
                Circle().fill(Theme.deepPink)
                Circle().strokeBorder(Color.white, lineWidth: 2)
                HStack(spacing: 2.5) {
                    RoundedRectangle(cornerRadius: 1, style: .continuous).fill(Color.white).frame(width: 2.5, height: 8)
                    RoundedRectangle(cornerRadius: 1, style: .continuous).fill(Color.white).frame(width: 2.5, height: 8)
                }
            }
            .frame(width: 22, height: 22)
            .scaleEffect(paused ? 1 : 0.01)
            .opacity(paused ? 1 : 0)
            .offset(x: 15, y: 13)
        }
        .frame(width: 54, height: 54)
        .shadow(color: Theme.ink.opacity(0.1), radius: 5, y: 3)
    }
}

/// An egg: narrower at the top than the bottom.
struct EggShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + h * 0.62),
            control1: CGPoint(x: rect.minX + w * 0.82, y: rect.minY),
            control2: CGPoint(x: rect.maxX, y: rect.minY + h * 0.32)
        )
        p.addCurve(
            to: CGPoint(x: rect.midX, y: rect.maxY),
            control1: CGPoint(x: rect.maxX, y: rect.maxY),
            control2: CGPoint(x: rect.minX + w * 0.72, y: rect.maxY)
        )
        p.addCurve(
            to: CGPoint(x: rect.minX, y: rect.minY + h * 0.62),
            control1: CGPoint(x: rect.minX + w * 0.28, y: rect.maxY),
            control2: CGPoint(x: rect.minX, y: rect.maxY)
        )
        p.addCurve(
            to: CGPoint(x: rect.midX, y: rect.minY),
            control1: CGPoint(x: rect.minX, y: rect.minY + h * 0.32),
            control2: CGPoint(x: rect.minX + w * 0.18, y: rect.minY)
        )
        p.closeSubpath()
        return p
    }
}
// MARK: - Lesson 2: the whole pack at once (don't!)

struct WholePackAnimation: View {
    /// How many of the pack's last tablets are placebo (grey), matching the pack the lesson is about: 7, 4 or 0.
    var placeboCount: Int

    private let mascotWidth: CGFloat = 230
    private let mascotY: CGFloat = -22
    private let pack = TabletPackLayout()
    private let packCentre = CGSize(width: -112, height: 82)
    private let tilt: Angle = .degrees(-8)
    private let count = 28
    private let tabletSize: CGFloat = 14

    // 0 rest · 1 pour out to the right of the mascot · 2 into the mouth, one by one · 3 sick + NOPE · 4 hold
    // 5 NOPE and the cross fade · 6 hidden reset (tablets back in their cells while invisible)
    private let hold = 4, out = 5, reset = 6

    init(placeboCount: Int = 7) {
        self.placeboCount = max(0, min(placeboCount, 28))
    }

    var body: some View {
        HeroLoop([0, 1, 2, 3, 4, 5, 6], rest: 4) { phase in
            scene(phase)
        } pacing: { phase in
            switch phase {
            case 0: return .easeOut(duration: 0.4).delay(0.3)
            case 1: return .easeIn(duration: 1.1).delay(0.6)
            case 2: return .easeIn(duration: 0.9).delay(0.55)
            case 3: return .spring(duration: 0.45, bounce: 0.55).delay(0.3)
            case 4: return .easeInOut(duration: 0.3).delay(1.2)
            case 5: return .easeInOut(duration: 0.45).delay(0.6)
            default: return .linear(duration: 0.01)
            }
        }
    }

    @ViewBuilder
    private func scene(_ phase: Int) -> some View {
        let s = phase == out ? hold : (phase == reset ? 0 : phase)
        let sick = s >= 3

        ZStack {
            PillMascot(
                mood: sick ? .sick : .worried,
                mouthOpen: (s == 1 || s == 2) ? 1 : 0
            )
            .frame(width: mascotWidth)
            .offset(x: s == 3 ? 8 : 0, y: mascotY)
            .rotationEffect(.degrees(sick ? -4 : 0))

            // every cell is drawn popped: the flying tablets below are the pack's pills, the last few in placebo grey
            TabletPack(layout: pack, popped: count, placeboCount: placeboCount)
                .rotationEffect(tilt)
                .offset(packCentre)

            ForEach(0..<count, id: \.self) { i in
                let placebo = i >= count - placeboCount
                TabletGraphic(
                    size: tabletSize,
                    color: placebo ? TabletPack.placeboRim : Theme.pink,
                    secondary: placebo ? TabletPack.placeboFace : Color(hex: 0xFFB1C5)
                )
                .rotationEffect(.degrees(s == 0 ? 0 : Double(i * 37 % 360)))
                .scaleEffect(s == 0 ? 11 / tabletSize : (s == 1 ? 1 : (s == 2 ? 0.05 : 0.01)))
                .opacity((phase == reset || s >= 2) ? 0 : 1)
                .offset(tabletOffset(index: i, shown: s))
                .animation(tabletAnimation(phase: phase, index: i), value: phase)
            }

            // the stamp and the word pop in and later shrink and fade in place (scale before offset)
            let stamped = phase == 3 || phase == hold
            ZStack {
                Circle()
                    .fill(Theme.danger)
                    .frame(width: 92, height: 92)
                    .shadow(color: Theme.danger.opacity(0.4), radius: 12, y: 6)
                Image(systemName: "xmark")
                    .font(.system(size: 46, weight: .black))
                    .foregroundStyle(.white)
            }
            .scaleEffect(phase == 3 ? 1.15 : (stamped ? 1 : 0.3))
            .opacity(stamped ? 1 : 0)
            .offset(x: 112, y: -70)

            Text("NOPE")
                .font(.system(size: 22, weight: .black, design: .rounded))
                .foregroundStyle(Theme.danger)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Capsule().fill(.white))
                .rotationEffect(.degrees(-10))
                .scaleEffect(stamped ? 1 : 0.3)
                .opacity(stamped ? 1 : 0)
                .offset(x: -112, y: -90)
        }
    }

    /// 0: the exact centre of each cell on the tilted pack · 1: a loose pile to the right of the mascot, below its jaw,
    /// so the pour never crosses the body · 2+: the mouth.
    private func tabletOffset(index: Int, shown s: Int) -> CGSize {
        switch s {
        case 0:
            let cell = pack.cellOffset(index, tilt: tilt)
            return CGSize(width: packCentre.width + cell.width, height: packCentre.height + cell.height)
        case 1:
            let angle = Double(index) * 0.7
            let radius = 10 + CGFloat(index % 6) * 6
            return CGSize(
                width: 145 + CGFloat(cos(angle)) * radius,
                height: 48 + CGFloat(sin(angle)) * radius * 0.6
            )
        default:
            return CGSize(width: mascotWidth * 0.16, height: mascotY + mascotWidth * 0.10 + 4)
        }
    }

    private func tabletAnimation(phase: Int, index i: Int) -> Animation {
        switch phase {
        case 0: return .easeOut(duration: 0.4).delay(0.3)
        case 1: return .easeIn(duration: 0.45).delay(0.6 + Double(i) * 0.02)
        case 2: return .easeIn(duration: 0.3).delay(0.55 + Double(i) * 0.02)
        default: return .linear(duration: 0.01)
        }
    }
}

// MARK: - Lesson 3: same time every day

struct SameTimeAnimation: View {
    var body: some View {
        PhaseAnimator([0, 1, 2, 3]) { phase in
            ZStack {
                ClockFace(hourAngle: phase >= 1 ? 240 : 150, minuteAngle: phase >= 1 ? 0 : 200)
                    .frame(width: 170, height: 170)
                    .offset(x: -70, y: -20)

                PillMascot(mood: phase >= 2 ? .excited : .sleepy)
                    .frame(width: 150)
                    .offset(x: 110, y: 80)
                    .rotationEffect(.degrees(phase >= 2 ? -6 : 4))

                BellGraphic()
                    .frame(width: 46, height: 50)
                    .rotationEffect(.degrees(phase == 2 ? 18 : (phase == 3 ? -18 : 0)), anchor: .top)
                    .offset(x: 110, y: -80)
                    .scaleEffect(phase >= 2 ? 1.1 : 0.9)

                if phase >= 2 {
                    HStack(spacing: 10) {
                        Image(systemName: "pills.fill")
                            .foregroundStyle(Theme.pink)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text("Pill time").font(.system(.subheadline, design: .rounded, weight: .bold))
                                PillGraphic(size: 18, angle: .degrees(-30))
                            }
                            Text("Take ONE pill now.").font(.system(.caption, design: .rounded))
                        }
                        .foregroundStyle(Theme.ink)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(.white)
                            .shadow(color: Theme.ink.opacity(0.15), radius: 10, y: 5)
                    )
                    .offset(x: -70, y: 100)          // clears the 270pt frame so it never crowds the headline
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
        } animation: { phase in
            switch phase {
            case 0: return .easeInOut(duration: 0.4).delay(0.5)
            case 1: return .easeInOut(duration: 1.0)
            case 2: return .spring(duration: 0.45, bounce: 0.5).delay(0.2)
            default: return .easeInOut(duration: 0.25).delay(1.2)
            }
        }
        .frame(height: 270)
    }
}

/// A bell drawn in the same flat, glossy style as the mascot.
struct BellGraphic: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                BellShape()
                    .fill(LinearGradient(colors: [Color(hex: 0xFFB05C), Theme.warning], startPoint: .top, endPoint: .bottom))
                    .shadow(color: Theme.warning.opacity(0.35), radius: 6, y: 4)
                BellShape()
                    .stroke(Color(hex: 0xD96F2B).opacity(0.5), lineWidth: 1.5)
                Ellipse()
                    .fill(.white.opacity(0.5))
                    .frame(width: w * 0.18, height: h * 0.12)
                    .rotationEffect(.degrees(-30))
                    .position(x: w * 0.36, y: h * 0.28)
                Circle()
                    .fill(Color(hex: 0xD96F2B))
                    .frame(width: w * 0.22, height: w * 0.22)
                    .position(x: w / 2, y: h * 0.9)
                Circle()
                    .fill(Color(hex: 0xD96F2B))
                    .frame(width: w * 0.16, height: w * 0.16)
                    .position(x: w / 2, y: h * 0.06)
            }
        }
    }
}

struct BellShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        p.move(to: CGPoint(x: w * 0.08, y: h * 0.78))
        p.addQuadCurve(to: CGPoint(x: w * 0.2, y: h * 0.42), control: CGPoint(x: w * 0.2, y: h * 0.7))
        p.addQuadCurve(to: CGPoint(x: w * 0.5, y: h * 0.08), control: CGPoint(x: w * 0.2, y: h * 0.1))
        p.addQuadCurve(to: CGPoint(x: w * 0.8, y: h * 0.42), control: CGPoint(x: w * 0.8, y: h * 0.1))
        p.addQuadCurve(to: CGPoint(x: w * 0.92, y: h * 0.78), control: CGPoint(x: w * 0.8, y: h * 0.7))
        p.addQuadCurve(to: CGPoint(x: w * 0.08, y: h * 0.78), control: CGPoint(x: w * 0.5, y: h * 0.9))
        p.closeSubpath()
        return p
    }
}

struct ClockFace: View {
    var hourAngle: Double
    var minuteAngle: Double

    var body: some View {
        ZStack {
            Circle()
                .fill(.white)
                .shadow(color: Theme.ink.opacity(0.12), radius: 12, y: 6)
            Circle()
                .strokeBorder(Theme.blush, lineWidth: 8)
            ForEach(0..<12, id: \.self) { i in
                Capsule()
                    .fill(i % 3 == 0 ? Theme.deepPink : Theme.blush)
                    .frame(width: 4, height: i % 3 == 0 ? 14 : 8)
                    .offset(y: -66)
                    .rotationEffect(.degrees(Double(i) * 30))
            }
            Capsule()
                .fill(Theme.ink)
                .frame(width: 6, height: 44)
                .offset(y: -22)
                .rotationEffect(.degrees(hourAngle))
            Capsule()
                .fill(Theme.pink)
                .frame(width: 4, height: 60)
                .offset(y: -30)
                .rotationEffect(.degrees(minuteAngle))
            Circle()
                .fill(Theme.deepPink)
                .frame(width: 12, height: 12)
        }
    }
}

// MARK: - Lesson 4: why it matters

struct WhyItMattersArt: View {
    var body: some View {
        PhaseAnimator([0, 1]) { phase in
            ZStack {
                Circle()
                    .fill(Theme.blush.opacity(0.6))
                    .frame(width: 230, height: 230)
                    .scaleEffect(phase == 1 ? 1.06 : 1)
                Image(systemName: "shield.fill")
                    .font(.system(size: 150, weight: .regular))
                    .foregroundStyle(Theme.gradient)
                    .shadow(color: Theme.pink.opacity(0.4), radius: 16, y: 8)
                Image(systemName: "heart.fill")
                    .font(.system(size: 62, weight: .bold))
                    .foregroundStyle(.white)
                    .offset(y: -8)
                    .scaleEffect(phase == 1 ? 1.12 : 1)
                PillMascot(mood: .happy)
                    .frame(width: 120)
                    .offset(x: 95, y: 95)
                    .rotationEffect(.degrees(-8))
            }
            .scaleEffect(0.8)
        } animation: { _ in
            .easeInOut(duration: 0.9)
        }
        .frame(height: 200)
    }
}

// MARK: - Lesson 5: missed a pill

struct MissedPillArt: View {
    var body: some View {
        PhaseAnimator([0, 1]) { phase in
            ZStack {
                BlisterPack(rows: 4, popped: 9, width: 190)
                    .rotationEffect(.degrees(-6))
                    .offset(x: -40, y: 10)
                PillMascot(mood: phase == 0 ? .worried : .happy)
                    .frame(width: 140)
                    .offset(x: 90, y: 100)
                Image(systemName: "questionmark.circle.fill")
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(Theme.warning)
                    .background(Circle().fill(.white).padding(3))
                    .offset(x: 120, y: -50)
                    .rotationEffect(.degrees(phase == 0 ? -10 : 10))
            }
            .scaleEffect(0.7)
        } animation: { _ in
            .easeInOut(duration: 1.2)
        }
        .frame(height: 165)
    }
}

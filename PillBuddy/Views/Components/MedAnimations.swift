import SwiftUI

// MARK: - Hero router

/// Hero animation for a medication page. `key` comes from the catalog's education.animation.
/// `placeboCount` is the pill pack's inert-tablet count (7 for 21 + 7, 4 for 24 + 4, 0 for none); nil takes the key's
/// classic pack: 21 + 7 for the combined pill, all-active for the progestin-only pill.
/// How the generic (fallback) hero tells its story. Featured keys ignore it.
enum HeroVariant: Equatable {
    case standard     // today's behaviour, unchanged
    case asNeeded     // as-needed or controlled substance: calm Pip, hourglass, no celebration beat
    case injection    // weekly/interval shots and pens: a pen injector, calm Pip, a calendar day ticked
    case weekly       // weekly or every-few-weeks pills: a calendar card with one day ringed, a gentle check
}

struct MedicationHero: View {
    let key: String
    let color: MedColor
    var placeboCount: Int? = nil
    var variant: HeroVariant = .standard

    init(key: String, color: MedColor, placeboCount: Int? = nil, variant: HeroVariant = .standard) {
        self.key = key
        self.color = color
        self.placeboCount = placeboCount
        self.variant = variant
    }

    var body: some View {
        switch key {
        case "oral_contraceptive":  OnePillAnimation(placeboCount: placeboCount ?? 7, egg: true)
        case "progestin_only_pill": OnePillAnimation(placeboCount: placeboCount ?? 0, egg: false)
        case "isotretinoin":        IsotretinoinAnimation(color: color)
        case "atorvastatin":        AtorvastatinAnimation(color: color)
        case "lisinopril":          LisinoprilAnimation(color: color)
        case "metformin":           MetforminAnimation(color: color)
        default:                    GenericPillAnimation(color: color, variant: variant)
        }
    }
}

// MARK: - Loop scaffold

/// A looping PhaseAnimator at hero size. With Reduce Motion on, the `rest` phase is shown as a still.
///
/// Loop convention used by every scene: the last visible phase is a `hold`; an `out` phase then fades the moving
/// actors (its pacing carries the hold delay); a hidden 0.01 s `reset` phase moves the now-invisible actors back to
/// their start positions; phase 0 fades them in again. Scenes whose whole story changes state (isotretinoin,
/// atorvastatin, metformin) instead draw the story twice: atorvastatin and metformin cross-fade the ending into a
/// copy of the beginning during `out`; isotretinoin fades the ending out and then the beginning in, so no frame
/// double-exposes its gland. Each then swaps the two identical layers at `reset`. Nothing visible ever teleports.
/// Note that a per-element `.animation(_:value:)` override ignores the phase's delay, so overridden elements must
/// only change in phases where they are meant to move, never in `out`, and must snap (0.01 s) in `reset`.
struct HeroLoop<Scene: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let phases: [Int]
    let rest: Int
    let scene: (Int) -> Scene
    let pacing: (Int) -> Animation?

    init(_ phases: [Int], rest: Int,
         @ViewBuilder scene: @escaping (Int) -> Scene,
         pacing: @escaping (Int) -> Animation?) {
        self.phases = phases
        self.rest = rest
        self.scene = scene
        self.pacing = pacing
    }

    var body: some View {
        Group {
            if reduceMotion || UIAccessibility.isReduceMotionEnabled {
                scene(rest)
            } else {
                PhaseAnimator(phases) { phase in
                    scene(phase)
                } animation: { phase in
                    pacing(phase)
                }
            }
        }
        .frame(height: 270)
    }
}

// MARK: - Shared drawing helpers

/// Soft tinted ground behind every scene so the hero matches its page colour.
struct HeroHalo: View {
    let color: MedColor
    var body: some View {
        Ellipse()
            .fill(color.soft.opacity(0.6))
            .frame(width: 300, height: 210)
            .blur(radius: 6)
    }
}

/// The medication's pill with an optional glow ring (`glow` 0…1).
struct HeroPill: View {
    let color: MedColor
    var glow: Double = 0
    var size: CGFloat = 56
    var angle: Angle = .degrees(-25)

    var body: some View {
        ZStack {
            Circle()
                .fill(color.main.opacity(0.32 * glow))
                .frame(width: size * 1.5, height: size * 1.5)
                .blur(radius: 8)
                .scaleEffect(0.5 + 0.7 * glow)
            Circle()
                .stroke(color.main.opacity(0.45 * glow), lineWidth: 3)
                .frame(width: size * 1.2, height: size * 1.2)
                .scaleEffect(0.6 + 0.5 * glow)
            PillGraphic(size: size, color: color.main, angle: angle)
        }
    }
}

/// Four-point sparkle.
struct SparkleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let rx = rect.width / 2, ry = rect.height / 2
        let pinch: CGFloat = 0.2
        p.move(to: CGPoint(x: c.x, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: c.y), control: CGPoint(x: c.x + rx * pinch, y: c.y - ry * pinch))
        p.addQuadCurve(to: CGPoint(x: c.x, y: rect.maxY), control: CGPoint(x: c.x + rx * pinch, y: c.y + ry * pinch))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: c.y), control: CGPoint(x: c.x - rx * pinch, y: c.y + ry * pinch))
        p.addQuadCurve(to: CGPoint(x: c.x, y: rect.minY), control: CGPoint(x: c.x - rx * pinch, y: c.y - ry * pinch))
        p.closeSubpath()
        return p
    }
}

struct HeroSparkle: View {
    var size: CGFloat = 20
    var tint: Color = .white
    var body: some View {
        SparkleShape()
            .fill(tint)
            .frame(width: size, height: size)
            .shadow(color: tint.opacity(0.5), radius: 4)
            .transition(.scale.combined(with: .opacity))
    }
}

/// Like ArcShape, but animatable so a frown can melt into a smile.
struct SmileShape: Shape {
    var curve: Double
    var animatableData: Double {
        get { curve }
        set { curve = newValue }
    }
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

/// Two dot eyes and a mouth, for giving organs a mood. `smile` -0.5 (frown) … 0.5 (grin).
struct TinyFace: View {
    var smile: Double
    var eyeGap: CGFloat = 12
    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: eyeGap) {
                Circle().fill(Theme.ink).frame(width: 6, height: 6)
                Circle().fill(Theme.ink).frame(width: 6, height: 6)
            }
            SmileShape(curve: smile)
                .stroke(Theme.ink, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .frame(width: 16, height: 8)
        }
    }
}

/// A red blood cell: disc with a dimple and a gloss.
struct BloodCell: View {
    var size: CGFloat = 22
    var body: some View {
        ZStack {
            Circle().fill(Color(hex: 0xE5484D))
            Circle().fill(Color(hex: 0xC9353B)).frame(width: size * 0.42, height: size * 0.42)
            Circle().strokeBorder(Theme.ink.opacity(0.12), lineWidth: 1.5)
            Ellipse()
                .fill(.white.opacity(0.55))
                .frame(width: size * 0.3, height: size * 0.14)
                .rotationEffect(.degrees(-30))
                .offset(x: -size * 0.2, y: -size * 0.24)
        }
        .frame(width: size, height: size)
    }
}

struct HexShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        for i in 0..<6 {
            let a = Double(i) * .pi / 3 - .pi / 6
            let pt = CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

/// A sugar (glucose) hexagon.
struct SugarHex: View {
    var size: CGFloat = 22
    var body: some View {
        ZStack {
            HexShape().fill(Color(hex: 0xFFF3C9))
            HexShape().stroke(Color(hex: 0xE2B441), lineWidth: 2)
            Ellipse()
                .fill(.white.opacity(0.85))
                .frame(width: size * 0.28, height: size * 0.14)
                .rotationEffect(.degrees(-30))
                .offset(x: -size * 0.16, y: -size * 0.22)
        }
        .frame(width: size, height: size)
        .shadow(color: Theme.ink.opacity(0.1), radius: 2, y: 1)
    }
}

struct LiverShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: w * 0.06, y: h * 0.38))
        p.addQuadCurve(to: CGPoint(x: w * 0.42, y: h * 0.06), control: CGPoint(x: w * 0.08, y: h * 0.04))
        p.addQuadCurve(to: CGPoint(x: w * 0.94, y: h * 0.32), control: CGPoint(x: w * 0.82, y: -h * 0.02))
        p.addQuadCurve(to: CGPoint(x: w * 0.68, y: h * 0.9), control: CGPoint(x: w * 1.02, y: h * 0.74))
        p.addQuadCurve(to: CGPoint(x: w * 0.3, y: h * 0.96), control: CGPoint(x: w * 0.5, y: h * 1.08))
        p.addQuadCurve(to: CGPoint(x: w * 0.06, y: h * 0.38), control: CGPoint(x: -w * 0.04, y: h * 0.86))
        p.closeSubpath()
        return p
    }
}

struct LiverCrease: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.width * 0.64, y: rect.height * 0.16))
        p.addQuadCurve(
            to: CGPoint(x: rect.width * 0.7, y: rect.height * 0.82),
            control: CGPoint(x: rect.width * 0.56, y: rect.height * 0.5)
        )
        return p
    }
}

/// A cute liver with a face.
struct LiverGraphic: View {
    var smile: Double = 0.4
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                LiverShape()
                    .fill(LinearGradient(colors: [Color(hex: 0xE38B78), Color(hex: 0xC55F4E)], startPoint: .top, endPoint: .bottom))
                    .shadow(color: Theme.ink.opacity(0.14), radius: 8, y: 4)
                LiverShape()
                    .stroke(Color(hex: 0xA5473A).opacity(0.45), lineWidth: 2)
                LiverCrease()
                    .stroke(Color(hex: 0xA5473A).opacity(0.4), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                Ellipse()
                    .fill(.white.opacity(0.45))
                    .frame(width: w * 0.2, height: h * 0.12)
                    .rotationEffect(.degrees(-25))
                    .position(x: w * 0.26, y: h * 0.24)
                TinyFace(smile: smile)
                    .position(x: w * 0.38, y: h * 0.56)
            }
        }
    }
}

/// A pressure dial. `level` 0 (green, low) … 1 (red, high).
/// With `readout` on, a heart glyph and a HIGH / OK word sit in the free lower half of the face so the dial reads on its own.
/// `wordDelay` puts the word swap inside the phase that moves the needle; `wordSnap` flips it instantly (hidden resets).
struct GaugeDial: View {
    var level: Double
    var size: CGFloat = 92
    var readout: Bool = true
    var wordDelay: Double = 0.55
    var wordSnap: Bool = false

    var body: some View {
        let r = size / 2
        ZStack {
            Circle()
                .fill(.white)
                .shadow(color: Theme.ink.opacity(0.14), radius: 8, y: 4)
            Circle()
                .strokeBorder(Theme.ink.opacity(0.08), lineWidth: 2)
            arc(from: 150, sweep: 80, color: Theme.mint)
            arc(from: 230, sweep: 80, color: Theme.warning)
            arc(from: 310, sweep: 80, color: Theme.danger)
            if readout {
                Image(systemName: "heart.fill")
                    .font(.system(size: size * 0.11, weight: .bold))
                    .foregroundStyle(Theme.danger.opacity(0.6))
                    .offset(y: r * 0.3)
                MeterWord(high: level > 0.6, delay: wordDelay, snap: wordSnap, size: size * 0.115)
                    .offset(y: r * 0.62)
            }
            Capsule()
                .fill(Theme.ink)
                .frame(width: 5, height: r * 0.72)
                .offset(y: -r * 0.36)
                .rotationEffect(.degrees(-120 + level * 240))
            Circle().fill(Theme.ink).frame(width: 12, height: 12)
            Circle().fill(.white).frame(width: 4, height: 4)
        }
        .frame(width: size, height: size)
    }

    private func arc(from start: Double, sweep: Double, color: Color) -> some View {
        Circle()
            .trim(from: 0, to: sweep / 360)
            .stroke(color, style: StrokeStyle(lineWidth: size * 0.11, lineCap: .butt))
            .padding(size * 0.12)
            .rotationEffect(.degrees(start))
    }
}

/// A HIGH / OK word for a meter. The two words never overlap: the old one fades out fully, and only then does the
/// new one fade in, so a mid-transition frame never reads "HOKH". `delay` places the swap inside the phase that moves
/// the needle (a per-element animation ignores the phase's own delay); `snap` flips it instantly for hidden resets.
struct MeterWord: View {
    var high: Bool
    var delay: Double = 0.55
    var snap: Bool = false
    var size: CGFloat = 11

    var body: some View {
        let outward: Animation = snap ? .linear(duration: 0.01) : .easeOut(duration: 0.25).delay(delay)
        let inward: Animation = snap ? .linear(duration: 0.01) : .easeIn(duration: 0.25).delay(delay + 0.35)
        ZStack {
            Text("HIGH")
                .foregroundStyle(Theme.danger)
                .opacity(high ? 1 : 0)
                .animation(high ? inward : outward, value: high)
            Text("OK")
                .foregroundStyle(Theme.mint)
                .opacity(high ? 0 : 1)
                .animation(high ? outward : inward, value: high)
        }
        .font(.system(size: size, weight: .black, design: .rounded))
    }
}

/// A tiny HIGH / OK readout for a meter, in a white capsule. `high` 0…1 is read as a switch at 0.5.
struct MeterLabel: View {
    var high: Double
    var delay: Double = 0.55
    var snap: Bool = false
    var body: some View {
        MeterWord(high: high > 0.5, delay: delay, snap: snap)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                Capsule()
                    .fill(.white)
                    .shadow(color: Theme.ink.opacity(0.1), radius: 4, y: 2)
            )
    }
}

// MARK: - Isotretinoin: the oil gland calms down

struct IsotretinoinAnimation: View {
    let color: MedColor

    // 0 gland pumping · 1 oil rises, pore clogs · 2 pill arrives · 3 gland shrinks, pore clears · 4 clear skin (hold)
    // 5 the clear-skin actors fade out · 6 the beginning's actors fade in · 7 hidden reset. Isotretinoin's effect
    // lasts, so the loop never plays "acne returns": nothing swells back, the start state simply fades in. The two
    // fades are staggered so no frame ever shows two capsules or two glands; the slab and its pore stay throughout.
    private let hold = 4, out = 5, back = 6, reset = 7

    var body: some View {
        HeroLoop([0, 1, 2, 3, 4, 5, 6, 7], rest: 4) { phase in
            scene(phase)
        } pacing: { phase in
            switch phase {
            case 0: return .easeOut(duration: 0.45).delay(0.3)
            case 1: return .easeInOut(duration: 1.1).delay(0.6)
            case 2: return .spring(duration: 0.6, bounce: 0.3).delay(0.5)
            case 3: return .easeInOut(duration: 1.1).delay(0.4)
            case 4: return .spring(duration: 0.5, bounce: 0.5).delay(0.3)
            case 5: return .easeInOut(duration: 0.45).delay(1.4)
            case 6: return .easeOut(duration: 0.6).delay(0.1)
            default: return .linear(duration: 0.01)
            }
        }
    }

    @ViewBuilder
    private func scene(_ phase: Int) -> some View {
        let s = (phase == out || phase == back) ? hold : (phase == reset ? 0 : phase)      // what the live layer shows
        // the pore is part of the stage: narrow once the skin has calmed, widening again as the beginning fades in
        let poreCalm = (s == 3 || s == hold) && phase != back

        ZStack {
            HeroHalo(color: color)

            // stage: the skin block
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xFFDFC6), Color(hex: 0xF7BFA2)], startPoint: .top, endPoint: .bottom))
                .frame(width: 320, height: 120)
                .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(Theme.ink.opacity(0.1), lineWidth: 2))
                .shadow(color: Theme.ink.opacity(0.12), radius: 10, y: 6)
                .offset(y: 58)
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(hex: 0xF2AC90).opacity(0.5))
                .frame(width: 290, height: 40)
                .offset(y: 92)

            // pore channel
            Capsule()
                .fill(Color(hex: 0xD98E70))
                .frame(width: poreCalm ? 6 : 16, height: 48)
                .offset(y: 24)

            // the beginning fades in only once the ending has fully faded out; at the hidden reset the two layers
            // swap while identical
            story(shown: 0, phase: 0)
                .opacity(phase == back ? 1 : 0)
            story(shown: s, phase: phase)
                .opacity((phase == out || phase == back) ? 0 : 1)
        }
    }

    @ViewBuilder
    private func story(shown s: Int, phase: Int) -> some View {
        let calm = s == 3 || s == hold
        let pillHome = s >= 2
        let glandScale: CGFloat = s == 1 ? 1.25 : (s == 0 ? 1.12 : (s == 2 ? 0.95 : 0.62))
        let bumpScale: CGFloat = s == 1 ? 1.18 : (calm ? 0.05 : 1)
        let plugScale: CGFloat = (s == 1 || s == 2) ? 1.1 : (calm ? 0.01 : 0.6)
        let reach: CGFloat = s == 3 ? 1.3 : (s == hold ? 1 : 0.01)

        ZStack {
            // the drug reaching the gland
            Circle()
                .fill(color.main.opacity(0.28))
                .frame(width: 90, height: 90)
                .blur(radius: 10)
                .scaleEffect(reach)
                .opacity(calm ? 1 : 0)
                .offset(y: 78)

            // oil droplets: tucked behind the gland at rest, rising up the duct while it over-produces
            ForEach(0..<3, id: \.self) { i in
                Ellipse()
                    .fill(Color(hex: 0xFFC94D))
                    .overlay(Ellipse().strokeBorder(Color(hex: 0xC98A3A).opacity(0.5), lineWidth: 1.5))
                    .frame(width: 11, height: 14)
                    .scaleEffect(pillHome ? 0.01 : 1)
                    .opacity(pillHome ? 0 : 1)
                    .offset(dropletOffset(i, shown: s))
                    .animation(dropletAnimation(i, phase: phase), value: phase)
            }

            // oil gland: one soft lobe
            ZStack {
                Ellipse()
                    .fill(LinearGradient(colors: [Color(hex: 0xFFE08A), Color(hex: 0xF2B441)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 66, height: 50)
                Ellipse()
                    .strokeBorder(Color(hex: 0xC98A3A).opacity(0.5), lineWidth: 2)
                    .frame(width: 66, height: 50)
                Ellipse()
                    .fill(.white.opacity(0.5))
                    .frame(width: 14, height: 7)
                    .rotationEffect(.degrees(-25))
                    .offset(x: -18, y: -12)
                TinyFace(smile: calm ? 0.45 : -0.35).offset(y: 4)
            }
            .scaleEffect(glandScale)
            .shadow(color: Color(hex: 0xC98A3A).opacity(calm ? 0.1 : 0.35), radius: 8, y: 3)
            .offset(y: 80)

            // inflamed bump on the surface + the plug in the pore
            Ellipse()
                .fill(LinearGradient(colors: [Color(hex: 0xFF8E8E), Color(hex: 0xF25F5F)], startPoint: .top, endPoint: .bottom))
                .frame(width: 66, height: 30)
                .overlay(Ellipse().strokeBorder(Theme.ink.opacity(0.1), lineWidth: 1.5))
                .scaleEffect(bumpScale)
                .opacity(calm ? 0 : 1)
                .offset(y: -3)
            Circle()
                .fill(Color(hex: 0xC98A3A))
                .frame(width: 16, height: 16)
                .scaleEffect(plugScale)
                .opacity(calm ? 0 : 1)
                .offset(y: -4)

            if s == hold {
                HeroSparkle(size: 24, tint: color.main).offset(x: -70, y: -40)
                HeroSparkle(size: 16, tint: .white).offset(x: 62, y: -32)
                HeroSparkle(size: 12, tint: color.main).offset(x: 38, y: -52)
            }

            HeroPill(color: color, glow: (s == 2 || s == 3) ? 1 : 0, angle: .degrees(pillHome ? -10 : -30))
                .offset(x: pillHome ? 0 : 112, y: pillHome ? -72 : -82)
        }
    }

    private func dropletOffset(_ i: Int, shown s: Int) -> CGSize {
        switch s {
        case 1:
            return CGSize(width: [-4, 4, 0][i], height: [8, 14, -8][i])       // in the duct
        default:
            return CGSize(width: [-8, 8, 0][i], height: [72, 68, 64][i])      // hidden inside the gland
        }
    }

    private func dropletAnimation(_ i: Int, phase: Int) -> Animation {
        switch phase {
        case 1: return .easeInOut(duration: 0.8).delay(0.6 + Double(i) * 0.12)
        case 2: return .easeOut(duration: 0.35).delay(0.5)
        default: return .linear(duration: 0.01)
        }
    }
}

// MARK: - Atorvastatin: the liver makes less cholesterol

/// A teardrop with the point at the top, for a drip hanging off an organ.
struct DripShape: Shape {
    func path(in rect: CGRect) -> Path {
        let r = rect.width / 2
        let cy = rect.maxY - r                       // centre of the round bottom
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: cy), control: CGPoint(x: rect.maxX, y: cy - r * 0.4))
        p.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: cy), control: CGPoint(x: rect.minX, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY), control: CGPoint(x: rect.minX, y: cy - r * 0.4))
        p.closeSubpath()
        return p
    }
}

/// A cholesterol drip, in the plaque's yellow.
struct DripGraphic: View {
    var size: CGFloat = 17
    var body: some View {
        ZStack {
            DripShape().fill(Color(hex: 0xF7CE5B))
            DripShape().stroke(Color(hex: 0xC98A3A).opacity(0.5), lineWidth: 1.5)
        }
        .frame(width: size * 0.78, height: size)
    }
}

struct AtorvastatinAnimation: View {
    let color: MedColor

    // 0 liver churning, a drip swells on its lower lobe · 1 the drip falls into the bloodstream, is carried along to the
    // plaque and merges (plaque grows); a second drip swells · 2 the second drip falls and merges (plaque grows again),
    // and nothing new forms · 3 pill docks, liver smiles · 4 plaque shrinks · 5 free flow (hold) · 6 the healthy state
    // cross-fades into the beginning · 7 hidden reset.
    // Drips exist only in phases 0–2: each one finishes (lands and fades) inside its own phase, the last of them well
    // before the dock phase starts, so no frame ever shows a drip beside a smiling liver, and nothing travels back up
    // to the liver. The cross-faded copy of the beginning is drawn in its reset state, so it carries no drip either.
    private let hold = 5, out = 6, reset = 7

    var body: some View {
        HeroLoop([0, 1, 2, 3, 4, 5, 6, 7], rest: 5) { phase in
            scene(phase)
        } pacing: { phase in
            switch phase {
            case 0: return .easeOut(duration: 0.45).delay(0.3)
            case 1: return .easeOut(duration: 0.4).delay(0.9)      // the plaque bump lands as the first drip merges
            case 2: return .easeOut(duration: 0.4).delay(0.9)      // and again for the second; the drip is gone by 1.05 s
            case 3: return .spring(duration: 0.6, bounce: 0.3).delay(0.5)
            case 4: return .easeInOut(duration: 1.0).delay(0.4)
            case 5: return .easeInOut(duration: 1.0).delay(0.3)
            case 6: return .easeInOut(duration: 0.7).delay(1.2)
            default: return .linear(duration: 0.01)
            }
        }
    }

    @ViewBuilder
    private func scene(_ phase: Int) -> some View {
        let s = phase == out ? hold : (phase == reset ? 0 : phase)

        ZStack {
            HeroHalo(color: color)

            // stage: artery
            Capsule()
                .fill(Color(hex: 0xF08A94))
                .frame(width: 320, height: 58)
                .overlay(Capsule().strokeBorder(Theme.ink.opacity(0.1), lineWidth: 2))
                .shadow(color: Theme.ink.opacity(0.1), radius: 8, y: 4)
                .offset(y: 72)
            Capsule()
                .fill(Color(hex: 0xFFD6DA))
                .frame(width: 306, height: 42)
                .offset(y: 72)

            // the beginning (as it looks at the hidden reset: no drip yet), cross-faded in beneath the ending; at the
            // reset the two layers swap while identical, and phase 0 then swells the first drip on the live layer
            story(shown: 0, phase: reset)
                .opacity(phase == out ? 1 : 0)
            story(shown: s, phase: phase)
                .opacity(phase == out ? 0 : 1)
        }
    }

    @ViewBuilder
    private func story(shown s: Int, phase: Int) -> some View {
        let treated = s >= 3
        let plaqueScale: CGFloat = s == 0 ? 0.65 : (s == 1 ? 0.9 : ((s == 2 || s == 3) ? 1.15 : (s == 4 ? 0.55 : 0.01)))
        let glow: Double = s == 3 ? 1 : (s == 4 ? 0.6 : (s == hold ? 1 : 0))     // pulses into the liver

        ZStack {
            // the drips, under everything else: each hangs from behind the liver's lower lobe and slides in behind the
            // plaque as it merges
            ForEach(0..<2, id: \.self) { i in
                drip(i, shown: s, phase: phase)
            }

            // plaque piled on the lower wall
            ZStack {
                Ellipse().fill(Color(hex: 0xF7CE5B)).frame(width: 36, height: 22).offset(x: -14, y: 4)
                Ellipse().fill(Color(hex: 0xF7CE5B)).frame(width: 30, height: 18).offset(x: 14, y: 6)
                Ellipse().fill(Color(hex: 0xFFE08A)).frame(width: 24, height: 14).offset(x: 0, y: -4)
                Ellipse().strokeBorder(Color(hex: 0xC98A3A).opacity(0.4), lineWidth: 1.5).frame(width: 36, height: 22).offset(x: -14, y: 4)
                Ellipse().strokeBorder(Color(hex: 0xC98A3A).opacity(0.4), lineWidth: 1.5).frame(width: 30, height: 18).offset(x: 14, y: 6)
            }
            .scaleEffect(plaqueScale, anchor: .bottom)
            .offset(x: 44, y: 84)

            // blood cells wait at the entrance while the liver drips, queue up behind the plaque as the statin docks,
            // then flow once it has shrunk
            ForEach(0..<4, id: \.self) { i in
                BloodCell(size: 20)
                    .offset(x: cellX(i, shown: s), y: 72 + [-8, 6, -4, 8][i])
            }

            LiverGraphic(smile: treated ? 0.45 : -0.3)
                .frame(width: 130, height: 95)
                .scaleEffect(s == 3 ? 1.06 : 1)
                .offset(x: -95, y: -42)

            if s == hold {
                HeroSparkle(size: 22, tint: color.main).offset(x: 60, y: 56)
                HeroSparkle(size: 14, tint: .white).offset(x: 24, y: 92)
                HeroSparkle(size: 12, tint: color.main).offset(x: 100, y: 88)
            }

            // stops ~20pt short of the liver's outline; only the glow ring reaches in
            HeroPill(color: color, glow: glow, angle: .degrees(treated ? -12 : -30))
                .offset(x: treated ? 10 : 118, y: treated ? -60 : -80)
        }
    }

    /// Drip `i` swells on the liver's lower lobe in phase `i` and, in phase `i + 1`, falls into the bloodstream, is
    /// carried along the lumen to the plaque and fades as it slides in behind it. Its tip is tucked behind the liver's
    /// edge, and its lane (x -54 → 30 at y 78) stays clear of the cells, which are still at the entrance.
    /// Before it swells the drip sits at the lip at scale 0.01; after it merges it stays at the plaque at opacity 0, and
    /// the hidden reset snaps it back. Every per-element animation here ends inside the phase that starts it.
    @ViewBuilder
    private func drip(_ i: Int, shown s: Int, phase: Int) -> some View {
        let fallen = s > i
        let swollen = fallen || phase == i

        DripGraphic()
            .scaleEffect(swollen ? 1 : 0.01, anchor: .top)
            .animation(dripSwell(i, phase: phase), value: phase)
            .opacity(fallen ? 0 : 1)
            .animation(dripMerge(i, phase: phase), value: phase)
            .offset(y: fallen ? 78 : -6)
            .animation(dripFall(i, phase: phase), value: phase)
            .offset(x: fallen ? 30 : -54)
            .animation(dripCarry(i, phase: phase), value: phase)
    }

    /// The drop forms with a little wobble: the first one during the opening beat, the second while the first is
    /// being carried away.
    private func dripSwell(_ i: Int, phase: Int) -> Animation {
        phase == i ? .spring(duration: 0.4, bounce: 0.4).delay(i == 0 ? 0.2 : 0.7) : .linear(duration: 0.01)
    }

    private func dripFall(_ i: Int, phase: Int) -> Animation {
        phase == i + 1 ? .easeIn(duration: 0.45).delay(0.05) : .linear(duration: 0.01)
    }

    /// Starts as the drop hits the stream, so it curves into the flow rather than cornering.
    private func dripCarry(_ i: Int, phase: Int) -> Animation {
        phase == i + 1 ? .easeInOut(duration: 0.65).delay(0.35) : .linear(duration: 0.01)
    }

    /// Fades over the last stretch of the carry, ending at 1.05 s, before the phase's 1.3 s is up.
    private func dripMerge(_ i: Int, phase: Int) -> Animation {
        phase == i + 1 ? .easeIn(duration: 0.25).delay(0.8) : .linear(duration: 0.01)
    }

    private func cellX(_ i: Int, shown s: Int) -> CGFloat {
        let base = CGFloat(i) * 22
        switch s {
        case 3: return -60 + base * 0.8
        case 4: return -30 + base * 0.8
        case 5: return 60 + base * 1.1
        default: return -140 + base
        }
    }
}

// MARK: - Lisinopril: the vessel relaxes and the pressure drops

struct LisinoprilAnimation: View {
    let color: MedColor

    // 0 tense, narrow · 1 cells squeeze through, gauge in the red · 2 pill arrives · 3 wall relaxes, needle drops
    // 4 free flow (hold) · 5 pill, sparkles and cells fade · 6 hidden reset (the cells go back to the entrance while
    // invisible) · 7 fresh cells fade in at the entrance, round, in the still-relaxed vessel · 8 the dose wears off:
    // the wall re-tenses around them over a second or so and the needle climbs (true for lisinopril, which is why you
    // keep taking it) · then 0 fades the next pill in. The vessel only ever constricts with cells inside it.
    private let hold = 4, fade = 5, reset = 6, refill = 7, wear = 8

    var body: some View {
        HeroLoop([0, 1, 2, 3, 4, 5, 6, 7, 8], rest: 4) { phase in
            scene(phase)
        } pacing: { phase in
            switch phase {
            case 0: return .easeOut(duration: 0.45).delay(0.3)
            case 1: return .easeInOut(duration: 0.9).delay(0.4)
            case 2: return .spring(duration: 0.6, bounce: 0.3).delay(0.4)
            case 3: return .easeInOut(duration: 1.1).delay(0.3)
            case 4: return .easeInOut(duration: 0.9).delay(0.3)
            case 5: return .easeInOut(duration: 0.5).delay(1.3)
            case 6: return .linear(duration: 0.01)
            case 7: return .easeOut(duration: 0.5).delay(0.15)
            case 8: return .easeInOut(duration: 1.3).delay(0.4)
            default: return .linear(duration: 0.01)
            }
        }
    }

    @ViewBuilder
    private func scene(_ phase: Int) -> some View {
        let relaxed = phase >= 3 && phase <= refill
        let treated = phase >= 2 && phase <= fade
        let pill: Double = phase <= hold ? 1 : 0
        let cells: Double = (phase == fade || phase == reset) ? 0 : 1
        let lumen: CGFloat = relaxed ? 70 : 34
        let wall: CGFloat = relaxed ? 10 : 16
        let level: Double = phase == 1 ? 0.95 : (phase == 2 ? 0.9 : (phase == 3 ? 0.22 : (relaxed ? 0.18 : 0.88)))

        ZStack {
            HeroHalo(color: color)

            // vessel wall + lumen
            Capsule()
                .fill(relaxed ? Color(hex: 0xF29AA3) : Color(hex: 0xD64550))
                .frame(width: 330, height: lumen + wall * 2)
                .overlay(Capsule().strokeBorder(Theme.ink.opacity(0.1), lineWidth: 2))
                .shadow(color: Theme.ink.opacity(0.12), radius: 8, y: 4)
                .offset(y: 30)
            Capsule()
                .fill(Color(hex: 0xFFD6DA))
                .frame(width: 330 - wall * 2, height: lumen)
                .offset(y: 30)

            // tension marks: gone as soon as the wall starts to relax, back only once it is nearly tense again, so a
            // half-way frame of the re-tensing wall never reads as already constricted
            ForEach(0..<6, id: \.self) { i in
                Capsule()
                    .fill(Theme.ink.opacity(0.28))
                    .frame(width: 3, height: 12)
                    .rotationEffect(.degrees(i % 2 == 0 ? -18 : 18))
                    .opacity(relaxed ? 0 : 1)
                    .animation(tickAnimation(phase: phase), value: relaxed)
                    .offset(x: -125 + CGFloat(i) * 50, y: 30 - lumen / 2 - wall / 2)
            }

            // blood cells: squished while tense, round when relaxed
            ForEach(0..<5, id: \.self) { i in
                BloodCell(size: 24)
                    .scaleEffect(x: relaxed ? 1 : 1.2, y: relaxed ? 1 : 0.68)
                    .opacity(cells)
                    .offset(x: cellX(i, phase: phase), y: 30 + (relaxed ? [-18, 12, -6, 16, -14][i] : [-2, 2, -1, 3, 0][i]))
            }

            GaugeDial(level: level, size: 88, wordSnap: phase == reset)
                .rotationEffect(.degrees(phase == 1 ? 2 : 0))
                .offset(x: 108, y: -70)

            if phase == hold {
                HeroSparkle(size: 22, tint: color.main).offset(x: 52, y: -104)
                HeroSparkle(size: 14, tint: .white).offset(x: 160, y: -18)
                HeroSparkle(size: 12, tint: color.main).offset(x: -140, y: 96)
            }

            HeroPill(color: color, glow: (phase == 2 || phase == 3) ? 1 : 0, angle: .degrees(treated ? -12 : -30))
                .opacity(pill)
                .offset(x: treated ? -20 : -112, y: treated ? -74 : -82)
        }
    }

    /// Cells cross left to right, fade out at the far end, and snap back to the entrance (unseen) at the reset.
    private func cellX(_ i: Int, phase: Int) -> CGFloat {
        let base = CGFloat(i)
        switch phase {
        case 1: return -100 + base * 40
        case 2: return -85 + base * 40
        case 3: return -80 + base * 38
        case 4, 5: return -10 + base * 38
        default: return -140 + base * 40
        }
    }

    /// The marks only change in the two phases where the wall moves; they vanish early and return late.
    private func tickAnimation(phase: Int) -> Animation {
        switch phase {
        case 3: return .easeOut(duration: 0.3).delay(0.3)
        case wear: return .easeIn(duration: 0.4).delay(1.1)
        default: return .linear(duration: 0.01)
        }
    }
}

// MARK: - Metformin: the liver turns its sugar output down

struct MetforminAnimation: View {
    let color: MedColor

    // One story. The liver pours sugar into the blood one hex at a time out of a single port while the meter climbs
    // into the red; the pill reaches the liver and glows; the pour drops to a trickle; only then does the meter settle
    // to green.
    // 0 liver busy · 1 three hexes pour, meter climbs · 2 pill arrives, another hex is mid-release · 3 trickle, meter
    // easing · 4 settled, green (hold) · 5 the settled state cross-fades into the beginning · 6 hidden reset.
    private let hold = 4, out = 5, reset = 6
    private let vesselY: CGFloat = 36

    var body: some View {
        HeroLoop([0, 1, 2, 3, 4, 5, 6], rest: 4) { phase in
            scene(phase)
        } pacing: { phase in
            switch phase {
            case 0: return .easeOut(duration: 0.45).delay(0.3)
            case 1: return .easeInOut(duration: 1.7).delay(0.3)
            case 2: return .spring(duration: 0.6, bounce: 0.3).delay(0.3)
            case 3: return .easeInOut(duration: 1.0).delay(0.3)
            case 4: return .easeInOut(duration: 0.9).delay(0.2)
            case 5: return .easeInOut(duration: 0.7).delay(1.2)
            default: return .linear(duration: 0.01)
            }
        }
    }

    @ViewBuilder
    private func scene(_ phase: Int) -> some View {
        let s = phase == out ? hold : (phase == reset ? 0 : phase)

        ZStack {
            HeroHalo(color: color)

            // stage: the bloodstream
            Capsule()
                .fill(Color(hex: 0xF08A94))
                .frame(width: 330, height: 54)
                .overlay(Capsule().strokeBorder(Theme.ink.opacity(0.1), lineWidth: 2))
                .shadow(color: Theme.ink.opacity(0.1), radius: 8, y: 4)
                .offset(y: vesselY)
            Capsule()
                .fill(Color(hex: 0xFFD6DA))
                .frame(width: 316, height: 38)
                .offset(y: vesselY)

            // the beginning, cross-faded in beneath the ending; at the hidden reset the two layers swap while identical
            story(shown: 0, phase: 0)
                .opacity(phase == out ? 1 : 0)
            story(shown: s, phase: phase)
                .opacity(phase == out ? 0 : 1)

            // the meter lives on the stage, not in the cross-faded layers, so its label is never blank: during the
            // cross-fade it runs ahead into the beginning, the bar climbing back into the red (the dose is wearing
            // off) while the word swaps OK → HIGH inside that same window.
            meter(shown: phase == out ? 0 : s, phase: phase)
        }
    }

    @ViewBuilder
    private func meter(shown s: Int, phase: Int) -> some View {
        let level: CGFloat = s == 0 ? 0.62 : ((s == 1 || s == 2) ? 0.92 : (s == 3 ? 0.55 : 0.3))
        let high = level > 0.5

        HStack(spacing: 8) {
            Image(systemName: "drop.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(high ? Theme.danger : Theme.mint)
            ZStack(alignment: .leading) {
                Capsule().fill(.white)
                Capsule()
                    .fill(high ? Theme.danger : Theme.mint)
                    .frame(width: 150 * level)
                    .padding(3)
                Capsule().strokeBorder(Theme.ink.opacity(0.12), lineWidth: 2)
            }
            .frame(width: 150, height: 18)
            .shadow(color: Theme.ink.opacity(0.1), radius: 6, y: 3)
            MeterLabel(high: high ? 1 : 0, delay: phase == out ? 1.25 : 0.55, snap: phase == reset)
        }
        .offset(x: -30, y: 104)
    }

    @ViewBuilder
    private func story(shown s: Int, phase: Int) -> some View {
        let treated = s >= 2
        let glow: Double = s == 2 ? 1 : (s == 3 ? 0.6 : (s == hold ? 1 : 0))

        ZStack {
            // sugar, drawn under the liver so each hex emerges from behind its edge through the one port
            ForEach(0..<4, id: \.self) { i in
                SugarHex(size: 20)
                    .scaleEffect(hexScale(i, shown: s))
                    .opacity(hexOpacity(i, shown: s))
                    .offset(hexOffset(i, shown: s))
                    .animation(hexAnimation(phase: phase, index: i), value: phase)
            }

            LiverGraphic(smile: s >= 3 ? 0.45 : (s == 2 ? 0.05 : -0.3))
                .frame(width: 130, height: 95)
                .scaleEffect(s == 2 ? 1.06 : 1)
                .offset(x: -90, y: -52)

            // the port the sugar leaves through
            ZStack {
                Ellipse().fill(Color(hex: 0xA5473A)).frame(width: 16, height: 10)
                Ellipse()
                    .fill(Color(hex: 0xFFF3C9).opacity(s >= 3 ? 0.25 : 0.7))
                    .frame(width: 9, height: 5)
                    .offset(y: 1)
            }
            .offset(x: -44, y: -27)

            // stops short of the liver; the glow ring is what touches it
            HeroPill(color: color, glow: glow, angle: .degrees(treated ? -12 : -30))
                .offset(x: treated ? 22 : 112, y: treated ? -62 : -82)
        }
    }

    /// Hexes 0–2 are the pre-pill pour; hex 3 is the one still leaving as the pill lands, which becomes the trickle.
    /// Every path ends inside the lumen's straight run (inner half-width 158, rounded ends from x = 139, hex 20 wide,
    /// so centres stay ≤ 126): a hex shrinks and fades out on its way along the lumen and never touches the wall.
    private func hexOffset(_ i: Int, shown s: Int) -> CGSize {
        let port = CGSize(width: -62, height: -38)                 // inside the liver, behind its edge
        if i == 3 {
            switch s {
            case 2: return CGSize(width: -34, height: -6)
            case 3: return CGSize(width: -2, height: vesselY + 4)
            case 4: return CGSize(width: 84, height: vesselY + 4)
            default: return port
            }
        }
        let lane = vesselY + (i % 2 == 0 ? -2 : 4)
        let xs: [CGFloat]
        switch s {
        case 1: xs = [64, 22, -20]
        case 2: xs = [112, 70, 28]
        case 3: xs = [126, 98, 66]
        case 4: xs = [126, 98, 104]
        default: return port
        }
        return CGSize(width: xs[i], height: lane)
    }

    /// A hex that is fading out also shrinks, so it reads as carried off rather than as a ghost on the wall.
    private func hexScale(_ i: Int, shown s: Int) -> CGFloat {
        if i == 3 { return s == 2 ? 0.85 : (s >= 3 ? 0.6 : 0.9) }
        return hexOpacity(i, shown: s) == 0 ? 0.6 : 1
    }

    private func hexOpacity(_ i: Int, shown s: Int) -> Double {
        if i == 3 { return 1 }
        switch s {
        case 3: return i == 2 ? 1 : 0        // the first two have been carried away
        case 4: return 0
        default: return 1
        }
    }

    private func hexAnimation(phase: Int, index i: Int) -> Animation {
        switch phase {
        case 1: return i < 3 ? .easeInOut(duration: 0.9).delay(0.3 + Double(i) * 0.4) : .linear(duration: 0.01)
        case 2: return .easeInOut(duration: 0.8).delay(0.1)
        case 3: return .easeInOut(duration: 1.0).delay(0.2)
        case 4: return .easeInOut(duration: 0.9).delay(0.1)
        default: return .linear(duration: 0.01)
        }
    }
}
// MARK: - Generic: one capsule from the bottle, on time

struct GenericPillAnimation: View {
    let color: MedColor
    let variant: HeroVariant
    private let mascotWidth: CGFloat = 200
    private let mascotOffset = CGSize(width: 45, height: 25)

    init(color: MedColor, variant: HeroVariant = .standard) {
        self.color = color
        self.variant = variant
    }

    // 0 rest · 1 bottle tips, capsule pops out · 2 into the open mouth · 3 swallow · 4 excited + check · 5 wink (hold)
    // 6 check fades while the clock runs on · 7 hidden reset (capsule back in the bottle while invisible)
    // .asNeeded: Pip stays happy throughout (4 is a quiet beat), no check; an hourglass runs instead of the clock and
    //   turns over in 6 (its drawing is point-symmetric, so the hidden reset matches the turned glass).
    // .weekly: no bottle; one tablet lifts off a "1×/wk" tag. Pip happy at 4, wink at 5; a calendar card replaces the
    //   clock, its dose day rings in 1 and the ring pulses in 4 (no check: the page may say "Not due today"); it fades in 6. .injection has its own scene (GenericInjectionAnimation).
    private let hold = 5, out = 6, reset = 7

    var body: some View {
        if variant == .injection {
            GenericInjectionAnimation(color: color)
        } else {
            pillLoop
        }
    }

    private var pillLoop: some View {
        HeroLoop([0, 1, 2, 3, 4, 5, 6, 7], rest: 5) { phase in
            scene(phase)
        } pacing: { phase in
            switch phase {
            case 0: return .easeOut(duration: 0.4).delay(0.5)
            case 1: return .spring(duration: 0.6, bounce: 0.3).delay(0.5)
            case 2: return .easeInOut(duration: 0.7).delay(0.2)
            case 3: return .easeIn(duration: 0.3)
            case 4:
                switch variant {
                case .asNeeded: return .easeInOut(duration: 0.4)
                case .weekly: return .spring(duration: 0.5, bounce: 0.15)
                default: return .spring(duration: 0.5, bounce: 0.4)
                }
            case 5: return .easeInOut(duration: 0.4).delay(0.5)
            case 6: return .easeInOut(duration: 0.5).delay(1.0)
            default: return .linear(duration: 0.01)
            }
        }
    }

    private func mood(_ s: Int) -> PillMascot.Mood {
        switch variant {
        case .standard: return s == 4 ? .excited : (s == hold ? .wink : .happy)
        case .weekly: return s == hold ? .wink : .happy
        default: return .happy
        }
    }

    @ViewBuilder
    private func scene(_ phase: Int) -> some View {
        let s = phase == out ? hold : (phase == reset ? 0 : phase)
        let tipped = s == 1 || s == 2
        let capOn = s == 0 || s >= 4
        let mouth = CGSize(width: mascotOffset.width + mascotWidth * 0.16, height: mascotOffset.height + mascotWidth * 0.13)
        // the minute hand only ever sweeps forward: it runs on to 12 as the loop ends, which is where it restarts
        let minute: Double = phase == out ? 360 : (phase == reset ? 0 : Double(phase) * 15)

        ZStack {
            HeroHalo(color: color)

            PillMascot(
                mood: mood(s),
                mouthOpen: (s == 2 || s == 3) ? 1 : 0
            )
            .frame(width: mascotWidth)
            .offset(mascotOffset)
            .scaleEffect(variant == .standard && s == 4 ? 1.06 : 1)

            switch variant {
            case .asNeeded:
                // sand runs 0.2 → 0.8 over the loop; turned over, 0.8 reads exactly as upright 0.2
                HeroHourglass(
                    color: color,
                    drained: 0.2 + 0.12 * Double(s),
                    flow: (phase >= 1 && phase <= hold) ? 1 : 0
                )
                .rotationEffect(.degrees(phase == out ? 180 : 0))
                .shadow(color: Theme.ink.opacity(0.12), radius: 8, y: 4)   // after the turn, so it stays below
                .offset(x: 120, y: -84)
            case .weekly:
                HeroCalendarCard(
                    color: color,
                    ring: s >= 1 ? 1 : 0,
                    ringOpacity: (phase == out || phase == reset) ? 0 : 1,
                    ringScale: phase == 4 ? 1.3 : 1
                )
                .offset(x: 120, y: -80)
            default:
                ClockFace(hourAngle: 240, minuteAngle: minute)
                    .frame(width: 170, height: 170)
                    .scaleEffect(0.38)
                    .offset(x: 120, y: -85)
            }

            if variant == .weekly {
                // one tablet waits on its "once a week" tag; it fades back in there after the hidden reset
                Text("1×/wk")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(color.deep)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(.white))
                    .overlay(Capsule().strokeBorder(color.main.opacity(0.4), lineWidth: 2))
                    .shadow(color: Theme.ink.opacity(0.12), radius: 6, y: 3)
                    .offset(x: -105, y: 50)

                PillGraphic(size: 40, color: color.main, angle: .degrees(s == 1 ? 30 : (s >= 2 ? 60 : 0)))
                    .scaleEffect(s == 3 ? 0.05 : 1)
                    .opacity((phase == reset || s >= 4) ? 0 : 1)
                    .offset(weeklyTabletOffset(shown: s, mouth: mouth))
            } else {
                // the cap, set down while the bottle pours
                if !capOn {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(color.deep)
                        .frame(width: 44, height: 16)
                        .rotationEffect(.degrees(24))
                        .offset(x: -142, y: 60)
                        .transition(.identity)
                }

                PillBottle(color: color, capOn: capOn)
                    .rotationEffect(.degrees(tipped ? 100 : 0))
                    .offset(x: tipped ? -108 : -100, y: tipped ? -52 : 10)

                PillGraphic(size: 40, color: color.main, angle: .degrees(s == 1 ? 30 : (s >= 2 ? 60 : 0)))
                    .scaleEffect(s == 3 ? 0.05 : (s == 0 ? 0.3 : 1))
                    .opacity((s == 0 || s >= 4) ? 0 : 1)
                    .offset(capsuleOffset(shown: s, mouth: mouth))
            }

            // pops in, then shrinks and fades in place (scale before offset, so it never slides towards the centre)
            if variant == .standard {
                let checkShown = phase == 4 || phase == hold
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(Theme.mint)
                    .background(Circle().fill(.white).padding(4))
                    .scaleEffect(checkShown ? 1 : 0.4)
                    .opacity(checkShown ? 1 : 0)
                    .offset(x: 138, y: -22)
            }
        }
    }

    private func weeklyTabletOffset(shown s: Int, mouth: CGSize) -> CGSize {
        switch s {
        case 0: return CGSize(width: -105, height: 12)          // resting on its tag
        case 1: return CGSize(width: -60, height: -34)          // lifted towards Pip
        default: return mouth
        }
    }

    private func capsuleOffset(shown s: Int, mouth: CGSize) -> CGSize {
        switch s {
        case 0: return CGSize(width: -100, height: -30)         // inside the upright bottle
        case 1: return CGSize(width: -44, height: -28)          // just out of the tipped neck
        default: return mouth
        }
    }
}

/// A pill bottle in the app's flat, glossy style, tinted with the medication colour.
struct PillBottle: View {
    let color: MedColor
    var capOn: Bool = true

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xFFF7F0), Color(hex: 0xFFE9D6)], startPoint: .leading, endPoint: .trailing))
                .frame(width: 60, height: 74)
                .offset(y: 12)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(color.main)
                .frame(width: 60, height: 30)
                .overlay(PillGraphic(size: 22, color: .white, secondary: color.soft, angle: .degrees(-25)))
                .offset(y: 16)
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.ink.opacity(0.12), lineWidth: 2)
                .frame(width: 60, height: 74)
                .offset(y: 12)
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Color(hex: 0xFFE9D6))
                .frame(width: 34, height: 14)
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Theme.ink.opacity(0.12), lineWidth: 2))
                .offset(y: -30)
            if capOn {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(color.deep)
                    .frame(width: 44, height: 16)
                    .offset(y: -37)
                    .transition(.identity)
            }
            Capsule()
                .fill(.white.opacity(0.55))
                .frame(width: 6, height: 44)
                .offset(x: -20, y: 6)
        }
        .frame(width: 64, height: 90)
        .shadow(color: Theme.ink.opacity(0.14), radius: 8, y: 5)
    }
}

// MARK: - Generic injection: a pen on its day

struct GenericInjectionAnimation: View {
    let color: MedColor
    private let mascotWidth: CGFloat = 200
    private let mascotOffset = CGSize(width: 45, height: 25)

    // 0 rest, the capped pen stands · 1 cap slides off the tip and fades, the dose day rings · 2 pen swings onto Pip's shoulder
    // 3 press and hold: the button sinks and the window fills · 4 pen lifts, the day gets a small check (hold)
    // 5 pen, cap, ring and check fade · 6 hidden reset (pen upright, cap back on, window empty)
    private let hold = 4, out = 5, reset = 6

    var body: some View {
        HeroLoop([0, 1, 2, 3, 4, 5, 6], rest: 4) { phase in
            scene(phase)
        } pacing: { phase in
            switch phase {
            case 0: return .easeOut(duration: 0.4).delay(0.5)
            case 1: return .spring(duration: 0.6, bounce: 0.25).delay(0.5)
            case 2: return .easeInOut(duration: 0.7).delay(0.2)
            case 3: return .easeInOut(duration: 1.4).delay(0.15)
            case 4: return .spring(duration: 0.5, bounce: 0.15).delay(0.3)
            case 5: return .easeInOut(duration: 0.5).delay(1.2)
            default: return .linear(duration: 0.01)
            }
        }
    }

    @ViewBuilder
    private func scene(_ phase: Int) -> some View {
        let s = phase == out ? hold : (phase == reset ? 0 : phase)
        let shown = phase != out && phase != reset
        let capOn = s == 0
        let angle: Double = s >= 2 ? -45 : 0

        ZStack {
            HeroHalo(color: color)

            PillMascot(mood: .happy)
                .frame(width: mascotWidth)
                .offset(mascotOffset)

            HeroCalendarCard(
                color: color,
                ring: s >= 1 ? 1 : 0,
                ringOpacity: shown ? 1 : 0,
                ticked: phase == hold
            )
            .offset(x: 120, y: -80)

            // pulled straight off the tip and faded; snapped back on while everything is hidden
            PenCap(color: color)
                .offset(capOn ? CGSize(width: -110, height: 55) : CGSize(width: -110, height: 82))
                .opacity(capOn && phase != reset ? 1 : 0)

            PenInjector(color: color, press: s >= 3 ? 1 : 0, dose: s >= 3 ? 1 : 0)
                .rotationEffect(.degrees(angle))
                .shadow(color: Theme.ink.opacity(0.14), radius: 8, y: 5)
                .offset(penOffset(s))
                .opacity(shown ? 1 : 0)
        }
    }

    /// Pen centre. Tilted −45°, the tip sits 40 pt right and 40 pt below it; (−39, −14) is Pip's upper-left shoulder.
    private func penOffset(_ s: Int) -> CGSize {
        switch s {
        case 0: return CGSize(width: -110, height: 5)
        case 1: return CGSize(width: -110, height: -4)
        case 2: return CGSize(width: -79, height: -54)
        case 3: return CGSize(width: -75, height: -50)
        default: return CGSize(width: -90, height: -66)
        }
    }
}

/// A pen injector, needle end down, drawn with shapes. `press` 0…1 sinks the button; `dose` 0…1 fills the window.
/// The frame is centred on the pen; the needle guard's tip is at y = +57. The cap is `PenCap`, drawn separately.
struct PenInjector: View {
    let color: MedColor
    var press: Double = 0
    var dose: Double = 0

    var body: some View {
        ZStack {
            // button, sliding into the body as it is pressed
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(color.deep)
                .frame(width: 18, height: 14)
                .offset(y: -57 + 6 * press)
            // needle guard
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color(hex: 0xEADFE4))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Theme.ink.opacity(0.12), lineWidth: 1.5))
                .frame(width: 18, height: 14)
                .offset(y: 50)
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0xFFF7F0), Color(hex: 0xFFE9D6)], startPoint: .leading, endPoint: .trailing))
                .frame(width: 30, height: 96)
                .offset(y: -4)
            // label band
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(color.main)
                .frame(width: 30, height: 32)
                .offset(y: -24)
            VStack(spacing: 5) {
                Capsule().fill(.white.opacity(0.85)).frame(width: 14, height: 3)
                Capsule().fill(.white.opacity(0.85)).frame(width: 9, height: 3)
            }
            .offset(y: -24)
            // dose window, filling from the bottom
            ZStack(alignment: .bottom) {
                Rectangle().fill(.white)
                Rectangle().fill(color.main).frame(height: 22 * dose)
            }
            .frame(width: 12, height: 22)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Theme.ink.opacity(0.2), lineWidth: 1.5))
            .offset(y: 16)
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(Theme.ink.opacity(0.12), lineWidth: 2)
                .frame(width: 30, height: 96)
                .offset(y: -4)
            Capsule()
                .fill(.white.opacity(0.55))
                .frame(width: 5, height: 50)
                .offset(x: -8, y: -8)
        }
        .frame(width: 40, height: 136)
    }
}

/// The pen's cap. Placed 50 pt below the pen's centre it covers the needle guard.
struct PenCap: View {
    let color: MedColor
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(color.deep)
            Capsule()
                .fill(.white.opacity(0.35))
                .frame(width: 4, height: 20)
                .offset(x: 9, y: 2)
        }
        .frame(width: 34, height: 36)
    }
}

/// A small desk calendar with one dose day. `ring` 0…1 draws the circle round it (`ringScale` pulses it);
/// `ticked` pops a small check on it.
struct HeroCalendarCard: View {
    let color: MedColor
    var ring: Double = 1
    var ringOpacity: Double = 1
    var ringScale: CGFloat = 1
    var ticked: Bool = false

    private let width: CGFloat = 80, height: CGFloat = 78
    private let doseDay = (row: 1, col: 2)

    var body: some View {
        let cell: CGFloat = 10, colGap: CGFloat = 8, rowGap: CGFloat = 7
        let gridX = (width - (cell * 4 + colGap * 3)) / 2
        let gridY: CGFloat = 28
        let dayX = gridX + CGFloat(doseDay.col) * (cell + colGap) + cell / 2
        let dayY = gridY + CGFloat(doseDay.row) * (cell + rowGap) + cell / 2

        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.white)
                .shadow(color: Theme.ink.opacity(0.12), radius: 8, y: 4)
            UnevenRoundedRectangle(topLeadingRadius: 12, topTrailingRadius: 12, style: .continuous)
                .fill(color.main)
                .frame(width: width, height: 20)
                .position(x: width / 2, y: 10)
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.ink.opacity(0.10), lineWidth: 2)
            ForEach(0..<2, id: \.self) { i in
                Capsule()
                    .fill(color.deep)
                    .frame(width: 6, height: 14)
                    .position(x: width / 2 + (i == 0 ? -17 : 17), y: 3)
            }
            ForEach(0..<12, id: \.self) { i in
                let r = i / 4, c = i % 4
                let isDose = r == doseDay.row && c == doseDay.col
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(isDose ? color.main : Theme.blush)
                    .frame(width: cell, height: cell)
                    .position(x: gridX + CGFloat(c) * (cell + colGap) + cell / 2,
                              y: gridY + CGFloat(r) * (cell + rowGap) + cell / 2)
            }
            Circle()
                .trim(from: 0, to: ring)
                .stroke(color.deep, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 22, height: 22)
                .scaleEffect(ringScale)
                .opacity(ringOpacity)
                .position(x: dayX, y: dayY)
            ZStack {
                Circle().fill(Theme.mint)
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(.white)
            }
            .frame(width: 16, height: 16)
            .scaleEffect(ticked ? 1 : 0.4)
            .opacity(ticked ? 1 : 0)
            .position(x: dayX, y: dayY)
        }
        .frame(width: width, height: height)
    }
}

/// A glass hourglass. `drained` 0…1 moves sand from the top bulb to the bottom; `flow` 0…1 shows the falling stream.
/// The drawing is point-symmetric, so turned 180° with `drained` d it looks exactly like upright with 1 − d.
struct HeroHourglass: View {
    let color: MedColor
    var drained: Double
    var flow: Double = 0

    private let glassW: CGFloat = 36, glassH: CGFloat = 52, sandMax: CGFloat = 22

    var body: some View {
        let top = sandMax * (1 - drained)
        let bottom = sandMax * drained
        let stream = max(0, glassH / 2 - bottom)

        ZStack {
            ZStack {
                HourglassGlass().fill(.white)
                ZStack {
                    Rectangle().fill(color.main)
                        .frame(width: glassW, height: top)
                        .position(x: glassW / 2, y: sandMax - top / 2)
                    Rectangle().fill(color.main)
                        .frame(width: glassW, height: bottom)
                        .position(x: glassW / 2, y: glassH - bottom / 2)
                    Rectangle().fill(color.main)
                        .frame(width: 2.5, height: stream)
                        .position(x: glassW / 2, y: glassH / 2 + stream / 2)
                        .opacity(flow)
                }
                .frame(width: glassW, height: glassH)
                .mask(HourglassGlass())
                HourglassGlass().stroke(Theme.ink.opacity(0.18), lineWidth: 2)
            }
            .frame(width: glassW, height: glassH)
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .fill(color.deep)
                .frame(width: 46, height: 8)
                .offset(y: -30)
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .fill(color.deep)
                .frame(width: 46, height: 8)
                .offset(y: 30)
        }
        .frame(width: 46, height: 68)
    }
}

/// Two bulbs meeting at a narrow neck; point-symmetric about the centre.
struct HourglassGlass: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let neck = r.width * 0.07
        let bulge = r.height * 0.1
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.midX + neck, y: r.midY), control: CGPoint(x: r.maxX, y: r.midY - bulge))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY), control: CGPoint(x: r.maxX, y: r.midY + bulge))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.midX - neck, y: r.midY), control: CGPoint(x: r.minX, y: r.midY + bulge))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY), control: CGPoint(x: r.minX, y: r.midY - bulge))
        p.closeSubpath()
        return p
    }
}

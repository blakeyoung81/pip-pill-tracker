import SwiftUI

// Shared building blocks used across onboarding, medication pages and settings.

struct LessonText: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.system(.body, design: .rounded))
            .foregroundStyle(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct StepRow: View {
    let number: Int
    let text: String
    var tint: Color = Theme.pink
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.system(.headline, design: .rounded, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(Circle().fill(tint))
            Text(text)
                .font(.system(.body, design: .rounded, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
    }
}

struct Callout: View {
    let symbol: String
    let tint: Color
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(.body, design: .rounded, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Text(text)
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(tint.opacity(0.12)))
    }
}

/// Expandable section card used on medication pages.
struct SectionCard<Content: View>: View {
    let title: String
    let symbol: String
    let tint: Color
    var startsExpanded: Bool = false
    var onOpen: (() -> Void)? = nil
    @ViewBuilder let content: () -> Content

    @State private var expanded: Bool

    init(title: String, symbol: String, tint: Color, startsExpanded: Bool = false, onOpen: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title; self.symbol = symbol; self.tint = tint; self.startsExpanded = startsExpanded
        self.onOpen = onOpen; self.content = content
        _expanded = State(initialValue: startsExpanded)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                withAnimation(.spring(duration: 0.35)) { expanded.toggle() }
                if expanded { onOpen?() }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: symbol)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(tint)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(tint.opacity(0.14)))
                    Text(title)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Theme.inkSoft)
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("section-\(title)")

            if expanded {
                VStack(alignment: .leading, spacing: 14) { content() }
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .card(padding: 16)
        .clipped()
    }
}

/// Small coloured pill/dot used in lists.
struct MedDot: View {
    let color: MedColor
    let symbol: String
    var size: CGFloat = 36
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(color.gradient))
    }
}

/// A state chip: Taken / Missed / Due / Later.
struct StateChip: View {
    let state: SlotState
    /// Overrides the chip colour (used so an overdue chip matches an orange rail on a red medication).
    var tint: Color? = nil
    var body: some View {
        let (text, baseColor, symbol): (String, Color, String) = {
            switch state {
            case .taken(let d): return ("Taken \(d.formatted(date: .omitted, time: .shortened))", Theme.mint, "checkmark.circle.fill")
            case .missed: return ("Missed", Theme.danger, "exclamationmark.circle.fill")
            case .skipped: return ("Skipped", Theme.inkSoft, "minus.circle.fill")
            case .due: return ("Due now", Theme.warning, "clock.badge.exclamationmark.fill")
            case .overdue: return ("Overdue", Theme.danger, "clock.badge.xmark.fill")
            case .upcoming: return ("Later", Theme.inkSoft, "clock")
            case .future: return ("Scheduled", Theme.inkSoft, "calendar")
            }
        }()
        let color = tint ?? baseColor
        return Label(text, systemImage: symbol)
            .font(.system(.caption, design: .rounded, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Capsule().fill(color.opacity(0.12)))
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    let text: String
    var body: some View {
        VStack(spacing: 10) {
            PillMascot(mood: .happy).frame(width: 140)
            Text(title).font(.system(.title3, design: .rounded, weight: .heavy)).foregroundStyle(Theme.ink)
            Text(text).font(.system(.subheadline, design: .rounded)).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(24)
    }
}

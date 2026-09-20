import SwiftUI

/// First run: who you are (pseudonymously), what you take, how you want reminding, and consent.
struct OnboardingFlow: View {
    @Environment(PipStore.self) private var store
    @State private var page: Int
    @State private var forward = true
    @State private var profile = Profile()
    @State private var reminderStyle: ReminderStyle = .bannerAndSound
    @State private var showAdd = false
    @State private var requesting = false

    private let pageCount = 6

    init(initialPage: Int = 0) { _page = State(initialValue: initialPage) }

    var body: some View {
        ZStack {
            Theme.background
            VStack(spacing: 0) {
                dots.padding(.top, 12).padding(.bottom, 4)
                ZStack {
                    pageView(page)
                        .id(page)
                        .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                                removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
                }
                .animation(.easeInOut(duration: 0.35), value: page)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .mask(VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 22)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 30)
                })
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                controls.padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 8)
                    .background(Theme.cream)
            }
        }
        .sheet(isPresented: $showAdd) { AddMedicationView() }
    }

    // MARK: Pages

    @ViewBuilder
    private func pageView(_ i: Int) -> some View {
        switch i {
        case 0: welcome
        case 1: profilePage
        case 2: medsPage
        case 3: reminderPage
        case 4: consentPage
        default: donePage
        }
    }

    private var welcome: some View {
        Page(title: "Hi, I'm Pip.") {
            PhaseAnimator([false, true]) { b in
                ZStack {
                    Circle().fill(Theme.blush.opacity(0.5)).frame(width: 300, height: 300).scaleEffect(b ? 1.04 : 0.98)
                    PillMascot(mood: b ? .excited : .happy).frame(width: 260).rotationEffect(.degrees(b ? 4 : -4)).offset(y: b ? -8 : 8)
                }
            } animation: { _ in .easeInOut(duration: 0.9) }
            .frame(height: 320)
        } content: {
            LessonText("Tell me what you take. I'll build your daily plan, remind you for every dose, and teach you how each one actually works in your body.")
            LessonText("No account. No name. Just you and your meds.")
        }
    }

    private var profilePage: some View {
        Page(title: "A little about you") {
            ZStack {
                Circle().fill(Theme.blush.opacity(0.6)).frame(width: 200, height: 200)
                PillMascot(mood: .wink).frame(width: 170)
            }.frame(height: 220)
        } content: {
            LessonText("This never leaves your phone with your name on it. It only helps us see how people like you do with their meds.")
            field("Year you were born") {
                Picker("Year you were born", selection: Binding(
                    get: { profile.birthYear ?? 0 },
                    set: { profile.birthYear = $0 == 0 ? nil : $0 }
                )) {
                    Text("Skip").tag(0)
                    ForEach(Array(stride(from: Calendar.current.component(.year, from: Date()) - 12, through: 1930, by: -1)), id: \.self) { y in
                        Text(String(y)).tag(y)
                    }
                }
                .pickerStyle(.wheel)
                .frame(height: 118)
                .clipped()
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                .accessibilityIdentifier("birthYear")
            }
            field("Sex assigned at birth") {
                VStack(spacing: 8) {
                    ForEach(SexAtBirth.allCases) { s in
                        Button { profile.sexAtBirth = s } label: {
                            HStack {
                                Text(s.label).font(.system(.body, design: .rounded, weight: .semibold)).foregroundStyle(Theme.ink)
                                Spacer()
                                Image(systemName: profile.sexAtBirth == s ? "checkmark.circle.fill" : "circle").foregroundStyle(profile.sexAtBirth == s ? Theme.mint : Theme.blush)
                            }
                            .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                        }.buttonStyle(.plain).accessibilityIdentifier("sex-\(s.rawValue)")
                    }
                }
            }
            field("Time zone") {
                HStack {
                    Image(systemName: "globe").foregroundStyle(Theme.inkSoft)
                    Text(TimeZone.current.identifier.replacingOccurrences(of: "_", with: " ")).font(.system(.body, design: .rounded, weight: .semibold)).foregroundStyle(Theme.ink)
                    Spacer()
                    Text("auto").font(.system(.caption, design: .rounded, weight: .bold)).foregroundStyle(Theme.inkSoft)
                }
                .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
            }
        }
    }

    private var medsPage: some View {
        Page(title: "What do you take?") {
            HStack(spacing: -20) {
                ForEach(Array(Catalog.shared.featured.prefix(5).enumerated()), id: \.element.id) { i, t in
                    MedDot(color: t.color, symbol: t.symbol, size: 62)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                        .offset(y: i % 2 == 0 ? -10 : 10)
                }
            }.frame(height: 160)
        } content: {
            LessonText("Search by name, or hold the mic and just say it. Add everything you take regularly.")
            ForEach(store.activeMedications) { m in
                HStack(spacing: 12) {
                    MedDot(color: m.color, symbol: Catalog.shared.template(id: m.catalogId)?.symbol ?? "pills.fill", size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.displayName).font(.system(.body, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
                        Text("\(m.dose) · \(m.times.sorted().map(\.label).joined(separator: ", "))").font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft)
                    }
                    Spacer()
                    Button { store.remove(id: m.id) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.inkSoft) }
                }
                .padding(12).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white))
            }
            Button { showAdd = true } label: { Label(store.activeMedications.isEmpty ? "Add a medication" : "Add another", systemImage: "plus") }
                .buttonStyle(.secondary)
                .accessibilityIdentifier("onboardingAddMed")
        }
    }

    private var reminderPage: some View {
        Page(title: "How should I remind you?") {
            SameTimeAnimation()
        } content: {
            ForEach(ReminderStyle.allCases) { s in
                Button { reminderStyle = s } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: s == .bannerAndSound ? "bell.badge.fill" : (s == .bannerOnly ? "bell.fill" : "bell.slash.fill"))
                            .foregroundStyle(reminderStyle == s ? .white : Theme.deepPink)
                            .frame(width: 36, height: 36).background(Circle().fill(reminderStyle == s ? Theme.deepPink : Theme.blush))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(s.label).font(.system(.body, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
                            Text(s.detail).font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Image(systemName: reminderStyle == s ? "checkmark.circle.fill" : "circle").foregroundStyle(reminderStyle == s ? Theme.mint : Theme.blush)
                    }
                    .padding(12).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(reminderStyle == s ? Theme.pink : Theme.blush, lineWidth: reminderStyle == s ? 2 : 1))
                }.buttonStyle(.plain).accessibilityIdentifier("reminder-\(s.rawValue)")
            }
            LessonText("Each medication also has its own on/off switch and nudges. You set those when you add it.")
        }
    }

    private var consentPage: some View {
        Page(title: "Help improve Pip") {
            ZStack {
                Circle().fill(Theme.blush.opacity(0.6)).frame(width: 104, height: 104)
                Image(systemName: "shield.fill").font(.system(size: 68)).foregroundStyle(Theme.gradient)
                Image(systemName: "heart.fill").font(.system(size: 28, weight: .bold)).foregroundStyle(.white).offset(y: -3)
            }.frame(height: 108)
        } content: {
            LessonText("Pip can send anonymous usage data so we can see what actually helps people take their meds: which medications you added, when you log doses, which lessons you open.")
            IconRow(symbol: "person.crop.circle.badge.questionmark", tint: Theme.deepPink, title: "Never your name, email, or an account.", detail: "Everything is filed under a random ID this app makes up on first launch.")
            IconRow(symbol: "iphone", tint: Theme.sky, title: "Your dose history stays on your phone.", detail: "Only anonymous events leave it, and only if you say yes.")
            IconRow(symbol: "person.2.fill", tint: Theme.lavender, title: "Includes your birth year, sex, and time zone.", detail: "Compared across groups only. Turn either switch off any time in Settings.")
        }
    }

    private var donePage: some View {
        Page(title: "Ready.") {
            PhaseAnimator([false, true]) { b in
                ZStack {
                    Circle().fill(Theme.blush.opacity(0.5)).frame(width: 300, height: 300).scaleEffect(b ? 1.04 : 0.98)
                    ForEach(Array(store.activeMedications.prefix(4).enumerated()), id: \.element.id) { i, m in
                        MedDot(color: m.color, symbol: Catalog.shared.template(id: m.catalogId)?.symbol ?? "pills.fill", size: 44)
                            .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                            .offset(x: [-125, 125, -105, 105][i], y: [-70, -60, 80, 90][i])
                            .scaleEffect(b ? 1.06 : 0.96)
                    }
                    PillMascot(mood: .excited).frame(width: 230).scaleEffect(b ? 1.05 : 0.95)
                }
            } animation: { _ in .easeInOut(duration: 0.8) }
            .frame(height: 320)
        } content: {
            LessonText(store.activeMedications.isEmpty
                       ? "You haven't added a medication yet. That's fine, you can do it from the My Meds tab any time."
                       : "\(store.activeMedications.count) medication\(store.activeMedications.count == 1 ? "" : "s") set up. I'll ask to send notifications next, so I can actually remind you.")
        }
    }

    // MARK: Controls

    private var dots: some View {
        HStack(spacing: 8) {
            ForEach(0..<pageCount, id: \.self) { i in
                Capsule().fill(i == page ? Theme.deepPink : Theme.blush).frame(width: i == page ? 26 : 8, height: 8)
                    .animation(.spring(duration: 0.35), value: page)
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 10) {
            if page == 4 {
                Button {
                    profile.analyticsEnabled = true; profile.shareProfileForResearch = true
                    Analytics.shared.track("consent_choice", ["share": true])
                    forward = true; page += 1
                } label: { Text("Yes, share anonymously") }
                    .buttonStyle(.primary)
                    .accessibilityIdentifier("consentShare")
                HStack(spacing: 12) {
                    Button("Back") { forward = false; page -= 1 }.buttonStyle(.secondary).frame(maxWidth: 120)
                    Button {
                        profile.analyticsEnabled = false; profile.shareProfileForResearch = false
                        forward = true; page += 1
                    } label: { Text("Not now") }
                        .buttonStyle(.secondary)
                        .accessibilityIdentifier("consentDecline")
                }
            }
        HStack(spacing: 12) {
            if page > 0 && page != 4 { Button("Back") { forward = false; page -= 1 }.buttonStyle(.secondary).frame(maxWidth: 120) }
            if page != 4 {
            Button {
                if page == pageCount - 1 { finish() } else { forward = true; page += 1; Analytics.shared.track("onboarding_step", ["step": page]) }
            } label: {
                HStack { if requesting { ProgressView().tint(.white) }; Text(nextTitle) }
            }
            .buttonStyle(.primary)
            .disabled(requesting)
            .accessibilityIdentifier("onboardingNext")
            }
        }
        }
    }

    private var nextTitle: String {
        switch page {
        case 0: return "Let's go"
        case pageCount - 1: return "Turn on reminders"
        default: return "Next"
        }
    }

    private func finish() {
        var p = profile
        p.reminderStyle = reminderStyle
        p.timeZone = TimeZone.current.identifier
        store.profile = p
        requesting = true
        Analytics.shared.track("onboarding_completed", ["medications": store.activeMedications.count, "has_birth_year": p.birthYear != nil, "sex_given": p.sexAtBirth != nil])
        Task {
            let granted = await NotificationManager.shared.requestAuthorization()
            await MainActor.run {
                Analytics.shared.track("notification_permission", ["granted": granted])
                requesting = false
                store.hasOnboarded = true
            }
        }
    }

    private func field<C: View>(_ label: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.system(.footnote, design: .rounded, weight: .bold)).foregroundStyle(Theme.inkSoft)
            c()
        }
    }
}

struct Page<Art: View, Content: View>: View {
    let title: String
    @ViewBuilder let art: () -> Art
    @ViewBuilder let content: () -> Content
    var body: some View {
        // Short pages centre in the space above the button bar instead of leaving it empty at the bottom; long pages scroll.
        GeometryReader { geo in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    Spacer(minLength: 0)
                    art().frame(maxWidth: .infinity).padding(.top, 6)
                    Text(title).font(.system(size: 32, weight: .heavy, design: .rounded)).foregroundStyle(Theme.ink).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 14) { content() }.frame(maxWidth: .infinity, alignment: .leading)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 24).padding(.top, 4).padding(.bottom, 36)
                .frame(minHeight: geo.size.height)
            }
        }
    }
}

import SwiftUI

@main
struct PillBuddyApp: App {
    @State private var store: PipStore
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let store = PipStore()
        DebugLaunch.applySeed(to: store)
        _store = State(initialValue: store)
        NotificationManager.shared.configure(store: store)
        Analytics.shared.track("app_launched")
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .tint(Theme.pink)
                .fontDesign(.rounded)
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .active:
                        Analytics.shared.newSession()
                        let p = store.todayProgress
                        Analytics.shared.track("app_foregrounded", ["doses_done": p.done, "doses_total": p.total, "medications": store.activeMedications.count])
                        store.refreshToday()
                        NotificationManager.shared.refreshStatus()
                        NotificationManager.shared.reschedule()
                    case .background:
                        Analytics.shared.track("app_backgrounded")
                        Analytics.shared.flushNow()
                    default: break
                    }
                }
        }
    }
}

struct RootView: View {
    @Environment(PipStore.self) private var store

    var body: some View {
        Group {
            if store.hasOnboarded {
                MainTabView().transition(.opacity)
            } else {
                OnboardingFlow(initialPage: DebugLaunch.onboardingPage ?? 0).transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: store.hasOnboarded)
    }
}

struct MainTabView: View {
    @State private var selection: MainTab = DebugLaunch.tab ?? .today

    var body: some View {
        TabView(selection: Binding(
            get: { selection },
            set: { v in if v != selection { Analytics.shared.track("tab_selected", screen: v.rawValue) }; selection = v }
        )) {
            TodayView()
                .tabItem { Label("Today", systemImage: "checklist") }
                .tag(MainTab.today)
            MedsView()
                .tabItem { Label("My Meds", systemImage: "pills.fill") }
                .tag(MainTab.meds)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(MainTab.settings)
        }
    }
}

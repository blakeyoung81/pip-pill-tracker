import SwiftUI

struct SettingsView: View {
    @Environment(PipStore.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var confirmReset = false
    @State private var copiedId = false

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Section { } header: { ScreenHeader(title: "Settings").textCase(nil).listRowInsets(EdgeInsets()).padding(.bottom, -8) }

                Section {
                    Picker("Year of birth", selection: Binding(get: { store.profile.birthYear ?? 0 }, set: { store.profile.birthYear = $0 == 0 ? nil : $0 })) {
                        Text("Not set").tag(0)
                        ForEach(Array(stride(from: Calendar.current.component(.year, from: Date()) - 12, through: 1930, by: -1)), id: \.self) { y in
                            Text(String(y)).tag(y)
                        }
                    }
                    Picker("Sex at birth", selection: Binding(get: { store.profile.sexAtBirth ?? .preferNotToSay }, set: { store.profile.sexAtBirth = $0 })) {
                        ForEach(SexAtBirth.allCases) { Text($0.label).tag($0) }
                    }
                    LabeledContent("Time zone", value: TimeZone.current.identifier.replacingOccurrences(of: "_", with: " "))
                } header: { Text("About you") } footer: { Text("Pseudonymous. Used only to look at adherence by group when you've allowed sharing below.") }

                Section {
                    Picker("Reminder style", selection: $store.profile.reminderStyle) {
                        ForEach(ReminderStyle.allCases) { Text($0.label).tag($0) }
                    }
                    HStack { Text("Notifications"); Spacer(); Text(statusLabel).foregroundStyle(statusColor).font(.system(.body, design: .rounded, weight: .semibold)) }
                    if store.notificationStatus == .denied {
                        Button("Turn on in Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }
                    } else if store.notificationStatus == .notDetermined {
                        Button("Allow notifications") { Task { await NotificationManager.shared.requestAuthorization() } }
                    }
                } header: { Text("Reminders") } footer: { Text("Each medication has its own reminder and nudge switches on its page.") }

                Section {
                    Toggle("Share anonymous usage data", isOn: $store.profile.analyticsEnabled)
                    Toggle("Include my profile", isOn: $store.profile.shareProfileForResearch).disabled(!store.profile.analyticsEnabled)
                    if let id = UserDefaults.standard.string(forKey: "pillbuddy.analytics.installId") {
                        HStack {
                            Text("Your random ID")
                            Spacer()
                            Text(String(id.prefix(8))).font(.system(.footnote, design: .monospaced, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                            Button {
                                UIPasteboard.general.string = id
                                copiedId = true
                                Task { @MainActor in try? await Task.sleep(for: .seconds(1.5)); copiedId = false }
                            } label: { Image(systemName: copiedId ? "checkmark.circle.fill" : "doc.on.doc").foregroundStyle(copiedId ? Theme.mint : Theme.deepPink) }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Copy your random ID")
                        }
                    }
                    if let url = URL(string: "https://blakeyoung81.github.io/pill-buddy/#privacy") {
                        Link(destination: url) { Label("Read the privacy policy", systemImage: "arrow.up.right.square") }
                    }
                } header: { Text("Privacy") } footer: {
                    Text("Sends which meds you take and when you log doses, under a random ID this app made up. Never your name, email or an account. Your dose history stays on your phone.")
                }

                Section("About") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Pip exists because too many people take their medications wrong, not because they don't care, but because nobody showed them. Every drug here gets a plain-English lesson and a reminder that actually nags.")
                        Text("It is a reminder and an explainer, not medical advice. Your prescriber, your pharmacist and the leaflet in the box always win.")
                    }
                    .font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft)
                    LabeledContent("Made by", value: "Blake Young and Daniela Baboun")
                    LabeledContent("Version", value: appVersion)
                }

                Section { Button("Reset everything", role: .destructive) { confirmReset = true } }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .toolbar(.hidden, for: .navigationBar)
            .statusBarBackdrop()
            .alert("Reset everything?", isPresented: $confirmReset) {
                Button("Reset", role: .destructive) { store.resetAll() }
                Button("Cancel", role: .cancel) {}
            } message: { Text("Removes every medication, your history and your profile from this phone, and shows the intro again.") }
        }
    }

    private var statusLabel: String {
        switch store.notificationStatus { case .authorized, .provisional, .ephemeral: return "On"; case .denied: return "Off"; default: return "Not set" }
    }
    private var statusColor: Color {
        switch store.notificationStatus { case .authorized, .provisional, .ephemeral: return Theme.mint; case .denied: return Theme.danger; default: return Theme.inkSoft }
    }
    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }
}

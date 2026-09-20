import SwiftUI

struct MedsView: View {
    @Environment(PipStore.self) private var store
    @State private var showAdd = false
    @State private var path: [UUID] = []
    @State private var autoOpened = false

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Theme.background
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        ScreenHeader(title: "My Meds", subtitle: store.activeMedications.isEmpty ? "Nothing here yet." : "\(store.activeMedications.count) medication\(store.activeMedications.count == 1 ? "" : "s") · tap one to learn it")
                        if store.activeMedications.isEmpty {
                            EmptyState(symbol: "pills", title: "Add your first medication", text: "Search by name, or hold the mic and just say it.")
                        }
                        ForEach(store.activeMedications) { med in
                            Button { path.append(med.id) } label: { MedCard(med: med) }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("medcard-\(med.catalogId)")
                        }
                        Button { showAdd = true } label: { Label("Add a medication", systemImage: "plus") }
                            .buttonStyle(.primary)
                            .accessibilityIdentifier("addMedication")
                    }
                    .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 32)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .statusBarBackdrop()
            .navigationDestination(for: UUID.self) { id in
                if store.medication(id: id) != nil { MedDetailView(medId: id) } else { Text("Removed") }
            }
            .sheet(isPresented: $showAdd) { AddMedicationView() }
            .onAppear {
                guard !autoOpened, let cid = DebugLaunch.openMedicationCatalogId,
                      let med = store.activeMedications.first(where: { $0.catalogId == cid }) else { return }
                autoOpened = true
                path = [med.id]
            }
        }
    }
}

struct MedCard: View {
    @Environment(PipStore.self) private var store
    let med: UserMedication

    private var template: MedicationTemplate? { Catalog.shared.template(id: med.catalogId) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                MedDot(color: med.color, symbol: template?.symbol ?? "pills.fill", size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(med.displayName)
                        .font(.system(.title3, design: .rounded, weight: .heavy))
                        .foregroundStyle(.white)
                    Text(template?.education?.tagline ?? template?.drugClass ?? "")
                        .font(.system(.footnote, design: .rounded, weight: .medium))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.white.opacity(0.8))
            }
            .padding(16)
            .background(med.color.gradient)

            HStack(spacing: 0) {
                stat(title: "Dose", value: med.shortDose)
                divider
                switch med.schedule {
                case .asNeeded:
                    stat(title: "When", value: "As needed")
                    divider
                    stat(title: "7 days", value: "\(store.asNeededDoses(for: med, since: Date().addingTimeInterval(-7 * 24 * 3600)).count) taken")
                case .weekly, .interval:
                    stat(title: "When", value: cardFrequency)
                    divider
                    stat(title: "Next", value: nextLabel)
                default:
                    stat(title: "When", value: med.times.sorted().map(\.label).joined(separator: ", "))
                    divider
                    if let a = store.adherence(for: med) {
                        stat(title: "30 days", value: "\(Int((a * 100).rounded()))%")
                    } else if store.isControlled(med) {
                        stat(title: "30 days", value: "–")
                    } else {
                        stat(title: "Streak", value: "\(store.streak(for: med))d")
                    }
                }
                if let d = med.daysRemaining {
                    divider
                    stat(title: "Left", value: "\(max(0, d))d")
                } else if med.isPack, let type = med.packType {
                    divider
                    stat(title: "Pack", value: "\(store.todayPackDay(for: med) + 1)/\(type.packLength)")
                }
            }
            .padding(.vertical, 12)
            .background(.white)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: med.color.deep.opacity(0.14), radius: 14, y: 6)
    }

    private var divider: some View { Rectangle().fill(Theme.blush).frame(width: 1, height: 30) }

    private var nextLabel: String {
        guard let slot = store.nextSlot(for: med) else { return "–" }
        return ComingUpRow.dayText(slot.day)
    }

    /// Short enough for the stat strip: "Saturdays", "Every 13 wks".
    private var cardFrequency: String {
        switch med.schedule {
        case .weekly: return med.startDate.formatted(.dateTime.weekday(.wide)) + "s"
        case .interval: return med.repeatDays % 7 == 0 ? "Every \(med.repeatDays / 7) wks" : "Every \(med.repeatDays) d"
        default: return med.frequencyLabel
        }
    }

    private func stat(title: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(.subheadline, design: .rounded, weight: .heavy)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.85)
            Text(title).font(.system(.caption2, design: .rounded, weight: .semibold)).foregroundStyle(Theme.inkSoft)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
    }
}

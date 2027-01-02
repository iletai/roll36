import os
import SwiftUI

/// Darkroom tab (PLAN §13.2). A `TimelineView` ticks once a second while the screen is visible and re-reads the rolls, which also
/// lets the repository stamp `developedAt` lazily (PLAN §10.2). No `Timer`, and no way to skip developing (PLAN §10.4).
struct DarkroomView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var openedRoll: Roll?
    @State private var showPaywall = false
    @State private var showImport = false
    var isTabActive = true

    var body: some View {
        NavigationStack {
            Group {
                if isTabActive {
                    TimelineView(.periodic(from: .now, by: 1)) { content(now: $0.date) }
                } else {
                    content(now: .now)
                }
            }
            .background(Theme.ground)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $openedRoll) { ContactSheetView(roll: $0) }
        }
        .fullScreenCover(isPresented: $showPaywall) { PaywallView() }
        .fullScreenCover(isPresented: $showImport) { ImportView() }
        .onChange(of: env.repository.wipes) { openedRoll = nil }
    }

    private func content(now: Date) -> some View {
        let rolls = (try? env.repository.rolls(now: now)) ?? []
        let imports = importRollWithFrames()
        let developing = rolls.filter { if case .developing = $0.state(now: now) { true } else { false } }
        let waiting = rolls.filter { $0.state(now: now) == .exposed }
        let shooting = rolls.filter { if case .active = $0.state(now: now) { true } else { false } }
        let done = rolls.filter { $0.state(now: now) == .developed } + [imports].compactMap(\.self)
        let action = DevelopingTicker.developAction(
            otherRollDeveloping: !developing.isEmpty, canDevelopInParallel: env.entitlements.canDevelopInParallel
        )
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(say("tab.darkroom")).letters(.huge).accessibilityAddTraits(.isHeader)
                    Spacer()
                    RoundButton(icon: "img", label: say("import.title")) { showImport = true }.accessibilityIdentifier("darkroom.import")
                }
                ForEach(developing) { DevelopingCard(roll: $0, now: now) }
                ForEach(waiting) { roll in
                    WaitingCard(roll: roll, action: action, readyAt: developing.compactMap { $0.readyAt() }.min(), now: now) { develop(roll) }
                }
                ForEach(shooting) { roll in
                    LoadedRow(roll: roll) { env.selectedTab = .camera }
                }
                if done.isEmpty {
                    if rolls.isEmpty { emptyState }
                } else {
                    HStack(alignment: .firstTextBaseline) {
                        Text(say("darkroom.done")).letters(.heading, size: 20)
                        Spacer()
                        Text(count("rolls", done.count)).letters(.small, Theme.soft)
                    }
                    .padding(.top, 4)
                    ForEach(done) { roll in
                        RollCard(roll: roll, now: now) { openedRoll = roll }
                    }
                }
            }
            .padding(.horizontal, Theme.pad).padding(.top, 8).padding(.bottom, 24)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Canister(film: env.selectedStockID, kind: .stand, width: 240)
            Text(say("darkroom.empty")).letters(.heading)
            Text(say("darkroom.emptyText")).letters(.body, Theme.soft)
            BigButton(title: say("film.load", env.selectedStock.displayName), icon: "cam") { env.selectedTab = .camera }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
    }

    // MARK: - Actions

    /// The import pseudo-roll only counts once it holds frames (it is created on first access).
    private func importRollWithFrames() -> Roll? {
        guard let roll = try? env.repository.existingImportRoll(), !roll.shots.isEmpty else { return nil }
        return roll
    }

    private func develop(_ roll: Roll) {
        do {
            try env.startDeveloping(roll)
        } catch RollRepository.RollError.developingLimitReached {
            showPaywall = true
        } catch {
            Log.app.error("startDeveloping failed: \(error)")
            env.ask = Ask(title: say("wrong.title"), text: say("roll.noDevelop"))
        }
    }
}

@MainActor
extension Roll {
    /// Name on its card.
    var title: String { isImportRoll ? say("import.roll") : FilmCatalog.profile(id: stockID)?.displayName ?? stockID }

    var day: String { createdAt.formatted(.dateTime.weekday(.wide).day().month(.defaultDigits).locale(Look.shared.locale)) }
}

#Preview {
    DarkroomView().environment(AppEnvironment.preview())
}

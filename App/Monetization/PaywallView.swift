import SwiftUI

/// Sells the whole shelf, paid once (PLAN 13.6). `highlightStockID` names the film that led here; it can be bought alone.
struct PaywallView: View {
    var highlightStockID: String?
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var flow = PurchaseFlow()
    @State private var wantsAll = true

    /// A film worth offering on its own: known, paid and not yet owned.
    private var single: FilmProfile? {
        guard let id = highlightStockID, let film = FilmCatalog.profile(id: id), !env.entitlements.isUnlocked(stockID: id) else { return nil }
        return film
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                FilmShelf().padding(.horizontal, -Theme.pad)
                Text(say("pay.title", FilmCatalog.all.count)).letters(.title).accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(["pay.films", "pay.clean", "pay.parallel", "pay.import"], id: \.self) { key in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Glyph("ok", 20).foregroundStyle(Theme.accent).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 4 }
                            Text(say(key)).letters(.body)
                        }
                    }
                }
                if let single {
                    plan(say("pay.all", FilmCatalog.all.count), say("pay.allText"), env.purchases.fullUnlockPrice, isOn: wantsAll) { wantsAll = true }
                    plan(say("pay.one", single.displayName), say("pay.oneText"), env.purchases.price(forStock: single.id), isOn: !wantsAll) { wantsAll = false }
                }
            }
            .padding(.horizontal, Theme.pad).padding(.bottom, 12)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                RoundButton(icon: "x", label: say("close")) { dismiss() }.accessibilityIdentifier("paywall.close")
                Spacer()
                Button { Task { await flow.restore { try await env.purchases.restore() } } } label: {
                    Text(say("restore")).letters(.smallStrong, size: 15, Theme.soft).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(Press())
            }
            .padding(.horizontal, Theme.pad).padding(.vertical, 6)
            .background(Theme.ground)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { footer }
        .disabled(flow.isBusy)
        .background(Theme.ground.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("paywall")
        .task { await env.purchases.loadProducts() }
        .onChange(of: env.entitlements.hasFullUnlock) { _, unlocked in
            if unlocked { dismiss() }
        }
    }

    private func plan(_ title: String, _ text: String, _ price: String, isOn: Bool, choose: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            choose()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).letters(.strong)
                    Text(text).letters(.small, Theme.soft)
                }
                .multilineTextAlignment(.leading)
                Spacer()
                Text(price).letters(.heading, size: 19).lineLimit(1)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(isOn ? Theme.accent : Theme.line, lineWidth: isOn ? 2.5 : 1.5))
        }
        .buttonStyle(Press())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }

    private var footer: some View {
        VStack(spacing: 8) {
            if let message = flow.message { Text(message).letters(.small, Theme.ink).multilineTextAlignment(.center) }
            if let single, !wantsAll {
                BigButton(title: say("pay.buyOne", env.purchases.price(forStock: single.id)), isBusy: flow.isBusy) {
                    Task { if await flow.purchase({ try await env.purchases.purchase(stockID: single.id) }) { dismiss() } }
                }
                .accessibilityIdentifier("paywall.buyStock")
            } else {
                BigButton(title: say("pay.buyAll", env.purchases.fullUnlockPrice), isBusy: flow.isBusy) {
                    Task { _ = await flow.purchase { try await env.purchases.purchaseFullUnlock() } }
                }
                .accessibilityIdentifier("paywall.buy")
            }
            Text(say("pay.note")).letters(.small, Theme.soft).multilineTextAlignment(.center)
            HStack(spacing: 20) {
                if let url = LegalLinks.terms { Link(destination: url) { Text(say("terms")).letters(.small, Theme.soft).underline() } }
                if let url = LegalLinks.privacy { Link(destination: url) { Text(say("privacy")).letters(.small, Theme.soft).underline() } }
            }
            .frame(minHeight: 30)
        }
        .padding(.horizontal, Theme.pad).padding(.top, 10)
        .background(Theme.ground)
    }
}

/// All canisters on two boards.
struct FilmShelf: View {
    private static let rows = [
        ["hp5", "fuji400h", "portra800", "ultramax400", "acros100", "expiredGold", "expiredFuji"],
        ["trix400", "gold200", "cinestill800t", "portra400", "velvia50", "ektar100", "provia100"]
    ]

    var body: some View {
        VStack(spacing: 8) {
            ForEach(Self.rows, id: \.self) { row in
                VStack(spacing: -2) {
                    HStack(spacing: -7) {
                        ForEach(row, id: \.self) { film in
                            if let picture = Art.picture(.front, film) {
                                Image(uiImage: picture).resizable().scaledToFit().shadow(color: .black.opacity(0.25), radius: 3, y: 2)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    LinearGradient(colors: [Theme.line, Theme.card], startPoint: .top, endPoint: .bottom).frame(height: 9)
                }
            }
        }
        .frame(maxWidth: 430)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}

#Preview {
    PaywallView(highlightStockID: "trix400").environment(AppEnvironment.preview())
}

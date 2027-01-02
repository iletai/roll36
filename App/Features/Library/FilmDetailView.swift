import SwiftUI

/// One film: what it does to a picture, whom it suits, and where to get it. Trying it on an own photo costs nothing.
struct FilmDetailView: View {
    let film: FilmProfile
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var flow = PurchaseFlow()
    @State private var tries = false

    private var isUnlocked: Bool { env.entitlements.isUnlocked(stockID: film.id) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Compare(name: film.displayName, tagsTop: 78, tagsEnd: 74) { FilmScene(film: film.id, kind: .plain) } after: { FilmScene(film: film.id) }
                    .containerRelativeFrame(.vertical) { height, _ in max(340, height * 0.5) }
                    .overlay(alignment: .bottomTrailing) {
                        Canister(film: film.id, kind: .stand, width: 176).offset(x: 10, y: 46).allowsHitTesting(false)
                    }
                    .zIndex(1)
                VStack(alignment: .leading, spacing: 14) {
                    Text(film.displayName).letters(.title).padding(.trailing, 150).accessibilityAddTraits(.isHeader)
                    Text(say("film.\(film.id)")).letters(.body, Theme.soft)
                    HStack(spacing: 8) {
                        fact(say("fact.speed"), "ISO \(film.iso)")
                        fact(say("fact.grain"), say(film.grainIntensity < 0.3 ? "grain.fine" : film.grainIntensity < 0.55 ? "grain.soft" : "grain.strong"))
                        fact(say("fact.frames"), "\(film.frames)")
                    }
                    Button { tries = true } label: {
                        HStack(spacing: 12) {
                            Glyph("img").foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(say("try.title")).letters(.strong)
                                Text(say("try.text")).letters(.small, Theme.soft)
                            }
                            .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            Glyph("go", 20).foregroundStyle(Theme.soft)
                        }
                        .padding(14)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(Press())
                    .accessibilityIdentifier("film.detail.try")
                }
                .padding(.horizontal, Theme.pad).padding(.top, 22).padding(.bottom, 16)
            }
        }
        .ignoresSafeArea(edges: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        .overlay(alignment: .topTrailing) { RoundButton(icon: "x", label: say("close")) { dismiss() }.padding(.trailing, 16).padding(.top, 6) }
        .background(Theme.ground.ignoresSafeArea())
        .disabled(flow.isBusy)
        .task { await env.purchases.loadProducts() }
        .fullScreenCover(isPresented: $tries) { ImportView(film: film) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("film.detail")
    }

    private func fact(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).letters(.small, Theme.soft)
            Text(value).letters(.strong)
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    private var actions: some View {
        VStack(spacing: 10) {
            if let message = flow.message { Text(message).letters(.small, Theme.soft).multilineTextAlignment(.center) }
            if isUnlocked {
                BigButton(title: say(env.selectedStockID == film.id ? "film.isNext" : "film.useNext"), icon: env.selectedStockID == film.id ? "ok" : "roll") {
                    env.selectedStockID = film.id
                    env.selectedTab = .camera
                    dismiss()
                }
                .accessibilityIdentifier("film.detail.use")
            } else {
                BigButton(title: say("film.buy", env.purchases.price(forStock: film.id)), isBusy: flow.isBusy) {
                    Task { _ = await flow.purchase { try await env.purchases.purchase(stockID: film.id) } }
                }
                .accessibilityIdentifier("film.detail.buy")
                BigButton(title: say("film.buyAll", FilmCatalog.all.count, env.purchases.fullUnlockPrice), kind: .second) {
                    Task { _ = await flow.purchase { try await env.purchases.purchaseFullUnlock() } }
                }
                .accessibilityIdentifier("film.detail.unlockAll")
            }
        }
        .padding(.horizontal, Theme.pad).padding(.vertical, 10)
        .background(Theme.ground)
    }
}

#Preview {
    FilmDetailView(film: FilmCatalog.all[8]).environment(AppEnvironment.preview())
}

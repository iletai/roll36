import SwiftUI
import UIKit

/// Presented as a sheet from the camera (PLAN 13.7).
struct SettingsView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var model = SettingsModel()
    @State private var restore = PurchaseFlow()
    @State private var ask: Ask?
    @State private var notice: String?
    @State private var showsGuide = false
    @State private var showsPaywall = false
    @Bindable private var look = Look.shared

    @AppStorage(CameraDefaultZoom.key) private var zoom = CameraDefaultZoom.mm35.rawValue
    @AppStorage(CameraFrameAspect.key) private var aspect = CameraFrameAspect.ratio4_3.rawValue
    @AppStorage(Haptics.key) private var haptics = true
    @AppStorage("camera_show_grid") private var grid = false
    @AppStorage(DevelopReminder.key) private var reminds = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                owned
                box {
                    row(say("settings.language")) {
                        Segments(values: AppLanguage.allCases, selection: $look.language) {
                            $0 == .system ? say("settings.system") : $0 == .vi ? "Tiếng Việt" : "English"
                        }
                    }
                    line
                    row(say("settings.theme")) {
                        Segments(values: AppTheme.allCases, selection: $look.theme) { say("theme.\($0.rawValue)") }
                    }
                }
                box {
                    row(say("settings.lens")) {
                        Segments(values: CameraDefaultZoom.allCases.map(\.rawValue), selection: $zoom) { CameraDefaultZoom(rawValue: $0)?.title ?? $0 }
                    }
                    line
                    row(say("settings.shape"), say("settings.shapeText")) {
                        Segments(values: CameraFrameAspect.allCases.map(\.rawValue), selection: $aspect) { $0 }
                    }
                    line
                    row(say("settings.haptics")) { Lever(label: say("settings.haptics"), isOn: $haptics) }
                    line
                    row(say("settings.grid")) { Lever(label: say("settings.grid"), isOn: $grid) }
                    line
                    row(say("settings.reminder")) { Lever(label: say("settings.reminder"), isOn: $reminds) }
                }
                box {
                    button(say("guide.title")) { showsGuide = true }
                    line
                    button(say("restore"), isBusy: restore.isBusy) {
                        Task {
                            await restore.restore { try await env.purchases.restore() }
                            notice = restore.message
                        }
                    }
                    .accessibilityIdentifier("settings.restore")
                    line
                    link(say("terms"), LegalLinks.terms)
                    line
                    link(say("privacy"), LegalLinks.privacy)
                }
                box {
                    button(say("delete.title"), color: Theme.red, isBusy: model.isDeleting, action: askDelete)
                        .accessibilityIdentifier("settings.delete")
                }
                Text(verbatim: version).letters(.small, Theme.soft).frame(maxWidth: .infinity)
            }
            .padding(.horizontal, Theme.pad).padding(.bottom, 24)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Text(say("settings")).letters(.title).accessibilityAddTraits(.isHeader)
                Spacer()
                RoundButton(icon: "x", label: say("close")) { dismiss() }.accessibilityIdentifier("settings.close")
            }
            .padding(.horizontal, Theme.pad).padding(.top, 16).padding(.bottom, 10)
            .background(Theme.ground)
        }
        .background(Theme.ground.ignoresSafeArea())
        .notice($notice)
        .ask($ask)
        .sheet(isPresented: $showsGuide) { GuideView() }
        .fullScreenCover(isPresented: $showsPaywall) { PaywallView() }
        .presentationCornerRadius(28)
        .task { await env.purchases.loadProducts() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings")
    }

    private var version: String {
        let name = say("settings.version", SettingsModel.versionString())
        // Prod builds hide the environment name.
        return AppConfiguration.environment == .prod ? name : "\(name) \(AppConfiguration.environment.rawValue)"
    }

    private var owned: some View {
        Button {
            guard !env.entitlements.hasFullUnlock else { return }
            showsPaywall = true
        } label: {
            HStack(spacing: 14) {
                Canister(film: env.selectedStockID, width: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(SettingsModel.ownedText(for: env.entitlements)).letters(.strong)
                    if !env.entitlements.hasFullUnlock {
                        Text(say("film.buyAll", FilmCatalog.all.count, env.purchases.fullUnlockPrice)).letters(.small, Theme.soft)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if !env.entitlements.hasFullUnlock { Glyph("go", 20).foregroundStyle(Theme.soft) }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(Press())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("settings.owned")
    }

    private func askDelete() {
        ask = Ask(title: say("delete.ask"), text: say("delete.text"), yes: say("delete.yes"), isDanger: true) {
            Task {
                await model.deleteAll(in: env)
                notice = model.deleteMessage
            }
        }
    }

    // MARK: - Building blocks

    private func box(@ViewBuilder _ rows: () -> some View) -> some View {
        VStack(spacing: 0, content: rows).background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
    }

    private var line: some View { Theme.line.frame(height: 1).padding(.leading, 14) }

    /// The control goes under the name when letters are large.
    private func row(_ name: String, _ text: String? = nil, @ViewBuilder control: () -> some View) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                label(name, text)
                Spacer(minLength: 6)
                control()
            }
            VStack(alignment: .leading, spacing: 6) {
                label(name, text)
                control()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14).padding(.vertical, 7)
        .frame(minHeight: 54)
    }

    private func label(_ name: String, _ text: String?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(name).letters(.body)
            if let text { Text(text).letters(.small, Theme.soft) }
        }
    }

    private func button(_ name: String, color: Color = Theme.ink, isBusy: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) { line(name, color, isBusy) }.buttonStyle(Press()).disabled(isBusy)
    }

    @ViewBuilder private func link(_ name: String, _ url: URL?) -> some View {
        if let url { Link(destination: url) { line(name, Theme.ink, false) }.buttonStyle(Press()) }
    }

    private func line(_ name: String, _ color: Color, _ isBusy: Bool) -> some View {
        HStack {
            Text(name).letters(.body, color).multilineTextAlignment(.leading)
            Spacer()
            if isBusy { Spinner() } else { Glyph("go", 20).foregroundStyle(Theme.soft) }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }
}

#Preview {
    SettingsView().environment(AppEnvironment.preview())
}

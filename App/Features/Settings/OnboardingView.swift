import SwiftUI

/// Shown once, before the tabs; `onFinish` marks it as seen (PLAN 13.8). One screen that says what is different about this camera.
struct OnboardingView: View {
    let onFinish: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { space in
                Canister(film: "gold200", kind: .stand, width: min(space.size.width * 0.92, space.size.height * 1.1))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            VStack(alignment: .leading, spacing: 14) {
                Text(say("hello.title")).letters(.title).accessibilityAddTraits(.isHeader)
                Text(say("hello.text")).letters(.body, Theme.soft)
                HStack(spacing: 8) {
                    step("roll", "hello.load")
                    step("cam", "hello.shoot")
                    step("tank", "hello.wait")
                }
                BigButton(title: say("hello.start"), action: onFinish).accessibilityIdentifier("hello.start")
                Text(say("hello.note")).letters(.small, Theme.soft).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            }
            .padding(.horizontal, Theme.pad).padding(.bottom, 10)
        }
        .overlay(alignment: .topTrailing) { language }
        .background {
            ZStack {
                Theme.ground
                RadialGradient(
                    colors: [Color(hex: 0xA8321C), Color(hex: 0x6A2013), Color(hex: 0x6A2013).opacity(0)],
                    center: UnitPoint(x: 0.46, y: 0.26), startRadius: 0, endRadius: 330
                )
            }
            .ignoresSafeArea()
        }
        // The darkroom look, whatever the phone is set to: this page is the poster of the app.
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hello")
    }

    private func step(_ icon: String, _ words: String) -> some View {
        VStack(spacing: 5) {
            Glyph(icon).foregroundStyle(Theme.accent)
            Text(say(words)).letters(.smallStrong).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 12).padding(.horizontal, 4)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    /// The other language, one tap away.
    private var language: some View {
        let other: AppLanguage = Look.shared.code == "vi" ? .en : .vi
        return Button { Look.shared.language = other } label: {
            HStack(spacing: 6) {
                Glyph("globe", 18)
                Text(verbatim: other == .vi ? "Tiếng Việt" : "English").letters(.smallStrong)
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 13).frame(minHeight: 44)
            .background(Theme.card.opacity(0.85), in: Capsule())
        }
        .buttonStyle(Press())
        .padding(.trailing, 16).padding(.top, 6)
        .accessibilityIdentifier("hello.language")
    }
}

#Preview {
    OnboardingView {}
}

import SwiftUI

/// How the app works, in five short pieces.
struct GuideView: View {
    @Environment(\.dismiss) private var dismiss
    private static let parts = [("roll", 1), ("cam", 2), ("tank", 3), ("dn", 4), ("img", 5)]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(say("guide.title")).letters(.heading).accessibilityAddTraits(.isHeader)
                Spacer()
                RoundButton(icon: "x", label: say("close")) { dismiss() }
            }
            .padding(.horizontal, Theme.pad).padding(.vertical, 10)
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(Self.parts, id: \.1) { icon, number in
                        HStack(alignment: .top, spacing: 14) {
                            Glyph(icon, 28).foregroundStyle(Theme.accent).frame(width: 34)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(say("guide.\(number)")).letters(.strong, size: 17.5)
                                Text(say("guide.\(number).text")).letters(.body, Theme.soft)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(16)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20))
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, Theme.pad).padding(.bottom, 24)
            }
        }
        .background(Theme.ground.ignoresSafeArea())
    }
}

#Preview {
    GuideView()
}

import SwiftUI

/// A question or a notice in the app's own clothes.
struct Ask: Identifiable {
    let id = UUID()
    let title: String
    var text: String?
    /// nil = only something to read.
    var yes: String?
    var isDanger = false
    var run: () -> Void = {}
}

private struct AskPanel: View {
    let ask: Ask
    let close: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture(perform: close).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                Text(ask.title).letters(.heading).accessibilityAddTraits(.isHeader)
                if let text = ask.text { Text(text).letters(.body, Theme.soft) }
                VStack(spacing: 10) {
                    if let yes = ask.yes {
                        BigButton(title: yes, kind: ask.isDanger ? .danger : .main) {
                            close()
                            ask.run()
                        }
                        .accessibilityIdentifier("ask.yes")
                    }
                    BigButton(title: say(ask.yes == nil ? "ok" : "cancel"), kind: ask.yes == nil ? .main : .second, action: close)
                        .accessibilityIdentifier("ask.no")
                }
                .padding(.top, 6)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 26))
            .padding(10)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
    }
}

private struct AskModifier: ViewModifier {
    @Binding var ask: Ask?
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        content.overlay {
            if let ask {
                AskPanel(ask: ask) { self.ask = nil }.transition(still ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.25), value: ask?.id)
    }
}

/// A short word at the top that leaves by itself.
private struct Notice: ViewModifier {
    @Binding var text: String?

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let text {
                Text(text).letters(.smallStrong, size: 15)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.line))
                    .shadow(color: .black.opacity(0.3), radius: 12, y: 5)
                    .padding(.horizontal, Theme.pad).padding(.top, 10)
                    .onTapGesture { self.text = nil }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: text) {
                        AccessibilityNotification.Announcement(text).post()
                        try? await Task.sleep(for: .seconds(3.2))
                        if !Task.isCancelled { self.text = nil }
                    }
            }
        }
        .animation(.snappy(duration: 0.25), value: text)
    }
}

extension View {
    func ask(_ ask: Binding<Ask?>) -> some View { modifier(AskModifier(ask: ask)) }
    func notice(_ text: Binding<String?>) -> some View { modifier(Notice(text: text)) }
}

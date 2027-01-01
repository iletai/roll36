import SwiftUI

/// Every button sinks a little under the finger.
struct Press: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var still

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed && !still ? 0.97 : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct BigButton: View {
    enum Kind { case main, second, danger }

    let title: String
    var icon: String?
    var kind = Kind.main
    var isBusy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isBusy {
                    Spinner(color: ink)
                } else if let icon {
                    Glyph(icon)
                }
                Text(title).letters(.button, ink).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background { if kind != .second { shape.fill(kind == .main ? Theme.accent : Theme.red) } }
            .overlay { if kind == .second { shape.strokeBorder(Theme.line, lineWidth: 1.5) } }
            .contentShape(shape)
        }
        .buttonStyle(Press())
        .disabled(isBusy)
        .accessibilityLabel(Text(title))
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 16) }
    private var ink: Color {
        switch kind {
        case .main: Theme.onAccent
        case .second: Theme.ink
        case .danger: .white
        }
    }
}

struct RoundButton: View {
    let icon: String
    let label: String
    var isOn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Glyph(icon)
                .foregroundStyle(isOn ? Theme.onAccent : Theme.ink)
                .frame(width: 44, height: 44)
                .background(isOn ? Theme.accent : Theme.card, in: Circle())
                .overlay { if !isOn { Circle().strokeBorder(Theme.line, lineWidth: 1) } }
                .contentShape(Circle())
        }
        .buttonStyle(Press())
        .accessibilityLabel(Text(label))
    }
}

/// A film spool turning, in place of the system's spinner.
struct Spinner: View {
    var color = Theme.soft
    var size: CGFloat = 22
    @State private var turning = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack {
            Circle().strokeBorder(color.opacity(0.35), lineWidth: 2)
            ForEach(0 ..< 3, id: \.self) { spoke in
                Capsule().fill(color).frame(width: 2.5, height: size * 0.3).offset(y: -size * 0.22).rotationEffect(.degrees(Double(spoke) * 120))
            }
        }
        .frame(width: size, height: size)
        .rotationEffect(.degrees(turning ? 360 : 0))
        .animation(still ? nil : .linear(duration: 1.4).repeatForever(autoreverses: false), value: turning)
        .onAppear { turning = true }
        .accessibilityLabel(Text(say("wait")))
    }
}

struct ShutterButton: View {
    let isReady: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle().strokeBorder(Theme.ink, lineWidth: 4).frame(width: 78, height: 78)
                .overlay {
                    Circle()
                        .fill(RadialGradient(
                            colors: [Color(hex: 0xFF7A5C), Color(hex: 0xD93A22), Color(hex: 0xA92714)],
                            center: UnitPoint(x: 0.38, y: 0.3), startRadius: 0, endRadius: 46
                        ))
                        .frame(width: 60, height: 60)
                        .saturation(isReady ? 1 : 0.2)
                }
                .contentShape(Circle())
        }
        .buttonStyle(Press())
        .disabled(!isReady)
        .accessibilityLabel(Text(say("camera.shoot")))
        .accessibilityIdentifier("camera.shutter")
    }
}

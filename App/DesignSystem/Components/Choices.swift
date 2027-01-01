import SwiftUI

/// One choice out of a few, side by side.
struct Segments<Value: Hashable>: View {
    let values: [Value]
    @Binding var selection: Value
    let name: (Value) -> String
    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        HStack(spacing: 0) {
            ForEach(values, id: \.self) { value in
                let isOn = value == selection
                Button {
                    guard !isOn else { return }
                    Haptics.selection()
                    withAnimation(still ? nil : .snappy(duration: 0.2)) { selection = value }
                } label: {
                    Text(name(value)).letters(.smallStrong, isOn ? Theme.onAccent : Theme.soft)
                        .lineLimit(1).fixedSize()
                        .padding(.horizontal, 10)
                        .frame(minWidth: 36, minHeight: 36)
                        .background { if isOn { RoundedRectangle(cornerRadius: 9).fill(Theme.accent).matchedGeometryEffect(id: "on", in: space) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.ground, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct Lever: View {
    let label: String
    @Binding var isOn: Bool
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Button {
            Haptics.selection()
            withAnimation(still ? nil : .snappy(duration: 0.18)) { isOn.toggle() }
        } label: {
            Capsule().fill(isOn ? Theme.accent : Theme.line).frame(width: 50, height: 30)
                .overlay(alignment: isOn ? .trailing : .leading) { Circle().fill(.white).padding(3).shadow(color: .black.opacity(0.2), radius: 1, y: 1) }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(label, isOn: $isOn) }
    }
}

/// Filter chips that scroll sideways.
struct Chips<Value: Hashable>: View {
    let values: [Value]
    @Binding var selection: Value
    let name: (Value) -> String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(values, id: \.self) { value in
                    let isOn = value == selection
                    Button {
                        Haptics.selection()
                        selection = value
                    } label: {
                        Text(name(value)).letters(.smallStrong, size: 15, isOn ? Theme.ground : Theme.ink)
                            .padding(.horizontal, 15).frame(minHeight: 42)
                            .background(isOn ? Theme.ink : Theme.card, in: Capsule())
                    }
                    .buttonStyle(Press())
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(.horizontal, Theme.pad)
        }
        .scrollClipDisabled()
    }
}

enum AppTab: CaseIterable {
    case camera, darkroom, library

    var title: String {
        switch self {
        case .camera: say("tab.camera")
        case .darkroom: say("tab.darkroom")
        case .library: say("tab.library")
        }
    }

    var icon: String {
        switch self {
        case .camera: "cam"
        case .darkroom: "tank"
        case .library: "roll"
        }
    }
}

struct AppTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                let isOn = tab == selection
                Button {
                    guard !isOn else { return }
                    Haptics.selection()
                    selection = tab
                } label: {
                    VStack(spacing: 3) {
                        Glyph(tab.icon, 26)
                        Text(tab.title).letters(.small, size: 12.5, isOn ? Theme.accent : Theme.soft).lineLimit(1)
                    }
                    .foregroundStyle(isOn ? Theme.accent : Theme.soft)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(tab.title))
                .accessibilityAddTraits(isOn ? [.isSelected] : [])
                .accessibilityIdentifier("tab.\(tab.icon)")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.top, 6)
        .background(Theme.ground)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
    }
}

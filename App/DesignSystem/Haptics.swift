import UIKit

enum Haptics {
    static let key = "camera_haptics"
    /// The switch in Settings; on until someone turns it off.
    private static var isOn: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    static func shutter() {
        guard isOn else { return }
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }

    static func developed() {
        guard isOn else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func selection() {
        guard isOn else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

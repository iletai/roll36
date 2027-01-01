import SwiftUI

/// A new version: a word that can wait, or a full page when this version may not be used any more.
struct UpdateView: View {
    let notice: UpdateNotice
    let later: () -> Void
    @Environment(\.openURL) private var openURL

    private var isMust: Bool { if case .required = notice { true } else { false } }
    private var version: String {
        switch notice {
        case let .offered(version, _), let .required(version, _): version
        }
    }

    private var notes: [String] {
        switch notice {
        case let .offered(_, notes), let .required(_, notes): notes
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Canister(film: "provia100", kind: .stand, width: 300).frame(maxWidth: .infinity).padding(.top, 40).padding(.bottom, 20)
                    Text(isMust ? say("update.must") : say("update.soft", version)).letters(.title).accessibilityAddTraits(.isHeader)
                    Text(say(isMust ? "update.mustText" : "update.softText")).letters(.body, Theme.soft)
                    ForEach(notes, id: \.self) { note in
                        HStack(alignment: .top, spacing: 10) {
                            Glyph("ok", 20).foregroundStyle(Theme.accent)
                            Text(verbatim: note).letters(.body)
                        }
                    }
                }
                .padding(.horizontal, Theme.pad)
            }
            VStack(spacing: 10) {
                BigButton(title: say("update.go")) { if let url = AppConfiguration.appStoreURL { openURL(url) } }
                    .accessibilityIdentifier("update.go")
                if !isMust { BigButton(title: say("update.later"), kind: .second, action: later).accessibilityIdentifier("update.later") }
            }
            .padding(Theme.pad)
        }
        .background(Theme.ground.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("update")
    }
}

/// The rolls on disk did not open. Shooting now would lose the new frames, so the app waits instead of pretending.
struct StorageFailedView: View {
    var body: some View {
        VStack(spacing: 16) {
            Glyph("warn", 48).foregroundStyle(Theme.accent)
            Text(say("storage.title")).letters(.title)
            Text(say("storage.text")).letters(.body, Theme.soft)
        }
        .multilineTextAlignment(.center)
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.ground.ignoresSafeArea())
    }
}

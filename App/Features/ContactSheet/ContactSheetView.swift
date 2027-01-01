import os
import SwiftUI

/// Developed frames of one roll, cut into strips on the light table (PLAN §13.3). Frames show only for `.developed` rolls (PLAN §18.5).
struct ContactSheetView: View {
    let roll: Roll

    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var opened: Opened?
    @State private var ask: Ask?
    @State private var notice: String?
    @State private var saved: Int?

    private struct Opened: Identifiable {
        let id: Int
    }

    private static let perStrip = 4

    private var isViewable: Bool { roll.isAlive && roll.state() == .developed }
    private var shots: [Shot] { isViewable ? roll.shots.sorted { $0.index < $1.index } : [] }

    @ViewBuilder var body: some View {
        if roll.isAlive { sheet } else { Theme.ground.ignoresSafeArea() }
    }

    private var sheet: some View {
        let shots = shots
        return VStack(spacing: 0) {
            header(shots.count)
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(Array(stride(from: 0, to: shots.count, by: Self.perStrip)), id: \.self) { start in
                        strip(shots, from: start)
                    }
                    if !isViewable { Text(say("sheet.notYet")).letters(.body, Theme.soft).padding(.top, 60) }
                }
                .padding(.horizontal, 10).padding(.vertical, 14)
            }
            .background(Theme.lightTable)
            footer(shots)
        }
        .background(Theme.ground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(item: $opened) { ShotDetailView(shots: shots, startIndex: $0.id) }
        .notice($notice)
        .ask($ask)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sheet")
    }

    private func header(_ frames: Int) -> some View {
        HStack(spacing: 8) {
            RoundButton(icon: "back", label: say("back")) { dismiss() }.accessibilityIdentifier("sheet.back")
            VStack(spacing: 1) {
                Text(roll.title).letters(.strong, size: 17)
                Text(verbatim: roll.isImportRoll ? count("frames", frames) : "\(roll.day), \(count("frames", frames))").letters(.small, Theme.soft)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            RoundButton(icon: "trash", label: say("sheet.delete"), action: askDelete).accessibilityIdentifier("sheet.delete")
        }
        .padding(.horizontal, Theme.pad).padding(.vertical, 8)
    }

    private func strip(_ shots: [Shot], from start: Int) -> some View {
        FilmStrip {
            HStack(spacing: 6) {
                ForEach(start ..< start + Self.perStrip, id: \.self) { position in
                    if shots.indices.contains(position) {
                        frame(shots[position], position)
                    } else {
                        Color.clear.aspectRatio(3 / 4, contentMode: .fit)
                    }
                }
            }
            .padding(.horizontal, 8)
        }
    }

    private func frame(_ shot: Shot, _ position: Int) -> some View {
        Button { opened = Opened(id: position) } label: {
            FrameThumbnail(shot: shot, imageStore: env.imageStore)
                .aspectRatio(3 / 4, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 2))
                .overlay(alignment: .bottomLeading) {
                    Text(verbatim: "\(shot.index + 1)").filmNumber(11, Color(hex: 0xFFC98A)).shadow(color: .black, radius: 1).padding(4)
                }
                .overlay(alignment: .topTrailing) {
                    if env.favourites.ids.contains(shot.id) { Glyph("heart", 16).foregroundStyle(.white).shadow(color: .black, radius: 2).padding(4) }
                }
        }
        .buttonStyle(Press())
        .accessibilityLabel(Text(say("frame", shot.index + 1)))
        .accessibilityIdentifier("sheet.frame")
    }

    private func footer(_ shots: [Shot]) -> some View {
        HStack(spacing: 10) {
            BigButton(title: saved.map { say("sheet.saving", $0, shots.count) } ?? say("sheet.saveAll"), icon: "dn", isBusy: saved != nil) { saveAll(shots) }
                .accessibilityIdentifier("sheet.saveAll")
            ShareLink(item: contactPrint(shots), preview: SharePreview(say("sheet.print"))) {
                HStack(spacing: 8) {
                    Glyph("pr")
                    Text(say("sheet.print")).letters(.button).lineLimit(1).minimumScaleFactor(0.7)
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 54)
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.line, lineWidth: 1.5))
                .contentShape(Rectangle())
            }
            .buttonStyle(Press())
        }
        .disabled(shots.isEmpty)
        .padding(.horizontal, Theme.pad).padding(.vertical, 10)
    }

    private func contactPrint(_ shots: [Shot]) -> ContactPrint {
        ContactPrint(
            title: roll.title, day: roll.day, thumbnails: shots.map { env.imageStore.thumbnailURL($0.thumbnailFilename) },
            mark: env.entitlements.removesWatermark ? nil : "ROLL 36"
        )
    }

    private func saveAll(_ shots: [Shot]) {
        saved = 0
        let frames = shots.map(env.exportable)
        Task {
            let outcome = await PhotoSaver.save(frames) { saved = $0 }
            saved = nil
            switch outcome {
            case let .saved(number): notice = count("sheet.saved", number)
            case .refused: ask = .photosOff
            case let .failed(number): ask = Ask(title: say("wrong.title"), text: say("sheet.someFailed", number, frames.count))
            }
        }
    }

    private func askDelete() {
        ask = Ask(title: say("sheet.deleteTitle"), text: count("sheet.deleteText", roll.shots.count), yes: say("sheet.delete"), isDanger: true) {
            dismiss()
            Task {
                do { try await env.delete(roll) } catch { Log.app.error("delete roll failed: \(error)") }
            }
        }
    }
}

extension Ask {
    static var photosOff: Ask {
        Ask(title: say("photos.off"), text: say("photos.offText"), yes: say("openSettings")) {
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        }
    }
}

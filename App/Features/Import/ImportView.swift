import PhotosUI
import SwiftUI

/// Any film on a photo that is already on the phone (DECISIONS D8). Looking is free for every film; keeping the result is not
/// for films that are not owned.
struct ImportView: View {
    var film: FilmProfile?
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ImportContent(model: ImportViewModel(env: env, film: film)) { dismiss() }
    }
}

private struct ImportContent: View {
    @State private var model: ImportViewModel
    let close: () -> Void
    @Environment(AppEnvironment.self) private var env
    @State private var pickerItem: PhotosPickerItem?
    @State private var picks = false

    init(model: ImportViewModel, close: @escaping () -> Void) {
        _model = State(initialValue: model)
        self.close = close
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(say("import.title")).letters(.heading).accessibilityAddTraits(.isHeader)
                Spacer()
                if model.originalThumbnail != nil {
                    RoundButton(icon: "img", label: say("import.change")) { picks = true }
                }
                RoundButton(icon: "x", label: say("close"), action: close).accessibilityIdentifier("import.close")
            }
            .padding(.horizontal, Theme.pad).padding(.top, 8).padding(.bottom, 12)
            picture.frame(maxHeight: .infinity).padding(.horizontal, Theme.pad)
            films.padding(.top, 14)
            VStack(spacing: 10) {
                if let message = model.errorMessage { Text(message).letters(.small, Theme.red).multilineTextAlignment(.center) }
                actions
            }
            .padding(.horizontal, Theme.pad).padding(.vertical, 12)
        }
        .background(Theme.ground.ignoresSafeArea())
        .photosPicker(isPresented: $picks, selection: $pickerItem, matching: .images)
        .task(id: pickerItem) {
            guard let item = pickerItem else { return }
            if let data = try? await item.loadTransferable(type: Data.self) {
                await model.load(data)
            } else {
                model.loadFailed()
            }
        }
        .onChange(of: env.entitlements.isImportUnlimited) { _, _ in model.refreshQuota() }
        .fullScreenCover(item: $model.paywall) { PaywallView(highlightStockID: $0.stockID) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("import")
        #if DEBUG
            .task { if let photo = DemoSeed.importPhoto { await model.load(photo) } }
        #endif
    }

    @ViewBuilder private var picture: some View {
        if let original = model.originalThumbnail, let developed = model.image {
            Compare(name: model.stock.displayName) {
                Image(uiImage: original).resizable().scaledToFill()
            } after: {
                Image(uiImage: developed).resizable().scaledToFill()
            }
            .aspectRatio(original.size, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(alignment: .bottom) {
                if model.isPreviewing {
                    HStack(spacing: 8) {
                        Spinner(color: .white, size: 18)
                        Text(say("import.previewing")).letters(.smallStrong, .white)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Theme.veil, in: Capsule())
                    .padding(.bottom, 14)
                }
            }
        } else {
            Button { picks = true } label: {
                VStack(spacing: 14) {
                    Canister(film: model.stock.id, kind: .stand, width: 220)
                    Text(say("import.pickTitle")).letters(.heading)
                    Text(say("import.pickText")).letters(.body, Theme.soft)
                    HStack(spacing: 8) {
                        Glyph("plus", 20)
                        Text(say("import.pick")).letters(.strong, Theme.onAccent)
                    }
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 22).frame(minHeight: 48)
                    .background(Theme.accent, in: Capsule())
                }
                .multilineTextAlignment(.center)
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 22))
                .contentShape(Rectangle())
            }
            .buttonStyle(Press())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("import.pick")
        }
    }

    private var films: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(FilmCatalog.all) { film in
                        let isOn = film.id == model.stock.id
                        Button {
                            Haptics.selection()
                            model.select(film)
                        } label: {
                            VStack(spacing: 4) {
                                Canister(film: film.id, width: 46)
                                Text(film.displayName).letters(isOn ? .smallStrong : .small, size: 12.5, isOn ? Theme.ink : Theme.soft)
                                    .lineLimit(1).minimumScaleFactor(0.7)
                                Glyph(model.isLocked(film) ? "lock" : "ok", 14).foregroundStyle(model.isLocked(film) ? Theme.soft : Theme.accent)
                            }
                            .frame(width: 82)
                            .padding(.vertical, 8)
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(isOn ? Theme.accent : .clear, lineWidth: 2.5))
                        }
                        .buttonStyle(Press())
                        .id(film.id)
                        .accessibilityLabel(Text(film.displayName))
                        .accessibilityValue(Text(model.isLocked(film) ? say("film.notOwned") : say("film.owned")))
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                        .accessibilityIdentifier("import.film.\(film.id)")
                    }
                }
                .padding(.horizontal, Theme.pad)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
            .onAppear { scroll.scrollTo(model.stock.id, anchor: .center) }
        }
    }

    @ViewBuilder private var actions: some View {
        if model.phase == .developed {
            Text(say("import.done")).letters(.smallStrong, size: 15, Theme.soft).multilineTextAlignment(.center)
            HStack(spacing: 10) {
                BigButton(title: say("import.again"), icon: "roll", kind: .second) { model.tryAnotherStock() }
                BigButton(title: say("import.another"), icon: "plus") {
                    pickerItem = nil
                    model.reset()
                }
            }
        } else if model.phase != .empty {
            if model.isStockLocked {
                BigButton(title: say("import.buy", model.stock.displayName), icon: "lock") { Task { await model.develop() } }
                    .disabled(!model.canDevelop)
                    .accessibilityIdentifier("import.buy")
            } else {
                BigButton(title: say("import.develop"), icon: "tank", isBusy: model.phase == .developing) { Task { await model.develop() } }
                    .disabled(!model.canDevelop)
                    .accessibilityIdentifier("import.develop")
            }
            if let left = model.remaining, !model.isStockLocked {
                Text(count("import.left", left)).letters(.small, Theme.soft)
            } else {
                Text(say(model.isStockLocked ? "import.lookFree" : "import.where")).letters(.small, Theme.soft)
            }
        }
    }
}

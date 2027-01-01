import SwiftUI

/// Camera tab (PLAN §13.1). The view model needs the environment, so it is built on first appearance.
/// `isTabActive` is false when another tab is selected; the camera pauses while hidden and resumes on return.
/// Always dark, also by day: the picture is what has to stand out.
struct ViewfinderView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var model: ViewfinderViewModel?
    var isTabActive = true

    var body: some View {
        Group {
            if let model {
                ViewfinderContent(model: model, isTabActive: isTabActive)
            } else {
                Theme.ground
            }
        }
        .task { if model == nil { model = ViewfinderViewModel(env: env) } }
    }
}

private struct ViewfinderContent: View {
    @Bindable var model: ViewfinderViewModel
    @Environment(AppEnvironment.self) private var env
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showSettings = false
    @State private var flashVisible = false
    @AppStorage("camera_show_grid") private var showGrid = false
    @AppStorage(CameraFrameAspect.key) private var aspect = CameraFrameAspect.ratio4_3.rawValue
    var isTabActive: Bool

    /// Camera runs only while the tab is active AND the app is in the foreground; cancellation stops it.
    private var cameraShouldRun: Bool { isTabActive && scenePhase == .active }
    /// Width by height of an upright frame: what the finder shows is what the film gets.
    private var shape: CGFloat { 1 / (CameraFrameAspect(rawValue: aspect) ?? .ratio4_3).ratio }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Spacer(minLength: 8)
            preview
            Spacer(minLength: 8)
            if model.hasActiveRoll { FrameTape(taken: model.exposedCount, capacity: model.capacity).padding(.horizontal, Theme.pad) }
            controls
        }
        .background(Theme.ground.ignoresSafeArea())
        .task(id: cameraShouldRun) {
            guard cameraShouldRun else { return }
            await model.run()
        }
        .task(id: model.flashCount) {
            guard model.flashCount > 0, !reduceMotion else { return }
            flashVisible = true
            try? await Task.sleep(for: .milliseconds(120))
            flashVisible = false
        }
        .notice($model.notice)
        .sheet(isPresented: $showSettings) { SettingsView() }
        .fullScreenCover(isPresented: $model.showStockPicker) { LoadFilmView(model: model) }
        .fullScreenCover(item: $model.paywall) { request in
            PaywallView(highlightStockID: request.stockID)
                .onDisappear { model.paywallClosed(stockID: request.stockID) }
        }
        .onChange(of: env.repository.wipes) { model.refresh() }
        .onChange(of: isTabActive) { if isTabActive { model.refresh() } }
        .onChange(of: model.state) {
            guard model.state == .captureError else { return }
            env.ask = Ask(title: say("wrong.title"), text: model.errorMessage)
            model.dismissError()
        }
    }

    // MARK: - Top

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                if model.canChangeStock { model.showStockPicker = true } else { model.explainLockedStock() }
            } label: {
                HStack(spacing: 10) {
                    Canister(film: model.stock.id, width: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(model.stock.displayName).letters(.strong).lineLimit(1).minimumScaleFactor(0.8)
                        Text(say(model.hasActiveRoll ? "camera.loaded" : "camera.next")).letters(.small, Theme.soft).lineLimit(1)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(Press())
            .accessibilityElement(children: .combine)
            .accessibilityHint(Text(say(model.canChangeStock ? "camera.choose" : "camera.filmLocked")))
            .accessibilityIdentifier("camera.film")
            Spacer(minLength: 4)
            Button { Task { await model.cycleFlash() } } label: {
                HStack(spacing: 4) {
                    Glyph(model.flashMode == .off ? "flashoff" : "flash", 22)
                    if model.flashMode == .auto { Text(say("flash.auto")).letters(.smallStrong, size: 13) }
                }
                .foregroundStyle(model.flashMode == .on ? Theme.onAccent : Theme.ink)
                .padding(.horizontal, 11)
                .frame(minWidth: 44, minHeight: 44)
                .background(model.flashMode == .on ? Theme.accent : Theme.card, in: Capsule())
                .overlay { if model.flashMode != .on { Capsule().strokeBorder(Theme.line) } }
            }
            .buttonStyle(Press())
            .accessibilityLabel(Text(say("flash")))
            .accessibilityValue(Text(say(model.flashMode == .auto ? "flash.auto" : model.flashMode == .on ? "on" : "off")))
            RoundButton(icon: "gear", label: say("settings")) { showSettings = true }
                .accessibilityIdentifier("camera.settings")
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, Theme.pad)
        .padding(.top, 6)
    }

    // MARK: - Finder

    private var preview: some View {
        ZStack {
            if model.state == .noPermission {
                permissionNotice
            } else {
                CameraPreviewView(service: env.camera)
                // A hint of the loaded film; the real colours appear when the roll is developed.
                Color(hex: model.stock.swatchHex).opacity(0.22).blendMode(.softLight).allowsHitTesting(false)
                if showGrid { GridOverlay() }
                if model.hasActiveRoll {
                    HorizonLevel()
                    FocusOverlay(
                        bias: model.exposureBias,
                        onFocus: { point in Task { await env.camera.focus(atNormalizedPoint: point) } },
                        onExposureBias: { ev in Task { await model.setExposureBias(ev) } }
                    )
                }
                stateOverlay
                if flashVisible { Color.black }
            }
        }
        .aspectRatio(shape, contentMode: .fit)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(alignment: .topLeading) { if model.hasActiveRoll, model.exposureBias != 0 { biasPill } }
        .overlay(alignment: .bottom) { if model.hasActiveRoll { lenses } }
        .padding(.horizontal, 12)
    }

    /// Says that the whole roll is being shot lighter or darker, and takes it back with one tap.
    private var biasPill: some View {
        Button { Task { await model.setExposureBias(0) } } label: {
            HStack(spacing: 6) {
                Glyph("undo", 17)
                Text(say("camera.bias", FocusOverlay.format(model.exposureBias))).letters(.smallStrong)
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 13).frame(minHeight: 40)
            .background(Theme.veil, in: Capsule())
        }
        .buttonStyle(Press())
        .padding(12)
        .accessibilityLabel(Text(say("camera.biasReset", FocusOverlay.format(model.exposureBias))))
        .accessibilityIdentifier("camera.bias")
    }

    private var lenses: some View {
        HStack(spacing: 0) {
            ForEach(ViewfinderViewModel.Lens.allCases, id: \.self) { lens in
                let isOn = model.lens == lens
                Button { Task { await model.select(lens) } } label: {
                    Text(lens.title).letters(.smallStrong, size: 15, isOn ? Color(hex: 0x2A1503) : Color(hex: 0xF8F0E6))
                        .frame(width: 46, height: 40)
                        .background(isOn ? Color(hex: 0xFFD27A) : .clear, in: Capsule())
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: "\(lens.title) mm"))
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.horizontal, 4)
        .background(Theme.veil, in: Capsule())
        .padding(.bottom, 12)
    }

    @ViewBuilder private var stateOverlay: some View {
        switch model.state {
        case .loading:
            Spinner(color: .white, size: 32)
        case .rollFull:
            dimmed {
                Canister(film: model.closedFilm.id, kind: .stand, width: 190)
                Text(say(model.taken < model.capacity ? "roll.closed" : "roll.full", model.taken, model.capacity)).letters(.heading)
                    .multilineTextAlignment(.center)
                developControl
                BigButton(title: say("camera.newRoll"), icon: "roll", kind: .second) { model.showStockPicker = true }
                    .accessibilityIdentifier("camera.newRoll")
            }
        case .noActiveRoll:
            dimmed {
                Canister(film: model.stock.id, kind: .stand, width: 230)
                BigButton(title: say("film.load", model.stock.displayName)) { model.loadSelectedStock() }
                    .accessibilityIdentifier("camera.load")
                BigButton(title: say("camera.other"), icon: "roll", kind: .second) { model.showStockPicker = true }
            }
        default:
            EmptyView()
        }
    }

    /// "Develop", or the countdown of the roll in the tank when the free tier cannot develop in parallel.
    private var developControl: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            if let readyAt = model.waitingUntil, readyAt > context.date {
                Text(say("roll.waits", DevelopingTicker.remainingText(until: readyAt, now: context.date)))
                    .letters(.body, Theme.soft).multilineTextAlignment(.center)
            } else {
                BigButton(title: say("roll.develop"), icon: "tank") { model.developNow() }.accessibilityIdentifier("camera.develop")
            }
        }
    }

    private func dimmed(@ViewBuilder _ content: () -> some View) -> some View {
        ZStack {
            Theme.ground.opacity(0.88)
            VStack(spacing: 14, content: content).padding(.horizontal, 24)
        }
    }

    private var permissionNotice: some View {
        VStack(spacing: 14) {
            Glyph("cam", 44).foregroundStyle(Theme.accent)
            Text(say("camera.off")).letters(.heading)
            Text(say("camera.offText")).letters(.body, Theme.soft).multilineTextAlignment(.center)
            BigButton(title: say("openSettings")) { model.openSettings() }
        }
        .padding(24)
    }

    // MARK: - Bottom

    private var controls: some View {
        HStack {
            VStack(alignment: .leading, spacing: 0) {
                if model.hasActiveRoll {
                    Text(verbatim: "\(model.capacity - model.exposedCount)").letters(.huge).monospacedDigit().contentTransition(.numericText())
                    Text(say("camera.left")).letters(.small, Theme.soft).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(say("frame.of", model.exposedCount, model.capacity)))
            .accessibilityHidden(!model.hasActiveRoll)
            ShutterButton(isReady: model.canShoot) { Task { await model.shutter() } }
            ZStack(alignment: .trailing) {
                Color.clear.frame(height: 1)
                if model.canFinishEarly {
                    Button(action: askFinish) {
                        VStack(spacing: 3) {
                            Glyph("tank").foregroundStyle(Theme.ink).frame(width: 44, height: 44)
                                .background(Theme.card, in: Circle()).overlay(Circle().strokeBorder(Theme.line))
                            Text(say("camera.finish")).letters(.small, Theme.soft).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(Press())
                    .accessibilityLabel(Text(say("camera.finish")))
                    .accessibilityIdentifier("camera.finish")
                }
            }
            .frame(maxWidth: .infinity)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, Theme.pad)
        .padding(.vertical, 12)
    }

    private func askFinish() {
        env.ask = Ask(
            title: say("finish.title"), text: say("finish.text", model.capacity - model.exposedCount), yes: say("finish.yes")
        ) { model.finishEarly() }
    }
}

/// The edge numbers of the film in the camera: gone, now, still to come.
private struct FrameTape: View {
    let taken: Int
    let capacity: Int

    var body: some View {
        HStack(spacing: 0) {
            ForEach(taken - 2 ... taken + 4, id: \.self) { number in
                let isNow = number == taken + 1, isGone = number <= taken
                Text(verbatim: (1 ... capacity).contains(number) ? "\(number)" : " ")
                    .filmNumber(14, isNow ? Theme.onAccent : Color(hex: isGone ? 0x5F5047 : 0xA08D7D))
                    .strikethrough(isGone && number > 0)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 3)
                    .background { if isNow, number <= capacity { RoundedRectangle(cornerRadius: 6).fill(Theme.accent).padding(.horizontal, 4) } }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
        .padding(.vertical, 9)
        .overlay(alignment: .top) { Holes(hole: CGSize(width: 7, height: 3)).padding(.top, 3) }
        .overlay(alignment: .bottom) { Holes(hole: CGSize(width: 7, height: 3)).padding(.bottom, 3) }
        .background(Theme.film, in: RoundedRectangle(cornerRadius: 10))
        .accessibilityHidden(true)
    }
}

#Preview {
    ViewfinderView().environment(AppEnvironment.preview())
}

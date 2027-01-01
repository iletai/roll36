import SwiftUI

/// Top of the view tree. A `ZStack` keeps all three tab root views alive so their state survives tab switches; only the selected
/// tab is visible and interactive. `AppTabBar` is the sole tab selector (no system `TabView` chrome).
struct RootView: View {
    @AppStorage("onboardingSeen") private var onboardingSeen = false
    @Environment(AppEnvironment.self) private var env
    @Environment(\.scenePhase) private var scenePhase

    private var tab: AppTab { env.selectedTab }

    var body: some View {
        Group {
            if env.storageFailed {
                StorageFailedView()
            } else if onboardingSeen {
                tabs
            } else {
                OnboardingView { onboardingSeen = true }
            }
        }
        .overlay {
            if let notice = env.versions.notice {
                UpdateView(notice: notice) { env.versions.later() }.transition(.opacity)
            }
        }
        .environment(\.locale, Look.shared.locale)
        .tint(Theme.accent)
        .onAppear { Look.shared.apply() }
        .task { await env.rescueFrames() }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await env.versions.check()
        }
    }

    // MARK: - Tabs

    private var tabs: some View {
        @Bindable var env = env
        return VStack(spacing: 0) {
            ZStack {
                // Always dark: the picture is what has to stand out.
                ViewfinderView(isTabActive: tab == .camera).environment(\.colorScheme, .dark).shown(tab == .camera)
                DarkroomView(isTabActive: tab == .darkroom).shown(tab == .darkroom)
                FilmLibraryView().shown(tab == .library)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            AppTabBar(selection: $env.selectedTab).environment(\.colorScheme, tab == .camera ? .dark : systemScheme)
        }
        .background { (tab == .camera ? Color(hex: 0x15100D) : Theme.ground).ignoresSafeArea() }
        .ask($env.ask)
        // Its dark letters would vanish on the dark camera by day.
        .statusBarHidden(tab == .camera && systemScheme == .light)
    }

    @Environment(\.colorScheme) private var systemScheme
}

private extension View {
    func shown(_ isShown: Bool) -> some View {
        opacity(isShown ? 1 : 0).allowsHitTesting(isShown).accessibilityHidden(!isShown)
    }
}

#Preview {
    RootView().environment(AppEnvironment.preview())
}

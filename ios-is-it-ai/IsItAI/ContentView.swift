import SwiftUI

enum AppTab: Hashable {
    case home, history, setup
}

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: AppTab = .home

    var body: some View {
        @Bindable var model = model
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "eye.fill", value: AppTab.home) {
                HomeView(selectedTab: $selectedTab)
            }
            Tab("History", systemImage: "clock.arrow.circlepath", value: AppTab.history) {
                HistoryView()
            }
            Tab("Setup", systemImage: "button.vertical.left.press.fill", value: AppTab.setup) {
                SetupView()
            }
        }
        .tint(Palette.text)
        .preferredColorScheme(.dark)
        .overlay(alignment: .top) {
            if let banner = model.banner {
                VerdictBannerView(banner: banner, style: model.islandStyle, onTap: { model.openBanner() }, onDismiss: { model.dismissBanner() })
                    .id(banner.id)
                    .padding(.top, 2)
                    .transition(.move(edge: .top).combined(with: .scale(scale: 0.6, anchor: .top)).combined(with: .opacity))
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                model.reload()
                Task { await model.refreshPermissions() }
            }
        }
        .task { await model.requestPendingPermissionsOnLaunch() }
        .sheet(item: $model.latestResult) { record in
            NavigationStack {
                CheckDetailView(record: record)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { model.latestResult = nil }
                        }
                    }
            }
            .presentationDragIndicator(.visible)
        }
        .fullScreenCover(isPresented: $model.isOnboardingPresented) {
            OnboardingView()
                .environment(model)
        }
    }
}

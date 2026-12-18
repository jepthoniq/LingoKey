import SwiftUI
import UIKit

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Group {
            if model.settings.hasCompletedOnboarding {
                MainTabView()
                    .transition(.opacity)
            } else {
                OnboardingView(onFinish: {
                    model.completeOnboarding()
                })
                .transition(.opacity)
            }
        }
        .tint(Brand.accent)
        .animation(.easeInOut(duration: 0.25), value: model.settings.hasCompletedOnboarding)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            Task { await model.handleMemoryWarning() }
        }
    }
}

struct MainTabView: View {
    var body: some View {
        TabView {
            NavigationStack {
                HomeView()
            }
            .tabItem {
                Label("Translate", systemImage: "character.bubble")
            }

            NavigationStack {
                LanguagesView()
            }
            .tabItem {
                Label("Languages", systemImage: "globe")
            }

            NavigationStack {
                ModelsView()
            }
            .tabItem {
                Label("Models", systemImage: "shippingbox")
            }

            NavigationStack {
                LibraryView()
            }
            .tabItem {
                Label("Library", systemImage: "bookmark")
            }

            NavigationStack {
                SettingsView()
            }
            .tabItem {
                Label("Settings", systemImage: "gearshape")
            }
        }
    }
}

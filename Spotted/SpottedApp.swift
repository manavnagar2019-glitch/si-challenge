import SwiftUI

@main
struct SpottedApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
            #if os(macOS)
                .frame(minWidth: 520, minHeight: 720)
            #endif
        }
        #if os(macOS)
        // Adds File > Import from iPhone or iPad > Take Photo (Continuity Camera).
        .commands { ImportFromDevicesCommands() }
        #endif
    }
}

/// The report screen, with the "AI Viewfinder" splash playing over it at launch.
struct RootView: View {
    @State private var showSplash = true

    var body: some View {
        ZStack {
            ReviewView()
            if showSplash {
                SplashView { showSplash = false }
                    .zIndex(1)
            }
        }
    }
}

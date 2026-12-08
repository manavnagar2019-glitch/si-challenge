import SwiftUI

@main
struct SpottedApp: App {
    var body: some Scene {
        WindowGroup {
            ReviewView()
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

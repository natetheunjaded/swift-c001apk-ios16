import CoolapkKit
import SwiftUI
import UIKit

@main
struct C001APKApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var appState = AppState()
    @State private var backgroundEnteredAt: Date?

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(appState)
                .tint(appState.settings.accentColor)
                .preferredColorScheme(appState.settings.appearanceMode.colorScheme)
                .task {
                    URLCache.shared.memoryCapacity = 16 * 1024 * 1024
                    URLCache.shared.diskCapacity = 48 * 1024 * 1024
                    await appState.bootstrap()
                    appState.checkClipboardForCoolapkLink()
                    await ImagePipeline.shared.pruneDiskCacheIfNeeded()
                }
                .onOpenURL { url in
                    appState.handleIncomingOpenURL(url)
                }
                .onChange(of: scenePhase) { newPhase in
                    switch newPhase {
                    case .background:
                        backgroundEnteredAt = Date()
                    case .active:
                        let returningFromBackground = (backgroundEnteredAt != nil)
                        backgroundEnteredAt = nil
                        appState.checkClipboardForCoolapkLink()
                        Task {
                            await CoolapkClient.shared.prepareForForeground(flushConnections: false)
                            if returningFromBackground {
                                await ImagePipeline.shared.pruneDiskCacheIfNeeded()
                            }
                        }
                    default:
                        break
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                    appState.purgeTransientCaches()
                    RichTextRenderer.purgeCache()
                    EmojiBundleStore.purgeCache()
                    Task { await ImagePipeline.shared.purgeMemory() }
                }
        }
    }
}

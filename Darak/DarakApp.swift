import SwiftUI

@main struct DarakApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("검증 A", id: "verifyA") {
            ContentView()
        }
        .windowResizability(.contentSize)
    }
}

/// 어떤 경로로 끝나든 숨김을 풀고 종료한다. SIGKILL(Xcode 정지 등)은 잡을 수 없다.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var signalSources: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        // LSUIElement 앱은 창이 뒤에 열릴 수 있어 앞으로 가져온다.
        NSApp.activate()

        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler {
                VerifyAModel.shared.release(reason: "시그널 \(sig)")
                exit(0)
            }
            source.resume()
            signalSources.append(source)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        VerifyAModel.shared.release(reason: "앱 종료")
    }
}

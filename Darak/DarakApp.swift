import SwiftUI

@main struct DarakApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // 창은 AppDelegate가 직접 띄운다. 메뉴바 클릭과 앱 재실행에서 열어야 하기 때문이다.
        Settings {
            EmptyView()
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let store = ZoneStore()
    private lazy var controller = HidingController(store: store)
    private let preferences = Preferences()
    private let spacing = SpacingSettings()
    private lazy var input = MenuBarInput(controller: controller, preferences: preferences)
    private lazy var arranger = ItemArranger(store: store)
    private let catalog = IconCatalog()
    private lazy var bar = DarakBarController(store: store, controller: controller, catalog: catalog, preferences: preferences)
    private var layoutWindow: NSWindow?
    private var signalSources: [DispatchSourceSignal] = []

    /// 로그인 항목으로 자동 실행됐는지. 실행 Apple Event는 이 시점에만 읽을 수 있다.
    private var launchedAtLogin = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        launchedAtLogin = event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        installSignalHandlers()
        input.onMenuRequest = { [weak self] location in
            self?.showMenu(at: location)
        }
        input.start()
        bar.start()
        arranger.arrange()
        controller.reconcile()

        // 직접 실행하면 설정 창을 연다. 로그인 시 자동 실행이면 조용히 시작하되, 권한이 없으면 알리려고 연다.
        if !launchedAtLogin || !AXIsProcessTrusted() {
            showLayout()
        }
    }

    /// Finder 등에서 다시 실행하면 배치 창을 연다.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showLayout()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.shutdown()
    }

    // MARK: - 배치 창

    @objc private func showLayout() {
        if layoutWindow == nil {
            let settings = SettingsView(
                controller: controller, store: store, arranger: arranger, catalog: catalog, preferences: preferences,
                spacing: spacing)
            let hosting = NSHostingController(rootView: settings)
            // 내용 크기에 맞춰 창이 늘어나지 않게 최소 크기만 따른다.
            hosting.sizingOptions = .minSize
            let window = NSWindow(contentViewController: hosting)
            window.styleMask.insert(.fullSizeContentView)
            window.titlebarAppearsTransparent = true
            window.toolbarStyle = .unified
            window.setContentSize(NSSize(width: 980, height: 640))
            window.title = "Darak"
            window.isReleasedWhenClosed = false
            window.delegate = self
            layoutWindow = window
        }
        layoutWindow?.center()
        layoutWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func windowWillClose(_ notification: Notification) {
        controller.setRevealAll(false)
        // 다음에 열 때 목록을 새로 읽도록 창을 새로 만든다.
        layoutWindow = nil
    }

    // MARK: - 우클릭 메뉴

    private func showMenu(at location: CGPoint) {
        let menu = NSMenu()
        let layoutItem = NSMenuItem(title: "배치 설정…", action: #selector(showLayout), keyEquivalent: "")
        layoutItem.target = self
        menu.addItem(layoutItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Darak 종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))
        menu.popUp(positioning: nil, at: location, in: nil)
    }

    // MARK: - 종료 시 복구

    /// SIGTERM 등으로 끝나도 숨김을 푼다. SIGKILL은 잡을 수 없지만 MenuBarAgent가 알아서 푼다.
    private func installSignalHandlers() {
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { [weak self] in
                self?.controller.shutdown()
                exit(0)
            }
            source.resume()
            signalSources.append(source)
        }
    }
}

import AppKit
import OSLog
import SwiftUI

/// Darak Bar에 보여줄 아이콘들.
@Observable
final class DarakBarModel {
    struct Item: Identifiable {
        let bundleID: String
        /// 같은 앱의 몇 번째 아이콘인지(메뉴바 왼쪽부터).
        let index: Int
        let name: String
        let image: NSImage
        let isRunning: Bool
        var id: String { "\(bundleID)#\(index)" }
    }

    var items: [Item] = []
    @ObservationIgnored var onOpen: ((Item) -> Void)?
}

/// 메뉴바 아래에 뜨는 둥근 Liquid Glass 줄.
struct DarakBarView: View {
    let model: DarakBarModel

    var body: some View {
        HStack(spacing: 8) {
            ForEach(model.items) { item in
                Button {
                    model.onOpen?(item)
                } label: {
                    Image(nsImage: item.image)
                        .frame(minWidth: 24, minHeight: 24)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .opacity(item.isRunning ? 1 : 0.4)
                .disabled(!item.isRunning)
                .help(item.isRunning ? item.name : "\(item.name) (실행 중 아님)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .glassEffect(.regular, in: .capsule)
        .fixedSize()
        .padding(2)
    }
}

/// 메뉴바에 마우스를 올리면 Hidden 아이콘을 메뉴바 아래에 보여주고, 누르면 그 앱만 잠깐 켜서 메뉴를 연다.
final class DarakBarController {
    /// 마우스가 메뉴바와 Bar를 벗어난 뒤 사라지기까지의 시간.
    private static let hideDelay: TimeInterval = 0.3
    private static let logger = Logger(subsystem: "com.hoax.Darak", category: "bar")

    private let store: ZoneStore
    private let controller: HidingController
    private let catalog: IconCatalog
    private let preferences: Preferences
    private let model = DarakBarModel()
    private lazy var panel = makePanel()

    private var monitors: [Any] = []
    private var watchTimer: Timer?
    private var lastInside = Date()
    /// 앱 메뉴를 여는 동안에는 Bar를 다시 띄우지 않는다.
    private var isOpening = false
    /// 화면 오른쪽 끝에서 Shown 아이콘 중 가장 왼쪽까지의 거리. Bar의 오른쪽 끝을 여기에 맞춘다.
    /// 메뉴바 아이콘은 모든 화면에서 오른쪽 기준으로 같게 놓이지만 AX는 한 화면 위치만 알려 주므로,
    /// 화면 좌표 대신 오른쪽 끝에서의 거리로 저장해 모든 화면에 쓴다.
    private var anchorOffset: CGFloat?

    init(store: ZoneStore, controller: HidingController, catalog: IconCatalog, preferences: Preferences) {
        self.store = store
        self.controller = controller
        self.catalog = catalog
        self.preferences = preferences
    }

    func start() {
        model.onOpen = { [weak self] item in self?.open(item) }
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved, handler: { [weak self] _ in
            let location = NSEvent.mouseLocation
            MainActor.assumeIsolated { self?.pointerMoved(to: location) }
        }) {
            monitors.append(monitor)
        }
        // Bar 밖을 클릭하면 닫는다. Bar 안의 클릭은 전역 감시에 잡히지 않는다.
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.hide() }
        }) {
            monitors.append(monitor)
        }
        // 처음 뜰 때 임시 위치에 보였다가 옮겨지지 않도록 미리 읽어 둔다.
        Task { await updateAnchor() }
    }

    // MARK: - 보이기 / 숨기기

    private func pointerMoved(to location: CGPoint) {
        guard preferences.displayMode == .bar, !isOpening, !panel.isVisible,
            let screen = Self.menuBarScreen(containing: location)
        else { return }
        show(on: screen)
    }

    private func show(on screen: NSScreen) {
        reloadItems()
        guard !model.items.isEmpty else { return }
        // 기준을 아직 모르면 엉뚱한 곳에 띄우지 않고 읽은 뒤에 띄운다(처음 한 번만 조금 늦다).
        guard anchorOffset != nil else {
            Task {
                await updateAnchor()
                if anchorOffset != nil, Self.menuBarScreen(containing: NSEvent.mouseLocation) == screen, !panel.isVisible {
                    show(on: screen)
                }
            }
            return
        }
        position(on: screen)
        panel.orderFrontRegardless()
        lastInside = Date()
        watchTimer?.invalidate()
        watchTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkPointer() }
        }
    }

    private func checkPointer() {
        let location = NSEvent.mouseLocation
        let inside = Self.menuBarScreen(containing: location) != nil || panel.frame.insetBy(dx: -6, dy: -6).contains(location)
        if inside {
            lastInside = Date()
        } else if Date().timeIntervalSince(lastInside) > Self.hideDelay {
            hide()
        }
    }

    func hide() {
        guard panel.isVisible else { return }
        watchTimer?.invalidate()
        watchTimer = nil
        panel.orderOut(nil)
        // 아이콘이 늘거나 줄었을 수 있으니 다음에 뜰 때를 위해 뒤에서 다시 읽어 둔다.
        Task { await updateAnchor() }
    }

    /// 배치 화면과 같은 순서(아이콘 하나씩)로 Hidden 아이콘을 모은다.
    private func reloadItems() {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let names = Dictionary(catalog.entries.map { ($0.bundleID, $0.name) }, uniquingKeysWith: { first, _ in first })
        let icons = catalog.icons.filter { store.zone(for: $0.owner) == .hidden && !$0.owner.hasPrefix("com.apple.") }
        var countByOwner: [String: Int] = [:]
        model.items = icons.map { icon in
            // 메뉴바에서 그 앱의 몇 번째 아이콘인지(왼쪽부터). 누를 때 이 순서로 찾는다.
            let index = countByOwner[icon.owner, default: 0]
            countByOwner[icon.owner] = index + 1
            return DarakBarModel.Item(
                bundleID: icon.owner, index: index, name: names[icon.owner] ?? icon.owner,
                image: catalog.image(for: icon) ?? appIcon(icon.owner), isRunning: running.contains(icon.owner))
        }
    }

    private func appIcon(_ bundleID: String) -> NSImage {
        let image = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            .map { NSWorkspace.shared.icon(forFile: $0.path) } ?? NSImage(systemSymbolName: "app", accessibilityDescription: nil) ?? NSImage()
        image.size = NSSize(width: 18, height: 18)
        return image
    }

    /// 메뉴바 바로 아래, 오른쪽 끝을 Shown 아이콘의 왼쪽 끝에 맞춘다(숨긴 아이콘이 원래 있을 자리).
    private func position(on screen: NSScreen) {
        guard let content = panel.contentView else { return }
        let size = content.fittingSize
        let right = screen.frame.maxX - (anchorOffset ?? 240)
        let x = min(max(right - size.width, screen.frame.minX + 8), screen.frame.maxX - size.width - 8)
        let y = screen.visibleFrame.maxY - size.height - 4
        panel.setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
    }

    private func updateAnchor() async {
        let shown = await MenuBarScan.scanRunningApps().filter { item in
            item.frame.width > 1 && (item.owner.hasPrefix("com.apple.") || store.zone(for: item.owner) == .visible)
        }
        // AX가 위치를 알려 준 화면(항목이 가장 많은 화면) 기준으로 오른쪽 끝에서의 거리를 구한다.
        let byScreen = Dictionary(grouping: shown) { item in
            NSScreen.screens.first { item.frame.midX >= $0.frame.minX && item.frame.midX < $0.frame.maxX }?.frame.maxX
        }
        guard let (screenMaxX, items) = byScreen.max(by: { $0.value.count < $1.value.count }), let screenMaxX,
            let left = items.map(\.frame.minX).min()
        else { return }
        anchorOffset = screenMaxX - left
    }

    // MARK: - 아이콘 누르기

    /// 그 앱만 잠깐 켜고, 메뉴바에 나타나면 대신 눌러 메뉴를 연다(검증 D2). 메뉴가 닫히면 다시 숨긴다.
    private func open(_ item: DarakBarModel.Item) {
        hide()
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: item.bundleID).first else { return }
        let pid = app.processIdentifier
        isOpening = true
        controller.peek(item.bundleID)
        Task {
            let start = Date()
            var opened: Set<Int> = []
            // 켜진 아이콘이 자리를 잡을 때까지 기다리며 누른다. 누른 뒤 새 창이 안 뜨면 다시 시도한다.
            while opened.isEmpty, Date().timeIntervalSince(start) < 1.5 {
                try? await Task.sleep(for: .milliseconds(120))
                let elements = MenuBarScan.scan([(pid: pid, bundleID: item.bundleID)]).sorted { $0.frame.minX < $1.frame.minX }
                guard item.index < elements.count else { continue }
                let before = Self.windowNumbers(of: pid)
                AXUIElementPerformAction(elements[item.index].element, kAXPressAction as CFString)
                for _ in 0..<12 {
                    try? await Task.sleep(for: .milliseconds(30))
                    opened = Self.windowNumbers(of: pid).subtracting(before)
                    if !opened.isEmpty { break }
                }
            }
            Self.logger.info(
                "open \(item.bundleID, privacy: .public): \(opened.isEmpty ? "no window" : "opened") in \(Int(Date().timeIntervalSince(start) * 1000)) ms")
            // 열린 메뉴나 창이 닫힐 때까지 기다린다(최대 10분).
            while !opened.isEmpty, Date().timeIntervalSince(start) < 600,
                !Self.windowNumbers(of: pid).isDisjoint(with: opened)
            {
                try? await Task.sleep(for: .milliseconds(30))
            }
            controller.endPeek()
            isOpening = false
        }
    }

    /// 그 프로세스가 화면에 띄운 창 번호들.
    private static func windowNumbers(of pid: pid_t) -> Set<Int> {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return Set(list.compactMap { info in
            (info[kCGWindowOwnerPID as String] as? pid_t) == pid ? info[kCGWindowNumber as String] as? Int : nil
        })
    }

    // MARK: - 도우미

    /// 마우스가 어느 화면의 메뉴바 띠 위에 있는지. 맨 위 1픽셀도 포함한다.
    private static func menuBarScreen(containing location: CGPoint) -> NSScreen? {
        NSScreen.screens.first { screen in
            let barHeight = screen.frame.maxY - screen.visibleFrame.maxY
            return barHeight > 0 && location.x >= screen.frame.minX && location.x < screen.frame.maxX
                && location.y >= screen.frame.maxY - barHeight && location.y <= screen.frame.maxY
        }
    }

    private func makePanel() -> NSPanel {
        let panel = BarPanel(
            contentRect: NSRect(x: 0, y: 0, width: 100, height: 34), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: true)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = FirstMouseHostingView(rootView: DarakBarView(model: model))
        return panel
    }
}

/// Darak을 앞으로 가져오지 않고도 버튼을 누를 수 있게 한다.
private final class BarPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// 비활성 창에서도 첫 클릭이 버튼에 바로 전달되게 한다.
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

#Preview {
    let catalog = IconCatalog()
    let model = DarakBarModel()
    model.items = catalog.entries.prefix(4).flatMap { entry in
        catalog.images(for: entry).enumerated().map { index, image in
            DarakBarModel.Item(bundleID: entry.bundleID, index: index, name: entry.name, image: image, isRunning: true)
        }
    }
    return DarakBarView(model: model)
        .padding(30)
        .background(LinearGradient(colors: [.indigo, .teal], startPoint: .topLeading, endPoint: .bottomTrailing))
}

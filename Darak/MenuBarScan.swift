import AppKit
import ApplicationServices

/// AX로 읽은 메뉴바 항목 하나. 좌표는 주 화면 왼쪽 위가 원점(전역 디스플레이 좌표).
/// AXUIElement는 스레드 안전한 CF 객체라 Sendable로 넘긴다.
nonisolated struct ScannedItem: @unchecked Sendable {
    let owner: String
    let pid: pid_t
    let identifier: String?
    let frame: CGRect
    let element: AXUIElement
}

/// 각 프로세스의 `AXExtrasMenuBar` 아래 항목 위치를 읽는다. 손쉬운 사용 권한이 필요하다.
nonisolated enum MenuBarScan {
    /// 응답 없는 앱 하나 때문에 전체가 멈추지 않도록 프로세스별 AX 대기 시간을 제한한다.
    private static let messagingTimeout: Float = 0.2

    /// 실행 중인 모든 앱을 백그라운드에서 읽는다.
    @MainActor static func scanRunningApps() async -> [ScannedItem] {
        let apps = NSWorkspace.shared.runningApplications.compactMap { app in
            app.bundleIdentifier.map { (pid: app.processIdentifier, bundleID: $0) }
        }
        return await Task.detached { scan(apps) }.value
    }

    static func scan(_ apps: [(pid: pid_t, bundleID: String)]) -> [ScannedItem] {
        let lock = NSLock()
        var result: [ScannedItem] = []
        DispatchQueue.concurrentPerform(iterations: apps.count) { index in
            let items = items(pid: apps[index].pid, owner: apps[index].bundleID)
            guard !items.isEmpty else { return }
            lock.lock()
            result.append(contentsOf: items)
            lock.unlock()
        }
        return result.sorted { $0.frame.minX < $1.frame.minX }
    }

    private static func items(pid: pid_t, owner: String) -> [ScannedItem] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, messagingTimeout)
        guard let bar = copy(app, "AXExtrasMenuBar") else { return [] }
        // MenuBarAgent의 시스템 항목은 그룹 한 단계 아래에 있다. 그룹이 아니면 그 자체가 항목이다.
        let barElement = bar as! AXUIElement
        return children(barElement).flatMap { child -> [ScannedItem] in
            let inner = children(child).filter { string($0, kAXRoleAttribute) == kAXMenuBarItemRole }
            let elements = inner.isEmpty ? [child] : inner
            return elements.compactMap { element in
                frame(element).map {
                    ScannedItem(
                        owner: owner, pid: pid, identifier: string(element, kAXIdentifierAttribute), frame: $0,
                        element: element)
                }
            }
        }
    }

    private static func copy(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }

    private static func children(_ element: AXUIElement) -> [AXUIElement] {
        copy(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        (copy(element, attribute) as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func frame(_ element: AXUIElement) -> CGRect? {
        guard let position = copy(element, kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
            let size = copy(element, kAXSizeAttribute), CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var point = CGPoint.zero
        var extent = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
            AXValueGetValue(size as! AXValue, .cgSize, &extent)
        else { return nil }
        return CGRect(origin: point, size: extent)
    }
}

import AppKit
import ApplicationServices

/// 메뉴바 클릭을 전역으로 지켜본다. 손쉬운 사용 권한이 있어야 위치를 판별할 수 있다.
/// - 빈 곳 좌클릭: 펼침 ↔ 접힘
/// - 빈 곳 우클릭: 메뉴
/// 숨김은 시스템 스위치로 하므로 다른 아이콘(시계, 배터리 등)의 클릭은 건드리지 않는다.
final class MenuBarInput {
    /// 우리가 보낸 마우스 이벤트에 붙이는 표식. 이 표식이 있으면 무시한다.
    static let syntheticMarker: Int64 = 0x4441_5241

    private let controller: HidingController
    private var monitor: Any?

    /// 빈 곳 우클릭 시 불린다. 인자는 화면 좌표(Cocoa, 왼쪽 아래 원점).
    var onMenuRequest: ((CGPoint) -> Void)?

    init(controller: HidingController) {
        self.controller = controller
    }

    func start() {
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard event.cgEvent?.getIntegerValueField(.eventSourceUserData) != Self.syntheticMarker else { return }
            let location = NSEvent.mouseLocation
            let isRight = event.type == .rightMouseDown
            MainActor.assumeIsolated {
                self?.handleClick(at: location, isRight: isRight)
            }
        }
    }

    private func handleClick(at location: CGPoint, isRight: Bool) {
        guard Self.isInMenuBar(location) else { return }
        let point = Self.globalPoint(location)
        // AX 조회는 다른 앱에 묻는 일이라 메인 스레드를 막지 않도록 뒤에서 한다.
        Task {
            let isEmpty = await Task.detached { Self.isEmptyMenuBar(at: point) }.value
            guard isEmpty else { return }
            if isRight {
                onMenuRequest?(location)
            } else {
                controller.toggle()
            }
        }
    }

    // MARK: - 도우미

    private static func isInMenuBar(_ location: CGPoint) -> Bool {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(location) }) else { return false }
        let barHeight = screen.frame.maxY - screen.visibleFrame.maxY
        return barHeight > 0 && location.y >= screen.frame.maxY - barHeight
    }

    /// Cocoa 좌표(왼쪽 아래 원점)를 AX/CG 전역 좌표(주 화면 왼쪽 위 원점)로 바꾼다.
    private static func globalPoint(_ location: CGPoint) -> CGPoint {
        let primaryHeight = NSScreen.screens.first?.frame.maxY ?? 0
        return CGPoint(x: location.x, y: primaryHeight - location.y)
    }

    /// 그 자리의 AX 역할이 `AXMenuBar`면 아이콘도 메뉴도 아닌 빈 곳이다(검증 C9).
    nonisolated private static func isEmptyMenuBar(at point: CGPoint) -> Bool {
        var element: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &element)
            == .success, let element
        else { return false }
        var role: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role) == .success else { return false }
        return role as? String == kAXMenuBarRole
    }
}

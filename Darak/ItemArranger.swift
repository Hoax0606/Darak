import AppKit
import OSLog

/// 실제 메뉴바 순서를 [Always Hidden][Hidden][Shown]으로 맞춘다.
/// 숨긴 아이콘이 왼쪽에 모여 있어야 펼칠 때 Shown이 밀리지 않는다.
/// ⌘+드래그를 흉내 내므로 모든 항목이 보이는 상태에서만 부른다. 마우스 위치는 끝나고 되돌린다.
final class ItemArranger {
    /// 한 번에 옮기는 최대 횟수. 위치가 기대대로 바뀌지 않을 때 끝없이 돌지 않게 한다.
    private static let maxMoves = 40
    private static let logger = Logger(subsystem: "com.hoax.Darak", category: "arranger")

    private let store: ZoneStore
    private(set) var isArranging = false
    /// T3: 포인터를 움직이지 않고 MenuBarAgent에만 보내는 방식이 통하는지. 한 번 실패하면 실제 포인터로 끈다.
    private var directPostWorks = true

    init(store: ZoneStore) {
        self.store = store
    }

    /// 옮긴 횟수를 돌려준다.
    @discardableResult
    func arrange() async -> Int {
        guard !isArranging, AXIsProcessTrusted() else { return 0 }
        isArranging = true
        defer { isArranging = false }

        let savedCursor = CGEvent(source: nil)?.location
        var moves = 0
        while moves < Self.maxMoves {
            let items = await MenuBarScan.scanRunningApps().filter { $0.frame.width > 1 }
            guard let (moving, anchor) = nextMove(in: items) else { break }
            let agentPID = directPostWorks ? Self.menuBarAgentPID() : nil
            Self.logger.info(
                "move \(moving.owner, privacy: .public) before \(anchor.owner, privacy: .public), direct: \(agentPID != nil)")
            await Self.drag(from: moving.frame, toLeftOf: anchor.frame, toPID: agentPID)
            moves += 1
            // 메뉴바가 다시 배치될 때까지 기다린다.
            try? await Task.sleep(for: .milliseconds(300))

            // 직접 보낸 드래그가 아무것도 옮기지 못했으면 실제 포인터 방식으로 바꾼다.
            if agentPID != nil {
                let after = await MenuBarScan.scanRunningApps().first { $0.owner == moving.owner }
                if after?.frame.minX == moving.frame.minX {
                    directPostWorks = false
                    Self.logger.info("direct post did not move the item; falling back to cursor drag")
                }
            }
        }
        if let savedCursor { CGWarpMouseCursorPosition(savedCursor) }
        Self.logger.info("arrange done, moves: \(moves)")
        return moves
    }

    /// 0 = Always Hidden, 1 = Hidden, 2 = Shown. Apple 항목은 옮기지 않으므로 항상 Shown으로 본다.
    private func rank(_ item: ScannedItem) -> Int {
        if item.owner.hasPrefix("com.apple.") { return 2 }
        switch store.zone(for: item.owner) {
        case .alwaysHidden: return 0
        case .hidden: return 1
        case .visible: return 2
        }
    }

    /// 왼쪽부터 보며 순서를 어기는 첫 항목을, 자기보다 높은 순위의 첫 항목 왼쪽으로 옮긴다(삽입 정렬).
    private func nextMove(in items: [ScannedItem]) -> (ScannedItem, ScannedItem)? {
        var highest = -1
        for (index, item) in items.enumerated() {
            let current = rank(item)
            if current < highest, let anchor = items[..<index].first(where: { rank($0) > current }) {
                return (item, anchor)
            }
            highest = max(highest, current)
        }
        return nil
    }

    private static func menuBarAgentPID() -> pid_t? {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.MenuBarAgent").first?.processIdentifier
    }

    /// 검증 D3 방식: ⌘를 누른 채 끌어 기준 아이콘 왼쪽 끝에 놓는다.
    /// `pid`가 있으면 그 프로세스에만 보낸다(포인터가 움직이지 않음). 없으면 실제 포인터로 보낸다.
    private static func drag(from source: CGRect, toLeftOf target: CGRect, toPID pid: pid_t?) async {
        let from = CGPoint(x: source.midX, y: source.midY)
        let to = CGPoint(x: target.minX + 2, y: target.midY)

        func post(_ type: CGEventType, _ point: CGPoint) {
            let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
            event?.flags = .maskCommand
            event?.setIntegerValueField(.eventSourceUserData, value: MenuBarInput.syntheticMarker)
            if let pid {
                event?.postToPid(pid)
            } else {
                event?.post(tap: .cghidEventTap)
            }
        }

        post(.mouseMoved, from)
        try? await Task.sleep(for: .milliseconds(50))
        post(.leftMouseDown, from)
        try? await Task.sleep(for: .milliseconds(150))
        let steps = 20
        for step in 1...steps {
            let t = CGFloat(step) / CGFloat(steps)
            post(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * t, y: from.y))
            try? await Task.sleep(for: .milliseconds(15))
        }
        try? await Task.sleep(for: .milliseconds(150))
        post(.leftMouseUp, to)
    }
}

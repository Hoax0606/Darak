import AppKit

/// 4-1 확인용 (임시): 처음 보는 메뉴바 아이콘이 어디에 생기는지 본다.
/// 매번 새 autosaveName으로 아이콘을 만들어 위치를 읽고 바로 지운다.
enum NewItemProbe {
    static func run() async -> String {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "DarakProbe-\(UUID().uuidString)"
        item.button?.title = "◆"
        defer { NSStatusBar.system.removeStatusItem(item) }

        try? await Task.sleep(for: .milliseconds(800))
        let items = await MenuBarScan.scanRunningApps().filter { $0.frame.width > 1 }
        let own = Bundle.main.bundleIdentifier ?? ""
        guard let index = items.firstIndex(where: { $0.owner == own }) else {
            return "새 아이콘을 찾지 못함 (전체 \(items.count)개)"
        }
        let left = index > 0 ? items[index - 1].owner : "없음"
        let right = index + 1 < items.count ? items[index + 1].owner : "없음"
        return "새 아이콘: \(items.count)개 중 왼쪽에서 \(index + 1)번째 (왼쪽 \(left), 오른쪽 \(right))"
    }
}

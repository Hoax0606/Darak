import AppKit
import OSLog

/// 실제 메뉴바 순서를 [Always Hidden][Hidden][Shown]으로 맞춘다.
/// 숨긴 아이콘이 왼쪽에 모여 있어야 펼칠 때 Shown이 밀리지 않는다.
///
/// 메뉴바 배치 표(그룹 컨테이너 `com.apple.MenuBar`의 `TrailingItemPreferredPositions`)를 고친다.
/// 키는 `status:<bundle ID 또는 프로세스 이름>::<항목 이름>`, Apple 항목은 `module:<이름>`이고,
/// 값은 오른쪽 끝에서부터의 위치라 클수록 왼쪽이다. cfprefsd로 쓰면 MenuBarAgent가 바로 다시 배치한다.
/// 마우스를 쓰지 않고, 숨긴 앱이 꺼져 있어도 값을 바꿔 둘 수 있다.
final class ItemArranger {
    private static let positionsKey = "TrailingItemPreferredPositions"
    /// 구역 사이와 항목 사이에 두는 간격. 값의 크기만 비교되므로 넉넉하면 된다.
    private static let step: Double = 20
    private static let logger = Logger(subsystem: "com.hoax.Darak", category: "arranger")

    private let store: ZoneStore
    private let preferences = ContainerPreferences(group: "com.apple.MenuBar")

    init(store: ZoneStore) {
        self.store = store
    }

    /// 순서가 어긋나 있는지.
    var needsArranging: Bool {
        guard let positions = readPositions() else { return false }
        return plan(for: positions) != nil
    }

    /// 순서를 맞춘다. 바꾼 항목 수를 돌려주고, 표를 읽거나 쓰지 못하면 nil.
    @discardableResult
    func arrange() -> Int? {
        guard let positions = readPositions() else { return nil }
        guard let changes = plan(for: positions) else { return 0 }
        var updated = positions
        for (key, value) in changes { updated[key] = value }
        let written = preferences.set(updated, forKey: Self.positionsKey)
        Self.logger.info("moved \(changes.count) items, written: \(written)")
        return written ? changes.count : nil
    }

    // MARK: - 아이콘 하나씩 옮기기

    /// 지금 메뉴바에 있는 그 앱의 키들, 왼쪽부터.
    /// 표에는 없어진 아이콘의 키도 남아 있어서, 앱 설정의 `NSStatusItem Preferred Position <이름>`으로 지금 쓰는 키만 고른다.
    func keys(for owner: String) -> [String] {
        guard let positions = readPositions() else { return [] }
        let lookup = Self.ownerLookup()
        var keys = positions.keys.filter { Self.owner(of: $0, lookup: lookup) == owner }
        let active = Self.activeItemNames(of: owner)
        let filtered = keys.filter { active.contains(Self.itemName(of: $0)) }
        if !filtered.isEmpty { keys = filtered }
        return keys.sorted { (positions[$0] ?? 0) > (positions[$1] ?? 0) }
    }

    /// Apple 항목의 AX 식별자 → 배치 표 키. 모르는 항목은 nil(그 옆에는 놓을 수 없다).
    static func moduleKey(forIdentifier identifier: String?) -> String? {
        switch identifier {
        case "com.apple.menuextra.bluetooth": "module:Bluetooth"
        case "com.apple.menuextra.battery": "module:Battery"
        case "com.apple.menuextra.wifi": "module:WiFi"
        case "com.apple.menuextra.controlcenter": "module:BentoBox-0"
        case "com.apple.menuextra.clock": "module:Clock"
        default: nil
        }
    }

    /// `keys`(왼쪽부터)를 `target` 키의 왼쪽 또는 오른쪽(`after`)에 연달아 놓는다.
    /// 다른 키는 건드리지 않고, 옮기는 키의 값만 양옆 키 값 사이로 나눠 준다.
    @discardableResult
    func move(_ keys: [String], beside target: String, after: Bool) -> Bool {
        guard !keys.isEmpty, !keys.contains(target), var positions = readPositions(),
            let targetValue = positions[target]
        else { return false }
        let moving = Set(keys)
        let others = positions.filter { !moving.contains($0.key) }.map(\.value)
        // 값이 클수록 왼쪽이다. upper = 왼쪽 경계, lower = 오른쪽 경계.
        let upper: Double
        let lower: Double
        if after {
            upper = targetValue
            lower = others.filter { $0 < targetValue }.max() ?? max(targetValue - 2 * Self.step, 0)
        } else {
            lower = targetValue
            upper = others.filter { $0 > targetValue }.min() ?? (targetValue + 2 * Self.step)
        }
        let gap = (upper - lower) / Double(keys.count + 1)
        for (index, key) in keys.enumerated() {
            positions[key] = upper - gap * Double(index + 1)
        }
        let written = preferences.set(positions, forKey: Self.positionsKey)
        Self.logger.info("placed \(keys.count) items \(after ? "after" : "before") \(target, privacy: .public), written: \(written)")
        return written
    }

    private static func itemName(of key: String) -> String {
        key.range(of: "::").map { String(key[$0.upperBound...]) } ?? key
    }

    /// 앱 설정에 남아 있는, 지금 쓰는 메뉴바 아이콘 이름들. 샌드박스 앱처럼 읽을 수 없으면 비어 있다.
    private static func activeItemNames(of bundleID: String) -> Set<String> {
        let prefix = "NSStatusItem Preferred Position "
        let keys = CFPreferencesCopyKeyList(bundleID as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String] ?? []
        return Set(keys.filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) })
    }

    private func readPositions() -> [String: Double]? {
        (preferences.value(forKey: Self.positionsKey) as? [String: Any])?.compactMapValues { ($0 as? NSNumber)?.doubleValue }
    }

    /// 바꿀 값들. 이미 맞으면 nil.
    /// Shown은 건드리지 않고, Hidden을 Shown 전체보다 왼쪽에, Always Hidden을 그보다 더 왼쪽에 둔다.
    /// 같은 구역 안의 순서는 지금 순서를 유지한다.
    private func plan(for positions: [String: Double]) -> [String: Double]? {
        let owners = Self.ownerLookup()
        var groups: [Int: [(key: String, value: Double)]] = [:]
        for (key, value) in positions {
            groups[rank(key: key, owners: owners), default: []].append((key, value))
        }
        let shown = groups[2] ?? []
        let hidden = (groups[1] ?? []).sorted { $0.value < $1.value }
        let alwaysHidden = (groups[0] ?? []).sorted { $0.value < $1.value }

        let shownMax = shown.map(\.value).max() ?? 0
        let hiddenOK = hidden.allSatisfy { $0.value > shownMax }
        let hiddenMax = hidden.map(\.value).max() ?? shownMax
        let alwaysOK = alwaysHidden.allSatisfy { $0.value > hiddenMax }
        if hiddenOK && alwaysOK { return nil }

        var changes: [String: Double] = [:]
        var next = shownMax + Self.step
        for item in hidden + alwaysHidden {
            if item.value != next { changes[item.key] = next }
            next += Self.step
        }
        return changes
    }

    /// 0 = Always Hidden, 1 = Hidden, 2 = Shown. Apple 항목과 주인을 모르는 항목은 Shown으로 둔다.
    private func rank(key: String, owners: [String: String]) -> Int {
        guard let owner = Self.owner(of: key, lookup: owners), !owner.hasPrefix("com.apple.") else { return 2 }
        switch store.zone(for: owner) {
        case .alwaysHidden: return 0
        case .hidden: return 1
        case .visible: return 2
        }
    }

    /// 키의 `status:<이름>::` 부분이 bundle ID면 그대로, 프로세스 이름이면 실행 중인 앱에서 찾는다.
    private static func owner(of key: String, lookup: [String: String]) -> String? {
        guard key.hasPrefix("status:"), let separator = key.range(of: "::") else { return nil }
        let name = String(key[key.index(key.startIndex, offsetBy: 7)..<separator.lowerBound])
        return lookup[name] ?? (name.contains(".") ? name : nil)
    }

    /// 프로세스 이름(실행 파일 이름) → bundle ID. 같은 이름이 둘 이상이면 어느 앱인지 모르므로 뺀다.
    private static func ownerLookup() -> [String: String] {
        var result: [String: String] = [:]
        var duplicates = Set<String>()
        for app in NSWorkspace.shared.runningApplications {
            guard let id = app.bundleIdentifier, let name = app.executableURL?.lastPathComponent else { continue }
            if result[name] != nil, result[name] != id { duplicates.insert(name) }
            result[name] = id
        }
        for name in duplicates { result[name] = nil }
        return result
    }
}

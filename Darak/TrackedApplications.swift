import Foundation
import OSLog

/// macOS 27 시스템 설정 "메뉴 막대에서 허용"의 앱별 스위치(`isAllowed`)를 읽고 쓴다. 전체 디스크 접근 권한이 필요하다.
/// 저장 형식(검증 D1): 그룹 컨테이너 `group.com.apple.controlcenter`의 `trackedApplications` 값이 이진 plist이고,
/// 풀면 [키, 값, 키, 값…] 배열이다. 키는 `{bundle:{_0:id}}` 또는 `{adhocBinary:…}`,
/// 값은 `{location, menuItemLocations:[…], isAllowed}`.
/// cfprefsd를 거쳐 쓰면 MenuBarAgent가 바로 반영한다(아이콘이 즉시 사라지고 돌아옴).
final class TrackedApplications {
    private static let key = "trackedApplications"
    private static let logger = Logger(subsystem: "com.hoax.Darak", category: "tracked")

    private let preferences = ContainerPreferences(group: "group.com.apple.controlcenter")

    /// 함수가 있고 목록을 읽을 수 있는지. 권한이 없으면 읽지 못한다.
    var isAvailable: Bool { readEntries() != nil }

    /// bundle ID별 isAllowed를 한 번에 바꾼다. 목록에서 찾지 못한 bundle ID를 돌려주고, 쓰지 못하면 nil.
    func setAllowed(_ changes: [String: Bool]) -> Set<String>? {
        guard var entries = readEntries() else { return nil }
        // 항목 키가 bundle ID와 같으면 그 항목을 쓴다. 없을 때만 아이콘 주인 목록으로 찾는다
        // (Electron처럼 여러 앱이 공유하는 헬퍼 때문에 엉뚱한 앱이 같이 꺼지지 않게).
        let pairs = stride(from: 0, to: entries.count - 1, by: 2).map { (index: $0, key: Self.bundleID(of: entries[$0])) }
        var targets: [Int: Bool] = [:]
        var missing = Set<String>()
        for (id, allowed) in changes {
            if let exact = pairs.first(where: { $0.key == id }) {
                targets[exact.index + 1] = allowed
            } else if let helper = pairs.first(where: { pair in
                Self.locationIDs(entries[pair.index + 1]).contains(id)
            }) {
                targets[helper.index + 1] = allowed
            } else {
                missing.insert(id)
            }
        }
        var modified = false
        for (valueIndex, allowed) in targets {
            guard var value = entries[valueIndex] as? [String: Any], value["isAllowed"] as? Bool != allowed else { continue }
            value["isAllowed"] = allowed
            entries[valueIndex] = value
            modified = true
        }
        if modified {
            guard let data = try? PropertyListSerialization.data(fromPropertyList: entries, format: .binary, options: 0)
            else { return nil }
            let synced = preferences.set(data, forKey: Self.key)
            Self.logger.info("wrote \(changes.count) changes, synced: \(synced)")
        }
        return missing
    }

    /// 목록에 있는 모든 bundle ID(항목 키와 아이콘 주인). 읽지 못하면 nil.
    func knownBundleIDs() -> Set<String>? {
        guard let entries = readEntries() else { return nil }
        var result = Set<String>()
        for index in stride(from: 0, to: entries.count - 1, by: 2) {
            if let id = Self.bundleID(of: entries[index]) { result.insert(id) }
            result.formUnion(Self.locationIDs(entries[index + 1]))
        }
        return result
    }

    private func readEntries() -> [Any]? {
        guard let data = preferences.value(forKey: Self.key) as? Data else { return nil }
        return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [Any]
    }

    /// 항목 값의 아이콘 주인 목록에 있는 bundle ID들 (예: Docker는 com.electron.dockerdesktop).
    private static func locationIDs(_ value: Any) -> Set<String> {
        let locations = (value as? [String: Any])?["menuItemLocations"] as? [Any] ?? []
        return Set(locations.compactMap { bundleID(of: $0) })
    }

    private static func bundleID(of location: Any) -> String? {
        ((location as? [String: Any])?["bundle"] as? [String: Any])?["_0"] as? String
    }
}

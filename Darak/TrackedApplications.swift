import Foundation
import OSLog

/// macOS 27 시스템 설정 "메뉴 막대에서 허용"의 앱별 스위치(`isAllowed`)를 읽고 쓴다. 전체 디스크 접근 권한이 필요하다.
/// 저장 형식(검증 D1): 그룹 컨테이너 `group.com.apple.controlcenter`의 `trackedApplications` 값이 이진 plist이고,
/// 풀면 [키, 값, 키, 값…] 배열이다. 키는 `{bundle:{_0:id}}` 또는 `{adhocBinary:…}`,
/// 값은 `{location, menuItemLocations:[…], isAllowed}`.
/// cfprefsd를 거쳐 쓰면 MenuBarAgent가 바로 반영한다(아이콘이 즉시 사라지고 돌아옴).
final class TrackedApplications {
    private static let domain = "group.com.apple.controlcenter" as CFString
    private static let key = "trackedApplications" as CFString
    private static let containerPath =
        (NSHomeDirectory() + "/Library/Group Containers/group.com.apple.controlcenter") as CFString
    private static let logger = Logger(subsystem: "com.hoax.Darak", category: "tracked")

    // CoreFoundation 비공개 함수. 시그니처는 공개된 역공학 헤더 기준이고 검증 D1에서 동작을 확인했다.
    private typealias CopyFn = @convention(c) (CFString, CFString, CFString, CFString, CFString) -> Unmanaged<CFPropertyList>?
    private typealias SetFn = @convention(c) (CFString, CFPropertyList?, CFString, CFString, CFString, CFString) -> Void
    private typealias SyncFn = @convention(c) (CFString, CFString, CFString, CFString) -> DarwinBoolean

    private let copyValue: CopyFn?
    private let setValue: SetFn?
    private let synchronize: SyncFn?

    init() {
        let handle = dlopen(nil, RTLD_NOW)
        func symbol<T>(_ name: String, as type: T.Type) -> T? {
            dlsym(handle, name).map { unsafeBitCast($0, to: type) }
        }
        copyValue = symbol("_CFPreferencesCopyValueWithContainer", as: CopyFn.self)
        setValue = symbol("_CFPreferencesSetValueWithContainer", as: SetFn.self)
        synchronize = symbol("_CFPreferencesSynchronizeWithContainer", as: SyncFn.self)
    }

    /// 함수가 있고 목록을 읽을 수 있는지. 권한이 없으면 읽지 못한다.
    var isAvailable: Bool { readEntries() != nil }

    /// bundle ID별 isAllowed를 한 번에 바꾼다. 목록에서 찾지 못한 bundle ID를 돌려주고, 쓰지 못하면 nil.
    func setAllowed(_ changes: [String: Bool]) -> Set<String>? {
        guard let setValue, let synchronize, var entries = readEntries() else { return nil }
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
            setValue(Self.key, data as CFData, Self.domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost, Self.containerPath)
            let synced = synchronize(Self.domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost, Self.containerPath).boolValue
            Self.logger.info("wrote \(changes.count) changes, synced: \(synced)")
        }
        return missing
    }

    private func readEntries() -> [Any]? {
        guard let copyValue,
            let data = copyValue(Self.key, Self.domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost, Self.containerPath)?
                .takeRetainedValue() as? Data
        else { return nil }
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

import Foundation

/// 다른 프로세스의 그룹 컨테이너 설정을 cfprefsd를 거쳐 읽고 쓴다. 전체 디스크 접근 권한이 필요하다.
/// cfprefsd를 거치므로 그 설정을 쓰는 프로세스(MenuBarAgent 등)가 바로 알아챈다(검증 D1, 배치 표 시험).
struct ContainerPreferences {
    // CoreFoundation 비공개 함수. 시그니처는 공개된 역공학 헤더 기준이고 검증 D1에서 동작을 확인했다.
    private typealias CopyFn = @convention(c) (CFString, CFString, CFString, CFString, CFString) -> Unmanaged<CFPropertyList>?
    private typealias SetFn = @convention(c) (CFString, CFPropertyList?, CFString, CFString, CFString, CFString) -> Void
    private typealias SyncFn = @convention(c) (CFString, CFString, CFString, CFString) -> DarwinBoolean

    private static let functions: (copy: CopyFn, set: SetFn, sync: SyncFn)? = {
        let handle = dlopen(nil, RTLD_NOW)
        guard let copy = dlsym(handle, "_CFPreferencesCopyValueWithContainer"),
            let set = dlsym(handle, "_CFPreferencesSetValueWithContainer"),
            let sync = dlsym(handle, "_CFPreferencesSynchronizeWithContainer")
        else { return nil }
        return (unsafeBitCast(copy, to: CopyFn.self), unsafeBitCast(set, to: SetFn.self), unsafeBitCast(sync, to: SyncFn.self))
    }()

    let domain: String
    let containerPath: String

    /// `~/Library/Group Containers/<group>`의 `<group>` 설정.
    init(group: String) {
        domain = group
        containerPath = NSHomeDirectory() + "/Library/Group Containers/" + group
    }

    func value(forKey key: String) -> Any? {
        Self.functions?.copy(
            key as CFString, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost, containerPath as CFString
        )?.takeRetainedValue()
    }

    /// 쓰고 동기화한다. 함수가 없거나 동기화에 실패하면 false.
    @discardableResult
    func set(_ value: Any, forKey key: String) -> Bool {
        guard let functions = Self.functions else { return false }
        let domain = domain as CFString
        let container = containerPath as CFString
        functions.set(key as CFString, value as CFPropertyList, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost, container)
        return functions.sync(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost, container).boolValue
    }
}

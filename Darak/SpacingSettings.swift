import Foundation
import Observation

/// 메뉴바 아이콘 간격. `defaults -currentHost -g NSStatusItemSpacing / NSStatusItemSelectionPadding`과 같다(검증 B).
/// 앱마다 실행될 때 읽으므로 로그아웃 후 다시 로그인해야 모든 아이콘에 적용된다.
@Observable
final class SpacingSettings {
    static let defaultValue = 6
    static let range = 0...16

    private static let spacingKey = "NSStatusItemSpacing"
    private static let paddingKey = "NSStatusItemSelectionPadding"

    /// 아이콘 사이 간격.
    var spacing: Int
    /// 아이콘을 눌렀을 때 강조되는 여백.
    var padding: Int
    /// 저장한 뒤 아직 로그아웃하지 않았는지.
    private(set) var needsRelogin = false

    init() {
        spacing = Self.read(Self.spacingKey) ?? Self.defaultValue
        padding = Self.read(Self.paddingKey) ?? Self.defaultValue
    }

    var isDefault: Bool { spacing == Self.defaultValue && padding == Self.defaultValue }

    func save() {
        Self.write(spacing, Self.spacingKey)
        Self.write(padding, Self.paddingKey)
        needsRelogin = true
    }

    func reset() {
        spacing = Self.defaultValue
        padding = Self.defaultValue
        save()
    }

    private static func read(_ key: String) -> Int? {
        (CFPreferencesCopyValue(
            key as CFString, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
            as? NSNumber)?.intValue
    }

    private static func write(_ value: Int, _ key: String) {
        CFPreferencesSetValue(
            key as CFString, value as CFNumber, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser,
            kCFPreferencesCurrentHost)
        CFPreferencesSynchronize(kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesCurrentHost)
    }
}

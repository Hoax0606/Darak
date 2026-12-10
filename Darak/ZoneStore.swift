import Foundation
import Observation

/// 메뉴바 아이콘이 놓이는 구역.
enum Zone: String, CaseIterable, Identifiable {
    case visible
    case hidden
    case alwaysHidden

    var id: String { rawValue }

    var title: String {
        switch self {
        case .visible: "Visible"
        case .hidden: "Hidden"
        case .alwaysHidden: "Always-Hidden"
        }
    }
}

/// 앱(bundle ID)별 구역. 지정하지 않은 앱은 Visible이고, Visible은 저장하지 않는다.
@Observable
final class ZoneStore {
    private static let defaultsKey = "zones"

    private(set) var zones: [String: Zone]

    init() {
        let stored = UserDefaults.standard.dictionary(forKey: Self.defaultsKey) as? [String: String] ?? [:]
        zones = stored.compactMapValues(Zone.init(rawValue:))
    }

    func zone(for bundleID: String) -> Zone {
        zones[bundleID] ?? .visible
    }

    func setZone(_ zone: Zone, for bundleID: String) {
        zones[bundleID] = zone == .visible ? nil : zone
        UserDefaults.standard.set(zones.mapValues(\.rawValue), forKey: Self.defaultsKey)
    }

    func bundleIDs(in selected: Set<Zone>) -> Set<String> {
        Set(zones.filter { selected.contains($0.value) }.keys)
    }
}

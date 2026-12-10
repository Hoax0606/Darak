import Foundation
import Observation

/// 숨긴 아이콘을 보여주는 방식.
enum DisplayMode: String, CaseIterable, Identifiable {
    /// 메뉴바에 마우스를 올리면 메뉴바 아래 Darak Bar에 보여준다.
    case bar
    /// 메뉴바 빈 곳을 클릭하면 메뉴바 왼쪽 끝에 펼친다.
    case inline

    var id: String { rawValue }
}

/// 앱 설정. 화면은 4-4에서 만든다.
@Observable
final class Preferences {
    private static let displayModeKey = "displayMode"

    var displayMode: DisplayMode {
        didSet { UserDefaults.standard.set(displayMode.rawValue, forKey: Self.displayModeKey) }
    }

    init() {
        displayMode = UserDefaults.standard.string(forKey: Self.displayModeKey).flatMap(DisplayMode.init) ?? .bar
    }
}

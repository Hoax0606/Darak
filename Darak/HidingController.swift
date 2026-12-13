import Foundation
import Observation

/// 구역과 현재 상태로 숨길 앱을 정하고, 시스템 메뉴바 스위치로 끄고 켠다.
/// Darak이 끈 앱만 기억해 되돌린다. 사용자가 시스템 설정에서 직접 끈 앱은 건드리지 않는다.
@Observable
final class HidingController {
    enum State {
        /// Shown만 보인다.
        case collapsed
        /// Always Hidden만 빼고 보인다.
        case expanded
        /// 배치 창이 열려 있는 동안. 아무것도 숨기지 않는다.
        case revealedAll
    }

    private static let disabledKey = "disabledByDarak"

    private(set) var state: State = .collapsed
    private(set) var lastError: String?

    @ObservationIgnored private let store: ZoneStore
    @ObservationIgnored private let tracked = TrackedApplications()
    /// Darak이 꺼 둔 앱. 강제 종료돼도 다음 실행 때 되돌릴 수 있게 저장한다.
    @ObservationIgnored private var disabledByDarak: Set<String> {
        didSet { UserDefaults.standard.set(disabledByDarak.sorted(), forKey: Self.disabledKey) }
    }

    init(store: ZoneStore) {
        self.store = store
        disabledByDarak = Set(UserDefaults.standard.stringArray(forKey: Self.disabledKey) ?? [])
    }

    var isAvailable: Bool { tracked.isAvailable }

    func toggle() {
        switch state {
        case .collapsed: state = .expanded
        case .expanded: state = .collapsed
        case .revealedAll: return
        }
        reconcile()
    }

    func setRevealAll(_ revealAll: Bool) {
        state = revealAll ? .revealedAll : .collapsed
        reconcile()
    }

    /// 잠깐 모두 보이게 한 뒤 `work`(캡처, 순서 정리)를 하고 원래 상태로 되돌린다.
    func revealAll(during work: () async -> Void) async {
        let previous = state
        state = .revealedAll
        reconcile()
        // 켜진 아이콘이 메뉴바에 다시 배치될 때까지 기다린다(검증 D2: 약 85 ms).
        try? await Task.sleep(for: .milliseconds(300))
        await work()
        state = previous == .revealedAll ? .collapsed : previous
        reconcile()
    }

    /// 시스템 목록에 있어 숨길 수 있는 앱. 읽지 못하면 nil.
    func hideableBundleIDs() -> Set<String>? {
        tracked.knownBundleIDs()
    }

    /// 종료가 시작됐는지. 그 뒤에는 다시 숨기지 않는다.
    @ObservationIgnored private var isShutDown = false

    /// 종료 직전에 부른다. Darak이 끈 앱을 모두 다시 켠다.
    /// 설정 창이 열린 채로 종료하면 이 뒤에 창이 닫히며 reconcile()이 불리므로, 이후 호출은 무시한다.
    func shutdown() {
        apply(hidden: [])
        isShutDown = true
    }

    /// 현재 상태에 맞게 스위치를 맞춘다. 바뀐 것이 없으면 쓰지 않는다.
    func reconcile() {
        guard !isShutDown else { return }
        apply(hidden: hiddenBundleIDs)
    }

    /// Darak Bar에서 누른 앱. 메뉴를 쓰는 동안 이 앱만 보이게 한다.
    @ObservationIgnored private var peeking: String?

    func peek(_ bundleID: String) {
        peeking = bundleID
        reconcile()
    }

    func endPeek() {
        peeking = nil
        reconcile()
    }

    private var hiddenBundleIDs: Set<String> {
        let hidden: Set<String> =
            switch state {
            case .collapsed: store.bundleIDs(in: [.hidden, .alwaysHidden])
            case .expanded: store.bundleIDs(in: [.alwaysHidden])
            case .revealedAll: []
            }
        return peeking.map { hidden.subtracting([$0]) } ?? hidden
    }

    private func apply(hidden: Set<String>) {
        var changes: [String: Bool] = [:]
        for id in hidden.subtracting(disabledByDarak) { changes[id] = false }
        for id in disabledByDarak.subtracting(hidden) { changes[id] = true }
        guard !changes.isEmpty else { return }

        guard let missing = tracked.setAllowed(changes) else {
            lastError = "시스템 메뉴바 설정을 바꾸지 못했습니다. 전체 디스크 접근 권한을 확인하세요."
            return
        }
        // 목록에 없는 앱은 끄지 못했으니 기억하지 않는다.
        disabledByDarak = disabledByDarak.subtracting(changes.filter(\.value).keys)
            .union(changes.filter { !$0.value }.keys)
            .subtracting(missing)
        lastError = missing.isEmpty ? nil : "시스템 목록에 없어 숨기지 못한 앱: \(missing.sorted().joined(separator: ", "))"
    }
}

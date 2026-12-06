import AppKit
import Observation

/// 검증 A: Setapp만 숨겼다가 되돌린다. 안전을 위해 일정 시간 뒤 자동으로 되돌린다.
@Observable
final class VerifyAModel {
    static let shared = VerifyAModel()

    /// 숨길 대상. Setapp 아이콘의 소유 프로세스가 SetappAgent일 수 있어 접두어로 모두 뺀다.
    static let hiddenBundleIDPrefix = "com.setapp."
    static let autoReleaseSeconds = 15

    private(set) var log: [String] = []
    private(set) var isRestricting = false

    private let bridge = MenuBarAgentBridge()
    private var autoReleaseTask: Task<Void, Never>?

    var isAvailable: Bool { bridge.isAvailable }

    private init() {
        append("macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        append("MenuBarClientCore: \(bridge.isAvailable ? "로드됨, 클래스/선택자 확인됨" : "사용 불가")")
        append("내 bundle ID: \(Bundle.main.bundleIdentifier ?? "없음")")
    }

    func hideSetapp() {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let hidden = running.filter { $0.hasPrefix(Self.hiddenBundleIDPrefix) }.sorted()
        var allowed = running.subtracting(hidden).union(SystemItems.alwaysAllowedBundleIDs)
        if let own = Bundle.main.bundleIdentifier { allowed.insert(own) }

        append("숨길 대상(실행 중): \(hidden.isEmpty ? "없음" : hidden.joined(separator: ", "))")
        append("허용 bundle ID \(allowed.count)개로 제한 요청")

        isRestricting = true
        bridge.restrict(allowedBundleIDs: allowed.sorted()) { [weak self] error, elapsed in
            guard let self else { return }
            let ms = Int(elapsed * 1000)
            if let error {
                self.isRestricting = false
                self.append("실패 (\(ms) ms): \(error.localizedDescription)")
            } else {
                self.append("활성화 성공 (\(ms) ms). \(Self.autoReleaseSeconds)초 뒤 자동 복구")
                self.scheduleAutoRelease()
            }
        }
    }

    func release(reason: String = "수동") {
        autoReleaseTask?.cancel()
        autoReleaseTask = nil
        guard bridge.isRestricting else { return }
        bridge.release()
        isRestricting = false
        append("복구 (\(reason))")
    }

    private func scheduleAutoRelease() {
        autoReleaseTask?.cancel()
        autoReleaseTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.autoReleaseSeconds))
            guard !Task.isCancelled else { return }
            self?.release(reason: "자동")
        }
    }

    private func append(_ line: String) {
        let stamped = "\(Date.now.formatted(date: .omitted, time: .standard))  \(line)"
        log.append(stamped)
        print("[VerifyA] \(stamped)")
    }
}

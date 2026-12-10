// Adapted from menu-hider (https://github.com/SkyCTing/menu-hider)
//   MenuHider/Services/MenuBarAgentBridge.swift, MenuHider/Services/SystemItems.swift
//
// MIT License
//
// Copyright (c) 2026 SkyCTing
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.

import Foundation

/// 비공개 MenuBarClientCore의 `MBAssessmentModeAssertion`. 클래스는 런타임에 찾는다.
/// 완료 핸들러는 XPC 큐에서 불리므로 MainActor 격리에서 뺀다.
@objc nonisolated private protocol AssessmentModeAssertion {
    @objc(activateWithConfiguration:completionHandler:)
    func activate(with configuration: AnyObject, completionHandler: @escaping @Sendable (NSError?) -> Void)
    func invalidate()
}

enum MenuBarAgentBridgeError: LocalizedError {
    case unavailable
    case configurationFailed
    case activation(String)

    var errorDescription: String? {
        switch self {
        case .unavailable: return "MenuBarClientCore.framework가 없거나 클래스가 바뀜"
        case .configurationFailed: return "허용 목록 구성 생성 실패"
        case .activation(let message): return "MenuBarAgent 거부: \(message)"
        }
    }
}

enum SystemItems {
    /// MBSystemItemIdentifier 원시값. menu-hider는 이후 빌드에 대비해 0..<64를 모두 허용한다.
    static let allowedIdentifiers: [NSNumber] = (0..<64).map { NSNumber(value: $0) }

    /// 시스템 항목 번호가 아니라 bundle ID로 표시되는 Apple 항목들.
    static let alwaysAllowedBundleIDs: Set<String> = [
        "com.apple.controlcenter",
        "com.apple.MenuBarAgent",
        "com.apple.systemuiserver",
        "com.apple.TextInputMenuAgent",
        "com.apple.Siri",
        "com.apple.Spotlight",
        "com.apple.wifi.WiFiAgent",
        "com.apple.ScreenTimeAgent",
        "com.apple.AirPlayUIAgent",
        "com.apple.UserNotificationCenter",
        "com.apple.notificationcenterui",
        "com.apple.loginwindow",
    ]
}

/// "허용 목록에 있는 항목만 보이기" 제한을 걸고 푸는 최소 브리지.
final class MenuBarAgentBridge {
    private static let frameworkPath =
        "/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore"
    private static let configurationInit = NSSelectorFromString("initWithAllowedSystemItems:allowedBundleIdentifiers:")

    private let classes: (assertion: NSObject.Type, configuration: NSObject.Type)?
    private var active: AssessmentModeAssertion?
    /// 늦게 도착한 완료 핸들러가 새 요청을 건드리지 않도록 요청마다 번호를 붙인다.
    private var generation = 0

    init() {
        // 선택자가 하나라도 없으면 메시지 전송이 크래시하므로 전부 확인한다.
        guard dlopen(Self.frameworkPath, RTLD_NOW) != nil,
            let assertion = NSClassFromString("MBAssessmentModeAssertion") as? NSObject.Type,
            let configuration = NSClassFromString("MBAssessmentModeConfiguration") as? NSObject.Type,
            assertion.instancesRespond(to: #selector(AssessmentModeAssertion.activate(with:completionHandler:))),
            assertion.instancesRespond(to: #selector(AssessmentModeAssertion.invalidate)),
            configuration.instancesRespond(to: Self.configurationInit)
        else {
            classes = nil
            return
        }
        classes = (assertion, configuration)
    }

    var isAvailable: Bool { classes != nil }
    var isRestricting: Bool { active != nil }

    /// `completion`은 메인 스레드에서 한 번 불린다. 두 번째 인자는 활성화까지 걸린 시간(초).
    func restrict(
        allowedSystemItems: [NSNumber] = SystemItems.allowedIdentifiers,
        allowedBundleIDs: [String],
        completion: @escaping (Error?, TimeInterval) -> Void
    ) {
        guard let classes else {
            completion(MenuBarAgentBridgeError.unavailable, 0)
            return
        }
        guard let configuration = Self.makeConfiguration(
            classes.configuration, systemItems: allowedSystemItems, bundleIDs: allowedBundleIDs)
        else {
            completion(MenuBarAgentBridgeError.configurationFailed, 0)
            return
        }

        // 이전 제한은 새 제한이 걸린 뒤에 푼다. 먼저 풀면 그 사이 숨긴 항목이 잠깐 보인다.
        nonisolated(unsafe) let previous = active
        generation += 1
        let requestGeneration = generation
        let assertion = unsafeBitCast(classes.assertion.init(), to: AssessmentModeAssertion.self)
        active = assertion
        let start = Date()
        assertion.activate(with: configuration) { [weak self] error in
            let message = error.map { "\($0.localizedDescription) [\($0.domain) \($0.code)]" }
            let elapsed = Date().timeIntervalSince(start)
            let bridge = self
            Task { @MainActor in
                previous?.invalidate()
                guard let self = bridge, self.generation == requestGeneration else { return }
                if let message {
                    self.release()
                    completion(MenuBarAgentBridgeError.activation(message), elapsed)
                } else {
                    completion(nil, elapsed)
                }
            }
        }
    }

    func release() {
        active?.invalidate()
        active = nil
    }

    /// `[[MBAssessmentModeConfiguration alloc] initWithAllowedSystemItems:allowedBundleIdentifiers:]`
    private static func makeConfiguration(
        _ cls: NSObject.Type, systemItems: [NSNumber], bundleIDs: [String]
    ) -> AnyObject? {
        // alloc의 +1은 init이 소비하고, init이 돌려준 +1은 우리가 소유한다.
        let allocated = (cls as AnyObject).perform(NSSelectorFromString("alloc"))?.takeUnretainedValue()
        return allocated?.perform(configurationInit, with: systemItems as NSArray, with: bundleIDs as NSArray)?
            .takeRetainedValue()
    }
}

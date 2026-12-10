import AppKit
import SwiftUI

/// 배치 창. Bartender/Ice처럼 Shown / Hidden / Always Hidden 세 줄에 실제 메뉴바 아이콘을 보여주고,
/// 드래그로 줄을 옮기면 바로 적용한다. 줄 안의 순서는 실제 메뉴바 순서를 따른다.
struct LayoutView: View {
    let controller: HidingController
    let store: ZoneStore
    let arranger: ItemArranger
    let catalog: IconCatalog

    @State private var hideable: Set<String>?
    @State private var running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    @State private var status = ""
    @State private var isBusy = false
    @State private var isTrusted = AXIsProcessTrusted()
    @State private var canCapture = CGPreflightScreenCaptureAccess()

    @State private var targetedZone: Zone?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 16)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    permissionBanners
                    if let error = controller.lastError {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                    ForEach(Zone.allCases) { zone in
                        zoneSection(zone)
                    }
                }
                .padding(24)
            }
        }
        .frame(minWidth: 720, idealWidth: 900, minHeight: 520, idealHeight: 560)
        .task { await refreshAll() }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("메뉴바 배치")
                    .font(.title2.weight(.semibold))
                Text("아이콘을 다른 줄로 끌어다 놓으면 바로 적용됩니다.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if isBusy {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(status)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            Button {
                Task { await refreshAll() }
            } label: {
                Label("다시 캡처", systemImage: "arrow.clockwise")
            }
            .disabled(isBusy)
        }
    }

    // MARK: - 줄

    private func zoneSection(_ zone: Zone) -> some View {
        let entries = catalog.entries.filter { effectiveZone(of: $0.bundleID) == zone }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: zone.symbolName)
                    .foregroundStyle(.secondary)
                Text(zone.title)
                    .font(.headline)
                Text(zone.caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            zoneRow(zone, entries: entries)
        }
    }

    /// 메뉴바처럼 오른쪽 정렬. 넘치면 줄 안에서만 가로로 스크롤한다.
    private func zoneRow(_ zone: Zone, entries: [IconCatalog.Entry]) -> some View {
        let isTargeted = targetedZone == zone
        return GeometryReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if entries.isEmpty {
                        Text("여기에 끌어다 놓으세요")
                            .font(.callout)
                            .foregroundStyle(.white.opacity(0.35))
                            .frame(maxWidth: .infinity)
                    } else {
                        ForEach(entries) { entry in
                            tile(entry)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .frame(minWidth: proxy.size.width, minHeight: proxy.size.height, alignment: .trailing)
            }
            .defaultScrollAnchor(.trailing)
        }
        .frame(height: 52)
        // 아이콘이 메뉴바 모양(어두운 바탕용)으로 찍히므로 줄도 메뉴바처럼 어둡게 둔다.
        .background(Color(white: 0.13), in: .rect(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(isTargeted ? Color.accentColor : Color.white.opacity(0.08), lineWidth: isTargeted ? 2 : 1)
        }
        .dropDestination(for: String.self) { ids, _ in
            move(ids, to: zone)
        }
        .onDropSessionUpdated { session in
            switch session.phase {
            case .entering, .active: targetedZone = zone
            default: if targetedZone == zone { targetedZone = nil }
            }
        }
    }

    @ViewBuilder
    private func tile(_ entry: IconCatalog.Entry) -> some View {
        let reason = lockReason(entry.bundleID)
        let isRunning = running.contains(entry.bundleID)
        let content = HStack(spacing: 0) {
            let images = catalog.images(for: entry)
            if images.isEmpty {
                Image(nsImage: appIcon(entry.bundleID))
                    .resizable()
                    .frame(width: 18, height: 18)
                    .padding(.horizontal, 4)
            } else {
                ForEach(images.indices, id: \.self) { index in
                    Image(nsImage: images[index])
                }
            }
        }
        .frame(height: 30)
        .padding(.horizontal, 4)
        .background(Color.white.opacity(0.06), in: .rect(cornerRadius: 7))
        .opacity(isRunning ? 1 : 0.45)
        .overlay(alignment: .topTrailing) {
            if reason != nil {
                Image(systemName: "lock.fill")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(3)
            }
        }
        .help([entry.name, reason, isRunning ? nil : "실행 중 아님"].compactMap { $0 }.joined(separator: "\n"))

        if reason == nil {
            content.draggable(entry.bundleID)
        } else {
            content
        }
    }

    // MARK: - 권한

    @ViewBuilder
    private var permissionBanners: some View {
        if !isTrusted {
            banner("손쉬운 사용 권한이 없으면 메뉴바 클릭과 아이콘 위치 읽기가 동작하지 않습니다.", button: "권한 요청") {
                let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
                isTrusted = AXIsProcessTrustedWithOptions(options)
            }
        }
        if !controller.isAvailable {
            banner("전체 디스크 접근 권한이 없으면 아이콘을 숨길 수 없습니다.", button: "설정 열기") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
        if !canCapture {
            banner("화면 기록 권한이 없으면 실제 아이콘 대신 앱 아이콘이 보입니다.", button: "권한 요청") {
                canCapture = CGRequestScreenCaptureAccess()
            }
        }
    }

    private func banner(_ text: String, button: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.shield.fill")
                .foregroundStyle(.orange)
            Text(text)
                .font(.callout)
            Spacer()
            Button(button, action: action)
        }
        .padding(12)
        .background(.orange.opacity(0.12), in: .rect(cornerRadius: 10))
    }

    // MARK: - 동작

    /// 창을 열 때와 [다시 캡처]: 순서를 맞춘 뒤, 잠깐 모두 보이게 해서 순서와 모양을 읽는다.
    private func refreshAll() async {
        guard !isBusy else { return }
        isBusy = true
        status = "아이콘 읽는 중…"
        arranger.arrange()
        await controller.revealAll {
            await catalog.refresh()
        }
        hideable = controller.hideableBundleIDs()
        running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        isTrusted = AXIsProcessTrusted()
        canCapture = CGPreflightScreenCaptureAccess()
        status = ""
        isBusy = false
    }

    /// 줄을 옮기면 숨김과 실제 순서를 바로 바꾼다. 순서는 배치 표만 고치므로 마우스가 움직이지 않는다.
    private func move(_ ids: [String], to zone: Zone) {
        let movable = ids.filter { lockReason($0) == nil && store.zone(for: $0) != zone }
        guard !movable.isEmpty, !isBusy else { return }
        for id in movable { store.setZone(zone, for: id) }
        arranger.arrange()
        controller.reconcile()
    }

    // MARK: - 도우미

    /// 옮길 수 없는 아이콘은 Shown에 둔다.
    private func effectiveZone(of bundleID: String) -> Zone {
        lockReason(bundleID) == nil ? store.zone(for: bundleID) : .visible
    }

    private func lockReason(_ bundleID: String) -> String? {
        if bundleID.hasPrefix("com.apple.") { return "Apple 항목은 아직 옮길 수 없습니다." }
        if let hideable, !hideable.contains(bundleID) { return "시스템 메뉴바 목록에 없어 숨길 수 없습니다." }
        return nil
    }

    private func appIcon(_ bundleID: String) -> NSImage {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return NSImage(systemSymbolName: "app", accessibilityDescription: nil) ?? NSImage()
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }
}

#Preview {
    let store = ZoneStore()
    LayoutView(
        controller: HidingController(store: store), store: store, arranger: ItemArranger(store: store),
        catalog: IconCatalog()
    )
    .frame(width: 900, height: 560)
}

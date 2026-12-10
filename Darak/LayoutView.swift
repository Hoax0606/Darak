import AppKit
import SwiftUI

/// 구역 지정 창. 4단계-2에서 세 줄 드래그 UI로 바뀐다. 지금은 앱 목록에서 구역을 고른다.
struct LayoutView: View {
    let controller: HidingController
    let store: ZoneStore
    let arranger: ItemArranger

    @State private var rows: [AppRow] = []
    @State private var isTrusted = AXIsProcessTrusted()
    @State private var status = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !isTrusted {
                HStack {
                    Text("손쉬운 사용 권한이 없으면 메뉴바 클릭과 아이콘 목록이 동작하지 않습니다.")
                    Spacer()
                    Button("권한 요청") {
                        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
                        isTrusted = AXIsProcessTrustedWithOptions(options)
                    }
                }
                .padding(8)
                .background(.yellow.opacity(0.2), in: .rect(cornerRadius: 6))
            }

            HStack {
                Text("숨김은 창을 닫으면 적용되고, 순서는 바로 정리됩니다. 메뉴바 빈 곳 좌클릭: 펼치기/접기, 우클릭: 메뉴")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("다시 읽기") {
                    Task { await reload() }
                }
            }

            // 4-1 확인용 (임시)
            HStack {
                Button("새 아이콘 위치 확인") {
                    Task { status = await NewItemProbe.run() }
                }
                Button("순서 정리") {
                    Task { await arrange() }
                }
                Text(status).foregroundStyle(.secondary)
            }

            if let error = controller.lastError {
                Text(error).foregroundStyle(.red)
            }

            List(rows) { row in
                HStack {
                    Image(nsImage: row.icon)
                        .resizable()
                        .frame(width: 20, height: 20)
                    Text(row.name)
                    Text("아이콘 \(row.itemCount)개")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker("구역", selection: zoneBinding(for: row.bundleID)) {
                        ForEach(Zone.allCases) { zone in
                            Text(zone.title).tag(zone)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 160)
                    .disabled(row.isLocked)
                }
            }
        }
        .padding()
        .frame(minWidth: 560, minHeight: 420)
        .task {
            await reload()
            await arrange()
        }
    }

    private func zoneBinding(for bundleID: String) -> Binding<Zone> {
        Binding(
            get: { store.zone(for: bundleID) },
            set: { zone in
                store.setZone(zone, for: bundleID)
                Task { await arrange() }
            }
        )
    }

    /// 창이 열려 있는 동안은 모두 보이므로 바로 끌어 옮길 수 있다.
    private func arrange() async {
        status = "순서 정리 중… 마우스를 만지지 마세요"
        let moves = await arranger.arrange()
        status = "순서 정리 끝 (\(moves)번 옮김)"
        await reload()
    }

    /// 창이 열리면 제한이 풀리므로 메뉴바가 다시 배치될 때까지 잠깐 기다린 뒤 읽는다.
    private func reload() async {
        isTrusted = AXIsProcessTrusted()
        try? await Task.sleep(for: .milliseconds(400))
        let apps = NSWorkspace.shared.runningApplications
        let targets = apps.compactMap { app in app.bundleIdentifier.map { (pid: app.processIdentifier, bundleID: $0) } }
        let items = await Task.detached { MenuBarScan.scan(targets) }.value

        // 메뉴바 순서(첫 항목 위치)대로, 앱 단위로 묶는다.
        var order: [String] = []
        var counts: [String: Int] = [:]
        for item in items {
            if counts[item.owner] == nil { order.append(item.owner) }
            counts[item.owner, default: 0] += 1
        }
        rows = order.map { bundleID in
            let app = apps.first { $0.bundleIdentifier == bundleID }
            return AppRow(
                bundleID: bundleID,
                name: app?.localizedName ?? bundleID,
                icon: app?.icon ?? NSImage(),
                itemCount: counts[bundleID] ?? 0,
                // Apple 항목은 시스템 번호 대응을 확인하기 전까지 고정한다.
                isLocked: bundleID.hasPrefix("com.apple.")
            )
        }
    }
}

private struct AppRow: Identifiable {
    let bundleID: String
    let name: String
    let icon: NSImage
    let itemCount: Int
    let isLocked: Bool

    var id: String { bundleID }
}

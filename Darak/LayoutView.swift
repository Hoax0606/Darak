import AppKit
import SwiftUI

/// 배치 화면. Bartender/Ice처럼 Shown / Hidden / Always Hidden 세 줄에 실제 메뉴바 아이콘을 보여주고,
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

    @State private var targetedZone: Zone?
    @State private var dropMarker: (tileID: String, after: Bool)?
    /// 아이콘 → 배치 표 키. 캡처할 때(모든 아이콘이 제자리에 있을 때) 짝을 맞춘다.
    @State private var iconKeys: [String: String] = [:]
    /// 키와 짝을 맞추지 못해 묶어서 옮기는 앱 → 그 앱의 키들.
    @State private var groupKeys: [String: [String]] = [:]
    /// 칸 위치(줄 기준). 칸 사이나 빈 곳에 놓았을 때 가장 가까운 칸을 찾는 데 쓴다.
    @State private var tileFrames: [String: CGRect] = [:]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageHeader(title: "배치", subtitle: "아이콘을 다른 줄로 끌어다 놓으면 바로 적용됩니다.") {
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
                if !isTrusted || !controller.isAvailable {
                    Label("필요한 권한이 없어 일부 기능이 동작하지 않습니다. 권한 탭을 확인하세요.", systemImage: "exclamationmark.shield.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
                if let error = controller.lastError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
                let allTiles = tiles
                ForEach(Zone.allCases) { zone in
                    zoneSection(zone, tiles: allTiles.filter { effectiveZone(of: $0.owner) == zone })
                }
            }
            .padding(28)
        }
        .task { await refreshAll() }
    }

    // MARK: - 줄

    /// 배치 화면의 칸 하나. 보통 메뉴바 아이콘 하나지만, 배치 표의 키와 짝을 맞추지 못한 앱은 아이콘을 묶어 한 칸으로 둔다.
    private struct Tile: Identifiable {
        let id: String
        let iconIDs: [String]
        let owner: String
        let name: String
        /// 배치 표의 키(왼쪽부터). 모르면 비어 있어 그 옆에 놓을 수 없다.
        let keys: [String]
        let images: [NSImage]
    }

    /// 지금 순서(왼쪽부터)대로 칸을 만든다.
    private var tiles: [Tile] {
        let names = Dictionary(catalog.entries.map { ($0.bundleID, $0.name) }, uniquingKeysWith: { first, _ in first })
        var result: [Tile] = []
        var groupedDone = Set<String>()
        for icon in catalog.icons {
            let name = names[icon.owner] ?? icon.owner
            if let keys = groupKeys[icon.owner] {
                guard groupedDone.insert(icon.owner).inserted else { continue }
                let icons = catalog.icons.filter { $0.owner == icon.owner }
                result.append(Tile(
                    id: icon.id, iconIDs: icons.map(\.id), owner: icon.owner, name: name, keys: keys,
                    images: icons.compactMap { catalog.image(for: $0) }))
            } else {
                result.append(Tile(
                    id: icon.id, iconIDs: [icon.id], owner: icon.owner, name: name,
                    keys: iconKeys[icon.id].map { [$0] } ?? [], images: catalog.image(for: icon).map { [$0] } ?? []))
            }
        }
        return result
    }

    private func zoneSection(_ zone: Zone, tiles: [Tile]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: zone.symbolName)
                    .foregroundStyle(.secondary)
                Text(zone.title)
                    .font(.headline)
                Text(zone.caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if zone == .visible {
                    Button("Apple 항목 숨기기…", systemImage: "gearshape") { Self.openMenuBarSettings() }
                        .buttonStyle(.link)
                        .font(.caption)
                        .help("시스템 설정의 메뉴 막대 화면을 엽니다. 와이파이, 블루투스, 배터리 등을 메뉴바에서 끌 수 있습니다.")
                }
            }
            zoneRow(zone, tiles: tiles)
        }
    }

    /// 메뉴바처럼 오른쪽 정렬. 넘치면 줄 안에서만 가로로 스크롤한다.
    private func zoneRow(_ zone: Zone, tiles: [Tile]) -> some View {
        let isTargeted = targetedZone == zone
        return GeometryReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if tiles.isEmpty {
                        Text("여기에 끌어다 놓으세요")
                            .font(.callout)
                            .foregroundStyle(.white.opacity(0.35))
                            .frame(maxWidth: .infinity)
                    } else {
                        ForEach(tiles) { tile in
                            tileView(tile, zone: zone)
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
        .coordinateSpace(.named(zone.rawValue))
        // 칸 사이나 빈 곳에 놓으면 가장 가까운 칸의 앞이나 뒤에 넣는다. 빈 줄이면 줄만 바꾼다.
        .dropDestination(for: String.self) { ids, session in
            dropOnRow(ids, zone: zone, tiles: tiles, x: session.location.x)
        }
        .onDropSessionUpdated { session in
            switch session.phase {
            case .entering, .active: targetedZone = zone
            default: if targetedZone == zone { targetedZone = nil }
            }
        }
    }

    private func tileView(_ tile: Tile, zone: Zone) -> some View {
        let reason = lockReason(tile.owner)
        let isRunning = running.contains(tile.owner)
        let content = HStack(spacing: 0) {
            if tile.images.isEmpty {
                Image(nsImage: appIcon(tile.owner))
                    .resizable()
                    .frame(width: 18, height: 18)
                    .padding(.horizontal, 4)
            } else {
                ForEach(tile.images.indices, id: \.self) { index in
                    Image(nsImage: tile.images[index])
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
        // 놓일 자리 표시: 칸의 왼쪽 또는 오른쪽 가장자리에 세로 막대.
        .overlay(alignment: dropMarker?.after == true ? .trailing : .leading) {
            if dropMarker?.tileID == tile.id {
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: 3, height: 34)
                    .offset(x: dropMarker?.after == true ? 5 : -5)
            }
        }
        // 칸의 왼쪽 절반에 놓으면 그 앞, 오른쪽 절반에 놓으면 그 뒤에 들어간다.
        .overlay {
            HStack(spacing: 0) {
                dropHalf(tile, zone: zone, after: false)
                dropHalf(tile, zone: zone, after: true)
            }
        }
        .help([tile.name, reason, isRunning ? nil : "실행 중 아님"].compactMap { $0 }.joined(separator: "\n"))
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(zone.rawValue)) } action: { frame in
            tileFrames[tile.id] = frame
        }

        return Group {
            if reason == nil {
                content.draggable(tile.id)
            } else if tile.owner.hasPrefix("com.apple.") {
                // Apple 항목은 Darak이 숨기지 않으므로 시스템 설정으로 안내한다.
                content.onTapGesture { Self.openMenuBarSettings() }
            } else {
                content
            }
        }
    }

    private func dropHalf(_ tile: Tile, zone: Zone, after: Bool) -> some View {
        Color.clear
            .contentShape(.rect)
            .dropDestination(for: String.self) { ids, _ in
                dropMarker = nil
                place(ids, beside: tile, after: after, zone: zone)
            }
            .onDropSessionUpdated { session in
                switch session.phase {
                case .entering, .active: dropMarker = (tile.id, after)
                default: if dropMarker?.tileID == tile.id && dropMarker?.after == after { dropMarker = nil }
                }
            }
    }

    // MARK: - 동작

    /// 창을 열 때와 [다시 캡처]: 순서를 맞춘 뒤, 잠깐 모두 보이게 해서 순서와 모양을 읽는다.
    private func refreshAll() async {
        guard !isBusy else { return }
        // Xcode 미리보기에서는 실제 메뉴바(숨김 스위치, 배치 표)를 바꾸지 않고 저장된 것만 보여준다.
        if ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" {
            matchKeys()
            hideable = controller.hideableBundleIDs()
            return
        }
        isBusy = true
        status = "아이콘 읽는 중…"
        arranger.arrange()
        await controller.revealAll {
            await catalog.refresh()
        }
        matchKeys()
        hideable = controller.hideableBundleIDs()
        running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        isTrusted = AXIsProcessTrusted()
        status = ""
        isBusy = false
    }

    /// 아이콘과 배치 표 키의 짝을 맞춘다. 앱의 아이콘 수와 지금 쓰는 키 수가 같을 때만 하나씩 옮길 수 있다.
    private func matchKeys() {
        var keysByIcon: [String: String] = [:]
        var grouped: [String: [String]] = [:]
        for (owner, icons) in Dictionary(grouping: catalog.icons, by: \.owner) {
            let ordered = icons.sorted { $0.index < $1.index }
            if owner.hasPrefix("com.apple.") {
                for icon in ordered {
                    if let key = ItemArranger.moduleKey(forIdentifier: icon.identifier) { keysByIcon[icon.id] = key }
                }
                continue
            }
            let keys = arranger.keys(for: owner)
            if keys.count == ordered.count {
                for (icon, key) in zip(ordered, keys) { keysByIcon[icon.id] = key }
            } else if ordered.count > 1 {
                grouped[owner] = keys
            } else if let key = keys.first {
                keysByIcon[ordered[0].id] = key
            }
        }
        iconKeys = keysByIcon
        groupKeys = grouped
    }

    /// 칸을 다른 칸 옆에 놓는다. 다른 줄이면 그 앱의 구역도 바꾼다(숨김은 앱 단위).
    private func place(_ ids: [String], beside target: Tile, after: Bool, zone: Zone) {
        let current = tiles
        guard !isBusy, let id = ids.first, let dragged = current.first(where: { $0.id == id }), dragged.id != target.id,
            lockReason(dragged.owner) == nil
        else { return }
        if store.zone(for: dragged.owner) != zone {
            store.setZone(zone, for: dragged.owner)
        }
        if let anchor = after ? target.keys.last : target.keys.first, !dragged.keys.isEmpty {
            arranger.move(dragged.keys, beside: anchor, after: after)
        }
        if let anchorIcon = after ? target.iconIDs.last : target.iconIDs.first {
            catalog.moveIcons(dragged.iconIDs, beside: anchorIcon, after: after)
        }
        // 구역 순서([Always Hidden][Hidden][Shown])가 어긋났으면 맞춘다.
        arranger.arrange()
        controller.reconcile()
    }

    /// 칸 사이나 빈 곳에 놓았을 때: 가장 가까운 칸의 앞이나 뒤에 넣는다.
    private func dropOnRow(_ ids: [String], zone: Zone, tiles rowTiles: [Tile], x: CGFloat) {
        let nearest = rowTiles.compactMap { tile in tileFrames[tile.id].map { (tile, $0) } }
            .min { abs($0.1.midX - x) < abs($1.1.midX - x) }
        guard let (tile, frame) = nearest, !ids.contains(tile.id) else {
            moveToZone(ids, zone: zone)
            return
        }
        place(ids, beside: tile, after: x > frame.midX, zone: zone)
    }

    /// 줄의 빈 곳에 놓으면 구역만 바꾼다.
    private func moveToZone(_ ids: [String], zone: Zone) {
        let owners = Set(ids.compactMap { id in tiles.first { $0.id == id }?.owner })
            .filter { lockReason($0) == nil && store.zone(for: $0) != zone }
        guard !owners.isEmpty, !isBusy else { return }
        for owner in owners { store.setZone(zone, for: owner) }
        arranger.arrange()
        controller.reconcile()
    }

    // MARK: - 도우미

    /// 옮길 수 없는 아이콘은 Shown에 둔다.
    private func effectiveZone(of bundleID: String) -> Zone {
        lockReason(bundleID) == nil ? store.zone(for: bundleID) : .visible
    }

    private func lockReason(_ bundleID: String) -> String? {
        if bundleID.hasPrefix("com.apple.") { return "Apple 항목은 시스템 설정 → 메뉴 막대에서 숨길 수 있습니다. 누르면 열립니다." }
        if let hideable, !hideable.contains(bundleID) { return "시스템 메뉴바 목록에 없어 숨길 수 없습니다." }
        return nil
    }

    /// 시스템 설정 → 메뉴 막대(제어 센터 설정) 화면.
    private static func openMenuBarSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    private func appIcon(_ bundleID: String) -> NSImage {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return NSImage(systemSymbolName: "app", accessibilityDescription: nil) ?? NSImage()
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }
}


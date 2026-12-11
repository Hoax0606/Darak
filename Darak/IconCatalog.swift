import AppKit
import Observation
import OSLog
import ScreenCaptureKit

/// 메뉴바 아이콘의 실제 모양과 순서. 모든 아이콘이 보일 때 캡처해서 디스크에 저장해 두고,
/// 숨겨졌거나 실행 중이 아닌 앱은 저장해 둔 것을 보여준다(숨긴 아이콘은 캡처할 수 없다, 검증 C7).
@Observable
final class IconCatalog {
    /// 앱 하나. 아이콘이 여러 개인 앱(Stats 등)은 이미지를 여러 장 가진다.
    struct Entry: Codable, Identifiable {
        let bundleID: String
        var name: String
        /// 저장된 이미지 파일 이름과 크기(포인트).
        var images: [StoredImage]
        var id: String { bundleID }
    }

    /// 메뉴바 아이콘 하나. `icons`에 실제 메뉴바 순서(왼쪽부터)로 둔다.
    struct Icon: Codable, Identifiable {
        let owner: String
        /// Apple 항목의 AX 식별자(com.apple.menuextra.clock 등).
        let identifier: String?
        /// 같은 앱의 몇 번째 아이콘인지(왼쪽부터).
        let index: Int
        let image: StoredImage?
        var id: String { "\(owner)#\(index)" }
    }

    struct StoredImage: Codable {
        let file: String
        let width: Double
        let height: Double
    }

    private static let logger = Logger(subsystem: "com.hoax.Darak", category: "catalog")
    private static let directory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Darak/Icons", isDirectory: true)
    }()
    private static let indexFile = directory.appendingPathComponent("index.json")
    private static let iconsFile = directory.appendingPathComponent("icons.json")

    /// 마지막으로 본 실제 메뉴바 순서(왼쪽부터). 실행 중이 아니어서 못 본 앱은 뒤에 남는다.
    private(set) var entries: [Entry] = []
    /// 아이콘 하나씩, 마지막으로 본 실제 메뉴바 순서(왼쪽부터). 배치 화면이 쓴다.
    private(set) var icons: [Icon] = []
    @ObservationIgnored private var imageCache: [String: NSImage] = [:]

    init() {
        if let data = try? Data(contentsOf: Self.indexFile),
            let saved = try? JSONDecoder().decode([Entry].self, from: data)
        {
            entries = saved
        }
        if let data = try? Data(contentsOf: Self.iconsFile),
            let saved = try? JSONDecoder().decode([Icon].self, from: data)
        {
            icons = saved
        }
    }

    var canCapture: Bool { CGPreflightScreenCaptureAccess() }

    /// 저장된 이미지. 없으면 nil.
    func images(for entry: Entry) -> [NSImage] {
        entry.images.compactMap(load)
    }

    func image(for icon: Icon) -> NSImage? {
        icon.image.flatMap(load)
    }

    private func load(_ stored: StoredImage) -> NSImage? {
        if let cached = imageCache[stored.file] { return cached }
        guard let image = NSImage(contentsOf: Self.directory.appendingPathComponent(stored.file)) else { return nil }
        image.size = NSSize(width: stored.width, height: stored.height)
        imageCache[stored.file] = image
        return image
    }

    /// 배치 화면에서 옮긴 순서를 다시 캡처하기 전까지 반영해 둔다.
    func moveIcons(_ ids: [String], beside target: String, after: Bool) {
        let moving = icons.filter { ids.contains($0.id) }
        var rest = icons.filter { !ids.contains($0.id) }
        guard !moving.isEmpty, let index = rest.firstIndex(where: { $0.id == target }) else { return }
        rest.insert(contentsOf: moving, at: after ? index + 1 : index)
        icons = rest
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) {
            try? data.write(to: Self.indexFile)
        }
        if let data = try? JSONEncoder().encode(icons) {
            try? data.write(to: Self.iconsFile)
        }
    }

    /// 지금 메뉴바를 읽어 순서를 갱신하고, 화면 기록 권한이 있으면 모양도 캡처한다.
    /// 모든 아이콘이 보이는 상태에서 불러야 한다.
    func refresh() async {
        let items = await MenuBarScan.scanRunningApps().filter { $0.frame.width > 1 }
        let names = Dictionary(
            NSWorkspace.shared.runningApplications.compactMap { app in
                app.bundleIdentifier.map { ($0, app.localizedName ?? $0) }
            }, uniquingKeysWith: { first, _ in first })
        let capture = canCapture
        try? FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true)
        // 메뉴바 창만 찍으면 바탕화면 없이 아이콘만 남는다. 실패하면 화면 영역을 찍는다.
        let bars = capture ? await Self.captureMenuBarWindows() : []

        var seen: [Entry] = []
        var seenIcons: [Icon] = []
        for item in items {
            var images: [StoredImage] = []
            let index = seen.first { $0.bundleID == item.owner }?.images.count ?? 0
            let image: CGImage?
            if !capture {
                image = nil
            } else if let cropped = Self.crop(item.frame, from: bars) {
                image = cropped
            } else {
                image = try? await SCScreenshotManager.captureImage(in: item.frame)
            }
            if let image {
                images.append(save(image, file: "\(item.owner)-\(index).png", size: item.frame.size))
            }
            let iconID = "\(item.owner)#\(index)"
            let oldImage = icons.first { $0.id == iconID }?.image
            seenIcons.append(Icon(owner: item.owner, identifier: item.identifier, index: index, image: images.first ?? (capture ? nil : oldImage)))
            if let index = seen.firstIndex(where: { $0.bundleID == item.owner }) {
                seen[index].images += images
            } else {
                // 캡처하지 못했으면 예전에 저장한 이미지를 그대로 둔다.
                let old = entries.first { $0.bundleID == item.owner }?.images ?? []
                seen.append(Entry(bundleID: item.owner, name: names[item.owner] ?? item.owner, images: capture ? images : old))
            }
        }
        // 이번에 보지 못한 앱(실행 중 아님)은 예전 정보를 뒤에 남긴다.
        let missing = entries.filter { old in !seen.contains { $0.bundleID == old.bundleID } }
        entries = seen + missing
        let missingIcons = icons.filter { old in !seen.contains { $0.bundleID == old.owner } }
        icons = seenIcons + missingIcons
        imageCache = [:]
        save()
        Self.logger.info("refreshed \(items.count) items, captured: \(capture), bar windows: \(bars.count)")
    }

    /// 메뉴바 창 한 장과 그 창의 화면 위치(전역 좌표), 픽셀 배율.
    private struct BarCapture {
        let image: CGImage
        let frame: CGRect
        let scale: CGFloat
    }

    /// 디스플레이마다 있는 MenuBarAgent의 메뉴바 창(레벨 24)을 배경 없이 찍는다.
    private static func captureMenuBarWindows() async -> [BarCapture] {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        else { return [] }
        let barLevel = Int(CGWindowLevelForKey(.mainMenuWindow))
        let windows = content.windows.filter {
            $0.owningApplication?.bundleIdentifier == "com.apple.MenuBarAgent" && $0.windowLayer == barLevel
                && $0.frame.height < 60
        }
        var result: [BarCapture] = []
        for window in windows {
            let filter = SCContentFilter(desktopIndependentWindow: window)
            let config = SCStreamConfiguration()
            let scale = CGFloat(filter.pointPixelScale)
            config.width = Int(window.frame.width * scale)
            config.height = Int(window.frame.height * scale)
            config.showsCursor = false
            config.ignoreShadowsSingleWindow = true
            config.backgroundColor = .clear
            if let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) {
                result.append(BarCapture(image: image, frame: window.frame, scale: scale))
            }
        }
        return result
    }

    /// 항목 위치에 해당하는 부분을 메뉴바 창 이미지에서 잘라 낸다.
    private static func crop(_ frame: CGRect, from bars: [BarCapture]) -> CGImage? {
        guard let bar = bars.first(where: { $0.frame.contains(CGPoint(x: frame.midX, y: frame.midY)) }) else { return nil }
        let rect = CGRect(
            x: (frame.minX - bar.frame.minX) * bar.scale, y: (frame.minY - bar.frame.minY) * bar.scale,
            width: frame.width * bar.scale, height: frame.height * bar.scale)
        return bar.image.cropping(to: rect.integral)
    }

    /// 같은 앱의 몇 번째 이미지인지로 파일 이름을 정해 덮어쓴다.
    private func save(_ image: CGImage, file: String, size: CGSize) -> StoredImage {
        if let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try? png.write(to: Self.directory.appendingPathComponent(file))
        }
        return StoredImage(file: file, width: size.width, height: size.height)
    }
}

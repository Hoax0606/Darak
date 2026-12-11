import ApplicationServices
import ServiceManagement
import SwiftUI

/// 설정 창. Ice/Bartender처럼 왼쪽 사이드바로 화면을 나눈다.
struct SettingsView: View {
    enum Page: String, CaseIterable, Identifiable {
        case general, layout, spacing, permissions, about
        var id: String { rawValue }

        var title: String {
            switch self {
            case .general: "일반"
            case .layout: "배치"
            case .spacing: "간격"
            case .permissions: "권한"
            case .about: "정보"
            }
        }

        var symbol: String {
            switch self {
            case .general: "gearshape"
            case .layout: "menubar.rectangle"
            case .spacing: "arrow.left.and.right"
            case .permissions: "lock.shield"
            case .about: "info.circle"
            }
        }
    }

    let controller: HidingController
    let store: ZoneStore
    let arranger: ItemArranger
    let catalog: IconCatalog
    let preferences: Preferences
    let spacing: SpacingSettings

    @State var page: Page = .layout

    var body: some View {
        NavigationSplitView {
            List(Page.allCases, selection: $page) { page in
                Label(page.title, systemImage: page.symbol)
                    .tag(page)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 220)
        } detail: {
            switch page {
            case .general: GeneralPage(controller: controller, preferences: preferences)
            case .layout: LayoutView(controller: controller, store: store, arranger: arranger, catalog: catalog)
            case .spacing: SpacingPage(spacing: spacing)
            case .permissions: PermissionsPage(controller: controller)
            case .about: AboutPage()
            }
        }
        // 각 화면에 제목이 있으므로 도구막대 제목은 뺀다.
        .toolbar(removing: .title)
        .frame(minWidth: 860, minHeight: 560)
    }
}

// MARK: - 공통

/// 각 화면 위쪽의 제목과 설명.
struct PageHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.title2.weight(.semibold))
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            trailing
        }
    }
}

extension PageHeader where Trailing == EmptyView {
    init(title: String, subtitle: String) {
        self.init(title: title, subtitle: subtitle) { EmptyView() }
    }
}

/// 화면 안의 묶음 상자.
private struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: 14))
    }
}

private struct SettingsPage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                content
            }
            .padding(28)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - 일반

private struct GeneralPage: View {
    let controller: HidingController
    @Bindable var preferences: Preferences

    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        SettingsPage {
            PageHeader(title: "일반", subtitle: "숨긴 아이콘을 보여주는 방식과 실행 설정")

            Text("숨긴 아이콘 보기")
                .font(.headline)
            HStack(spacing: 14) {
                ForEach(DisplayMode.allCases) { mode in
                    ModeCard(mode: mode, isSelected: preferences.displayMode == mode) {
                        preferences.displayMode = mode
                        // 펼쳐 둔 채로 방식을 바꾸면 접어 둔다.
                        controller.setRevealAll(false)
                    }
                }
            }

            Text("실행")
                .font(.headline)
                .padding(.top, 6)
            Card {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("로그인 시 Darak 실행")
                        Text("Darak이 꺼져 있으면 숨긴 아이콘이 모두 다시 보입니다.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("로그인 시 Darak 실행", isOn: $launchAtLogin)
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
                .onChange(of: launchAtLogin) { _, enabled in
                    setLaunchAtLogin(enabled)
                }
                if let loginError {
                    Text(loginError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

/// 표시 방식 선택 카드. 메뉴바 모양을 간단히 그려 차이를 보여준다.
private struct ModeCard: View {
    let mode: DisplayMode
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                illustration
                    .frame(height: 70)
                    .frame(maxWidth: .infinity)
                    .background(
                        LinearGradient(colors: [.indigo.opacity(0.7), .teal.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: .rect(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                    Text(description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: .rect(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: isSelected ? 2 : 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var title: String {
        switch mode {
        case .bar: "Darak Bar"
        case .inline: "메뉴바 안에서 펼치기"
        }
    }

    private var description: String {
        switch mode {
        case .bar: "메뉴바에 마우스를 올리면 아래에 숨긴 아이콘이 나타납니다. 누르면 그 앱의 메뉴가 열립니다."
        case .inline: "메뉴바 빈 곳을 클릭하면 숨긴 아이콘이 왼쪽 끝에 펼쳐지고, 다시 클릭하면 접힙니다."
        }
    }

    /// 위쪽 띠는 메뉴바, 흰 점은 아이콘, 강조색은 숨긴 아이콘.
    private var illustration: some View {
        VStack(spacing: 8) {
            HStack(spacing: 5) {
                Spacer()
                if mode == .inline {
                    ForEach(0..<3, id: \.self) { _ in dot(.accentColor) }
                }
                ForEach(0..<4, id: \.self) { _ in dot(.white) }
            }
            .padding(.horizontal, 10)
            .frame(height: 16)
            .background(.black.opacity(0.35))
            if mode == .bar {
                HStack(spacing: 5) {
                    ForEach(0..<3, id: \.self) { _ in dot(.accentColor) }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.white.opacity(0.35), in: .capsule)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 44)
            }
            Spacer(minLength: 0)
        }
        .clipShape(.rect(cornerRadius: 10))
    }

    private func dot(_ color: Color) -> some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(color)
            .frame(width: 8, height: 8)
    }
}

// MARK: - 간격

private struct SpacingPage: View {
    @Bindable var spacing: SpacingSettings

    var body: some View {
        SettingsPage {
            PageHeader(title: "간격", subtitle: "메뉴바 아이콘 사이의 간격") {
                Button("기본값으로") { spacing.reset() }
                    .disabled(spacing.isDefault)
            }
            Card {
                slider("아이콘 간격", value: $spacing.spacing, detail: "아이콘과 아이콘 사이의 거리")
                Divider()
                slider("선택 여백", value: $spacing.padding, detail: "아이콘을 눌렀을 때 강조되는 영역의 좌우 여백")
            }
            Label(
                spacing.needsRelogin
                    ? "저장했습니다. 로그아웃 후 다시 로그인하면 모든 아이콘에 적용됩니다."
                    : "바꾼 값은 로그아웃 후 다시 로그인하면 모든 아이콘에 적용됩니다.",
                systemImage: spacing.needsRelogin ? "checkmark.circle.fill" : "info.circle")
                .font(.callout)
                .foregroundStyle(spacing.needsRelogin ? .green : .secondary)
        }
    }

    private func slider(_ title: String, value: Binding<Int>, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text("\(value.wrappedValue)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Slider(
                value: Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0.rounded()) }),
                in: Double(SpacingSettings.range.lowerBound)...Double(SpacingSettings.range.upperBound), step: 1
            ) { editing in
                if !editing { spacing.save() }
            }
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - 권한

private struct PermissionsPage: View {
    let controller: HidingController

    @State private var accessibility = AXIsProcessTrusted()
    @State private var diskAccess = false
    @State private var screenCapture = CGPreflightScreenCaptureAccess()

    var body: some View {
        SettingsPage {
            PageHeader(title: "권한", subtitle: "Darak이 동작하는 데 필요한 권한")
            Card {
                row(
                    "손쉬운 사용", granted: accessibility, required: true,
                    detail: "메뉴바 클릭과 아이콘 위치를 읽는 데 필요합니다.", pane: "Privacy_Accessibility")
                Divider()
                row(
                    "전체 디스크 접근", granted: diskAccess, required: true,
                    detail: "아이콘을 숨기고 순서를 바꾸는 시스템 메뉴바 설정을 고치는 데 필요합니다.", pane: "Privacy_AllFiles")
                Divider()
                row(
                    "화면 기록", granted: screenCapture, required: false,
                    detail: "배치 화면과 Darak Bar에 실제 아이콘 모양을 보여주는 데 씁니다. 없으면 앱 아이콘이 보입니다.",
                    pane: "Privacy_ScreenCapture")
            }
            Text("권한을 바꾼 뒤 반영되지 않으면 Darak을 다시 실행해 주세요.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        // 시스템 설정에서 권한을 바꾸면 바로 보이도록 2초마다 다시 확인한다.
        .task {
            while !Task.isCancelled {
                refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func refresh() {
        accessibility = AXIsProcessTrusted()
        diskAccess = controller.isAvailable
        screenCapture = CGPreflightScreenCaptureAccess()
    }

    private func row(_ title: String, granted: Bool, required: Bool, detail: String, pane: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: granted ? "checkmark.circle.fill" : (required ? "exclamationmark.triangle.fill" : "minus.circle"))
                .font(.title3)
                .foregroundStyle(granted ? .green : (required ? .orange : .secondary))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                    Text(required ? "필수" : "선택")
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(.quaternary, in: .capsule)
                }
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if !granted {
                Button("설정 열기") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
    }
}

// MARK: - 정보

private struct AboutPage: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "버전 \(short) (\(build))"
    }

    var body: some View {
        SettingsPage {
            HStack(spacing: 18) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Darak")
                        .font(.largeTitle.weight(.semibold))
                    Text(version)
                        .foregroundStyle(.secondary)
                    Text("메뉴바 아이콘을 숨기고 정리합니다.")
                        .foregroundStyle(.secondary)
                }
            }
            Card {
                Link("GitHub: Hoax0606/Darak", destination: URL(string: "https://github.com/Hoax0606/Darak")!)
                Text("MIT License")
                    .foregroundStyle(.secondary)
            }
            Text("참고한 오픈소스")
                .font(.headline)
            Card {
                VStack(alignment: .leading, spacing: 4) {
                    Link("menu-hider", destination: URL(string: "https://github.com/SkyCTing/menu-hider")!)
                    Text("MIT License · Copyright (c) 2026 SkyCTing. MenuBarClientCore 연결 코드 일부를 가져와 고지와 함께 포함했습니다.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

#Preview("일반") {
    let store = ZoneStore()
    SettingsView(
        controller: HidingController(store: store), store: store, arranger: ItemArranger(store: store),
        catalog: IconCatalog(), preferences: Preferences(), spacing: SpacingSettings(), page: .general
    )
    .frame(width: 980, height: 640)
}

#Preview("배치") {
    let store = ZoneStore()
    SettingsView(
        controller: HidingController(store: store), store: store, arranger: ItemArranger(store: store),
        catalog: IconCatalog(), preferences: Preferences(), spacing: SpacingSettings(), page: .layout
    )
    .frame(width: 980, height: 640)
}

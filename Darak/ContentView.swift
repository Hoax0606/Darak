import SwiftUI

/// 검증 A 제어 창. 숨기는 동안 이 앱의 메뉴바 아이콘도 사라질 수 있어 창으로 조작한다.
struct ContentView: View {
    private let model = VerifyAModel.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button("Setapp 숨기기 (\(VerifyAModel.autoReleaseSeconds)초 뒤 자동 복구)") {
                    model.hideSetapp()
                }
                .disabled(!model.isAvailable || model.isRestricting)

                Button("되돌리기") {
                    model.release()
                }
                .disabled(!model.isRestricting)

                Spacer()

                Button("종료") {
                    NSApp.terminate(nil)
                }
            }

            ScrollView {
                Text(model.log.joined(separator: "\n"))
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding()
        .frame(width: 560, height: 320)
    }
}

#Preview {
    ContentView()
}

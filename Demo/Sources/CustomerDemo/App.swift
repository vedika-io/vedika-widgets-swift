#if canImport(SwiftUI)
import SwiftUI
import VedikaWidgets

@main struct CustomerDemoApp: App {
    var body: some Scene { WindowGroup { DemoScreen() } }
}
struct DemoScreen: View {
    @State private var theme = VedikaTheme(seed: "#0d9488", skin: "minimal", radius: 22)
    @State private var serif = true
    // Stable request outside body: presentation changes do not start another fetch.
    private let request = try! CustomerWidgetRequest(type: "moon-phase")
    private let provider = VedikaDataProvider() // Fixed keyless sandbox.
    private var palette: VedikaRoles { VedikaRoles(theme: theme.map) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Your daily readings").fontWeight(.semibold)
                Toggle("Serif font", isOn: $serif)
                VedikaThemePicker(theme: $theme)
                CustomerWidget(request: request, theme: theme) { endpoint, input in
                    try await provider.fetch(endpoint, params: input)
                }
            }.padding(20).frame(maxWidth: 980).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(.body, design: serif ? .serif : .monospaced))
        .foregroundColor(palette.text).background(palette.bg)
    }
}
#else
import Foundation
@main struct UnsupportedDemo {
    static func main() {
        fputs("This demo requires SwiftUI on macOS or iOS. Linux is a package-logic gate only.\n", stderr)
        exit(2)
    }
}
#endif

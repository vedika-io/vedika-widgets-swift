// Examples/Gallery.swift — the runnable SwiftUI EXAMPLE / GALLERY for VedikaWidgets.
//
// A VedikaThemePicker on top + ten VedikaWidgets below (all nine types) that recolor
// LIVE when the picker changes. Widgets that need request input (tarot-draw, birth-chart,
// numerology, compatibility) get the registry's `inputExample`.
// It is a guarded SwiftUI `View` — drop it into any iOS/macOS app:
//
//     import SwiftUI
//     import VedikaWidgets
//     @main struct DemoApp: App { var body: some Scene { WindowGroup { VedikaGallery() } } }
//
// One `@State VedikaTheme` is the single source of truth: the picker mutates it, and
// every widget below takes `theme.map`, so a pick recolors the whole gallery at once.
// Because each widget re-runs `derive()` (WCAG auto-contrast), every recolor stays
// legible.

#if canImport(SwiftUI)
import SwiftUI

@available(iOS 15, macOS 12, *)
public struct VedikaGallery: View {
    @State private var theme = VedikaTheme()

    public init() {}
    /// Seed the gallery with a starting theme (handy for previews / screenshots).
    public init(theme: VedikaTheme) { _theme = State(initialValue: theme) }

    private static func example(_ type: String) -> [String: Any] { widgets[type]?.inputExample ?? [:] }

    // The widgets the gallery shows. Opening it sends ten sandbox calls: the limit for one minute.
    private let demoWidgets: [(type: String, params: [String: String], input: [String: Any])] = [
        ("daily-horoscope", ["sign": "aries"], [:]),
        ("panchang", [:], [:]),
        ("daily-horoscope", ["sign": "scorpio"], [:]),
        ("choghadiya", [:], [:]),
        ("tarot-draw", [:], VedikaGallery.example("tarot-draw")),
        ("birth-chart", [:], VedikaGallery.example("birth-chart")),
        ("numerology", [:], VedikaGallery.example("numerology")),
        ("compatibility", [:], VedikaGallery.example("compatibility")),
        ("rahu-kaal", [:], [:]),
        ("moon-phase", [:], [:]),
    ]

    private var t: VedikaRoles { VedikaRoles(theme: theme.map) }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                // picker on top — drives the shared theme; the closure isn't even needed
                // because the $theme binding already recolors everything, but we show it
                // for hosts that also want a callback (analytics / persistence).
                VedikaThemePicker(theme: $theme) { _ in /* host could persist here */ }
                widgetGrid
            }
            .padding(20)
            .frame(maxWidth: 980)
            .frame(maxWidth: .infinity)
        }
        .background(t.bg)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Vedika Widgets — SwiftUI gallery")
                .font(.system(size: 24, weight: .heavy))
                .foregroundColor(t.text)
            Text("Pick an accent, mode or skin — the widgets recolor live and stay legible (WCAG-guarded).")
                .font(.system(size: 14))
                .foregroundColor(t.textMuted)
        }
    }

    // Adaptive grid: as many 300-point columns as fit.
    private var widgetGrid: some View {
        let cols = [GridItem(.adaptive(minimum: 300, maximum: 480), spacing: 16, alignment: .top)]
        return LazyVGrid(columns: cols, spacing: 16) {
            ForEach(Array(demoWidgets.enumerated()), id: \.offset) { _, w in
                VedikaWidget(type: w.type, params: w.params, input: w.input, theme: theme.map)
            }
        }
    }
}

// MARK: - Xcode preview (compiles only where #Preview is available)

#if DEBUG
@available(iOS 17, macOS 14, *)
#Preview("Gallery — gond / light") { VedikaGallery() }

@available(iOS 17, macOS 14, *)
#Preview("Gallery — minimal / dark") {
    VedikaGallery(theme: VedikaTheme(seed: "#6d3bf5", mode: "dark", skin: "minimal"))
}
#endif
#endif

// Watch.swift — the NATIVE WATCH SURFACE for the glance primitive.
//
// A watchOS WidgetKit-style compact View that consumes the SAME GlanceVM the web/
// Flutter/Compose/RN surfaces render. Suited to a watch-face complication or a
// home-screen-style glance tile: ONE datum, big and legible at a wrist's glance.
//
// Why this file exists: a phone-card glance (UI.swift renderGlance) has card chrome
// (shadow, top-rule, corner flourish) that is wrong for a tiny round/square watch
// face. This is the trimmed, chrome-free, watch-optimised View. It reuses the EXACT
// view-model contract + the same tone semantics (tone=="bad" -> danger) + the same
// glyph row, so a backend shape change is absorbed once in the adapter, not here.
//
// Guarded with `#if canImport(SwiftUI)` so the pure logic (ViewModels/Glyphs/Derive)
// still compiles on Linux for `swift test`. On a real watchOS target this View drops
// straight into a `WidgetKit` `Widget` body or an accessory-rectangular complication.
#if canImport(SwiftUI)
import SwiftUI

// MARK: - Compact glance view (watch face / complication body)

/// A compact, chrome-free glance suited to a watchOS complication or watch-face tile.
/// Renders a GlanceVM centered: glyph + title row, a big value, optional sub + footnote.
/// `tone == "bad"` colors the value (and sub) with the danger role, matching every
/// other Vedika surface.
@available(watchOS 8, iOS 15, macOS 12, *)
public struct VedikaWatchGlance: View {
    let vm: GlanceVM
    let t: VedikaRoles

    /// - Parameters:
    ///   - vm: the shared glance view-model (from `adaptRahuKaal` / `adaptMoonPhase`).
    ///   - theme: theme tokens (same map used by `VedikaWidget`); defaults to base theme.
    public init(vm: GlanceVM, theme: [String: Any] = [:]) {
        self.vm = vm
        self.t = VedikaRoles(theme: theme)
    }

    /// Direct theme-roles init — handy when the host already derived a palette.
    public init(vm: GlanceVM, roles: VedikaRoles) {
        self.vm = vm
        self.t = roles
    }

    private var bad: Bool { vm.tone == "bad" }
    private var valueColor: Color { bad ? t.danger : t.text }
    private var subColor: Color { bad ? t.danger : t.accent }

    public var body: some View {
        VStack(spacing: 2) {
            // glyph + title row (uppercased, faint) — the glanceable header
            HStack(spacing: 4) {
                if let g = vm.glyph, !g.isEmpty {
                    Text(g).font(.system(size: 12)).foregroundColor(t.accent)
                }
                Text(vm.title.uppercased())
                    .font(.system(size: 9, weight: .bold))
                    .kerning(0.8)
                    .foregroundColor(t.textFaint)
                    .lineLimit(1)
                if vm.stale {
                    Text("·")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(t.textFaint)
                    Text("stale")
                        .font(.system(size: 7, weight: .bold, design: .monospaced))
                        .foregroundColor(t.textFaint)
                }
            }

            // the one big datum
            Text(vm.value)
                .font(.system(size: 22, weight: .heavy))
                .foregroundColor(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .multilineTextAlignment(.center)

            if let sub = vm.sub {
                Text(sub)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(subColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            if let foot = vm.footnote {
                Text(foot)
                    .font(.system(size: 9))
                    .foregroundColor(t.textMuted)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(t.bg)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(vm.title): \(vm.value)\(vm.sub.map { ", \($0)" } ?? "")")
    }
}

// MARK: - Live, self-fetching watch tile

/// A self-contained watch glance that fetches its own datum (rahu-kaal / moon-phase)
/// and renders `VedikaWatchGlance`. Mirrors `VedikaWidget` but for a watch face — it
/// only accepts glance-primitive widget types and shows a minimal loading/error state
/// scaled for the wrist. Drop this into a watchOS app view or a WidgetKit timeline
/// entry view.
@available(watchOS 8, iOS 15, macOS 12, *)
public struct VedikaWatchWidget: View {
    let type: String
    let theme: [String: Any]
    let provider: VedikaDataProvider

    @State private var vm: GlanceVM?
    @State private var errorMsg: String?
    @State private var notice: String?
    @State private var loading = true

    /// - Parameter type: a glance widget id — `"rahu-kaal"` or `"moon-phase"`.
    public init(type: String, theme: [String: Any] = [:], provider: VedikaDataProvider = VedikaDataProvider()) {
        self.type = type; self.theme = theme; self.provider = provider
    }

    /// When the widget type or the provider changes, SwiftUI cancels the running load and
    /// starts a new one. A cancelled load writes nothing.
    private var requestKey: String {
        widgetRequestKey(type: type, params: [:], input: nil, provider: provider)
    }

    private func message(_ text: String, color: Color, _ t: VedikaRoles) -> some View {
        Text(text)
            .font(.system(size: 10))
            .foregroundColor(color)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(6)
            .background(t.bg)
    }

    public var body: some View {
        let t = VedikaRoles(theme: theme)
        Group {
            if loading {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(t.bg)
            } else if let e = errorMsg {
                message(e, color: t.danger, t)
            } else if let n = notice {
                message(n, color: t.textMuted, t)
            } else if let g = vm {
                VedikaWatchGlance(vm: g, roles: t)
            }
        }
        .task(id: requestKey) { await load() }
    }

    private func load() async {
        loading = true; errorMsg = nil; notice = nil; vm = nil
        guard let spec = widgets[type] else { errorMsg = "Unknown \"\(type)\""; loading = false; return }
        guard spec.primitive == "glance" else { errorMsg = "Not a watch glance"; loading = false; return }
        guard let outcome = await loadWidget(type: type, params: [:], input: nil, provider: provider),
              !Task.isCancelled else { return }
        switch outcome {
        case .viewModel(let model):
            if let g = model as? GlanceVM { vm = g } else { errorMsg = "Bad shape" }
        case .error(let text):
            // last-known-good would mark `stale: true`; here we surface the error compactly.
            errorMsg = text
        case .notice(let text):
            notice = text
        }
        loading = false
    }
}
#endif

// UI.swift — SwiftUI theme + render primitives + the VedikaWidget view.
// Mirrors the web and Flutter widgets. Guarded so non-Apple platforms
// still build the pure logic (Derive/ViewModels/DataProvider).
#if canImport(SwiftUI)
import SwiftUI

@available(iOS 15, macOS 12, watchOS 8, *)
public struct VedikaRoles {
    public let bg, surface, surface2, border, divider, text, textMuted, textFaint, accent, accentText, accentSoft, onAccentSoft, danger, skeleton: Color
    /// Card skin selected by the theme map ("gond" = painted folk-art chrome, "minimal" = flat).
    /// Mirrors the web `<vedika-widget skin>` attribute; drives `shell()` ornamentation.
    public let skin: String
    /// Corner radius from the derived theme (JS `roles.radius`, default 14). Honored by
    /// `shell()` and the card-shaped primitives — mirrors web `--vw-radius`,
    /// so a customer `theme.json` radius round-trips to the native shell.
    public let radius: CGFloat

    static func color(_ hex: String) -> Color {
        let rgb = hexToRgb(hex)
        return Color(red: Double(rgb[0]) / 255, green: Double(rgb[1]) / 255, blue: Double(rgb[2]) / 255)
    }

    public init(theme: [String: Any]) {
        let r = derive(theme)
        func c(_ k: String) -> Color { VedikaRoles.color(roleHex(r, k) ?? "#000000") }
        bg = c("bg"); surface = c("surface"); surface2 = c("surface2"); border = c("border"); divider = c("divider")
        text = c("text"); textMuted = c("textMuted"); textFaint = c("textFaint")
        accent = c("accent"); accentText = c("accentText"); accentSoft = c("accentSoft"); onAccentSoft = c("onAccentSoft"); danger = c("danger")
        skeleton = c("skeleton")
        // `skin`/`radius` come from the derived map (which applies the default + any override),
        // so platform feel-tokens stay in lockstep with derive() rather than re-reading theme.
        skin = (r["skin"] as? String) == "minimal" ? "minimal" : "gond"
        radius = CGFloat((r["radius"] as? Int) ?? 14)
    }
}

// Gond skin: a painted accent top-rule (3px gradient bar), a faint folk-art corner-dot
// flourish (radial fade top-right), and a soft elevation shadow — mirrors web .vw::before
// / .vw::after / box-shadow. Clipped to the card radius so the flourish bleeds cleanly.
@available(iOS 15, macOS 12, watchOS 8, *)
private func shell<Content: View>(_ t: VedikaRoles, @ViewBuilder _ content: () -> Content) -> some View {
    // "minimal" skin = flat card (no top-rule, no corner flourish, faint shadow);
    // "gond" skin = the painted folk-art chrome. Mirrors web .vw with/without ::before/::after.
    let gond = t.skin != "minimal"
    return VStack(alignment: .leading, spacing: 0) { content() }
        .padding(EdgeInsets(top: 16, leading: 18, bottom: 16, trailing: 18))
        .background(t.surface)
        // faint folk-art corner flourish — radial dot fading to clear, top-right (gond only)
        .overlay(
            Group {
                if gond {
                    RadialGradient(gradient: Gradient(colors: [t.accentSoft.opacity(0.6), .clear]),
                                   center: .center, startRadius: 0, endRadius: 37)
                        .frame(width: 74, height: 74)
                        .offset(x: 22, y: -22)
                        .allowsHitTesting(false)
                }
            },
            alignment: .topTrailing
        )
        // painted accent top-rule — 3px gradient bar (gond only)
        .overlay(
            Group {
                if gond {
                    LinearGradient(gradient: Gradient(colors: [t.accent, t.accentSoft]),
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(height: 3).opacity(0.9)
                }
            },
            alignment: .top
        )
        .overlay(RoundedRectangle(cornerRadius: t.radius).stroke(t.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: t.radius))
        // soft elevation shadow — mirrors web .vw box-shadow (lighter for minimal)
        .shadow(color: Color(red: 40 / 255, green: 20 / 255, blue: 90 / 255).opacity(gond ? 0.16 : 0.06),
                radius: gond ? 15 : 8, x: 0, y: gond ? 12 : 5)
}

@available(iOS 15, macOS 12, watchOS 8, *)
func renderCard(_ vm: CardVM, _ t: VedikaRoles) -> AnyView {
    AnyView(shell(t) {
        Text(vm.title).font(.system(size: 17, weight: .heavy)).foregroundColor(t.text)
        if let s = vm.subtitle { Text(s).font(.system(size: 12)).foregroundColor(t.textFaint).padding(.top, 2) }
        if !vm.badges.isEmpty {
            HStack(spacing: 8) {
                ForEach(Array(vm.badges.enumerated()), id: \.offset) { _, b in
                    HStack(spacing: 5) {
                        Text(b.label).font(.system(size: 10, weight: .bold)).foregroundColor(t.onAccentSoft)
                        Text(b.value).font(.system(size: 13, weight: .bold)).foregroundColor(t.onAccentSoft)
                    }.padding(.horizontal, 9).padding(.vertical, 5).background(t.accentSoft).clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }.padding(.top, 12)
        }
        if let body = vm.body { Text(body).font(.system(size: 14)).foregroundColor(t.text).padding(.vertical, 12) }
        ForEach(Array(vm.sections.enumerated()), id: \.offset) { _, s in
            VStack(alignment: .leading, spacing: 3) {
                Text(s.label.uppercased()).font(.system(size: 11, weight: .bold)).foregroundColor(t.accent)
                Text(s.text).font(.system(size: 13)).foregroundColor(t.textMuted)
            }.padding(.top, 9).overlay(Divider().background(t.divider), alignment: .top)
        }
    })
}

@available(iOS 15, macOS 12, watchOS 8, *)
func renderList(_ vm: ListVM, _ t: VedikaRoles) -> AnyView {
    AnyView(shell(t) {
        Text(vm.title).font(.system(size: 17, weight: .heavy)).foregroundColor(t.text)
        if let s = vm.subtitle { Text(s).font(.system(size: 12)).foregroundColor(t.textFaint).padding(.top, 2) }
        ForEach(Array(vm.items.enumerated()), id: \.offset) { i, it in
            HStack {
                Text(it.label).font(.system(size: 13)).foregroundColor(t.textMuted)
                Spacer()
                Text(it.value).font(.system(size: 13, weight: .bold)).foregroundColor(t.text)
            }.padding(.vertical, 9)
            if i != vm.items.count - 1 { Divider().background(t.divider) }
        }
    })
}

@available(iOS 15, macOS 12, watchOS 8, *)
func renderTiming(_ vm: TimingVM, _ t: VedikaRoles) -> AnyView {
    AnyView(shell(t) {
        Text(vm.title).font(.system(size: 17, weight: .heavy)).foregroundColor(t.text)
        if let s = vm.subtitle { Text(s).font(.system(size: 12)).foregroundColor(t.textFaint).padding(.top, 2) }
        ForEach(Array(vm.bands.enumerated()), id: \.offset) { _, b in
            HStack {
                let qg = qualityGlyph(b.quality)
                if !qg.isEmpty {
                    Text(qg).font(.system(size: 12)).foregroundColor(t.accent).frame(width: 14, alignment: .center)
                }
                Text(b.label).font(.system(size: 13, weight: .bold)).foregroundColor(b.active ? t.onAccentSoft : t.text)
                if b.active {
                    Text("NOW").font(.system(size: 8.5, weight: .bold)).foregroundColor(t.accentText)
                        .padding(.horizontal, 5).padding(.vertical, 3).background(t.accent).clipShape(RoundedRectangle(cornerRadius: 5))
                }
                Spacer()
                Text(b.range).font(.system(size: 11.5)).foregroundColor(t.textMuted)
                if let q = b.quality { Text(q).font(.system(size: 10, weight: .bold)).foregroundColor(t.textFaint) }
            }
            .padding(.horizontal, 10).padding(.vertical, 9)
            .background(b.active ? t.accentSoft : Color.clear).clipShape(RoundedRectangle(cornerRadius: 9))
        }
    })
}

@available(iOS 15, macOS 12, watchOS 8, *)
private func cellGrid(_ cells: [(value: String, label: String, hint: String?)], _ t: VedikaRoles) -> some View {
    let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    return LazyVGrid(columns: cols, spacing: 10) {
        ForEach(Array(cells.enumerated()), id: \.offset) { _, c in
            VStack(alignment: .leading, spacing: 3) {
                Text(c.value).font(.system(size: 16, weight: .heavy)).foregroundColor(t.accent)
                Text(c.label).font(.system(size: 11, weight: .bold)).foregroundColor(t.textMuted)
                if let h = c.hint { Text(h).font(.system(size: 10)).foregroundColor(t.textFaint) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10).background(t.surface2).clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }
}

@available(iOS 15, macOS 12, watchOS 8, *)
func renderGrid(_ vm: GridVM, _ t: VedikaRoles) -> AnyView {
    AnyView(shell(t) {
        Text(vm.title).font(.system(size: 17, weight: .heavy)).foregroundColor(t.text)
        cellGrid(vm.items.map { ($0.value, $0.label, $0.hint) }, t).padding(.top, 12)
    })
}

@available(iOS 15, macOS 12, watchOS 8, *)
func renderCards(_ vm: CardsVM, _ t: VedikaRoles) -> AnyView {
    AnyView(shell(t) {
        Text(vm.title).font(.system(size: 17, weight: .heavy)).foregroundColor(t.text)
        HStack(alignment: .top, spacing: 10) {
            ForEach(Array(vm.cards.enumerated()), id: \.offset) { _, card in
                VStack(alignment: .leading, spacing: 4) {
                    if let pos = card.position { Text(pos.uppercased()).font(.system(size: 10, weight: .bold)).foregroundColor(t.accent) }
                    Text(card.name + (card.reversed ? " (R)" : "")).font(.system(size: 13, weight: .bold)).foregroundColor(card.reversed ? t.danger : t.text)
                    if let m = card.meaning { Text(m).font(.system(size: 11)).foregroundColor(t.textMuted) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10).background(t.surface2)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(card.reversed ? t.danger : t.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }.padding(.top, 12)
    })
}

// Score — the compatibility/scorecard primitive: a conic-gradient ring showing the
// 0-100 score with the rounded number centred, an optional label, and per-factor bars
// (accent fill on a surface2 track). Mirrors web renderScore (.vw-ring + .vw-factor).
@available(iOS 15, macOS 12, watchOS 8, *)
func renderScore(_ vm: ScoreVM, _ t: VedikaRoles) -> AnyView {
    let pct = Swift.max(0, Swift.min(100, vm.score))
    return AnyView(shell(t) {
        Text(vm.title).font(.system(size: 17, weight: .heavy)).foregroundColor(t.text)
        // conic ring: accent sweep for the filled fraction, surface2 track for the rest
        ZStack {
            Circle().stroke(t.surface2, lineWidth: 9)
            Circle()
                .trim(from: 0, to: CGFloat(pct / 100))
                .stroke(t.accent, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(Int(pct.rounded()))").font(.system(size: 24, weight: .heavy)).foregroundColor(t.text)
        }
        .frame(width: 96, height: 96)
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.top, 12)
        if let label = vm.label {
            Text(label).font(.system(size: 13, weight: .bold)).foregroundColor(t.textMuted)
                .frame(maxWidth: .infinity, alignment: .center).padding(.top, 6)
        }
        ForEach(Array(vm.factors.enumerated()), id: \.offset) { _, f in
            VStack(alignment: .leading, spacing: 4) {
                Text(f.label).font(.system(size: 12, weight: .bold)).foregroundColor(t.textMuted)
                GeometryReader { geo in
                    let frac = Swift.max(0, Swift.min(100, f.score)) / 100
                    ZStack(alignment: .leading) {
                        Capsule().fill(t.surface2).frame(height: 7)
                        Capsule().fill(t.accent).frame(width: geo.size.width * CGFloat(frac), height: 7)
                    }
                }.frame(height: 7)
            }.padding(.top, 9)
        }
    })
}

// North-Indian diamond chart — fixed-house square + both diagonals + inner diamond,
// planets dropped into their house by glyph. Mirrors web renderChart / NI_HOUSE_XY,
// viewBox 0..200. The recognizable Vedic form (was a plain cell grid).
@available(iOS 15, macOS 12, watchOS 8, *)
let NI_HOUSE_XY: [Int: (CGFloat, CGFloat)] = [
    1: (100, 50), 2: (50, 25), 3: (25, 50), 4: (50, 100), 5: (25, 150), 6: (50, 175),
    7: (100, 150), 8: (150, 175), 9: (175, 150), 10: (150, 100), 11: (175, 50), 12: (150, 25),
]
private let PLANET_ABBR: [String: String] = [
    "sun": "Su", "moon": "Mo", "mercury": "Me", "venus": "Ve", "mars": "Ma", "jupiter": "Ju",
    "saturn": "Sa", "rahu": "Ra", "ketu": "Ke", "uranus": "Ur", "neptune": "Ne", "pluto": "Pl",
    "ascendant": "Asc", "lagna": "Asc",
]
private func planetMark(_ name: String) -> String {
    let g = planetGlyph(name)
    if !g.isEmpty { return g }
    let lc = name.lowercased()
    if let a = PLANET_ABBR[lc] { return a }
    return String(name.prefix(2))
}

@available(iOS 15, macOS 12, watchOS 8, *)
struct NorthIndianChart: View {
    let planets: [Planet]
    let t: VedikaRoles

    var body: some View {
        // group planets by house (1..12)
        var byHouse: [Int: [Planet]] = [:]
        for p in planets { if let h = p.house, h >= 1, h <= 12 { byHouse[h, default: []].append(p) } }

        return GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let k = side / 200  // viewBox 0..200 -> on-screen scale
            ZStack {
                // frame + diagonals + inner diamond
                Path { p in
                    // square frame
                    p.addRect(CGRect(x: 1 * k, y: 1 * k, width: 198 * k, height: 198 * k))
                    // diagonals
                    p.move(to: CGPoint(x: 1 * k, y: 1 * k)); p.addLine(to: CGPoint(x: 199 * k, y: 199 * k))
                    p.move(to: CGPoint(x: 199 * k, y: 1 * k)); p.addLine(to: CGPoint(x: 1 * k, y: 199 * k))
                    // inner diamond (edge midpoints)
                    p.move(to: CGPoint(x: 100 * k, y: 1 * k))
                    p.addLine(to: CGPoint(x: 199 * k, y: 100 * k))
                    p.addLine(to: CGPoint(x: 100 * k, y: 199 * k))
                    p.addLine(to: CGPoint(x: 1 * k, y: 100 * k))
                    p.closeSubpath()
                }.stroke(t.border, lineWidth: 1)

                // ascendant marker in house 1 (small "1" above the centre point)
                if let (ax, ay) = NI_HOUSE_XY[1] {
                    Text("1").font(.system(size: 8, weight: .bold)).foregroundColor(t.textFaint)
                        .position(x: ax * k, y: (ay - 14) * k)
                }

                // planets, dropped into their house by glyph
                ForEach(1...12, id: \.self) { h in
                    let marks = byHouse[h] ?? []
                    let (hx, hy) = NI_HOUSE_XY[h] ?? (100, 100)
                    ForEach(Array(marks.enumerated()), id: \.offset) { i, p in
                        let cols = min(marks.count, 3)
                        let dx = (CGFloat(i % cols) - CGFloat(cols - 1) / 2) * 14
                        let dy = CGFloat(i / cols) * 13
                        Text(planetMark(p.name)).font(.system(size: 11, weight: .bold)).foregroundColor(t.accent)
                            .position(x: (hx + dx) * k, y: (hy + dy) * k)
                    }
                }
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 300)
        .accessibilityLabel("North Indian birth chart")
    }
}

@available(iOS 15, macOS 12, watchOS 8, *)
func renderChart(_ vm: ChartVM, _ t: VedikaRoles) -> AnyView {
    AnyView(shell(t) {
        Text(vm.title).font(.system(size: 17, weight: .heavy)).foregroundColor(t.text)
        if let s = vm.subtitle { Text(s).font(.system(size: 12)).foregroundColor(t.textFaint).padding(.top, 2) }
        if let asc = vm.ascendant {
            Text("Ascendant: \(asc)").font(.system(size: 12, weight: .bold)).foregroundColor(t.accent).padding(.top, 2)
        }
        NorthIndianChart(planets: vm.planets, t: t)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, 8)
    })
}

// Glance — the watch/complication primitive: ONE datum, centered, big value, glyph row,
// sub in accent, footnote muted. tone=="bad" colors value+sub with danger. Mirrors web
// .vw-glance / .vw-tone-bad. Compact, suited to a complication or watch-face tile.
@available(iOS 15, macOS 12, watchOS 8, *)
func renderGlance(_ vm: GlanceVM, _ t: VedikaRoles) -> AnyView {
    let bad = vm.tone == "bad"
    let valueColor = bad ? t.danger : t.text
    let subColor = bad ? t.danger : t.accent
    return AnyView(shell(t) {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                if let g = vm.glyph, !g.isEmpty { Text(g).font(.system(size: 15)).foregroundColor(t.accent) }
                Text(vm.title.uppercased()).font(.system(size: 11, weight: .bold)).foregroundColor(t.textFaint)
                    .kerning(1.1)
                if vm.stale {
                    Text("stale").font(.system(size: 8, weight: .bold, design: .monospaced)).foregroundColor(t.textFaint)
                        .padding(.horizontal, 4).padding(.vertical, 2)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(t.border, lineWidth: 1))
                }
            }.padding(.bottom, 8)
            Text(vm.value).font(.system(size: 30, weight: .heavy)).foregroundColor(valueColor)
                .lineLimit(1).minimumScaleFactor(0.5).multilineTextAlignment(.center)
            if let sub = vm.sub { Text(sub).font(.system(size: 13, weight: .bold)).foregroundColor(subColor).padding(.top, 4) }
            if let foot = vm.footnote {
                Text(foot).font(.system(size: 11.5)).foregroundColor(t.textMuted).multilineTextAlignment(.center).padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    })
}

// Skeleton shimmer (loading) — shape-matched placeholders with an animated sheen that
// sweeps left→right, mirroring web .vw-skel / @keyframes vw-sheen. Respects Reduce
// Motion (the sheen freezes when the OS accessibility flag is on).
@available(iOS 15, macOS 12, watchOS 8, *)
struct SkeletonBar: View {
    let t: VedikaRoles
    let height: CGFloat
    let widthFraction: CGFloat
    @State private var phase: CGFloat = -1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width * widthFraction
            RoundedRectangle(cornerRadius: 6)
                .fill(t.skeleton)
                .frame(width: w, height: height)
                .overlay(
                    // sheen sweep
                    LinearGradient(
                        gradient: Gradient(colors: [.clear, Color.white.opacity(0.45), .clear]),
                        startPoint: .leading, endPoint: .trailing
                    )
                    .frame(width: w, height: height)
                    .offset(x: phase * w)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                )
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: height)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) { phase = 1 }
        }
    }
}

@available(iOS 15, macOS 12, watchOS 8, *)
func skeletonCard(_ t: VedikaRoles) -> AnyView {
    AnyView(shell(t) {
        SkeletonBar(t: t, height: 18, widthFraction: 0.52).padding(.bottom, 14).padding(.top, 2)
        ForEach(0..<4, id: \.self) { i in
            SkeletonBar(t: t, height: 13, widthFraction: (88 - CGFloat(i) * 12) / 100)
                .padding(.vertical, 5.5)
        }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Loading"))
}

/// The embeddable widget. Mirrors the web `<vedika-widget>`:
///
///     VedikaWidget(type: "daily-horoscope", params: ["sign": "leo"])
///     VedikaWidget(type: "numerology", input: ["birthDate": "1990-05-15"])
///
/// - `params`: path parameters (e.g. `sign`), trimmed, lower-cased and percent-encoded; a
///   `sign` that is not one of the twelve signs reads "aries".
/// - `input`: the request input — the JSON body for POST widgets, query parameters for GET
///   widgets (null values are left out). Values may be nested dictionaries (compatibility
///   takes `male` / `female`). When required input is missing the widget says so and sends
///   no request; a birth needs a date-time, latitude, longitude and a time zone (unless the
///   date-time carries its own offset). Panchang, choghadiya and rahu-kaal given coordinates
///   but no date-time send the current instant (`requestInput`).
/// - `provider`: where requests go. For production, pass a provider whose `baseURL` is your
///   own proxy (which adds the API key), or an `apiKey`.
@available(iOS 15, macOS 12, watchOS 8, *)
public struct VedikaWidget: View {
    let type: String
    let params: [String: String]
    let input: [String: Any]
    let theme: [String: Any]
    let provider: VedikaDataProvider

    @State private var vm: Any?
    @State private var errorMsg: String?
    @State private var notice: String?
    @State private var loading = true

    public init(type: String, params: [String: String] = [:], input: [String: Any] = [:], theme: [String: Any] = [:],
                provider: VedikaDataProvider = VedikaDataProvider()) {
        self.type = type; self.params = params; self.input = input; self.theme = theme; self.provider = provider
    }

    /// Everything that decides the request. When it changes, SwiftUI cancels the running
    /// load and starts a new one, and a cancelled load never writes its result.
    private var requestKey: String {
        widgetRequestKey(type: type, params: params, input: input, provider: provider)
    }

    private func stateBox(_ t: VedikaRoles, _ msg: String, isErr: Bool = false) -> AnyView {
        AnyView(Text(msg).font(.system(size: 13)).foregroundColor(isErr ? t.danger : t.textFaint)
            .frame(maxWidth: .infinity).padding(22).background(t.surface)
            .overlay(RoundedRectangle(cornerRadius: t.radius).stroke(t.border, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: t.radius)))
    }

    public var body: some View {
        let t = VedikaRoles(theme: theme)
        Group {
            if loading { skeletonCard(t) }
            else if let e = errorMsg { stateBox(t, e, isErr: true) }
            else if let n = notice { stateBox(t, n) }
            else if let card = vm as? CardVM { renderCard(card, t) }
            else if let list = vm as? ListVM { renderList(list, t) }
            else if let tm = vm as? TimingVM { renderTiming(tm, t) }
            else if let grid = vm as? GridVM { renderGrid(grid, t) }
            else if let score = vm as? ScoreVM { renderScore(score, t) }
            else if let cards = vm as? CardsVM { renderCards(cards, t) }
            else if let chart = vm as? ChartVM { renderChart(chart, t) }
            else if let glance = vm as? GlanceVM { renderGlance(glance, t) }
            else { stateBox(t, "Unsupported", isErr: true) }
        }.task(id: requestKey) { await load() }
    }

    private func load() async {
        loading = true; errorMsg = nil; notice = nil; vm = nil
        guard let outcome = await loadWidget(type: type, params: params, input: input, provider: provider),
              !Task.isCancelled else { return }
        switch outcome {
        case .viewModel(let model): vm = model
        case .error(let message): errorMsg = message
        case .notice(let message): notice = message
        }
        loading = false
    }
}
#endif

// ThemePicker.swift — VedikaThemePicker, the native SwiftUI port of web's
// <vedika-theme-picker>. The headline requirement: let a
// customer's END-USERS recolor the widgets live, always legibly.
//
// The picker is a tiny control — a row of preset accent swatches + a custom color
// well + a light/dark mode toggle + a gond/minimal skin toggle. On any change it
// produces a `VedikaTheme {seed, mode, skin}` and calls back (onThemeChange) so the
// host can pass it straight to `VedikaWidget(theme:)`. Because the widgets run every
// theme through the SAME `derive()` (with the WCAG auto-contrast guard), every pick
// stays legible automatically — the picker never has to reason about contrast.
//
// `VedikaTheme` is the pure value type (no SwiftUI) so it compiles on Linux for
// `swift test`; the View itself is guarded with `#if canImport(SwiftUI)` exactly
// like UI.swift / Watch.swift.

import Foundation

// MARK: - Theme value type (pure, testable, mirrors the {seed, mode, skin} contract)

/// The end-user-chosen theme: an accent `seed`, a `mode` (light|dark), and a card
/// `skin` (gond|minimal). Maps 1:1 to the web picker's emitted `theme.json` and to
/// the `[String: Any]` map every `VedikaWidget`/`derive()` consumes. Equatable so a
/// SwiftUI host can drive `onChange` / animation off it cleanly.
public struct VedikaTheme: Equatable {
    /// The 8 brand presets — identical hexes to the web picker.
    public static let presets = ["#d97706", "#6d3bf5", "#0d9488", "#e11d48",
                                 "#2563eb", "#c026d3", "#0891b2", "#111111"]
    /// The two skins the picker toggles between — as in the web picker.
    public static let skins = ["gond", "minimal"]

    public var seed: String
    public var mode: String   // "light" | "dark"
    public var skin: String   // "gond"  | "minimal"

    /// A second accent for the `info` and `chart` roles `derive()` returns: for your own
    /// views, no widget here draws them.
    public var seed2: String?
    public var neutral: String?
    public var radius: Int?
    public var density: String?
    public var overrides: [String: Any]
    /// App-registered font name; nil uses the host's font environment.
    public var fontFamily: String?

    public init(seed: String = "#d97706", mode: String = "light", skin: String = "gond",
                seed2: String? = nil, neutral: String? = nil, radius: Int? = nil,
                density: String? = nil, overrides: [String: Any] = [:],
                fontFamily: String? = nil) {
        self.seed = seed
        self.mode = mode
        self.skin = skin
        self.seed2 = seed2; self.neutral = neutral; self.radius = radius
        self.density = density; self.overrides = overrides
        self.fontFamily = fontFamily
    }

    /// The theme map every widget + `derive()` consumes — `{seed, mode, skin}`.
    /// Pass this straight into `VedikaWidget(type:theme:)`.
    public static func == (lhs: VedikaTheme, rhs: VedikaTheme) -> Bool {
        NSDictionary(dictionary: lhs.map).isEqual(to: rhs.map)
    }

    public var map: [String: Any] {
        var value: [String: Any] = ["seed": seed, "mode": mode, "skin": skin, "overrides": overrides]
        if let seed2 { value["seed2"] = seed2 }
        if let neutral { value["neutral"] = neutral }
        if let radius { value["radius"] = radius }
        if let density { value["density"] = density }
        if let fontFamily { value["fontFamily"] = fontFamily }
        return value
    }
}

#if canImport(SwiftUI)
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - VedikaThemePicker (the live-recolor control)

/// A compact theme control: preset accent swatches + a custom color well + a
/// light/dark mode toggle + a gond/minimal skin toggle. On any change it emits a
/// `VedikaTheme` via `onThemeChange`, and (if bound) updates `theme`.
///
/// Two ways to drive it:
///   1. Binding — `VedikaThemePicker(theme: $theme)` keeps a `@State VedikaTheme` in sync.
///   2. Callback — `VedikaThemePicker(initial: t) { newTheme in … }` for pure callback hosts.
/// (Both can be combined.) Mirrors web `<vedika-theme-picker>`'s presets + mode + skin
/// MVP — no color-wheel needed: presets + custom well + mode + skin keep it light and
/// every pick stays WCAG-legible because the widgets re-`derive()` it.
@available(iOS 15, macOS 12, watchOS 8, *)
public struct VedikaThemePicker: View {
    private let externalTheme: Binding<VedikaTheme>?
    @State private var localTheme: VedikaTheme
    @Environment(\.font) private var hostFont
    private var theme: VedikaTheme { externalTheme?.wrappedValue ?? localTheme }
    private let onThemeChange: (VedikaTheme) -> Void

    /// Binding-driven init. Optionally also fires `onThemeChange` on every pick.
    public init(theme: Binding<VedikaTheme>, onThemeChange: @escaping (VedikaTheme) -> Void = { _ in }) {
        self.externalTheme = theme
        self._localTheme = State(initialValue: theme.wrappedValue)
        self.onThemeChange = onThemeChange
    }

    /// Callback-only init — keeps its own internal state, fires `onThemeChange` on change.
    public init(initial: VedikaTheme = VedikaTheme(), onThemeChange: @escaping (VedikaTheme) -> Void) {
        self.externalTheme = nil
        self._localTheme = State(initialValue: initial)
        self.onThemeChange = onThemeChange
    }

    // Resolve the control's own chrome off the live theme so the picker recolors with it.
    private var t: VedikaRoles { VedikaRoles(theme: theme.map) }

    private func commit(_ patch: (inout VedikaTheme) -> Void) {
        var next = theme
        patch(&next)
        if let externalTheme { externalTheme.wrappedValue = next }
        else { localTheme = next }
        onThemeChange(next)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            accentRow
            modeAndSkin
        }
        .padding(EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14))
        .background(t.surface)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(t.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .font(theme.fontFamily.map { .custom($0, size: 15, relativeTo: .body) } ?? hostFont ?? .body)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Theme picker")
    }

    // Accent: preset swatches + a custom color well (ColorPicker where available).
    private var accentRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            label("Accent")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 8)], spacing: 8) {
                ForEach(VedikaTheme.presets, id: \.self) { hex in
                    let selected = theme.seed.lowercased() == hex.lowercased()
                    Button { commit { $0.seed = hex } } label: {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(VedikaRoles.color(hex))
                            .frame(width: 26, height: 26)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(t.text, lineWidth: selected ? 2 : 0)
                            )
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .buttonStyle(.plain)
                    .accessibilityLabel("accent \(hex)")
                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                }
                customWell
            }
        }
    }

    // Custom color well — ColorPicker on platforms that ship it; gracefully omitted on watchOS.
    @ViewBuilder private var customWell: some View {
        #if os(iOS) || os(macOS)
        if #available(iOS 15, macOS 12, *) {
            ColorPicker("Custom accent", selection: Binding(
                get: { VedikaRoles.color(theme.seed) },
                set: { newColor in commit { $0.seed = hexFromColor(newColor) } }
            ), supportsOpacity: false)
            .labelsHidden()
            .frame(minWidth: 44, minHeight: 44)
            .accessibilityLabel("custom accent color")
        }
        #endif
    }

    // Side by side where both fit on one line, one under the other where they do not (a phone, large text, a wide host font).
    @ViewBuilder private var modeAndSkin: some View {
        let stacked = VStack(alignment: .leading, spacing: 14) { modeGroup; skinGroup }
        if #available(iOS 16, macOS 13, watchOS 9, *) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 18) { modeGroup; skinGroup }
                stacked
            }
        } else {
            stacked
        }
    }

    // Mode: light / dark segmented toggle.
    private var modeGroup: some View {
        VStack(alignment: .leading, spacing: 8) {
            label("Mode")
            segmented(options: ["light", "dark"], selection: theme.mode) { m in
                commit { $0.mode = m }
            }
        }
    }

    // Skin: gond / minimal segmented toggle.
    private var skinGroup: some View {
        VStack(alignment: .leading, spacing: 8) {
            label("Skin")
            segmented(options: VedikaTheme.skins, selection: theme.skin) { s in
                commit { $0.skin = s }
            }
        }
    }

    // MARK: small building blocks

    private func label(_ s: String) -> some View {
        Text(s.uppercased())
            .font(theme.fontFamily.map { .custom($0, size: 11, relativeTo: .caption) } ?? hostFont ?? .body)
            .fontWeight(.bold)
            .kerning(0.8)
            .foregroundColor(t.textFaint)
    }

    // A pill segmented control mirroring web .seg — selected pill on accentSoft.
    private func segmented(options: [String], selection: String, onPick: @escaping (String) -> Void) -> some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { opt in
                let on = selection == opt
                Button { onPick(opt) } label: {
                    Text(opt.capitalized)
                        .font(theme.fontFamily.map { .custom($0, size: 12, relativeTo: .caption) } ?? hostFont ?? .body)
                        .fontWeight(.bold)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .foregroundColor(on ? t.onAccentSoft : t.textMuted)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(on ? t.accentSoft : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }
                .frame(minHeight: 44)
                .buttonStyle(.plain)
                .accessibilityLabel("\(opt)")
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .padding(3)
        .background(t.surface2)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Color <-> hex (for the custom well; pure, uses the shared Derive helpers)

/// Best-effort `Color` -> "#rrggbb". Resolves through the platform's RGB color space.
@available(iOS 15, macOS 12, watchOS 8, *)
func hexFromColor(_ color: Color) -> String {
    #if canImport(UIKit)
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
    return rgbHex(r, g, b)
    #elseif canImport(AppKit)
    let ns = NSColor(color).usingColorSpace(.sRGB) ?? NSColor(color)
    return rgbHex(ns.redComponent, ns.greenComponent, ns.blueComponent)
    #else
    return "#d97706"
    #endif
}

private func rgbHex(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> String {
    func h(_ v: CGFloat) -> String { String(format: "%02x", Int((max(0, min(1, v)) * 255).rounded())) }
    return "#\(h(r))\(h(g))\(h(b))"
}
#endif

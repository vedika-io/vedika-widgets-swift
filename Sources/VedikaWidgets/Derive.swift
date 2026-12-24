// Derive.swift — turns a theme into the colour of every role (Foundation only).
// Byte-for-byte identical to the web widgets' JS engine, with a WCAG auto-contrast guard. Powers
// end-user live recolor.
import Foundation

private func clampD(_ n: Double, _ lo: Double, _ hi: Double) -> Double { n < lo ? lo : (n > hi ? hi : n) }

public func hexToRgb(_ hex: String) -> [Int] {
    var h = hex.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
    if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
    let n = Int(h, radix: 16) ?? 0
    return [(n >> 16) & 255, (n >> 8) & 255, n & 255]
}

func rgbToHex(_ rgb: [Double]) -> String {
    func h(_ v: Double) -> String { String(format: "%02x", Int(clampD(v.rounded(), 0, 255))) }
    return "#\(h(rgb[0]))\(h(rgb[1]))\(h(rgb[2]))"
}

public func luminance(_ hex: String) -> Double {
    let rgb = hexToRgb(hex)
    func lin(_ c: Int) -> Double { let cc = Double(c) / 255; return cc <= 0.03928 ? cc / 12.92 : pow((cc + 0.055) / 1.055, 2.4) }
    return 0.2126 * lin(rgb[0]) + 0.7152 * lin(rgb[1]) + 0.0722 * lin(rgb[2])
}

public func contrast(_ a: String, _ b: String) -> Double {
    let la = luminance(a), lb = luminance(b)
    return (Swift.max(la, lb) + 0.05) / (Swift.min(la, lb) + 0.05)
}

// JS `%` is truncated remainder — Swift truncatingRemainder matches it.
private func rgbToHsl(_ rgb: [Int]) -> [Double] {
    let r = Double(rgb[0]) / 255, g = Double(rgb[1]) / 255, b = Double(rgb[2]) / 255
    let maxv = Swift.max(r, Swift.max(g, b)), minv = Swift.min(r, Swift.min(g, b))
    let d = maxv - minv
    let l = (maxv + minv) / 2
    let s = d == 0 ? 0.0 : d / (1 - abs(2 * l - 1))
    var h = 0.0
    if d != 0 {
        if maxv == r { h = ((g - b) / d).truncatingRemainder(dividingBy: 6) }
        else if maxv == g { h = (b - r) / d + 2 }
        else { h = (r - g) / d + 4 }
        h *= 60; if h < 0 { h += 360 }
    }
    return [h, s, l]
}

private func hslToHex(_ h: Double, _ s: Double, _ l: Double) -> String {
    let c = (1 - abs(2 * l - 1)) * s
    let x = c * (1 - abs((h / 60).truncatingRemainder(dividingBy: 2) - 1))
    let m = l - c / 2
    var r = 0.0, g = 0.0, b = 0.0
    if h < 60 { r = c; g = x } else if h < 120 { r = x; g = c } else if h < 180 { g = c; b = x }
    else if h < 240 { g = x; b = c } else if h < 300 { r = x; b = c } else { r = c; b = x }
    return rgbToHex([(r + m) * 255, (g + m) * 255, (b + m) * 255])
}

func withLightness(_ hex: String, _ l: Double) -> String {
    let hsl = rgbToHsl(hexToRgb(hex)); return hslToHex(hsl[0], hsl[1], clampD(l, 0, 1))
}

func mix(_ a: String, _ b: String, _ t: Double) -> String {
    let A = hexToRgb(a), B = hexToRgb(b)
    return rgbToHex([Double(A[0]) + (Double(B[0]) - Double(A[0])) * t,
                     Double(A[1]) + (Double(B[1]) - Double(A[1])) * t,
                     Double(A[2]) + (Double(B[2]) - Double(A[2])) * t])
}

public func legibleOn(_ bg: String, _ desired: String?, _ target: Double = 4.5) -> String {
    if let d = desired, contrast(d, bg) >= target { return d }
    if let d = desired {
        let bgL = luminance(bg)
        let hsl = rgbToHsl(hexToRgb(d))
        for step in 0...20 {
            let dir = bgL > 0.4 ? -1.0 : 1.0
            let cand = hslToHex(hsl[0], hsl[1], clampD(hsl[2] + dir * Double(step) * 0.05, 0.02, 0.98))
            if contrast(cand, bg) >= target { return cand }
        }
    }
    return contrast("#ffffff", bg) >= contrast("#111111", bg) ? "#ffffff" : "#111111"
}

/// derive(theme) -> the FULL semantic role map, identical to the JS engine.
///
/// Returns `[String: Any]` (widened from the old string-only map) because the role
/// set the JS engine emits is NOT all hex strings: `chart` is an array of 8 series
/// hexes, `radius` is a number, and `density`/`skin` are token strings. Every color
/// role is still a hex string; only `chart`/`radius`/`density`/`skin` are non-string.
/// `roleHex(roles, key)` is the convenience accessor for the color roles.
public func derive(_ input: [String: Any]) -> [String: Any] {
    let seed = (input["seed"] as? String) ?? "#7c5cf0"
    let seed2 = (input["seed2"] as? String) ?? seed
    let dark = (input["mode"] as? String) == "dark"
    let neutralHue = (input["neutral"] as? String) ?? seed

    let bg = dark ? withLightness(mix("#0c0a14", neutralHue, 0.10), 0.07) : withLightness(mix("#ffffff", neutralHue, 0.04), 0.985)
    let surface = dark ? withLightness(mix("#13111d", neutralHue, 0.12), 0.12) : withLightness(mix("#ffffff", neutralHue, 0.06), 0.965)
    let surface2 = dark ? withLightness(mix("#1b1828", neutralHue, 0.14), 0.17) : withLightness(mix("#ffffff", neutralHue, 0.10), 0.93)
    let border = dark ? withLightness(neutralHue, 0.30) : withLightness(neutralHue, 0.86)
    let divider = dark ? withLightness(neutralHue, 0.22) : withLightness(neutralHue, 0.91)

    let text = legibleOn(surface, dark ? "#f4f2fb" : "#1a1830", 7)
    let textMuted = legibleOn(surface, dark ? "#b9b4cf" : "#6b6880", 4.5)
    let textFaint = legibleOn(surface, dark ? "#857f9e" : "#9a97b0", 3)

    let accent = seed
    let accentText = legibleOn(accent, "#ffffff", 4.5)
    let accentSoft = dark ? withLightness(accent, 0.20) : withLightness(accent, 0.92)
    let onAccentSoft = legibleOn(accentSoft, accent, 4.5)
    let accentBorder = withLightness(accent, dark ? 0.40 : 0.70)

    func sem(_ base: String) -> [String: String] {
        let soft = dark ? withLightness(base, 0.18) : withLightness(base, 0.93)
        return ["fill": base, "on": legibleOn(base, "#ffffff", 4.5), "soft": soft,
                "onSoft": legibleOn(soft, withLightness(base, dark ? 0.7 : 0.35), 4.5)]
    }
    let good = sem("#2e9e5b"), warn = sem("#c98a1e"), bad = sem("#c0413b"), info = sem(seed2)

    // chart series — distinct, legible on surface, brand-anchored (mirrors JS `series`).
    let series = [accent, seed2, "#2e9e5b", "#c98a1e", "#c0413b", "#3a8dde", "#9b59b6", "#16a085"]
        .map { legibleOn(surface, $0, 3) }

    var roles: [String: Any] = [
        "bg": bg, "surface": surface, "surface2": surface2, "border": border, "divider": divider,
        "overlay": dark ? "rgba(0,0,0,.55)" : "rgba(20,18,40,.45)",
        "text": text, "textMuted": textMuted, "textFaint": textFaint, "textInverse": legibleOn(text, bg, 4.5),
        "accent": accent, "accentText": accentText, "accentSoft": accentSoft, "onAccentSoft": onAccentSoft, "accentBorder": accentBorder,
        "link": legibleOn(surface, accent, 4.5), "focusRing": withLightness(accent, dark ? 0.55 : 0.55),
        "success": good["fill"]!, "onSuccess": good["on"]!, "successSoft": good["soft"]!, "onSuccessSoft": good["onSoft"]!,
        "warning": warn["fill"]!, "onWarning": warn["on"]!, "warningSoft": warn["soft"]!, "onWarningSoft": warn["onSoft"]!,
        "danger": bad["fill"]!, "onDanger": bad["on"]!, "dangerSoft": bad["soft"]!, "onDangerSoft": bad["onSoft"]!,
        "info": info["fill"]!, "onInfo": info["on"]!, "infoSoft": info["soft"]!, "onInfoSoft": info["onSoft"]!,
        "skeleton": dark ? withLightness(neutralHue, 0.18) : withLightness(neutralHue, 0.90),
        "chart": series,
        // shape/feel tokens (carried through, platform maps to its primitives)
        "radius": (input["radius"] as? Int) ?? 14,
        "density": (input["density"] as? String) ?? "comfortable",
        "skin": (input["skin"] as? String) ?? "gond",
    ]
    // explicit per-role overrides win last (advanced customers)
    if let ov = input["overrides"] as? [String: Any] { ov.forEach { roles[$0] = $1 } }
    return roles
}

/// Convenience accessor for the hex color roles in a derived map. Non-color roles
/// (`chart`/`radius`/`density`/`skin`) are read directly off the `[String: Any]`.
public func roleHex(_ roles: [String: Any], _ key: String) -> String? {
    roles[key] as? String
}

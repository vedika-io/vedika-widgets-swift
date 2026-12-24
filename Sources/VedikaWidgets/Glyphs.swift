// Glyphs.swift — the same glyph map in every kit (pure strings, Foundation-free).
//
// Unicode astrological glyphs are the visual shorthand the whole domain runs on —
// the cheapest, highest-recognition aesthetic upgrade. Pure strings, so every
// platform (web/Dart/Swift/Kotlin/TS) uses the SAME map with zero asset pipeline.
import Foundation

public let SIGN_GLYPHS: [String: String] = [
    "aries": "♈", "taurus": "♉", "gemini": "♊", "cancer": "♋", "leo": "♌", "virgo": "♍",
    "libra": "♎", "scorpio": "♏", "sagittarius": "♐", "capricorn": "♑", "aquarius": "♒", "pisces": "♓",
]
public let PLANET_GLYPHS: [String: String] = [
    "sun": "☉", "moon": "☽", "mercury": "☿", "venus": "♀", "mars": "♂", "jupiter": "♃", "saturn": "♄",
    "rahu": "☊", "ketu": "☋", "uranus": "♅", "neptune": "♆", "pluto": "♇", "ascendant": "↑", "lagna": "↑",
]
// timing/quality marks (auspicious vs not) — used on choghadiya / muhurta bands
public let QUALITY_GLYPHS: [String: String] = [
    "excellent": "✦", "good": "◆", "auspicious": "✦", "neutral": "◦", "average": "◦", "bad": "✕", "inauspicious": "✕",
]

private func norm(_ s: String?) -> String { (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

public func signGlyph(_ name: String?) -> String { SIGN_GLYPHS[norm(name)] ?? "" }
public func planetGlyph(_ name: String?) -> String { PLANET_GLYPHS[norm(name)] ?? "" }
public func qualityGlyph(_ name: String?) -> String { QUALITY_GLYPHS[norm(name)] ?? "" }

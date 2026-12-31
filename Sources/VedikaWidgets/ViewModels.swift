// ViewModels.swift — Swift port of the kits' shared JavaScript core ("core" below).
// Same primitives, registry, and adapters (raw API json -> view-model). Every adapter is
// a line-for-line port of core, including JavaScript's `??`, `||`, `String()`,
// `Number()`, `parseFloat` and `Math.round` rules, so both produce the same view-model
// for the same response.
import Foundation

public struct LabelValue { public let label: String; public let value: String; public let hint: String?
    public init(_ label: String, _ value: String, hint: String? = nil) { self.label = label; self.value = value; self.hint = hint } }
public struct VWSection { public let label: String; public let text: String
    public init(_ label: String, _ text: String) { self.label = label; self.text = text } }

public struct CardVM { public let title: String; public let subtitle: String?; public let badges: [LabelValue]; public let body: String?; public let sections: [VWSection] }
public struct ListVM { public let title: String; public let subtitle: String?; public let items: [LabelValue] }
public struct TimingBand { public let label: String; public let range: String; public let quality: String?; public let active: Bool }
public struct TimingVM { public let title: String; public let subtitle: String?; public let bands: [TimingBand] }
public struct GridVM { public let title: String; public let items: [LabelValue] }
// score = the compatibility/scorecard primitive: a 0-100 ring + optional label + factor bars.
// Mirrors core's `score` schema: { title, score, label?, factors?:[{label,score}] }.
// Core omits `factors` when there are none; here that is an empty array.
public struct ScoreFactor { public let label: String; public let score: Double
    public init(_ label: String, _ score: Double) { self.label = label; self.score = score } }
public struct ScoreVM {
    public let title: String; public let score: Double; public let label: String?; public let factors: [ScoreFactor]
    public init(title: String, score: Double, label: String? = nil, factors: [ScoreFactor] = []) {
        self.title = title; self.score = score; self.label = label; self.factors = factors
    }
}
public struct TarotCard { public let position: String?; public let name: String; public let reversed: Bool; public let meaning: String? }
public struct CardsVM { public let title: String; public let cards: [TarotCard] }
public struct Planet { public let name: String; public let sign: String; public let degree: Double?; public let house: Int? }
/// chart = the birth-chart primitive. `subtitle` carries production's precision note (a
/// date without a birth time is cast for 12:00 local), shown under the title.
public struct ChartVM { public let title: String; public let subtitle: String?; public let ascendant: String?; public let planets: [Planet] }
// glance = the watch/complication primitive: ONE datum, big, glanceable, optional tone + stale marker.
// tone: "good" | "bad" | "neutral". Core adapters never set `stale`; false here means absent.
public struct GlanceVM {
    public let title: String; public let glyph: String?; public let value: String
    public let sub: String?; public let footnote: String?; public let tone: String?; public let stale: Bool
    public init(title: String, glyph: String? = nil, value: String, sub: String? = nil, footnote: String? = nil, tone: String? = nil, stale: Bool = false) {
        self.title = title; self.glyph = glyph; self.value = value; self.sub = sub; self.footnote = footnote; self.tone = tone; self.stale = stale
    }
}

public struct Endpoint { public let method: String; public let sandboxPath: String; public let prodPath: String
    public init(_ method: String, _ sandboxPath: String, _ prodPath: String) { self.method = method; self.sandboxPath = sandboxPath; self.prodPath = prodPath } }

/// One required request field: a key, or a list of alternative keys (any one is enough).
public enum InputRequirement: Equatable, ExpressibleByStringLiteral, ExpressibleByArrayLiteral {
    case key(String)
    case anyOf([String])
    public init(stringLiteral value: String) { self = .key(value) }
    public init(arrayLiteral elements: String...) { self = .anyOf(elements) }
    /// The keys that satisfy this requirement.
    public var keys: [String] {
        switch self { case .key(let k): return [k]; case .anyOf(let ks): return ks }
    }
    /// How a missing requirement is named: the key, or the alternatives joined with " or ".
    public var label: String {
        switch self { case .key(let k): return k; case .anyOf(let ks): return ks.joined(separator: " or ") }
    }
}

public struct WidgetSpec {
    public let title: String; public let primitive: String; public let endpoint: Endpoint
    public let status: String; public let pathParams: [String]
    /// Fields the request needs (JSON body for POST widgets, query parameters for GET).
    public let requiredInput: [InputRequirement]
    /// Birth details the request needs, as keys of nested objects; `""` is the input
    /// itself (birth-chart), and compatibility names its two people: `["male", "female"]`.
    /// Each one needs a date-time, a latitude, a longitude and a time zone — see `birthKeys`.
    public let requiredBirth: [String]
    /// The widget answers for "now": with coordinates but no date-time, the request
    /// carries the current instant rather than letting production stamp one (`requestInput`).
    public let anchorNow: Bool
    /// A request input that satisfies `requiredInput` / `requiredBirth`, for galleries and docs.
    public let inputExample: [String: Any]?
    public let adapt: (([String: Any]) -> Any)?

    init(title: String, primitive: String, endpoint: Endpoint, status: String, pathParams: [String] = [],
         requiredInput: [InputRequirement] = [], requiredBirth: [String] = [], anchorNow: Bool = false,
         inputExample: [String: Any]? = nil, adapt: (([String: Any]) -> Any)?) {
        self.title = title; self.primitive = primitive; self.endpoint = endpoint; self.status = status
        self.pathParams = pathParams; self.requiredInput = requiredInput; self.requiredBirth = requiredBirth
        self.anchorNow = anchorNow; self.inputExample = inputExample; self.adapt = adapt
    }
}

// MARK: - JavaScript value semantics
//
// Core is JavaScript. These helpers reproduce the few JS rules the adapters rely on, so
// a JSON `true` is never read as the number 1 (Foundation bridges it either way) and a
// number is stringified the way `String(n)` does it ("33", not "33.0").

enum JSValue {
    case undefined, null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([Any])
    case object([String: Any])
    case other(Any)
}

private protocol AnyOptional { var wrappedAny: Any? { get } }
extension Optional: AnyOptional {
    fileprivate var wrappedAny: Any? { map { $0 as Any } }
}

func isCFBoolean(_ n: NSNumber) -> Bool {
    #if canImport(Darwin)
    return CFGetTypeID(n) == CFBooleanGetTypeID()
    #else
    return String(cString: n.objCType) == "c"
    #endif
}

private func integerAsDouble<T: BinaryInteger>(_ x: T) -> Double { Double(x) }
private func floatAsDouble<T: BinaryFloatingPoint>(_ x: T) -> Double { Double(x) }

func js(_ raw: Any?) -> JSValue {
    guard let raw = raw else { return .undefined }
    if let opt = raw as? AnyOptional { return js(opt.wrappedAny) }
    if raw is NSNull { return .null }
    if let s = raw as? String { return .string(s) }
    if type(of: raw) == Bool.self, let b = raw as? Bool { return .bool(b) }
    if let n = raw as? NSNumber { return isCFBoolean(n) ? .bool(n.boolValue) : .number(n.doubleValue) }
    if let i = raw as? any BinaryInteger { return .number(integerAsDouble(i)) }
    if let f = raw as? any BinaryFloatingPoint { return .number(floatAsDouble(f)) }
    if let o = raw as? [String: Any] { return .object(o) }
    if let a = raw as? [Any] { return .array(a) }
    return .other(raw)
}

func nullish(_ v: Any?) -> Bool {
    switch js(v) { case .undefined, .null: return true; default: return false }
}

func truthy(_ v: Any?) -> Bool {
    switch js(v) {
    case .undefined, .null: return false
    case .bool(let b): return b
    case .number(let d): return d != 0 && !d.isNaN
    case .string(let s): return !s.isEmpty
    case .array, .object, .other: return true
    }
}

/// `v && typeof v === 'object'`
func isObj(_ v: Any?) -> Bool {
    switch js(v) { case .array, .object, .other: return true; default: return false }
}

/// `v && typeof v === 'object' && !Array.isArray(v) ? v : {}` — anything that does not
/// carry named keys (a string, a number, an array) reads as an empty object.
func asObject(_ v: Any?) -> [String: Any] {
    if case .object(let o) = js(v) { return o }
    return [:]
}

/// JS `a ?? b`
func jsNullishOr(_ a: Any?, _ b: @autoclosure () -> Any?) -> Any? { nullish(a) ? b() : a }
/// JS `a || b`
func jsOr(_ a: Any?, _ b: @autoclosure () -> Any?) -> Any? { truthy(a) ? a : b() }
/// JS `a && b`
func jsAnd(_ a: Any?, _ b: @autoclosure () -> Any?) -> Any? { truthy(a) ? b() : a }

/// JS `v.key` (only plain objects carry the named keys the adapters read).
func prop(_ v: Any?, _ key: String) -> Any? {
    if case .object(let o) = js(v) { return o[key] }
    return nil
}

/// The elements of a JS array (anything else reads as empty).
func jsArray(_ v: Any?) -> [Any?] {
    if case .array(let a) = js(v) { return a.map { $0 as Any? } }
    return []
}

/// `[...v]` for an array or a string (a string spreads into its code points).
func jsSpread(_ v: Any?) -> [Any?] {
    switch js(v) {
    case .array(let a): return a.map { $0 as Any? }
    case .string(let s): return s.unicodeScalars.map { String($0) as Any? }
    default: return []
    }
}

private func isArrayIndex(_ k: String) -> Bool {
    guard let n = UInt32(k), n < UInt32.max else { return false }
    return String(n) == k
}

/// `Object.keys(v).map((k) => [k, v[k]])`. Integer-like keys come first in ascending
/// order, as in JS. JSONSerialization does not keep the document order of the other
/// keys, so they are sorted; that matches core whenever the API emits them in order.
func jsEntries(_ v: Any?) -> [(String, Any?)] {
    switch js(v) {
    case .object(let o):
        let keys = o.keys.sorted { a, b in
            switch (isArrayIndex(a), isArrayIndex(b)) {
            case (true, true): return UInt32(a)! < UInt32(b)!
            case (true, false): return true
            case (false, true): return false
            case (false, false): return a < b
            }
        }
        return keys.map { ($0, o[$0]) }
    case .array(let a):
        return a.enumerated().map { (String($0.offset), $0.element as Any?) }
    case .string(let s):
        return s.utf16.enumerated().map { (String($0.offset), String(decoding: [$0.element], as: UTF16.self) as Any?) }
    default:
        return []
    }
}

/// `Number.prototype.toString()` for a double.
func jsNumberString(_ d: Double) -> String {
    if d.isNaN { return "NaN" }
    if d.isInfinite { return d < 0 ? "-Infinity" : "Infinity" }
    if d == 0 { return "0" }
    let negative = d < 0
    var text = (negative ? -d : d).description // shortest round-trip digits
    var exponent = 0
    if let e = text.firstIndex(where: { $0 == "e" || $0 == "E" }) {
        exponent = Int(text[text.index(after: e)...]) ?? 0
        text = String(text[..<e])
    }
    let parts = text.split(separator: ".", omittingEmptySubsequences: false)
    let whole = String(parts[0])
    var digits = whole + (parts.count > 1 ? String(parts[1]) : "")
    var n = whole.count + exponent
    while digits.first == "0" { digits.removeFirst(); n -= 1 }
    while digits.last == "0" { digits.removeLast() }
    if digits.isEmpty { return "0" }
    let k = digits.count
    var out: String
    if k <= n && n <= 21 {
        out = digits + String(repeating: "0", count: n - k)
    } else if 0 < n && n <= 21 {
        let i = digits.index(digits.startIndex, offsetBy: n)
        out = String(digits[..<i]) + "." + String(digits[i...])
    } else if -6 < n && n <= 0 {
        out = "0." + String(repeating: "0", count: -n) + digits
    } else {
        let e = n - 1
        let sign = e >= 0 ? "+" : "-"
        out = k == 1 ? digits : String(digits.prefix(1)) + "." + String(digits.dropFirst())
        out += "e" + sign + String(abs(e))
    }
    return negative ? "-" + out : out
}

/// JS `String(v)`
func jsString(_ v: Any?) -> String {
    switch js(v) {
    case .undefined: return "undefined"
    case .null: return "null"
    case .bool(let b): return b ? "true" : "false"
    case .number(let d): return jsNumberString(d)
    case .string(let s): return s
    case .array(let a): return a.map { nullish($0) ? "" : jsString($0) }.joined(separator: ",")
    case .object: return "[object Object]"
    case .other(let o): return String(describing: o)
    }
}

/// JavaScript white space — `WhiteSpace` + `LineTerminator`, what `trim()`, `Number()`
/// and `parseFloat()` skip. Foundation's `whitespacesAndNewlines` is not the same set:
/// it carries U+0085 and U+200B, which JavaScript does not skip.
private let jsWhitespace: CharacterSet = {
    var set = CharacterSet()
    set.insert(charactersIn: "\u{09}\u{0A}\u{0B}\u{0C}\u{0D}\u{20}\u{A0}\u{1680}")
    set.insert(charactersIn: Unicode.Scalar(0x2000)!...Unicode.Scalar(0x200A)!)
    set.insert(charactersIn: "\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}\u{FEFF}")
    return set
}()

/// JS `String.prototype.trim()`
func jsTrim(_ s: String) -> String { s.trimmingCharacters(in: jsWhitespace) }

private func jsStringToNumber(_ s: String) -> Double {
    let t = s.trimmingCharacters(in: jsWhitespace)
    if t.isEmpty { return 0 }
    if t == "Infinity" || t == "+Infinity" { return .infinity }
    if t == "-Infinity" { return -.infinity }
    for (prefix, radix) in [("0x", 16), ("0o", 8), ("0b", 2)] where t.lowercased().hasPrefix(prefix) {
        let body = t.dropFirst(2)
        guard !body.isEmpty, body.allSatisfy({ $0.isASCII && $0.isHexDigit }), let v = UInt64(body, radix: radix) else { return .nan }
        return Double(v)
    }
    guard t.range(of: #"^[+-]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][+-]?[0-9]+)?$"#, options: .regularExpression) != nil else { return .nan }
    return Double(t) ?? .nan
}

/// JS `Number(v)`
func jsNumber(_ v: Any?) -> Double {
    switch js(v) {
    case .undefined: return .nan
    case .null: return 0
    case .bool(let b): return b ? 1 : 0
    case .number(let d): return d
    case .string(let s): return jsStringToNumber(s)
    case .array: return jsStringToNumber(jsString(v))
    case .object, .other: return .nan
    }
}

/// JS `parseFloat(s)`: the longest decimal prefix after leading white space.
func jsParseFloat(_ s: String) -> Double {
    let t = String(String.UnicodeScalarView(s.unicodeScalars.drop(while: { jsWhitespace.contains($0) })))
    guard let r = t.range(of: #"^[+-]?(Infinity|([0-9]+\.?[0-9]*|\.[0-9]+)([eE][+-]?[0-9]+)?)"#, options: .regularExpression) else { return .nan }
    let literal = String(t[r])
    if literal.hasSuffix("Infinity") { return literal.hasPrefix("-") ? -.infinity : .infinity }
    return Double(literal) ?? .nan
}

/// JS `Math.round(x)`: halves round toward +Infinity.
func jsRound(_ x: Double) -> Double {
    guard x.isFinite else { return x }
    let floor = x.rounded(.down)
    let r = x - floor >= 0.5 ? floor + 1 : floor
    return r == 0 ? 0 : r
}

/// `v == null || v === '' ? undefined : String(v)`
func str(_ v: Any?) -> String? {
    switch js(v) {
    case .undefined, .null: return nil
    case .string(let s): return s.isEmpty ? nil : s
    default: return jsString(v)
    }
}

/// `s ? String(s).charAt(0).toUpperCase() + String(s).slice(1) : ''`
private func cap(_ v: Any?) -> String {
    guard truthy(v) else { return "" }
    let s = jsString(v)
    guard let first = s.unicodeScalars.first else { return "" }
    if UTF16.width(first) != 1 { return s } // charAt(0) is half of a surrogate pair
    return String(first).uppercased() + String(String.UnicodeScalarView(s.unicodeScalars.dropFirst()))
}

/// `v && typeof v === 'object' ? v.name : v`
private func nameOf(_ v: Any?) -> Any? { isObj(v) ? prop(v, "name") : v }

// MARK: - time helpers

private func isoFormatter(_ options: ISO8601DateFormatter.Options, timeZone: TimeZone? = nil) -> ISO8601DateFormatter {
    let f = ISO8601DateFormatter()
    f.formatOptions = options
    if let tz = timeZone { f.timeZone = tz }
    return f
}
private let isoFractional = isoFormatter([.withInternetDateTime, .withFractionalSeconds])
private let isoPlain = isoFormatter([.withInternetDateTime])
private let instantShape = try! NSRegularExpression(
    pattern: #"^([0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2})(:[0-9]{2}(?:\.[0-9]+)?)?(Z|[+-][0-9]{2}:?[0-9]{2})?\z"#)
private let offsetClock = try! NSRegularExpression(
    pattern: #"T([0-9]{2}:[0-9]{2})(?::[0-9]{2}(?:\.[0-9]+)?)?[+-][0-9]{2}:?[0-9]{2}\z"#)

private func group(_ m: NSTextCheckingResult, _ i: Int, in s: NSString) -> String? {
    let r = m.range(at: i)
    return r.location == NSNotFound ? nil : s.substring(with: r)
}

private let wallClockOptions: ISO8601DateFormatter.Options = [.withFullDate, .withTime, .withColonSeparatorInTime]
private let wallClockFractional = isoFormatter(wallClockOptions.union(.withFractionalSeconds), timeZone: TimeZone(identifier: "UTC")!)
private let wallClockPlain = isoFormatter(wallClockOptions, timeZone: TimeZone(identifier: "UTC")!)

/// The instant of a wall-clock time in `zone`, chosen as ECMAScript does. `wall` is the
/// wall clock read as if it were UTC. When the clocks go back and the time happens twice,
/// the earlier instant wins; when the clocks go forward and the time never happens, it is
/// read with the offset in effect before the change.
func localInstant(wall: TimeInterval, in zone: TimeZone) -> TimeInterval {
    func offset(at t: TimeInterval) -> Int { zone.secondsFromGMT(for: Date(timeIntervalSince1970: t)) }
    // Offsets are under a day, so every offset that can apply to this wall time is in effect
    // at one of these three points.
    var offsets: [Int] = []
    for probe in [wall - 86_400, wall, wall + 86_400] where !offsets.contains(offset(at: probe)) {
        offsets.append(offset(at: probe))
    }
    let matches = offsets.compactMap { o -> TimeInterval? in
        let t = wall - TimeInterval(o)
        return offset(at: t) == o ? t : nil
    }
    if let earliest = matches.min() { return earliest }
    return wall - TimeInterval(offset(at: wall - 86_400))
}

/// `Date.parse(s)` for the ISO 8601 date-times the API emits. A missing seconds field
/// reads as :00, and a date-time without an offset is wall-clock time in `zone` (the
/// device zone), as in JavaScript.
func parseInstant(_ raw: String, in zone: TimeZone = .current) -> Date? {
    let s = raw.uppercased() // V8 also accepts a lower-case 't' / 'z'
    let ns = s as NSString
    guard let m = instantShape.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)),
          let head = group(m, 1, in: ns) else { return nil }
    let text = head + (group(m, 2, in: ns) ?? ":00")
    let parsed: Date?
    if let offset = group(m, 3, in: ns) {
        // V8 rejects an offset past +23:59 (Foundation reads "+24:00" as a day)
        if offset != "Z" {
            let digits = offset.unicodeScalars.filter { ("0"..."9").contains($0) }.map { Int($0.value) - 48 }
            if digits[0] * 10 + digits[1] > 23 || digits[2] * 10 + digits[3] > 59 { return nil }
        }
        parsed = isoFractional.date(from: text + offset) ?? isoPlain.date(from: text + offset)
    } else {
        parsed = (wallClockFractional.date(from: text) ?? wallClockPlain.date(from: text)).map {
            Date(timeIntervalSince1970: localInstant(wall: $0.timeIntervalSince1970, in: zone))
        }
    }
    // Date.parse yields whole milliseconds; keep instants on that grid so they compare exactly.
    return parsed.map { Date(timeIntervalSince1970: ($0.timeIntervalSince1970 * 1000).rounded() / 1000) }
}

/// HH:mm on the device clock.
func deviceHHMM(_ date: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = TimeZone.current
    f.dateFormat = "HH:mm"
    return f.string(from: date)
}

private func inBand(_ now: String, _ start: String, _ end: String) -> Bool {
    start <= end ? (now >= start && now < end) : (now >= start || now < end)
}

func isInstant(_ v: Any?) -> Bool {
    let s = jsString(v)
    return s.range(of: "T[0-9]{2}:[0-9]{2}", options: .regularExpression) != nil && parseInstant(s) != nil
}

private let wholeOffset = try! NSRegularExpression(pattern: #"^([+-])([0-9]{2}):?([0-9]{2})\z"#)
private let trailingOffset = try! NSRegularExpression(pattern: #"([+-])([0-9]{2}):?([0-9]{2})\z"#)

/// The UTC offset, in minutes, that an ISO string or a '±HH:MM' timezone carries: the whole
/// string as ±HH[:]MM, or a date-time (it has THH:MM) that ends with ±HH[:]MM.
func offsetMinutes(_ v: Any?) -> Int? {
    let s = nullish(v) ? "" : jsString(v)
    let ns = s as NSString
    let all = NSRange(location: 0, length: ns.length)
    var m = wholeOffset.firstMatch(in: s, range: all)
    if m == nil, s.range(of: "T[0-9]{2}:[0-9]{2}", options: .regularExpression) != nil {
        m = trailingOffset.firstMatch(in: s, range: all)
    }
    guard let match = m, let sign = group(match, 1, in: ns), let hh = group(match, 2, in: ns).flatMap({ Int($0) }),
          let mm = group(match, 3, in: ns).flatMap({ Int($0) }) else { return nil }
    return (sign == "-" ? -1 : 1) * (hh * 60 + mm)
}

/// Milliseconds since the epoch of an instant, as `Date.parse` gives them.
func epochMillis(_ date: Date) -> Double { (date.timeIntervalSince1970 * 1000).rounded() }

/// HH:MM of the instant `ms` on a clock `offset` minutes from UTC.
func zoneHHMM(_ ms: Double, _ offset: Int) -> String {
    let minutes = Int((ms / 60000).rounded(.down)) + offset
    let ofDay = ((minutes % 1440) + 1440) % 1440
    return String(format: "%02d:%02d", ofDay / 60, ofDay % 60)
}

/// An API time value as HH:MM. 'HH:MM[:SS]' passes through; an ISO string with an
/// explicit offset shows the wall clock at that place; a UTC instant ('...Z') is shown
/// in device time.
func clockOf(_ v: Any?) -> String? {
    if nullish(v) { return nil }
    if case .string(let raw) = js(v), raw.isEmpty { return nil }
    let s = jsString(v)
    if s.range(of: "^[0-9]{2}:[0-9]{2}", options: .regularExpression) != nil {
        return String(String.UnicodeScalarView(s.unicodeScalars.prefix(5)))
    }
    let ns = s as NSString
    if let m = offsetClock.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) { return group(m, 1, in: ns) }
    guard isInstant(s), let date = parseInstant(s) else { return nil }
    return deviceHHMM(date)
}

/// Is `now` inside [start, end)? Instants compare exactly; plain HH:MM compares on the device clock.
func activeNow(_ start: Any?, _ end: Any?, now: Date = Date()) -> Bool {
    if isInstant(start) && isInstant(end), let a = parseInstant(jsString(start)), let b = parseInstant(jsString(end)) {
        return now >= a && now < b
    }
    guard let a = clockOf(start), let b = clockOf(end) else { return false }
    return inBand(deviceHHMM(now), a, b)
}

// MARK: - required input

/// Birth details and the other names the API accepts for them, in
/// core's order: the first key present wins.
public let birthKeys: [String: [String]] = [
    "datetime": ["datetime", "dateTime", "date", "dateOfBirth", "date_of_birth", "dob", "birth_date", "birthDate"],
    "latitude": ["latitude", "lat"],
    "longitude": ["longitude", "lon", "lng", "long"],
    "timezone": ["timezone", "tz"],
]

/// A key counts as supplied unless it is missing, null or an empty string.
private func present(_ obj: [String: Any], _ key: String) -> Bool {
    switch js(obj[key]) {
    case .undefined, .null: return false
    case .string(let s): return !s.isEmpty
    default: return true
    }
}

private let offsetAtEnd = try! NSRegularExpression(
    pattern: #"[T ][0-9]{2}:[0-9]{2}(?::[0-9]{2}(?:\.[0-9]+)?)?(?:Z|[+-][0-9]{2}:?[0-9]{2})\z"#, options: [.caseInsensitive])
private let bareOffset = try! NSRegularExpression(pattern: #"^[+-][0-9]{2}:?[0-9]{2}\z"#)

private func matches(_ re: NSRegularExpression, _ s: String) -> Bool {
    re.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil
}

/// Does this date-time carry its own UTC offset (or Z)?
private func hasOffset(_ v: Any?) -> Bool { matches(offsetAtEnd, jsString(v)) }

/// The birth fields still missing from `obj`. Production reads a datetime with no offset and
/// no timezone as UTC, so the timezone is required unless the datetime carries one.
private func birthGaps(_ obj: [String: Any]) -> [String] {
    var gaps = ["datetime", "latitude", "longitude"].filter { f in !birthKeys[f]!.contains { present(obj, $0) } }
    let when = birthKeys["datetime"]!.first { present(obj, $0) }.map { obj[$0] }
    if !birthKeys["timezone"]!.contains(where: { present(obj, $0) }) && !(when.map { hasOffset($0) } ?? false) {
        gaps.append("timezone")
    }
    return gaps
}

/// The required input the caller did not supply (empty = ready to fetch): the labels of
/// `requiredInput` first, then for each `requiredBirth` entry the entry itself when it is
/// absent, else its missing birth fields (`"male.timezone"`; bare for `""`, the input itself).
public func missingInput(_ spec: WidgetSpec?, _ input: [String: Any]?) -> [String] {
    let have = asObject(input)
    let keys = (spec?.requiredInput ?? []).compactMap { entry in
        entry.keys.contains { present(have, $0) } ? nil : entry.label
    }
    let births = (spec?.requiredBirth ?? []).flatMap { at -> [String] in
        if !at.isEmpty && !present(have, at) { return [at] }
        return birthGaps(at.isEmpty ? have : asObject(have[at])).map { at.isEmpty ? $0 : "\(at).\($0)" }
    }
    return keys + births
}

/// The input a widget actually sends. Widgets with `anchorNow` (panchang, choghadiya,
/// rahu-kaal) answer for "now"; given coordinates without a datetime, production stamps the
/// UTC clock with the local offset, which is hours off. The widget sends the current instant
/// instead, at the input's '±HH:MM' timezone when it has one (else as UTC, `...Z`).
public func requestInput(_ spec: WidgetSpec?, _ input: [String: Any]?, now: Date = Date()) -> [String: Any] {
    let have = asObject(input)
    guard let spec = spec, spec.anchorNow else { return have }
    func has(_ field: String) -> Bool {
        birthKeys[field]!.contains { present(have, $0) } || (field == "datetime" && present(have, "time"))
    }
    if has("datetime") || !(has("latitude") || has("longitude")) { return have }
    let tz = birthKeys["timezone"]!.lazy.compactMap { key -> String? in
        if case .string(let v) = js(have[key]), matches(bareOffset, v) { return v }
        return nil
    }.first
    // new Date(now): whole milliseconds; toISOString then drops them.
    let ms = (now.timeIntervalSince1970 * 1000).rounded(.towardZero)
    func iso(_ ms: Double) -> String {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let c = utc.dateComponents([.year, .month, .day, .hour, .minute, .second],
                                   from: Date(timeIntervalSince1970: (ms / 1000).rounded(.down)))
        return String(format: "%04d-%02d-%02dT%02d:%02d:%02d", c.year!, c.month!, c.day!, c.hour!, c.minute!, c.second!)
    }
    var out = have
    if let tz = tz, let off = offsetMinutes(tz) {
        let abs = Swift.abs(off)
        out["datetime"] = iso(ms + Double(off) * 60000) + String(format: "%@%02d:%02d", off < 0 ? "-" : "+", abs / 60, abs % 60)
    } else {
        out["datetime"] = iso(ms) + "Z"
    }
    return out
}

// MARK: - adapters

func adaptDailyHoroscope(_ d: [String: Any]) -> CardVM {
    // Production adds per-area predictions.{career,finance,health,relationship}.text;
    // the sandbox returns neither predictions nor categories.
    let cats = jsOr(d["categories"], jsOr(d["predictions"], [String: Any]()))
    var sections: [VWSection] = []
    for (k, c) in jsEntries(cats) {
        if let text = str(isObj(c) ? prop(c, "text") : c) { sections.append(VWSection(cap(k), text)) }
    }
    let lucky = jsNullishOr(d["lucky_number"], d["luckyNumber"])
    let color = str(jsOr(d["lucky_color"], d["luckyColor"]))
    let match = str(jsOr(d["compatibility"], d["compatibleSign"]))
    var badges: [LabelValue] = []
    if !nullish(lucky) { badges.append(LabelValue("Lucky #", jsString(lucky))) }
    if let color = color { badges.append(LabelValue("Color", color)) }
    if truthy(d["mood"]) { badges.append(LabelValue("Mood", jsString(d["mood"]))) }
    if let match = match { badges.append(LabelValue("Match", match)) }
    let symbol = truthy(d["symbol"]) ? jsString(d["symbol"]) + " " : ""
    var body: String?
    if case .string(let s) = js(d["prediction"]) { body = s }
    return CardVM(title: "\(symbol)\(cap(d["sign"])) — \(cap(jsOr(d["period"], "daily")))",
                  subtitle: str(d["date"]), badges: badges, body: body, sections: sections)
}

func adaptPanchang(_ d: [String: Any]) -> ListVM {
    var items: [LabelValue] = []
    func row(_ label: String, _ value: Any?, _ hint: Any? = nil) {
        if nullish(value) { return }
        if case .string(let s) = js(value), s.isEmpty { return }
        items.append(LabelValue(label, jsString(value), hint: truthy(hint) ? jsString(hint) : nil))
    }
    let tithi: Any? = isObj(d["tithi"])
        ? [nameOf(prop(d["tithi"], "paksha")), prop(d["tithi"], "name")].filter { truthy($0) }.map { jsString($0) }.joined(separator: " ")
        : d["tithi"]
    let yoga: Any? = isObj(d["yoga"]) ? d["yoga"] : nil
    // sunrise/muhurta are objects only when the caller asks for ?include=sunrise,muhurta
    let sunrise: Any?, sunset: Any?
    if isObj(d["sunrise"]) {
        sunrise = prop(d["sunrise"], "sunrise"); sunset = prop(d["sunrise"], "sunset")
    } else {
        sunrise = d["sunrise"]; sunset = d["sunset"]
    }
    let mu: Any? = isObj(d["muhurta"]) ? d["muhurta"] : [String: Any]()
    // Sunrise/sunset carry the place's offset while muhurta windows are UTC instants:
    // show every row at the place's offset so the card reads in one zone.
    let zone = offsetMinutes(sunrise) ?? offsetMinutes(sunset) ?? offsetMinutes(d["timezone"])
    func at(_ v: Any?) -> String? {
        if let zone = zone, isInstant(v), let date = parseInstant(jsString(v)) { return zoneHHMM(epochMillis(date), zone) }
        return clockOf(v)
    }
    func span(_ v: Any?) -> String? {
        if nullish(v) { return nil }
        if !isObj(v) { return jsString(v) }
        guard let a = at(prop(v, "start")), let b = at(prop(v, "end")) else { return nil }
        return "\(a)–\(b)"
    }
    row("Tithi", tithi)
    row("Nakshatra", nameOf(d["nakshatra"]))
    row("Yoga", nameOf(d["yoga"]), jsAnd(yoga, prop(yoga, "quality")))
    row("Karana", nameOf(d["karana"]))
    row("Day", jsAnd(d["vaara"], prop(d["vaara"], "englishName")))
    row("Sunrise", at(sunrise))
    row("Sunset", at(sunset))
    row("Rahu Kaal", span(jsNullishOr(prop(mu, "rahu_kaal"), d["rahu_kaal"])))
    row("Gulika Kaal", span(jsNullishOr(prop(mu, "gulika_kaal"), d["gulika_kaal"])))
    // datetime is UTC: from midnight to 05:30 in India it names the day before the one answered for.
    var subtitle = str(d["date"]) ?? str(prop(d["dayBasis"], "date"))
    if subtitle == nil, truthy(d["datetime"]) {
        subtitle = String(decoding: Array(jsString(d["datetime"]).utf16.prefix(10)), as: UTF16.self)
    }
    return ListVM(title: "Panchang", subtitle: subtitle, items: items)
}

func adaptChoghadiya(_ d: [String: Any], now: Date = Date()) -> TimingVM {
    let periods: [Any?]
    if case .array(let list) = js(d["choghadiya"]) {
        periods = list.map { $0 as Any? }
    } else {
        periods = jsSpread(jsOr(d["day"], [Any]())) + jsSpread(jsOr(d["night"], [Any]()))
    }
    let bands = periods.compactMap { p -> TimingBand? in
        let c: Any? = isObj(prop(p, "choghadiya")) ? prop(p, "choghadiya") : [String: Any]()
        // startsAt and endsAt carry the place's offset. start and end are UTC, which would print the viewer's own clock.
        let a = clockOf(jsOr(prop(p, "startsAt"), prop(p, "start"))), b = clockOf(jsOr(prop(p, "endsAt"), prop(p, "end")))
        let label = jsString(jsOr(prop(c, "name"), jsOr(prop(p, "name"), jsOr(prop(p, "period"), ""))))
        guard !label.isEmpty, let start = a, let end = b else { return nil }
        return TimingBand(label: label, range: "\(start)–\(end)",
                          quality: str(jsOr(prop(c, "vpiType"), prop(p, "quality"))),
                          active: activeNow(prop(p, "start"), prop(p, "end"), now: now))
    }
    return TimingVM(title: "Choghadiya", subtitle: str(d["date"]), bands: bands)
}

func adaptNumerology(_ d: [String: Any]) -> GridVM {
    let it = jsOr(d["interpretation"], [String: Any]())
    let keywords = prop(it, "keywords")
    var items = [LabelValue("Life Path", jsString(jsNullishOr(d["lifePathNumber"], "—")),
                            hint: truthy(keywords) ? jsString(keywords) : nil)]
    for x in jsArray(jsOr(prop(it, "strengths"), [Any]())).prefix(5) {
        items.append(LabelValue("Strength", jsString(x)))
    }
    return GridVM(title: "Numerology", items: items)
}

func adaptTarotDraw(_ d: [String: Any]) -> CardsVM {
    let r = jsOr(d["reading"], d)
    let cards = jsArray(jsOr(prop(r, "cards"), [Any]())).map { c -> TarotCard in
        let card = jsOr(prop(c, "card"), c)
        let pos = jsOr(prop(c, "position"), [String: Any]())
        var kw: String?
        if case .array(let keywords) = js(prop(card, "keywords")) {
            kw = keywords.prefix(3).map { nullish($0) ? "" : jsString($0) }.joined(separator: ", ")
        }
        return TarotCard(position: str(prop(pos, "name")),
                         name: jsString(jsOr(prop(card, "name"), "")),
                         reversed: truthy(jsNullishOr(prop(c, "isReversed"), jsNullishOr(prop(c, "reversed"), prop(card, "reversed")))),
                         meaning: str(prop(c, "interpretation")) ?? str(prop(pos, "meaning")) ?? kw)
    }
    let spread = prop(r, "spread")
    return CardsVM(title: jsString(jsOr(jsAnd(spread, prop(spread, "name")), "Tarot")), cards: cards)
}

func adaptBirthChart(_ d: [String: Any]) -> ChartVM {
    let ascRaw = d["ascendant"]
    let asc = isObj(ascRaw) ? jsOr(prop(ascRaw, "sign"), prop(ascRaw, "rashi")) : ascRaw
    let planets = jsArray(jsOr(d["planets"], [Any]())).map { p -> Planet in
        var degree: Double?
        if case .number(let n) = js(prop(p, "degree")) { degree = n }
        var house: Int?
        if case .number(let n) = js(prop(p, "house")), n.rounded() == n, abs(n) < 1e15 { house = Int(n) }
        let name = prop(p, "name"), sign = prop(p, "sign")
        return Planet(name: nullish(name) ? "" : jsString(name), sign: nullish(sign) ? "" : jsString(sign),
                      degree: degree, house: house)
    }
    // A date without a time is cast for 12:00 local; production says so in precisionNote.
    let note = truthy(d["precisionDegraded"]) ? str(d["precisionNote"]) : nil
    return ChartVM(title: "Birth Chart", subtitle: note.flatMap { $0.isEmpty ? nil : $0 }, ascendant: str(asc), planets: planets)
}

// Rahu Kaal — the inauspicious daily window: value = "HH:MM–HH:MM" (en dash), sub =
// duration in minutes, footnote flips while the window is open.
func adaptRahuKaal(_ d: [String: Any], now: Date = Date()) -> GlanceVM {
    let rk = jsOr(d["rahu_kaal"], jsOr(d["rahuKaal"], d))
    let start = prop(rk, "start"), end = prop(rk, "end")
    // Production can return an empty window (start == end) late in the day: show none.
    var empty = false
    if isInstant(start) && isInstant(end), let s = parseInstant(jsString(start)), let e = parseInstant(jsString(end)) {
        empty = epochMillis(e) <= epochMillis(s)
    }
    let a = empty ? nil : clockOf(start), b = empty ? nil : clockOf(end)
    var mins: Any?
    if empty {
        mins = nil
    } else if !nullish(prop(rk, "duration_minutes")) {
        mins = prop(rk, "duration_minutes")
    } else if isInstant(start) && isInstant(end), let s = parseInstant(jsString(start)), let e = parseInstant(jsString(end)) {
        // Both instants are whole milliseconds (parseInstant); subtract those, as core does.
        let ms = (e.timeIntervalSince1970 * 1000).rounded() - (s.timeIntervalSince1970 * 1000).rounded()
        mins = jsRound(ms / 60000)
    }
    let window = (a != nil && b != nil) ? "\(a!)–\(b!)" : nil
    return GlanceVM(
        title: "Rahu Kaal", glyph: "☊",
        value: window ?? "—",
        sub: mins.map { "\(jsString($0)) min" },
        footnote: window != nil && activeNow(start, end, now: now) ? "Active now · avoid new starts" : "Inauspicious window",
        tone: "bad"
    )
}

/// `s.replace(/\b\w/g, (m) => m.toUpperCase())` (\w is ASCII-only in JS).
private func titleCaseWords(_ s: String) -> String {
    func isWord(_ u: Unicode.Scalar) -> Bool {
        ("a"..."z").contains(u) || ("A"..."Z").contains(u) || ("0"..."9").contains(u) || u == "_"
    }
    var out = String.UnicodeScalarView()
    var previous: Unicode.Scalar?
    for u in s.unicodeScalars {
        if isWord(u) && !(previous.map(isWord) ?? false) {
            out.append(contentsOf: String(u).uppercased().unicodeScalars)
        } else {
            out.append(u)
        }
        previous = u
    }
    return String(out)
}

// Moon phase — current lunation: phase with underscores as spaces, title-cased; sub = %
// lit; footnote = moon sign · nakshatra, else whole days since the new moon.
func adaptMoonPhase(_ d: [String: Any]) -> GlanceVM {
    let phase = titleCaseWords(jsString(jsOr(d["phaseName"], jsOr(d["phase"], ""))).replacingOccurrences(of: "_", with: " "))
    var illumText = jsString(jsNullishOr(d["illuminationPct"], jsNullishOr(d["illumination"], "")))
    if let pct = illumText.range(of: "%") { illumText.replaceSubrange(pct, with: "") }
    let illum = jsParseFloat(illumText)
    let place = [d["moon_sign"], d["moon_nakshatra"]].filter { truthy($0) }.map { jsString($0) }.joined(separator: " · ")
    var day: String?
    if case .number(let n) = js(d["daysSinceNew"]) {
        day = "\(jsNumberString(n.rounded(.down))) days since new moon"
    }
    return GlanceVM(
        title: "Moon", glyph: "☽",
        value: phase.isEmpty ? "—" : phase,
        sub: illum.isFinite ? "\(jsNumberString(jsRound(illum)))% lit" : nil,
        footnote: place.isEmpty ? day : place,
        tone: "neutral"
    )
}

// Compatibility — Ashtakoota guna milan: total_points of maximum_points (36), plus 8
// kootas, mapped onto the shared `score` primitive (0-100 ring + per-koota factor bars).
func adaptCompatibility(_ d: [String: Any]) -> ScoreVM {
    let m = jsOr(d["match"], jsOr(d["result"], d))
    let maxRaw = jsNumber(jsNullishOr(prop(m, "maximum_points"), prop(m, "max_points")))
    let max = maxRaw.isNaN || maxRaw == 0 ? 36 : maxRaw
    let total = jsNumber(jsNullishOr(prop(m, "total_points"), prop(m, "total")))
    let pct = jsNumber(prop(m, "percentage"))
    let raw = pct.isFinite ? pct : (total.isFinite ? (total / max) * 100 : 0)
    let score = Swift.max(0, Swift.min(100, jsRound(raw)))
    let label = jsOr(prop(m, "recommendation"), jsOr(prop(m, "match_result"), prop(m, "verdict")))
    var kootas: [Any?] = []
    if case .array = js(prop(m, "guna_kootas")) { kootas = jsArray(prop(m, "guna_kootas")) }
    else if case .array = js(prop(m, "kootas")) { kootas = jsArray(prop(m, "kootas")) }
    let factors = kootas.compactMap { k -> ScoreFactor? in
        let kMaxRaw = jsNumber(jsNullishOr(prop(k, "maximum_points"), prop(k, "max")))
        let kMax = kMaxRaw.isNaN || kMaxRaw == 0 ? 0 : kMaxRaw
        let got = jsNumber(jsNullishOr(prop(k, "points"), prop(k, "score")))
        let name = jsString(jsOr(prop(k, "name"), ""))
        guard !name.isEmpty else { return nil }
        return ScoreFactor(name, kMax > 0 && got.isFinite ? Swift.max(0, Swift.min(100, jsRound((got / kMax) * 100))) : 0)
    }
    return ScoreVM(title: "Compatibility", score: score, label: truthy(label) ? jsString(label) : nil, factors: factors)
}

// MARK: - registry
// Every prodPath is a path in the public OpenAPI document, and every sandboxPath is
// '/sandbox' + prodPath without '/v2'.
// GET widgets send the request input as query parameters; POST widgets as the JSON body.

public let widgets: [String: WidgetSpec] = [
    "daily-horoscope": WidgetSpec(title: "Daily Horoscope", primitive: "card",
        endpoint: Endpoint("GET", "/sandbox/astrology/horoscope/{sign}", "/v2/astrology/horoscope/{sign}"), status: "ready", pathParams: ["sign"],
        adapt: { adaptDailyHoroscope($0) }),
    "panchang": WidgetSpec(title: "Panchang", primitive: "list",
        endpoint: Endpoint("GET", "/sandbox/astrology/panchang/today", "/v2/astrology/panchang/today"), status: "ready",
        anchorNow: true,
        adapt: { adaptPanchang($0) }),
    "choghadiya": WidgetSpec(title: "Choghadiya", primitive: "timing",
        endpoint: Endpoint("GET", "/sandbox/astrology/choghadiya", "/v2/astrology/choghadiya"), status: "ready",
        anchorNow: true,
        adapt: { adaptChoghadiya($0) }),
    "numerology": WidgetSpec(title: "Numerology", primitive: "grid",
        endpoint: Endpoint("POST", "/sandbox/astrology/numerology/life-path", "/v2/astrology/numerology/life-path"), status: "ready",
        requiredInput: [["birthDate", "dateOfBirth", "date", "datetime"]],
        inputExample: ["birthDate": "1990-05-15"],
        adapt: { adaptNumerology($0) }),
    "compatibility": WidgetSpec(title: "Compatibility", primitive: "score",
        endpoint: Endpoint("POST", "/sandbox/astrology/ashtakoot-match", "/v2/astrology/ashtakoot-match"), status: "ready",
        requiredBirth: ["male", "female"],
        inputExample: [
            "male": ["datetime": "1990-05-15T10:30:00", "latitude": 19.076, "longitude": 72.8777, "timezone": "+05:30"],
            "female": ["datetime": "1992-08-20T06:15:00", "latitude": 28.6139, "longitude": 77.209, "timezone": "+05:30"],
        ],
        adapt: { adaptCompatibility($0) }),
    "tarot-draw": WidgetSpec(title: "Tarot", primitive: "cards",
        endpoint: Endpoint("POST", "/sandbox/tarot/draw/three-card", "/v2/tarot/draw/three-card"), status: "ready",
        inputExample: ["question": "What should I focus on this week?"],
        adapt: { adaptTarotDraw($0) }),
    "birth-chart": WidgetSpec(title: "Birth Chart", primitive: "chart",
        endpoint: Endpoint("POST", "/sandbox/astrology/birth-chart", "/v2/astrology/birth-chart"), status: "ready",
        requiredBirth: [""],
        inputExample: ["datetime": "1990-05-15T10:30:00", "latitude": 19.076, "longitude": 72.8777, "timezone": "+05:30"],
        adapt: { adaptBirthChart($0) }),
    // ---- watch / glance widgets (one datum, glanceable) ----
    "rahu-kaal": WidgetSpec(title: "Rahu Kaal", primitive: "glance",
        endpoint: Endpoint("GET", "/sandbox/astrology/rahu-kaal", "/v2/astrology/rahu-kaal"), status: "ready",
        anchorNow: true,
        adapt: { adaptRahuKaal($0) }),
    "moon-phase": WidgetSpec(title: "Moon", primitive: "glance",
        endpoint: Endpoint("GET", "/sandbox/daily/moon-phase", "/v2/daily/moon-phase"), status: "ready",
        adapt: { adaptMoonPhase($0) }),
]

// MARK: - request plan (what the view does, without the view)

private let pathPlaceholder = try! NSRegularExpression(pattern: #"\{([^}]+)\}"#)

private let signs = ["aries", "taurus", "gemini", "cancer", "leo", "virgo", "libra", "scorpio", "sagittarius",
                     "capricorn", "aquarius", "pisces"]

/// A path parameter value, as the web element reads it: trimmed and lower-cased;
/// `sign` must be one of the twelve signs, and anything else empty reads "aries".
func pathParamValue(_ key: String, _ value: String?) -> String {
    let v = jsTrim(value ?? "").lowercased()
    if key == "sign" { return signs.contains(v) ? v : "aries" }
    return v.isEmpty ? "aries" : v
}

/// Fill `{name}` placeholders from `values` (only for the widget's path parameters) with
/// `pathParamValue`, percent-encoded, as on the web.
func resolvePath(_ template: String, pathParams: [String], values: [String: String]) -> String {
    let ns = template as NSString
    var out = ""
    var last = 0
    for m in pathPlaceholder.matches(in: template, range: NSRange(location: 0, length: ns.length)) {
        out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
        let key = ns.substring(with: m.range(at: 1))
        out += encodeURIComponent(pathParamValue(key, pathParams.contains(key) ? values[key] : nil))
        last = m.range.location + m.range.length
    }
    return out + ns.substring(from: last)
}

/// What a widget does before any network call.
enum WidgetRequest {
    /// Shown in the error style (unknown widget type).
    case error(String)
    /// Shown in the neutral style, with no request (missing input, no adapter).
    case notice(String)
    /// Ready: call `endpoint` with `input` — `requestInput` of the caller's input — as the
    /// query for GET and the JSON body otherwise, then `spec.adapt`.
    case fetch(spec: WidgetSpec, endpoint: Endpoint, input: [String: Any])
}

func planWidgetRequest(type: String, params: [String: String] = [:], input: [String: Any]? = nil, now: Date = Date()) -> WidgetRequest {
    guard let spec = widgets[type] else { return .error("Unknown widget \"\(type)\"") }
    guard spec.adapt != nil else { return .notice("\(spec.title): contract defined, adapter pending") }
    let missing = missingInput(spec, input)
    if !missing.isEmpty { return .notice("\(spec.title) needs input: \(missing.joined(separator: ", "))") }
    let endpoint = Endpoint(spec.endpoint.method,
                            resolvePath(spec.endpoint.sandboxPath, pathParams: spec.pathParams, values: params),
                            resolvePath(spec.endpoint.prodPath, pathParams: spec.pathParams, values: params))
    return .fetch(spec: spec, endpoint: endpoint, input: requestInput(spec, input, now: now))
}

/// The result of one widget load.
enum WidgetLoadOutcome {
    case viewModel(Any)
    case error(String)
    case notice(String)
}

/// Plan, fetch and adapt. Returns nil when the calling task was cancelled, so an older
/// request can never overwrite the result of a newer one.
/// Everything that decides a widget's request, as one string. A view restarts its load
/// (`.task(id:)`) when this changes. The provider's transport is not part of it, and neither
/// is the `datetime` that `requestInput` adds (it is read when the load starts).
func widgetRequestKey(type: String, params: [String: String], input: [String: Any]?, provider: VedikaDataProvider) -> String {
    let path = params.keys.sorted().map { "\($0)=\(params[$0] ?? "")" }.joined(separator: "&")
    let body = input.map { (try? jsonStringify($0)) ?? "?" } ?? ""
    let key = provider.apiKey.map { String($0.hashValue) } ?? ""
    return [type, path, body, provider.mode, provider.baseURL, provider.lang, key].joined(separator: "|")
}

func loadWidget(type: String, params: [String: String], input: [String: Any]?, provider: VedikaDataProvider) async -> WidgetLoadOutcome? {
    switch planWidgetRequest(type: type, params: params, input: input) {
    case .error(let message):
        return .error(message)
    case .notice(let message):
        return .notice(message)
    case .fetch(let spec, let endpoint, let body):
        do {
            let raw = try await provider.fetch(endpoint, params: body)
            if Task.isCancelled { return nil }
            guard let adapt = spec.adapt else { return .notice("\(spec.title): contract defined, adapter pending") }
            return .viewModel(adapt(raw))
        } catch {
            if Task.isCancelled { return nil }
            return .error(vedikaErrorMessage(error, endpoint: endpoint, provider: provider))
        }
    }
}

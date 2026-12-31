// DataProvider.swift — sends the widgets' requests (Foundation URLSession). Behaves as the
// kits' shared JavaScript core ("core" below).
//
// Contract: fetch(endpoint, params:) -> the response `data` object.
//   - mode "sandbox" uses sandboxPath (no auth); "prod" uses prodPath + apiKey.
//   - params go in the query string for GET (null and missing values are dropped) and in
//     the JSON body otherwise; nested values in a query are JSON-encoded. Content-Type is
//     sent only with a body.
//   - prod needs an apiKey, unless baseURL is your own proxy that adds it.
//   - an apiKey is sent to whatever host baseURL names, so a custom baseURL must be https
//     (a relative path, or http://localhost / http://127.0.0.1, is allowed for development).
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Sends one request. Inject one in tests, or to route through your own networking.
public typealias VedikaTransport = (URLRequest) async throws -> (Data, URLResponse)

public struct VedikaDataProvider {
    public static let defaultBaseURL = "https://api.vedika.io"

    /// "sandbox" or "prod" (anything else is treated as "sandbox", as in core).
    public let mode: String
    public let apiKey: String?
    public let lang: String
    public let baseURL: String
    /// True when the caller supplied `baseURL` (a proxy that may add the API key itself).
    public let hasCustomBaseURL: Bool
    let transport: VedikaTransport?

    public init(mode: String = "sandbox", apiKey: String? = nil, lang: String = "en", baseURL: String? = nil,
                transport: VedikaTransport? = nil) {
        self.mode = mode == "prod" ? "prod" : "sandbox"
        self.apiKey = (apiKey ?? "").isEmpty ? nil : apiKey
        self.lang = lang.isEmpty ? "en" : lang
        let custom = (baseURL ?? "").isEmpty ? nil : baseURL
        self.baseURL = custom ?? VedikaDataProvider.defaultBaseURL
        self.hasCustomBaseURL = custom != nil
        self.transport = transport
    }

    /// Core refuses to create a prod provider with neither an API key nor a proxy baseURL,
    /// and one that would send an API key to a custom baseURL that is not https. Swift keeps
    /// `init` non-throwing, so the same checks run before every request.
    public func validate() throws {
        if let key = apiKey, liveSecretKey.matches(key) { throw VedikaRequestError.liveSecretKey }
        if mode == "prod" && apiKey == nil && !hasCustomBaseURL { throw VedikaRequestError.prodRequiresKey }
        if apiKey != nil && hasCustomBaseURL && !keySafeBaseURL.matches(baseURL) { throw VedikaRequestError.insecureBaseURL }
    }

    /// The request method: upper-cased, GET when empty.
    func method(of endpoint: Endpoint) -> String {
        endpoint.method.isEmpty ? "GET" : endpoint.method.uppercased()
    }

    /// The path this provider calls: sandboxPath in sandbox mode, prodPath in prod.
    func path(of endpoint: Endpoint) -> String {
        mode == "sandbox" ? endpoint.sandboxPath : endpoint.prodPath
    }

    /// What a widget shows when the API answers `status` (core: "vedika METHOD path -> status").
    /// Only the status is shown, never the response body.
    func failureMessage(_ endpoint: Endpoint, status: Int) -> String {
        "vedika \(method(of: endpoint)) \(path(of: endpoint)) -> \(status)"
    }

    public func fetch(_ endpoint: Endpoint, params: [String: Any] = [:], lang callLang: String? = nil) async throws -> [String: Any] {
        try await fetch(endpoint.method, endpoint.sandboxPath, endpoint.prodPath, params: params, lang: callLang)
    }

    /// Throws `VedikaError.http(status)` for any response outside 200-299 (core: `!res.ok`),
    /// `VedikaRequestError` for a request it will not send or a response it cannot use.
    public func fetch(_ method: String, _ sandboxPath: String, _ prodPath: String, params: [String: Any] = [:],
                      lang callLang: String? = nil) async throws -> [String: Any] {
        let req = try makeRequest(method, sandboxPath, prodPath, params: params, lang: callLang)
        let send: VedikaTransport = transport ?? { try await URLSession.shared.data(for: $0) }
        let (data, resp) = try await send(req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            // never surface the raw backend body in client UI — status only
            throw VedikaError.http(http.statusCode)
        }
        let json = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        guard let obj = json as? [String: Any] else { throw VedikaRequestError.badResponse }
        // Vedika envelopes payloads under { success, data, ... }
        guard let inner = obj["data"] else { return obj }
        guard let data = inner as? [String: Any] else { throw VedikaRequestError.badResponse }
        return data
    }

    func makeRequest(_ method: String, _ sandboxPath: String, _ prodPath: String, params: [String: Any],
                     lang callLang: String?) throws -> URLRequest {
        try validate()
        let endpoint = Endpoint(method, sandboxPath, prodPath)
        let path = self.path(of: endpoint)
        let useLang = (callLang ?? "").isEmpty ? lang : callLang!
        let m = self.method(of: endpoint)
        var merged = params
        // lang is only honored in prod (the sandbox answers in English)
        if useLang != "en" && mode == "prod" { merged["lang"] = useLang }
        var url = baseURL + path
        var body: Data?
        if m == "GET" {
            let qs = try merged.keys.sorted().filter { !nullish(merged[$0]) }.map { key -> String in
                encodeURIComponent(key) + "=" + encodeURIComponent(try queryValue(merged[key]))
            }.joined(separator: "&")
            if !qs.isEmpty { url += (url.contains("?") ? "&" : "?") + qs }
        } else {
            body = Data((try jsonStringify(merged) ?? "{}").utf8)
        }
        guard let u = URL(string: url) else { throw VedikaError.badURL }
        var req = URLRequest(url: u)
        req.httpMethod = m
        if mode == "prod", let key = apiKey { req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        if let body = body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type") // a GET needs no CORS preflight for it
        }
        return req
    }
}

/// Transport-level failures.
public enum VedikaError: Error, CustomStringConvertible, LocalizedError {
    case badURL
    /// The API answered with this status (anything outside 200-299).
    case http(Int)

    public var description: String {
        switch self {
        case .badURL: return "vedika: invalid request URL"
        case .http(let code): return "vedika request -> \(code)"
        }
    }
    public var errorDescription: String? { description }
}

/// A request the provider will not send, or a response it cannot use.
public enum VedikaRequestError: Error, CustomStringConvertible, LocalizedError {
    /// prod mode with neither an apiKey nor a proxy baseURL.
    case prodRequiresKey
    /// An apiKey with a custom baseURL that is not https (nor relative, nor http://localhost
    /// or http://127.0.0.1): the key would travel in clear text.
    case insecureBaseURL
    /// A live secret key in `apiKey`: anyone who installs the app could read it.
    case liveSecretKey
    /// The input holds a value JSON cannot carry.
    case invalidInput
    /// The response, or its `data`, is not a JSON object.
    case badResponse

    public var description: String {
        switch self {
        case .prodRequiresKey: return "dataProvider: prod mode requires an apiKey or a proxy baseURL"
        case .insecureBaseURL: return "dataProvider: an apiKey is only sent to an https baseUrl"
        case .liveSecretKey: return "dataProvider: a live secret key must not be in an app. Use baseURL to call through your own server."
        case .invalidInput: return "vedika: request input is not JSON-encodable"
        case .badResponse: return "vedika: response data is not a JSON object"
        }
    }
    public var errorDescription: String? { description }
}

/// The message a widget shows for a failed load of `endpoint` through `provider`.
func vedikaErrorMessage(_ error: Error, endpoint: Endpoint? = nil, provider: VedikaDataProvider? = nil) -> String {
    if case VedikaError.http(let status)? = error as? VedikaError, let endpoint = endpoint, let provider = provider {
        return provider.failureMessage(endpoint, status: status)
    }
    if let e = error as? VedikaError { return e.description }
    if let e = error as? VedikaRequestError { return e.description }
    return error.localizedDescription
}

// A live key belongs on the customer's server, never in an app.
private let liveSecretKey = try! NSRegularExpression(pattern: #"vk_(live|ent|admin)_"#, options: .caseInsensitive)

/// core: `/^(https:\/\/|\/(?!\/)|http:\/\/(localhost|127\.0\.0\.1)(:\d+)?(\/|$))/i`
private let keySafeBaseURL = try! NSRegularExpression(
    pattern: #"^(https://|/(?!/)|http://(localhost|127\.0\.0\.1)(:[0-9]+)?(/|\z))"#, options: [.caseInsensitive])

private extension NSRegularExpression {
    func matches(_ s: String) -> Bool { firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil }
}

// MARK: - JavaScript-compatible encoding

private let uriComponentAllowed: CharacterSet = {
    var set = CharacterSet()
    set.insert(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()")
    return set
}()

/// JS `encodeURIComponent`
func encodeURIComponent(_ s: String) -> String {
    s.addingPercentEncoding(withAllowedCharacters: uriComponentAllowed) ?? s
}

/// A query value as core writes it: objects, arrays and null JSON-encoded, the rest `String(v)`.
private func queryValue(_ v: Any?) throws -> String {
    switch js(v) {
    case .null, .array, .object: return try jsonStringify(v) ?? "null"
    case .other: throw VedikaRequestError.invalidInput
    default: return jsString(v)
    }
}

private func jsonQuote(_ s: String) -> String {
    var out = "\""
    for u in s.unicodeScalars {
        switch u {
        case "\"": out += "\\\""
        case "\\": out += "\\\\"
        case "\u{08}": out += "\\b"
        case "\u{0C}": out += "\\f"
        case "\n": out += "\\n"
        case "\r": out += "\\r"
        case "\t": out += "\\t"
        default:
            if u.value < 0x20 { out += String(format: "\\u%04x", u.value) } else { out.unicodeScalars.append(u) }
        }
    }
    return out + "\""
}

/// JS `JSON.stringify(v)` (object keys sorted, since dictionaries have no order).
/// Returns nil for `undefined`; throws for values JSON cannot carry.
func jsonStringify(_ v: Any?) throws -> String? {
    switch js(v) {
    case .undefined: return nil
    case .null: return "null"
    case .bool(let b): return b ? "true" : "false"
    case .number(let d): return d.isFinite ? jsNumberString(d) : "null"
    case .string(let s): return jsonQuote(s)
    case .array(let a):
        return "[" + (try a.map { try jsonStringify($0) ?? "null" }).joined(separator: ",") + "]"
    case .object(let o):
        var parts: [String] = []
        for key in o.keys.sorted() {
            if let value = try jsonStringify(o[key]) { parts.append(jsonQuote(key) + ":" + value) }
        }
        return "{" + parts.joined(separator: ",") + "}"
    case .other:
        throw VedikaRequestError.invalidInput
    }
}

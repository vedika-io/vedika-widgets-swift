import Foundation

/// A request is independent of fonts, colours and branding. The app owns networking.
public struct CustomerWidgetRequest: Equatable {
    public let type: String
    public let endpoint: Endpoint
    public let input: [String: Any]
    public let identity: String

    public init(type: String, params: [String: String] = [:], input: [String: Any] = [:]) throws {
        guard let spec = widgets[type], spec.adapt != nil,
              missingInput(spec, input).isEmpty else { throw CustomerWidgetError.unavailable }

        self.type = type
        self.endpoint = Endpoint(spec.endpoint.method, resolvePath(spec.endpoint.sandboxPath, pathParams: spec.pathParams, values: params), resolvePath(spec.endpoint.prodPath, pathParams: spec.pathParams, values: params))
        // Preserve the existing validation and request clock/zone contract.
        self.input = requestInput(spec, input)
        let key: [String: Any] = ["type": type, "params": params, "input": self.input]
        guard JSONSerialization.isValidJSONObject(key) else { throw CustomerWidgetError.unavailable }
        self.identity = String(decoding: try JSONSerialization.data(withJSONObject: key, options: [.sortedKeys]), as: UTF8.self)
    }
    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.identity == rhs.identity }
}

public enum CustomerWidgetError: Error { case unavailable }
public typealias CustomerWidgetLoader = (Endpoint, [String: Any]) async throws -> [String: Any]

public struct CustomerReadout: Equatable {
    public let label: String
    public let value: String
    public let detail: String?
    public init(_ label: String, _ value: String, _ detail: String? = nil) {
        self.label = label; self.value = value; self.detail = detail
    }
}

/// Text representation of existing semantic models; no new interpretation or calculation.
public func customerReadouts(_ vm: Any) -> [CustomerReadout] {
    switch vm {
    case let v as CardVM:
        return [CustomerReadout(v.title, v.body ?? "", v.subtitle)] + v.badges.map { CustomerReadout($0.label, $0.value, $0.hint) } + v.sections.map { CustomerReadout($0.label, $0.text) }
    case let v as ListVM:
        return [CustomerReadout(v.title, "", v.subtitle)] + v.items.map { CustomerReadout($0.label, $0.value, $0.hint) }
    case let v as GridVM:
        return [CustomerReadout(v.title, "")] + v.items.map { CustomerReadout($0.label, $0.value, $0.hint) }
    case let v as TimingVM:
        return [CustomerReadout(v.title, "", v.subtitle)] + v.bands.map { CustomerReadout($0.label, $0.range, [$0.quality, $0.active ? "Active now" : nil].compactMap { $0 }.joined(separator: " · ")) }
    case let v as CardsVM:
        return [CustomerReadout(v.title, "")] + v.cards.map { CustomerReadout($0.position ?? "Card", $0.name + ($0.reversed ? " · Reversed" : ""), $0.meaning) }
    case let v as ChartVM:
        return [CustomerReadout(v.title, v.ascendant.map { "Ascendant: \($0)" } ?? "", v.subtitle)] + v.planets.map { CustomerReadout($0.name, $0.sign, [$0.degree.map { "\($0)°" }, $0.house.map { "House \($0)" }].compactMap { $0 }.joined(separator: " · ")) }
    case let v as ScoreVM:
        return [CustomerReadout(v.title, "\(v.score)", v.label)] + v.factors.map { CustomerReadout($0.label, "\($0.score)") }
    case let v as GlanceVM:
        return [CustomerReadout(v.title, v.value, [v.sub, v.footnote, v.stale ? "Stale" : nil].compactMap { $0 }.joined(separator: " · "))]
    default: return []
    }
}

#if canImport(SwiftUI)
import SwiftUI

/// A branding-free native panel. Keep the production key and token exchange on your backend.
@available(iOS 15, macOS 12, watchOS 8, *)
public struct CustomerWidget: View {
    public let request: CustomerWidgetRequest
    public let theme: VedikaTheme
    private let loader: CustomerWidgetLoader
    @Environment(\.font) private var hostFont
    @State private var loadedIdentity = ""
    @State private var rows: [CustomerReadout] = []
    @State private var failed = false

    public init(request: CustomerWidgetRequest, theme: VedikaTheme = VedikaTheme(), loader: @escaping CustomerWidgetLoader) {
        self.request = request; self.theme = theme; self.loader = loader
    }

    public var body: some View {
        let roles = VedikaRoles(theme: theme.map)
        VStack(alignment: .leading, spacing: theme.density == "compact" ? 8 : 14) {
            if loadedIdentity != request.identity { Text("Loading…").foregroundColor(roles.textMuted) }
            else if failed { Text("Unable to load. Please try again.").foregroundColor(roles.danger) }
            else {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.label).fontWeight(.semibold).foregroundColor(roles.text)
                        if !row.value.isEmpty { Text(row.value).foregroundColor(roles.text) }
                        if let detail = row.detail, !detail.isEmpty { Text(detail).foregroundColor(roles.textMuted) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .font(theme.fontFamily.map { .custom($0, size: 16, relativeTo: .body) } ?? hostFont ?? .body)
        .padding(theme.density == "compact" ? 12 : 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(roles.surface)
        .overlay(RoundedRectangle(cornerRadius: roles.radius).stroke(roles.border))
        .overlay(alignment: .top) {
            if roles.skin == "gond" { Rectangle().fill(roles.accent).frame(height: 3).accessibilityHidden(true) }
        }
        .clipShape(RoundedRectangle(cornerRadius: roles.radius))
        .accessibilityElement(children: .contain)
        .task(id: request.identity) {
            loadedIdentity = ""; failed = false; rows = []
            do {
                let raw = try await loader(request.endpoint, request.input)
                try Task.checkCancellation()
                guard let adapt = widgets[request.type]?.adapt else { throw CustomerWidgetError.unavailable }
                let next = customerReadouts(adapt(raw))
                guard !next.isEmpty else { throw CustomerWidgetError.unavailable }
                rows = next; loadedIdentity = request.identity
            } catch is CancellationError { }
            catch { if !Task.isCancelled { failed = true; loadedIdentity = request.identity } }
        }
    }
}
#endif

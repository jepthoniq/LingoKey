import Foundation

/// Immutable registry of engines available in the current process. The app and
/// the keyboard extension build different registries: the keyboard only gets
/// engines that are explicitly safe to use inside an extension.
public final class EngineRegistry: @unchecked Sendable {
    public let engines: [any TranslationEngine]

    public init(engines: [any TranslationEngine]) {
        self.engines = engines
    }

    public func engine(withID id: String) -> (any TranslationEngine)? {
        engines.first { $0.id == id }
    }

    /// Returns one route per engine (or only the preferred engine) with honest
    /// capability and availability information. Never triggers a download.
    public func routes(for pair: LanguagePair, style: TranslationStyle = .natural, preferredEngineID: String? = nil) async -> [EngineRoute] {
        let candidates: [any TranslationEngine]
        if let preferredEngineID {
            candidates = engines.filter { $0.id == preferredEngineID }
        } else {
            candidates = engines
        }

        var result: [EngineRoute] = []
        for engine in candidates {
            let capabilities = await engine.capabilities(for: pair)
            let availability = await engine.availability(for: pair)
            let supportsPair = capabilities.supports(sourceID: pair.sourceID, targetID: pair.targetID)
            let supportsStyle = capabilities.supportedStyles.contains(style)
            let score = Self.score(
                availability: availability,
                capabilities: capabilities,
                supportsPair: supportsPair,
                supportsStyle: supportsStyle
            )
            result.append(EngineRoute(
                engineID: engine.id,
                engineName: engine.displayName,
                kind: engine.kind,
                availability: availability,
                capabilities: capabilities,
                supportsPair: supportsPair,
                supportsStyle: supportsStyle,
                score: score
            ))
        }
        return result
    }

    /// Selects the best usable engine that supports both the pair and style.
    /// Returns `nil` when none qualifies.
    public func selectRoute(for pair: LanguagePair, style: TranslationStyle = .natural, preferredEngineID: String? = nil) async -> EngineRoute? {
        let all = await routes(for: pair, style: style, preferredEngineID: preferredEngineID)
        return all
            .filter { $0.supportsPair && $0.supportsStyle && $0.availability.isUsable }
            .max(by: { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score < rhs.score }
                // Preserve registry order on ties by preferring the earlier route.
                let li = all.firstIndex(of: lhs) ?? 0
                let ri = all.firstIndex(of: rhs) ?? 0
                return li > ri
            })
    }

    /// Scoring favors general-quality engines, installed engines, and then
    /// offline/stylistically capable ones. Download-needing engines stay
    /// selectable so the host app can show the system download prompt.
    public static func score(
        availability: EngineAvailability,
        capabilities: EngineCapabilities,
        supportsPair: Bool,
        supportsStyle: Bool
    ) -> Int {
        guard supportsPair else { return 0 }
        switch availability {
        case .unavailable:
            return 0
        case .ready, .needsDownload:
            break
        }
        var score = 0
        switch capabilities.quality {
        case .general: score += 60
        case .phrasebookOnly: score += 20
        case .experimental: score += 10
        }
        switch availability {
        case .ready: score += 40
        case .needsDownload: score += 10
        case .unavailable: break
        }
        if supportsStyle { score += 5 }
        return score
    }
}

public extension EngineAvailability {
    /// True when the engine can be asked to translate (possibly after a prompt).
    var isUsable: Bool {
        if case .unavailable = self { return false }
        return true
    }
}

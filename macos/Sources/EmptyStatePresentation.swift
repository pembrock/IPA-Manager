import Foundation

/// Presentation only: existing cached data always wins over transient failures.
enum EmptyStatePresentation: Equatable {
    case content, loading, failure, noMatches, empty, notLoaded
    static func resolve(total: Int, visible: Int, loading: Bool, failed: Bool, filtered: Bool, loaded: Bool = true) -> Self {
        if visible > 0 { return .content }
        if total > 0 && filtered { return .noMatches }
        if loading { return .loading }
        if failed { return .failure }
        if !loaded { return .notLoaded }
        return filtered ? .noMatches : .empty
    }
}

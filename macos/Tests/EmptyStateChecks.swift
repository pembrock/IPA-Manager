import Foundation

@main struct EmptyStateChecks {
    static func main() {
        precondition(EmptyStatePresentation.resolve(total: 0, visible: 0, loading: true, failed: false, filtered: false, loaded: false) == .loading)
        precondition(EmptyStatePresentation.resolve(total: 0, visible: 0, loading: false, failed: true, filtered: false) == .failure)
        precondition(EmptyStatePresentation.resolve(total: 0, visible: 0, loading: false, failed: true, filtered: true, loaded: false) == .failure)
        precondition(EmptyStatePresentation.resolve(total: 0, visible: 0, loading: false, failed: false, filtered: false, loaded: false) == .notLoaded)
        precondition(EmptyStatePresentation.resolve(total: 0, visible: 0, loading: false, failed: false, filtered: false) == .empty)
        precondition(EmptyStatePresentation.resolve(total: 0, visible: 0, loading: false, failed: false, filtered: true) == .noMatches)
        precondition(EmptyStatePresentation.resolve(total: 2, visible: 0, loading: false, failed: true, filtered: true) == .noMatches)
        precondition(EmptyStatePresentation.resolve(total: 2, visible: 0, loading: true, failed: false, filtered: true) == .noMatches)
        precondition(EmptyStatePresentation.resolve(total: 2, visible: 2, loading: true, failed: true, filtered: false) == .content)
        print("PASS: loading/error/unloaded/empty/filter distinctions, cached content retained on error and refresh")
    }
}

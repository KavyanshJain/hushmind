import Combine
import Foundation

@MainActor
final class MemoryCenter: ObservableObject {
    @Published var query = "" {
        didSet { if oldValue != query { reload() } }
    }
    @Published private(set) var items: [PersonalMemory] = []
    @Published private(set) var settings: MemorySettings?
    @Published private(set) var canLoadMore = false
    @Published private(set) var loading = false
    @Published private(set) var saving = false
    @Published private(set) var notice: String?
    @Published private(set) var sourceRevision = 0

    private var store: (any PersonalMemoryStore)?
    private var browsing = false
    private var operations = 0
    private var read: Task<Void, Never>?
    private var requested = 0
    private let pageSize = 24

    func attach(_ store: any PersonalMemoryStore) { self.store = store }

    func detach() async {
        disappear()
        store = nil
        while operations > 0 { try? await Task.sleep(for: .milliseconds(10)) }
    }

    func appear() {
        browsing = true
        reload()
    }

    func disappear() {
        browsing = false
        read?.cancel()
        items = []
        settings = nil
        notice = nil
    }

    func invalidate() {
        sourceRevision += 1
        reload()
    }

    func reload(append: Bool = false) {
        guard browsing, let store, !append || canLoadMore && !loading else { return }
        read?.cancel()
        requested += 1
        let request = requested, term = query, offset = append ? items.count : 0, size = pageSize
        if !append {
            items = []
            canLoadMore = false
        }
        loading = true
        read = Task {
            guard !Task.isCancelled else { return }
            operations += 1
            defer {
                operations -= 1
                if request == requested { loading = false }
            }
            do {
                let (preferences, records) = try await Task.detached(priority: .userInitiated) {
                    (try store.memorySettings(), try store.memories(query: term, offset: offset, limit: size + 1))
                }.value
                guard !Task.isCancelled, request == requested else { return }
                settings = preferences
                items = (append ? items : []) + Array(records.prefix(size))
                canLoadMore = records.count > size
            } catch {
                guard !Task.isCancelled, request == requested else { return }
                notice = "Personal memory couldn’t be read. Try opening Memory again."
            }
        }
    }

    func sources(matching query: String, offset: Int, limit: Int) async throws -> [MemorySource] {
        guard let store, browsing else { return [] }
        operations += 1
        defer { operations -= 1 }
        return try await Task.detached(priority: .userInitiated) {
            try store.manualHistorySources(query: query, offset: offset, limit: limit)
        }.value
    }

    func pendingReview(excluding ids: Set<UUID>) async -> [MemorySource] {
        guard let store, browsing else { return [] }
        let revision = sourceRevision
        operations += 1
        defer { operations -= 1 }
        let result = try? await Task.detached(priority: .userInitiated) {
            try store.unrelatedReviewCandidates()
        }.value
        guard !Task.isCancelled, browsing, revision == sourceRevision else { return [] }
        return (result ?? []).filter { !ids.contains($0.id) }
    }

    @discardableResult
    func change(_ action: MemoryAction) async -> Bool {
        guard let store, browsing, !saving else { return false }
        saving = true
        notice = nil
        operations += 1
        defer { operations -= 1; saving = false }
        do {
            try await Task.detached(priority: .userInitiated) { try store.applyMemory(action) }.value
            if case .reset = action {
                settings = nil
                query = ""
            }
            invalidate()
            return true
        } catch {
            notice = (error as? LocalizedError)?.errorDescription ?? "Personal memory couldn’t be changed."
            invalidate()
            return false
        }
    }
}

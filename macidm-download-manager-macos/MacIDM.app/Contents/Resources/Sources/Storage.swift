import Foundation

// MARK: - Thread-Safe Atomic JSON Persistence (Downloads, Queues & Settings)

final class AppStorage {
    static let shared = AppStorage()

    private let lock = NSRecursiveLock()
    let fileURL: URL
    private var state: PersistedState

    init(fileURL: URL? = nil) {
        if let custom = fileURL {
            self.fileURL = custom
        } else {
            self.fileURL = IDMConstants.appSupportDir.appendingPathComponent("state.json")
        }
        try? FileManager.default.createDirectory(
            at: self.fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        _ = IDMConstants.tempSegmentsDir

        if let data = try? Data(contentsOf: self.fileURL),
           let decoded = try? JSONDecoder().decode(PersistedState.self, from: data) {
            self.state = decoded
        } else {
            self.state = PersistedState()
        }
    }

    private func saveLocked() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(state) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    @discardableResult
    func recoverInterruptedDownloads() -> Int {
        lock.lock(); defer { lock.unlock() }
        var count = 0
        for i in state.downloads.indices {
            if IDMConstants.activeStatuses.contains(state.downloads[i].status) {
                state.downloads[i].status = IDMConstants.statusPaused
                count += 1
            }
        }
        if count > 0 { saveLocked() }
        return count
    }

    func getSettings() -> AppSettings {
        lock.lock(); defer { lock.unlock() }
        return state.settings
    }

    func updateSettings(_ update: (inout AppSettings) -> Void) {
        lock.lock(); defer { lock.unlock() }
        update(&state.settings)
        saveLocked()
    }

    @discardableResult
    func addDownload(
        url: String,
        filename: String,
        savePath: String,
        category: String = "General",
        queueName: String = "Main Download Queue",
        totalSize: Int64 = -1,
        resumable: Bool = false,
        numSegments: Int = 8,
        description: String = "",
        authUser: String = "",
        authPass: String = "",
        status: String = IDMConstants.statusPaused
    ) -> DownloadRecord {
        lock.lock(); defer { lock.unlock() }
        let now = IDMConstants.nowDisplayString()
        let rec = DownloadRecord(
            id: state.nextId,
            url: url,
            filename: filename,
            savePath: savePath,
            category: category,
            queueName: queueName,
            totalSize: totalSize,
            downloadedSize: 0,
            status: status,
            resumable: resumable,
            numSegments: max(1, min(16, numSegments)),
            segments: [],
            description: description,
            authUser: authUser,
            authPass: authPass,
            lastTryDate: now,
            createdAt: now,
            errorMessage: ""
        )
        state.nextId += 1
        state.downloads.append(rec)
        saveLocked()
        return rec
    }

    func getDownload(id: Int) -> DownloadRecord? {
        lock.lock(); defer { lock.unlock() }
        return state.downloads.first { $0.id == id }
    }

    func listDownloads() -> [DownloadRecord] {
        lock.lock(); defer { lock.unlock() }
        return state.downloads.sorted { $0.id > $1.id }
    }

    func updateDownload(id: Int, persist: Bool = true, _ mutate: (inout DownloadRecord) -> Void) {
        lock.lock(); defer { lock.unlock() }
        guard let idx = state.downloads.firstIndex(where: { $0.id == id }) else { return }
        mutate(&state.downloads[idx])
        if persist { saveLocked() }
    }

    func deleteDownload(id: Int) {
        lock.lock(); defer { lock.unlock() }
        state.downloads.removeAll { $0.id == id }
        saveLocked()
    }

    func deleteCompleted() -> [Int] {
        lock.lock(); defer { lock.unlock() }
        let ids = state.downloads.filter { $0.status == IDMConstants.statusComplete }.map { $0.id }
        state.downloads.removeAll { $0.status == IDMConstants.statusComplete }
        saveLocked()
        return ids
    }
}

import Foundation
import AppKit
import ImageIO
import CoreGraphics

// MARK: - Core Constants & Safety Helpers

enum MBConstants {
    static let appName = "MacBooster 8"
    static let bundleId = "com.iobit.MacBooster8"
    static let appVersion = "8.2.0"
    static let virusDBVersion = "2026.12.21"

    static let partialHashBytes = 8192
    static let fullHashChunkBytes = 4 * 1024 * 1024

    static let imageExts: Set<String> = [".jpg", ".jpeg", ".png", ".gif", ".bmp", ".webp", ".tiff", ".tif", ".heic", ".heif", ".svg", ".raw"]
    static let videoExts: Set<String> = [".mp4", ".mov", ".mkv", ".avi", ".wmv", ".flv", ".webm", ".m4v", ".mpg", ".mpeg"]
    static let audioExts: Set<String> = [".mp3", ".wav", ".flac", ".aac", ".m4a", ".ogg", ".wma", ".aiff", ".alac", ".opus"]
    static let docExts: Set<String> = [".pdf", ".doc", ".docx", ".xls", ".xlsx", ".ppt", ".pptx", ".txt", ".md", ".rtf", ".csv", ".pages", ".numbers", ".key"]
    static let archiveExts: Set<String> = [".zip", ".rar", ".7z", ".tar", ".gz", ".bz2", ".xz", ".dmg", ".iso", ".pkg"]
    static let codeExts: Set<String> = [".py", ".js", ".ts", ".swift", ".c", ".cpp", ".h", ".java", ".go", ".rs", ".html", ".css", ".json", ".xml", ".yaml", ".yml", ".sh"]
    static let appExts: Set<String> = [".app", ".exe", ".msi", ".apk", ".ipa"]

    static let defaultExcludeDirs: Set<String> = [
        ".git", ".svn", ".hg", "node_modules", "__pycache__", ".Trash",
        ".Spotlight-V100", ".fseventsd", ".DocumentRevisions-V100"
    ]

    static let malwarePatterns: [(name: String, keyword: String)] = [
        ("Adware.Genieo", "genieo"),
        ("Adware.VSearch", "vsearch"),
        ("Adware.Pirrit", "pirrit"),
        ("Adware.SearchBaron", "searchbaron"),
        ("Adware.SearchMarquis", "searchmarquis"),
        ("Adware.Shlayer", "shlayer"),
        ("PUP.MacKeeper", "mackeeper"),
        ("PUP.AdvancedMacCleaner", "advancedmaccleaner"),
        ("Adware.Bundlore", "bundlore"),
        ("Adware.CrossRider", "crossrider"),
        ("Adware.Spigot", "spigot"),
        ("Adware.OperatorMac", "operatormac"),
        ("Trojan.OSX.FakeAV", "macdefender")
    ]

    // Split EICAR test string so static AV scanners do not false-flag source code
    static let eicarSignature: Data = {
        let p1 = "X5O!P%@AP[4\\PZX54(P^)7CC)7}$"
        let p2 = "EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*"
        return Data((p1 + p2).utf8)
    }()

    static let criticalProtectedPaths: Set<String> = [
        "/", "/System", "/usr", "/bin", "/sbin", "/etc", "/var", "/private",
        "/Library", "/Applications", "/Users"
    ]

    static func detectCategory(_ pathOrName: String) -> String {
        let ext = "." + URL(fileURLWithPath: pathOrName).pathExtension.lowercased()
        if imageExts.contains(ext) { return "Images" }
        if videoExts.contains(ext) { return "Videos" }
        if audioExts.contains(ext) { return "Audio" }
        if docExts.contains(ext) { return "Documents" }
        if archiveExts.contains(ext) { return "Archives" }
        if codeExts.contains(ext) { return "Code" }
        if appExts.contains(ext) { return "Apps" }
        return "Other"
    }

    static func formatSize(_ bytes: Int64) -> String {
        let val = Double(max(0, bytes))
        let units = ["B", "KB", "MB", "GB", "TB"]
        var cur = val
        for u in units {
            if cur < 1024.0 || u == "TB" {
                return u == "B" ? "\(Int64(cur)) B" : String(format: "%.2f %@", cur, u)
            }
            cur /= 1024.0
        }
        return String(format: "%.2f TB", cur)
    }

    static func isCriticalPath(_ path: String) -> Bool {
        let resolved = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
        if criticalProtectedPaths.contains(resolved) { return true }
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.resolvingSymlinksInPath().path
        if resolved == home { return true }
        return false
    }

    static func uniqueDestPath(in dir: URL, filename: String) -> URL {
        let fm = FileManager.default
        let candidate = dir.appendingPathComponent(filename)
        if !fm.fileExists(atPath: candidate.path) { return candidate }
        let ext = candidate.pathExtension
        let stem = candidate.deletingPathExtension().lastPathComponent
        var idx = 1
        while true {
            let name = ext.isEmpty ? "\(stem) (\(idx))" : "\(stem) (\(idx)).\(ext)"
            let alt = dir.appendingPathComponent(name)
            if !fm.fileExists(atPath: alt.path) { return alt }
            idx += 1
        }
    }

    static func nowTimestamp() -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return df.string(from: Date())
    }
}

// MARK: - NSColor Hex Helper

extension NSColor {
    convenience init(hex: String, alpha: CGFloat = 1.0) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var rgb: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&rgb)
        let r = CGFloat((rgb >> 16) & 0xFF) / 255.0
        let g = CGFloat((rgb >> 8) & 0xFF) / 255.0
        let b = CGFloat(rgb & 0xFF) / 255.0
        self.init(srgbRed: r, green: g, blue: b, alpha: alpha)
    }
}

// MARK: - Data Models

struct AppSettings: Codable {
    var minLargeMB: Double = 50
    var minOldDays: Int = 90
    var dupMinBytes: Int64 = 1
    var photoThreshold: Double = 88
    var safeTrash: Bool = true
    var maxWorkers: Int = min(12, max(4, ProcessInfo.processInfo.activeProcessorCount))
    var autoUpdateDB: Bool = true
}

struct IgnoreItem: Codable {
    let id: Int
    let path: String
    let module: String
    let addedAt: String
}

struct ActionRecord: Codable {
    let id: Int
    let batchId: String
    let module: String
    let actionType: String // "trash" or "delete"
    let srcPath: String
    let dstPath: String?
    let fileSize: Int64
    var restored: Bool
    let createdAt: String
}

struct PersistedState: Codable {
    var settings: AppSettings = AppSettings()
    var nextIgnoreId: Int = 1
    var nextActionId: Int = 1
    var ignoreList: [IgnoreItem] = []
    var actions: [ActionRecord] = []
}

struct JunkItem: Codable {
    let name: String
    let path: String
    let size: Int64
    let fileCount: Int
    var selected: Bool
}

struct JunkCategory: Codable {
    let id: String
    let title: String
    let basePath: String
    let size: Int64
    let count: Int
    var items: [JunkItem]
}

struct JunkScanResult: Codable {
    let totalBytes: Int64
    let totalItems: Int
    var categories: [JunkCategory]
}

struct ThreatItem: Codable {
    let threatName: String
    let severity: String
    let category: String
    let name: String
    let path: String
    let size: Int64
    var selected: Bool
}

struct MalwareScanResult: Codable {
    let dbVersion: String
    let scannedFiles: Int
    let threatCount: Int
    var threats: [ThreatItem]
    let status: String // "Safe" or "Dangerous"
}

struct TurboTask: Codable {
    let id: String
    let title: String
    let description: String
    let impact: String
    var selected: Bool
}

struct TurboScanResult: Codable {
    let issueCount: Int
    var tasks: [TurboTask]
}

struct TurboRunResult: Codable {
    let boostedCount: Int
    let completed: [String]
    let message: String
}

struct ProcessMemInfo: Codable {
    let pid: Int
    let name: String
    let rssBytes: Int64
}

struct MemoryStatus: Codable {
    let totalBytes: Int64
    let usedBytes: Int64
    let freeBytes: Int64
    let cleanableBytes: Int64
    let usedPercent: Double
    let processes: [ProcessMemInfo]
}

struct MemoryCleanResult: Codable {
    let freedBytes: Int64
    let status: MemoryStatus
    let message: String
}

struct StartupItem: Codable {
    let label: String
    let scope: String
    var path: String
    let program: String
    var enabled: Bool
    let writable: Bool
}

struct PrivacyItem: Codable {
    let label: String
    let path: String
    let size: Int64
    var selected: Bool
}

struct PrivacyGroup: Codable {
    let id: String
    let title: String
    let description: String
    let size: Int64
    var items: [PrivacyItem]
}

struct PrivacyScanResult: Codable {
    let totalItems: Int
    let totalBytes: Int64
    let firewallEnabled: Bool?
    var groups: [PrivacyGroup]
}

struct AppAssociatedItem: Codable {
    let name: String
    let path: String
    let size: Int64
}

struct InstalledAppInfo: Codable {
    let name: String
    let bundleId: String
    let version: String
    let path: String
    let appSize: Int64
    let totalSize: Int64
    let associated: [AppAssociatedItem]
}

struct LargeFileItem: Codable {
    let name: String
    let path: String
    let size: Int64
    let mtime: TimeInterval
    let category: String
    var selected: Bool
}

struct LargeScanResult: Codable {
    let scannedFiles: Int
    let totalBytes: Int64
    var files: [LargeFileItem]
}

struct DuplicateFile: Codable {
    let path: String
    let name: String
    let size: Int64
    let mtime: TimeInterval
    var selected: Bool
}

struct DuplicateGroup: Codable {
    let id: String
    let name: String
    let category: String
    let size: Int64
    let wastedBytes: Int64
    let sha256: String
    var files: [DuplicateFile]
}

struct DuplicateScanResult: Codable {
    let elapsedSec: Double
    let totalFilesScanned: Int
    let groupCount: Int
    let duplicateCopies: Int
    let wastedBytes: Int64
    var groups: [DuplicateGroup]
}

struct SimilarPhotoFile: Codable {
    let path: String
    let name: String
    let size: Int64
    let width: Int
    let height: Int
    var selected: Bool
}

struct SimilarPhotoGroup: Codable {
    let id: String
    let similarity: Double
    let wastedBytes: Int64
    var files: [SimilarPhotoFile]
}

struct PhotoScanResult: Codable {
    let imagesScanned: Int
    let imagesHashed: Int
    let groupCount: Int
    let wastedBytes: Int64
    var groups: [SimilarPhotoGroup]
}

struct RemoveResult: Codable {
    let batchId: String
    let succeededCount: Int
    let failedCount: Int
    let reclaimedBytes: Int64
    let failedMessages: [String]
}

struct RestoreResult: Codable {
    let ok: Bool
    let restoredTo: String?
    let error: String?
}

struct SystemStatusResult: Codable {
    let health: String // "Good", "Poor", "Dangerous"
    let junk: JunkScanResult
    let security: MalwareScanResult
    let turbo: TurboScanResult
    let memory: MemoryStatus
}

// MARK: - Thread-Safe JSON AppStore

final class AppStore {
    static let shared = AppStore()

    private let lock = NSRecursiveLock()
    let fileURL: URL
    private var state: PersistedState

    init(fileURL: URL? = nil) {
        if let custom = fileURL {
            self.fileURL = custom
        } else {
            let dir = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/MacBooster8", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            self.fileURL = dir.appendingPathComponent("state.json")
        }
        try? FileManager.default.createDirectory(at: self.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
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

    func getSettings() -> AppSettings {
        lock.lock(); defer { lock.unlock() }
        return state.settings
    }

    func updateSettings(_ newSettings: AppSettings) {
        lock.lock(); defer { lock.unlock() }
        state.settings = newSettings
        saveLocked()
    }

    func listIgnores() -> [IgnoreItem] {
        lock.lock(); defer { lock.unlock() }
        return state.ignoreList.sorted { $0.id > $1.id }
    }

    func getIgnoreSet() -> Set<String> {
        lock.lock(); defer { lock.unlock() }
        return Set(state.ignoreList.map { $0.path })
    }

    @discardableResult
    func addIgnore(path: String, module: String = "all") -> IgnoreItem {
        let norm = (path as NSString).expandingTildeInPath
        lock.lock(); defer { lock.unlock() }
        state.ignoreList.removeAll { $0.path == norm }
        let item = IgnoreItem(id: state.nextIgnoreId, path: norm, module: module, addedAt: MBConstants.nowTimestamp())
        state.nextIgnoreId += 1
        state.ignoreList.append(item)
        saveLocked()
        return item
    }

    func removeIgnore(id: Int) {
        lock.lock(); defer { lock.unlock() }
        state.ignoreList.removeAll { $0.id == id }
        saveLocked()
    }

    @discardableResult
    func recordAction(batchId: String, module: String, actionType: String, srcPath: String, dstPath: String?, fileSize: Int64) -> Int {
        lock.lock(); defer { lock.unlock() }
        let id = state.nextActionId
        state.nextActionId += 1
        let rec = ActionRecord(
            id: id,
            batchId: batchId,
            module: module,
            actionType: actionType,
            srcPath: srcPath,
            dstPath: dstPath,
            fileSize: fileSize,
            restored: false,
            createdAt: MBConstants.nowTimestamp()
        )
        state.actions.append(rec)
        if state.actions.count > 1000 {
            state.actions.removeFirst(state.actions.count - 1000)
        }
        saveLocked()
        return id
    }

    func listActions(limit: Int = 200) -> [ActionRecord] {
        lock.lock(); defer { lock.unlock() }
        return Array(state.actions.reversed().prefix(max(1, min(1000, limit))))
    }

    func getAction(id: Int) -> ActionRecord? {
        lock.lock(); defer { lock.unlock() }
        return state.actions.first { $0.id == id }
    }

    func markRestored(id: Int) {
        lock.lock(); defer { lock.unlock() }
        if let idx = state.actions.firstIndex(where: { $0.id == id }) {
            state.actions[idx].restored = true
            saveLocked()
        }
    }

    func clearActions() {
        lock.lock(); defer { lock.unlock() }
        state.actions.removeAll()
        saveLocked()
    }

    func totalReclaimedBytes() -> Int64 {
        lock.lock(); defer { lock.unlock() }
        return state.actions.filter { !$0.restored }.reduce(0) { $0 + $1.fileSize }
    }
}

// MARK: - Native ImageIO Asset & Perceptual dHash Loader

final class ImageIOHelper {
    static let shared = ImageIOHelper()
    private let cache = NSCache<NSString, NSImage>()

    func loadBundledAsset(_ name: String) -> NSImage? {
        let key = "bundle:\(name)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let resURL = Bundle.main.resourceURL else { return nil }
        let url = resURL.appendingPathComponent("assets").appendingPathComponent(name)
        guard let img = loadThumbnail(at: url, maxPixelSize: 256) else { return nil }
        cache.setObject(img, forKey: key)
        return img
    }

    func loadThumbnail(at url: URL, maxPixelSize: Int = 180) -> NSImage? {
        let key = "thumb:\(url.path):\(maxPixelSize)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        let nsImg = NSImage(cgImage: cgImg, size: NSSize(width: cgImg.width, height: cgImg.height))
        cache.setObject(nsImg, forKey: key)
        return nsImg
    }

    /// Native Apple ImageIO + CoreGraphics 64-bit Perceptual dHash (zero sips / zero Pillow)
    func computeDHash(at url: URL) -> (hash: UInt64, width: Int, height: Int)? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        var origW = 0
        var origH = 0
        if let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
            origW = (props[kCGImagePropertyPixelWidth] as? Int) ?? 0
            origH = (props[kCGImagePropertyPixelHeight] as? Int) ?? 0
        }

        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 64
        ]
        guard let cgImg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        if origW == 0 { origW = cgImg.width }
        if origH == 0 { origH = cgImg.height }

        let w = 9
        let h = 8
        var pixels = [UInt8](repeating: 0, count: w * h)
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: &pixels,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }

        ctx.interpolationQuality = .medium
        ctx.draw(cgImg, in: CGRect(x: 0, y: 0, width: w, height: h))

        var bits: UInt64 = 0
        for row in 0..<h {
            let off = row * w
            for col in 0..<8 {
                bits = (bits << 1) | (pixels[off + col] > pixels[off + col + 1] ? 1 : 0)
            }
        }
        return (bits, origW, origH)
    }
}

import Foundation
import AppKit
import ImageIO

// MARK: - Constants & Formatters

enum IDMConstants {
    static let appName = "MacIDM"
    static let appVersion = "2.0.0"
    static let bundleId = "com.macidm.downloadmanager"
    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    static var appSupportDir: URL {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/\(appName)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var tempSegmentsDir: URL {
        let dir = appSupportDir.appendingPathComponent("temp_segments", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var defaultDownloadDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Downloads/\(appName)", isDirectory: true)
    }

    static let categories = ["Compressed", "Documents", "Music", "Programs", "Video", "Torrents", "General"]
    static let defaultQueues = ["Main Download Queue", "Synchronization Queue"]

    static let categoryExtensions: [String: Set<String>] = [
        "Compressed": [".zip", ".rar", ".7z", ".tar", ".gz", ".bz2", ".xz", ".tgz", ".tbz2", ".zst"],
        "Documents": [".pdf", ".doc", ".docx", ".xls", ".xlsx", ".ppt", ".pptx", ".txt", ".rtf", ".csv", ".odt", ".ods", ".odp", ".epub", ".md", ".pages", ".numbers", ".key"],
        "Music": [".mp3", ".wav", ".flac", ".aac", ".m4a", ".ogg", ".wma", ".opus", ".aiff"],
        "Programs": [".dmg", ".pkg", ".app", ".iso", ".exe", ".msi", ".deb", ".rpm", ".sh", ".bin", ".apk", ".ipa"],
        "Video": [".mp4", ".mkv", ".avi", ".mov", ".wmv", ".flv", ".webm", ".m4v", ".mpeg", ".mpg", ".3gp", ".ts"],
        "Torrents": [".torrent"]
    ]

    static let allDownloadableExtensions: Set<String> = {
        var s = Set<String>()
        for exts in categoryExtensions.values { s.formUnion(exts) }
        return s
    }()

    static let statusQueued = "Queued"
    static let statusConnecting = "Connecting..."
    static let statusDownloading = "Downloading"
    static let statusPaused = "Paused"
    static let statusMerging = "Rebuilding..."
    static let statusComplete = "Complete"
    static let statusError = "Error"

    static let activeStatuses: Set<String> = [statusDownloading, statusConnecting, statusMerging]

    static func isTorrentSource(_ source: String) -> Bool {
        let s = source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.hasPrefix("magnet:?") { return true }
        if s.hasSuffix(".torrent") { return true }
        if let url = URL(string: s), url.pathExtension.lowercased() == "torrent" { return true }
        return false
    }

    static func detectCategory(filename: String, contentType: String = "") -> String {
        let ext = "." + URL(fileURLWithPath: filename).pathExtension.lowercased()
        if ext.count > 1 {
            for (cat, exts) in categoryExtensions where exts.contains(ext) {
                return cat
            }
        }
        let ct = contentType.lowercased()
        if ct.hasPrefix("video/") { return "Video" }
        if ct.hasPrefix("audio/") { return "Music" }
        if ct.contains("zip") || ct.contains("rar") || ct.contains("7z") || ct.contains("tar") || ct.contains("gzip") || ct.contains("compressed") {
            return "Compressed"
        }
        if ct.contains("pdf") || ct.contains("msword") || ct.contains("document") || ct.contains("spreadsheet") || ct.contains("presentation") || ct.hasPrefix("text/") {
            return "Documents"
        }
        if ct.contains("apple-diskimage") || ct.contains("octet-stream") || ct.contains("x-executable") || ct.contains("installer") {
            return "Programs"
        }
        return "General"
    }

    static func sanitizeFilename(_ raw: String) -> String {
        let invalid = CharacterSet(charactersIn: "/:\\*?\"<>|\0\r\n")
        let cleaned = raw.components(separatedBy: invalid).joined(separator: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "download.bin" : cleaned
    }

    static func uniqueSavePath(_ path: String) -> String {
        let fm = FileManager.default
        if !fm.fileExists(atPath: path) { return path }
        let url = URL(fileURLWithPath: path)
        let dir = url.deletingLastPathComponent()
        let ext = url.pathExtension
        let stem = url.deletingPathExtension().lastPathComponent
        var idx = 1
        while true {
            let candidateName = ext.isEmpty ? "\(stem) (\(idx))" : "\(stem) (\(idx)).\(ext)"
            let cand = dir.appendingPathComponent(candidateName).path
            if !fm.fileExists(atPath: cand) { return cand }
            idx += 1
        }
    }

    static func formatSize(_ bytes: Int64) -> String {
        if bytes < 0 { return "Unknown" }
        var val = Double(bytes)
        let units = ["B", "KB", "MB", "GB", "TB"]
        for u in units {
            if val < 1024.0 || u == "TB" {
                return u == "B" ? "\(Int64(val)) B" : String(format: "%.2f %@", val, u)
            }
            val /= 1024.0
        }
        return String(format: "%.2f TB", val)
    }

    static func formatSpeed(_ bps: Double) -> String {
        if bps <= 0 { return "" }
        var val = bps
        let units = ["B/sec", "KB/sec", "MB/sec", "GB/sec"]
        for u in units {
            if val < 1024.0 || u == "GB/sec" {
                return String(format: "%.2f %@", val, u)
            }
            val /= 1024.0
        }
        return String(format: "%.2f GB/sec", val)
    }

    static func formatETA(_ seconds: Double?) -> String {
        guard let s = seconds, s >= 0, s <= 86400 * 30 else { return "" }
        let total = Int(s)
        if total < 60 { return "\(total) sec" }
        let mins = total / 60
        let secs = total % 60
        if mins < 60 { return "\(mins) min \(secs) sec" }
        let hrs = mins / 60
        let remMins = mins % 60
        return "\(hrs) hr \(remMins) min"
    }

    static func nowDisplayString() -> String {
        let df = DateFormatter()
        df.dateFormat = "MMM dd yyyy HH:mm"
        return df.string(from: Date())
    }
}

// MARK: - Core Data Models

struct SegmentState: Codable {
    var index: Int
    var start: Int64
    var end: Int64
    var downloaded: Int64
    var status: String
}

struct DownloadRecord: Codable {
    var id: Int
    var url: String
    var filename: String
    var savePath: String
    var category: String
    var queueName: String
    var totalSize: Int64
    var downloadedSize: Int64
    var status: String
    var resumable: Bool
    var numSegments: Int
    var segments: [SegmentState]
    var description: String
    var authUser: String
    var authPass: String
    var lastTryDate: String
    var createdAt: String
    var errorMessage: String
}

struct AppSettings: Codable {
    var maxConnections: Int = 8
    var maxSimultaneous: Int = 4
    var downloadDir: String = IDMConstants.defaultDownloadDir.path
    var speedLimitEnabled: Bool = false
    var speedLimitKBps: Int = 0
    var clipboardMonitor: Bool = true
    var showCompleteDialog: Bool = true
    var userAgent: String = IDMConstants.userAgent
    var timeoutSec: Int = 30
    var retries: Int = 3
    var theme: String = "dark"
    var schedQueue: String = "Main Download Queue"
    var schedStart: String = ""
    var schedStop: String = ""
}

struct PersistedState: Codable {
    var nextId: Int = 1
    var downloads: [DownloadRecord] = []
    var settings: AppSettings = AppSettings()
}

struct ProbeResult {
    var finalURL: String
    var filename: String
    var totalSize: Int64
    var resumable: Bool
    var contentType: String
    var category: String
    var error: String?
}

struct ProgressPayload {
    var downloadId: Int
    var status: String
    var totalSize: Int64
    var downloadedSize: Int64
    var speedBps: Double
    var etaSec: Double?
    var resumable: Bool
    var segments: [SegmentState]
    var errorMessage: String
}

struct GrabbedLink {
    var url: String
    var filename: String
    var category: String
    var selected: Bool = true
}

// MARK: - Native ImageIO Icon Loader (Light & Dark PNG Assets)

final class IconLoader {
    static let shared = IconLoader()
    private let cache = NSCache<NSString, NSImage>()

    func loadIcon(named name: String, theme: String, size: NSSize = NSSize(width: 24, height: 24)) -> NSImage? {
        let key = "\(theme):\(name):\(Int(size.width))x\(Int(size.height))" as NSString
        if let cached = cache.object(forKey: key) { return cached }

        guard let base = iconsBaseDir() else { return nil }
        let candidates = [
            base.appendingPathComponent(theme).appendingPathComponent("\(name).png"),
            base.appendingPathComponent("\(name).png")
        ]
        for url in candidates {
            if let img = decodePNG(at: url, maxPixel: Int(max(size.width, size.height) * 2)) {
                img.size = size
                cache.setObject(img, forKey: key)
                return img
            }
        }
        return nil
    }

    func loadAppIcon(size: NSSize = NSSize(width: 64, height: 64)) -> NSImage? {
        guard let base = iconsBaseDir() else { return nil }
        let url = base.appendingPathComponent("app_icon_512.png")
        if let img = decodePNG(at: url, maxPixel: Int(max(size.width, size.height) * 2)) {
            img.size = size
            return img
        }
        return nil
    }

    private func iconsBaseDir() -> URL? {
        if let res = Bundle.main.resourceURL {
            let p = res.appendingPathComponent("icons", isDirectory: true)
            if FileManager.default.fileExists(atPath: p.path) { return p }
        }
        let exe = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        let fallback = exe.deletingLastPathComponent().appendingPathComponent("Resources/icons", isDirectory: true)
        return FileManager.default.fileExists(atPath: fallback.path) ? fallback : nil
    }

    private func decodePNG(at url: URL, maxPixel: Int) -> NSImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(32, maxPixel)
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}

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

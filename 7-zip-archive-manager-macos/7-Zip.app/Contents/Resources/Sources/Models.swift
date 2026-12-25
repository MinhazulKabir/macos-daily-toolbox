import Foundation
import AppKit
import ImageIO
import CryptoKit
import UniformTypeIdentifiers

// MARK: - Archive Entry Model

struct ArchiveEntry: Sendable {
    var path: String
    var size: Int64
    var packedSize: Int64
    var modified: String
    var attributes: String
    var isDir: Bool
    var encrypted: Bool
    var crc: String

    var name: String {
        let trimmed = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if trimmed.isEmpty { return path }
        return (trimmed as NSString).lastPathComponent
    }
}

// MARK: - Pre-Formatted Panel Row Item (Zero Allocation During Table Scrolling)

struct FileRowItem {
    var name: String
    var fullPath: String
    var internalPath: String?
    var isDir: Bool
    var isArchive: Bool
    var isParentLink: Bool
    var size: Int64
    var packedSize: Int64
    var sizeText: String
    var packedText: String
    var modified: String
    var modifiedTimestamp: TimeInterval
    var attributes: String
    var encrypted: Bool
    var iconKey: String
}

// MARK: - App Configuration

struct AppConfig: Codable {
    var theme: String
    var showHidden: Bool
    var twoPanels: Bool
    var favorites: [String]
    var custom7zPath: String
    var viewLayout: String

    enum CodingKeys: String, CodingKey {
        case theme, showHidden, twoPanels, favorites, custom7zPath, viewLayout
    }

    init(theme: String, showHidden: Bool, twoPanels: Bool, favorites: [String], custom7zPath: String, viewLayout: String = "list") {
        self.theme = theme
        self.showHidden = showHidden
        self.twoPanels = twoPanels
        self.favorites = favorites
        self.custom7zPath = custom7zPath
        self.viewLayout = viewLayout
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let def = AppConfig.defaultConfig
        theme = (try? c.decode(String.self, forKey: .theme)) ?? def.theme
        showHidden = (try? c.decode(Bool.self, forKey: .showHidden)) ?? def.showHidden
        twoPanels = (try? c.decode(Bool.self, forKey: .twoPanels)) ?? def.twoPanels
        favorites = (try? c.decode([String].self, forKey: .favorites)) ?? def.favorites
        custom7zPath = (try? c.decode(String.self, forKey: .custom7zPath)) ?? def.custom7zPath
        viewLayout = (try? c.decode(String.self, forKey: .viewLayout)) ?? "list"
    }

    static var defaultConfig: AppConfig {
        let home = NSHomeDirectory()
        return AppConfig(
            theme: "system",
            showHidden: false,
            twoPanels: false,
            favorites: [
                home,
                (home as NSString).appendingPathComponent("Desktop"),
                (home as NSString).appendingPathComponent("Documents"),
                (home as NSString).appendingPathComponent("Downloads")
            ],
            custom7zPath: "",
            viewLayout: "list"
        )
    }

    static var configURL: URL {
        URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".7zip_mac_config.json")
    }

    static func load() -> AppConfig {
        guard let data = try? Data(contentsOf: configURL),
              let cfg = try? JSONDecoder().decode(AppConfig.self, from: data) else {
            return .defaultConfig
        }
        return cfg
    }

    func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(self) {
            try? data.write(to: AppConfig.configURL, options: .atomic)
        }
    }
}

// MARK: - Archive Format & Utility Helpers

enum ArchiveHelpers {
    static let archiveExtensions: Set<String> = [
        "7z", "zip", "tar", "gz", "tgz", "bz2", "tbz", "tbz2",
        "xz", "txz", "rar", "iso", "cab", "cpio", "xar", "zst"
    ]

    static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "heic", "heif",
        "tiff", "tif", "bmp", "ico", "icns", "svg", "avif"
    ]

    static let codeExtensions: Set<String> = [
        "swift", "py", "js", "ts", "jsx", "tsx", "c", "cpp", "h", "hpp",
        "m", "mm", "rs", "go", "java", "kt", "rb", "php", "sh", "zsh",
        "bash", "json", "xml", "plist", "yaml", "yml", "toml", "html",
        "css", "sql", "md", "txt"
    ]

    static func isArchiveFile(_ path: String) -> Bool {
        let lower = path.lowercased()
        if lower.hasSuffix(".tar.gz") || lower.hasSuffix(".tar.bz2") ||
           lower.hasSuffix(".tar.xz") || lower.hasSuffix(".tar.zst") {
            return true
        }
        let ext = (lower as NSString).pathExtension
        return archiveExtensions.contains(ext)
    }

    static func isImageFile(_ path: String) -> Bool {
        let ext = (path.lowercased() as NSString).pathExtension
        return imageExtensions.contains(ext)
    }

    static func isCodeFile(_ path: String) -> Bool {
        let ext = (path.lowercased() as NSString).pathExtension
        return codeExtensions.contains(ext)
    }

    static func iconKeyForItem(name: String, isDir: Bool, isArchive: Bool, isParentLink: Bool) -> String {
        if isParentLink { return "up" }
        if isDir { return "row_folder" }
        if isArchive { return "row_archive" }
        let lower = name.lowercased()
        if lower.hasSuffix(".pdf") { return "row_pdf" }
        if isImageFile(lower) { return "row_image" }
        if isCodeFile(lower) { return "row_code" }
        return "row_file"
    }

    static func stripArchiveExtension(_ filename: String) -> String {
        let lower = filename.lowercased()
        for compound in [".tar.gz", ".tar.bz2", ".tar.xz", ".tar.zst"] {
            if lower.hasSuffix(compound) {
                return String(filename.dropLast(compound.count))
            }
        }
        let ext = (filename as NSString).pathExtension
        if !ext.isEmpty {
            return (filename as NSString).deletingPathExtension
        }
        return filename + "_extracted"
    }

    private static let decimalLock = NSLock()
    private static let decimalFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return f
    }()

    static func formatSize(_ bytes: Int64) -> String {
        if bytes < 0 { return "" }
        decimalLock.lock()
        defer { decimalLock.unlock() }
        return decimalFormatter.string(from: NSNumber(value: bytes)) ?? "\(bytes)"
    }

    static func formatHumanSize(_ bytes: Int64) -> String {
        if bytes < 0 { return "" }
        if bytes < 1024 { return "\(bytes) B" }
        let kb = Double(bytes) / 1024.0
        if kb < 1024.0 { return String(format: "%.1f KB", kb) }
        let mb = kb / 1024.0
        if mb < 1024.0 { return String(format: "%.2f MB", mb) }
        let gb = mb / 1024.0
        if gb < 1024.0 { return String(format: "%.2f GB", gb) }
        return String(format: "%.2f TB", gb / 1024.0)
    }

    static func parseVolumeSize(_ spec: String) -> Int64? {
        let cleaned = spec.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if cleaned.isEmpty { return nil }
        let multipliers: [(String, Int64)] = [
            ("GB", 1024 * 1024 * 1024),
            ("G",  1024 * 1024 * 1024),
            ("MB", 1024 * 1024),
            ("M",  1024 * 1024),
            ("KB", 1024),
            ("K",  1024),
            ("B",  1)
        ]
        for (suffix, mult) in multipliers {
            if cleaned.hasSuffix(suffix) {
                let numPart = String(cleaned.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
                if let val = Double(numPart), val > 0 {
                    return Int64(val * Double(mult))
                }
                return nil
            }
        }
        if let val = Int64(cleaned), val > 0 {
            return val
        }
        return nil
    }

    static func estimateMemoryUsageMB(format: String, level: Int, threads: Int) -> (compressMB: Int, decompressMB: Int) {
        let t = max(1, threads)
        switch format.lowercased() {
        case "7z":
            let dictMB: Int
            switch level {
            case 0: dictMB = 1
            case 1: dictMB = 2
            case 3: dictMB = 4
            case 5: dictMB = 16
            case 7: dictMB = 32
            default: dictMB = 64
            }
            return (dictMB * 10 + t * 12, dictMB + 8)
        case "tar.xz", "xz":
            let dictMB = level >= 7 ? 32 : 8
            return (dictMB * 8 + t * 8, dictMB + 4)
        case "tar.bz2", "bz2":
            return (8 * t, 4)
        default:
            return (max(4, 2 * t), 4)
        }
    }

    static func makeDateFormatter() -> DateFormatter {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm"
        df.locale = Locale(identifier: "en_US_POSIX")
        return df
    }

    static let dateFormatter: DateFormatter = makeDateFormatter()
}

// MARK: - Native ImageIO Asset & Preview Engine (Pre-Cached for 120Hz Smooth UI)

final class ImageIOAssetLoader {
    static let shared = ImageIOAssetLoader()

    private var iconCache: [String: NSImage] = [:]
    private let lock = NSLock()

    private lazy var iconsDirectory: URL? = {
        if let resURL = Bundle.main.resourceURL {
            let dir = resURL.appendingPathComponent("icons", isDirectory: true)
            if FileManager.default.fileExists(atPath: dir.path) {
                return dir
            }
        }
        let execURL = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        let contentsDir = execURL.deletingLastPathComponent().deletingLastPathComponent()
        let fallback = contentsDir.appendingPathComponent("Resources/icons", isDirectory: true)
        if FileManager.default.fileExists(atPath: fallback.path) {
            return fallback
        }
        return nil
    }()

    /// Pre-warms row icons in memory once at launch so scrolling does zero disk I/O.
    func prewarmRowIcons() {
        let rowKeys: [(String, String)] = [
            ("up", "arrow.uturn.up"),
            ("row_folder", "folder.fill"),
            ("row_archive", "archivebox.fill"),
            ("row_pdf", "doc.richtext"),
            ("row_image", "photo"),
            ("row_code", "chevron.left.forwardslash.chevron.right"),
            ("row_file", "doc")
        ]
        let sz = NSSize(width: 18, height: 18)
        for (name, sym) in rowKeys {
            _ = loadIcon(named: name, size: sz, sfSymbolFallback: sym)
        }
    }

    /// Loads an icon PNG via Apple's ImageIO framework with crisp Retina scaling.
    func loadIcon(named name: String, size: NSSize, sfSymbolFallback: String? = nil) -> NSImage? {
        let key = "\(name)_\(Int(size.width))x\(Int(size.height))"
        lock.lock()
        if let cached = iconCache[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        if let dir = iconsDirectory {
            let fileURL = dir.appendingPathComponent("\(name).png")
            if FileManager.default.fileExists(atPath: fileURL.path),
               let source = CGImageSourceCreateWithURL(fileURL as CFURL, nil),
               let cgImg = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                let img = NSImage(cgImage: cgImg, size: size)
                lock.lock()
                iconCache[key] = img
                lock.unlock()
                return img
            }
        }

        if let sym = sfSymbolFallback,
           let img = NSImage(systemSymbolName: sym, accessibilityDescription: name) {
            let config = NSImage.SymbolConfiguration(pointSize: size.height * 0.82, weight: .medium)
            let configured = img.withSymbolConfiguration(config) ?? img
            configured.size = size
            lock.lock()
            iconCache[key] = configured
            lock.unlock()
            return configured
        }
        return nil
    }

    /// Generates a fast, memory-safe thumbnail using Apple's ImageIO without decoding the full bitmap.
    func loadThumbnail(for url: URL, maxPixelSize: Int = 400) -> NSImage? {
        let sourceOpts: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOpts as CFDictionary) else {
            return nil
        }
        let thumbOpts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgThumb = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOpts as CFDictionary) else {
            return nil
        }
        return NSImage(cgImage: cgThumb, size: NSSize(width: cgThumb.width, height: cgThumb.height))
    }

    /// Extracts image metadata (dimensions, DPI, color model, depth, format) using ImageIO.
    func inspectImageMetadata(for url: URL) -> String? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return nil
        }
        var lines: [String] = []
        if let uti = CGImageSourceGetType(source) as String? {
            lines.append("Image Format (UTI): \(uti)")
        }
        if let w = props[kCGImagePropertyPixelWidth], let h = props[kCGImagePropertyPixelHeight] {
            lines.append("Dimensions: \(w) x \(h) px")
        }
        if let dpiX = props[kCGImagePropertyDPIWidth], let dpiY = props[kCGImagePropertyDPIHeight] {
            lines.append("Resolution: \(dpiX) x \(dpiY) DPI")
        }
        if let colorModel = props[kCGImagePropertyColorModel] {
            lines.append("Color Model: \(colorModel)")
        }
        if let depth = props[kCGImagePropertyDepth] {
            lines.append("Bit Depth: \(depth)-bit")
        }
        if let hasAlpha = props[kCGImagePropertyHasAlpha] as? Bool {
            lines.append("Alpha Channel: \(hasAlpha ? "Yes" : "No")")
        }
        let frameCount = CGImageSourceGetCount(source)
        if frameCount > 1 {
            lines.append("Frames / Pages: \(frameCount)")
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
}

// MARK: - Native Checksum Engine (CRC32, CRC64-XZ, SHA-256, SHA-512, MD5)

enum ChecksumEngine {
    private static let crc32Table: [UInt32] = {
        (0..<256).map { i -> UInt32 in
            var c = UInt32(i)
            for _ in 0..<8 {
                c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1)
            }
            return c
        }
    }()

    private static let crc64Table: [UInt64] = {
        let poly: UInt64 = 0xC96C5795D7870F42
        return (0..<256).map { i -> UInt64 in
            var c = UInt64(i)
            for _ in 0..<8 {
                c = (c & 1) != 0 ? (poly ^ (c >> 1)) : (c >> 1)
            }
            return c
        }
    }()

    static func crc32(of data: Data, initial: UInt32 = 0) -> UInt32 {
        var crc = ~initial
        data.withUnsafeBytes { rawBuf in
            guard let ptr = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return }
            let count = rawBuf.count
            for i in 0..<count {
                let idx = Int((crc ^ UInt32(ptr[i])) & 0xFF)
                crc = crc32Table[idx] ^ (crc >> 8)
            }
        }
        return ~crc
    }

    static func crc64(of data: Data, initial: UInt64 = 0) -> UInt64 {
        var crc = ~initial
        data.withUnsafeBytes { rawBuf in
            guard let ptr = rawBuf.bindMemory(to: UInt8.self).baseAddress else { return }
            let count = rawBuf.count
            for i in 0..<count {
                let idx = Int((crc ^ UInt64(ptr[i])) & 0xFF)
                crc = crc64Table[idx] ^ (crc >> 8)
            }
        }
        return ~crc
    }

    struct FileChecksumResult {
        let path: String
        let size: Int64
        let crc32Hex: String
        let crc64Hex: String
        let md5Hex: String
        let sha256Hex: String
        let sha512Hex: String
    }

    static func compute(for path: String) throws -> FileChecksumResult {
        let url = URL(fileURLWithPath: path)
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var c32: UInt32 = 0
        var c64: UInt64 = 0
        var sha256 = SHA256()
        var sha512 = SHA512()
        var md5 = Insecure.MD5()
        var totalBytes: Int64 = 0

        let chunkSize = 2 * 1024 * 1024 // 2 MB streaming chunks for high throughput
        while true {
            let chunk = handle.readData(ofLength: chunkSize)
            if chunk.isEmpty { break }
            totalBytes += Int64(chunk.count)
            c32 = crc32(of: chunk, initial: c32)
            c64 = crc64(of: chunk, initial: c64)
            sha256.update(data: chunk)
            sha512.update(data: chunk)
            md5.update(data: chunk)
        }

        let hexStr: ([UInt8]) -> String = { bytes in
            bytes.map { String(format: "%02x", $0) }.joined()
        }

        return FileChecksumResult(
            path: path,
            size: totalBytes,
            crc32Hex: String(format: "%08X", c32),
            crc64Hex: String(format: "%016llX", c64),
            md5Hex: hexStr(Array(md5.finalize())),
            sha256Hex: hexStr(Array(sha256.finalize())),
            sha512Hex: hexStr(Array(sha512.finalize()))
        )
    }
}

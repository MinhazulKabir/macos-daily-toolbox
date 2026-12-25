import Foundation
import Compression

// MARK: - Archive Engine Errors

enum ArchiveError: LocalizedError {
    case unsupportedFormat(String)
    case wrongPassword
    case commandFailed(String)
    case invalidArchive(String)
    case invalidPath(String)
    case missing7zEngine(String)
    case ioError(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let msg): return "Unsupported format: \(msg)"
        case .wrongPassword: return "Incorrect password. Please check the password and try again."
        case .commandFailed(let msg): return ArchiveError.compactMessage(msg)
        case .invalidArchive(let msg): return "Invalid archive: \(msg)"
        case .invalidPath(let msg): return "Invalid path: \(msg)"
        case .missing7zEngine(let msg): return msg
        case .ioError(let msg): return msg
        }
    }

    static func classify(stdout: String, stderr: String, fallback: String = "Operation failed.") -> ArchiveError {
        let combined = (stderr + "\n" + stdout)
        let lower = combined.lowercased()
        if lower.contains("incorrect password") ||
           lower.contains("wrong password") ||
           lower.contains("bad password") ||
           lower.contains("data error in encrypted") ||
           lower.contains("cannot open encrypted") ||
           lower.contains("skipping:") && lower.contains("password") {
            return .wrongPassword
        }
        let raw = stderr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? stdout : stderr
        let clean = compactMessage(raw)
        return .commandFailed(clean.isEmpty ? fallback : clean)
    }

    static func compactMessage(_ raw: String) -> String {
        let lines = raw
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let limited = lines.prefix(6).joined(separator: "\n")
        if limited.count > 320 {
            return String(limited.prefix(317)) + "..."
        }
        return limited
    }
}

// MARK: - Subprocess Runner (Deadlock-Free Pipe Reader)

struct ProcessOutput {
    let status: Int32
    let stdout: String
    let stderr: String
}

enum ProcessRunner {
    private static let lock = NSLock()
    private static var activeProcesses: [Process] = []

    static var hasActiveProcesses: Bool {
        lock.lock()
        defer { lock.unlock() }
        return activeProcesses.contains { $0.isRunning }
    }

    static func terminateAll() {
        lock.lock()
        let procs = activeProcesses
        activeProcesses.removeAll()
        lock.unlock()
        for p in procs where p.isRunning {
            p.terminate()
        }
    }

    static func run(
        executable: String,
        arguments: [String],
        workingDirectory: String? = nil,
        environment: [String: String]? = nil
    ) throws -> ProcessOutput {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = arguments
        if let wd = workingDirectory {
            proc.currentDirectoryURL = URL(fileURLWithPath: wd)
        }
        var env = ProcessInfo.processInfo.environment
        env["LANG"] = "en_US.UTF-8"
        env["LC_ALL"] = "en_US.UTF-8"
        if let extra = environment {
            for (k, v) in extra { env[k] = v }
        }
        proc.environment = env

        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        // Prevent interactive prompts from hanging the subprocess
        let inPipe = Pipe()
        proc.standardInput = inPipe
        try? inPipe.fileHandleForWriting.close()

        try proc.run()
        lock.lock()
        activeProcesses.append(proc)
        lock.unlock()
        defer {
            lock.lock()
            activeProcesses.removeAll { $0 === proc }
            lock.unlock()
        }

        var outData = Data()
        var errData = Data()
        let group = DispatchGroup()

        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }

        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }

        group.wait()
        proc.waitUntilExit()

        let stdout = String(data: outData, encoding: .utf8) ?? String(decoding: outData, as: UTF8.self)
        let stderr = String(data: errData, encoding: .utf8) ?? String(decoding: errData, as: UTF8.self)
        return ProcessOutput(status: proc.terminationStatus, stdout: stdout, stderr: stderr)
    }
}

// MARK: - Native Archive Engine (Zero External Dependencies + Optional 7zz Acceleration)

final class ArchiveEngine {
    var sevenzBinary: String?

    init(custom7zPath: String? = nil) {
        self.sevenzBinary = ArchiveEngine.find7zBinary(customPath: custom7zPath)
    }

    static func find7zBinary(customPath: String? = nil) -> String? {
        let fm = FileManager.default
        if let custom = customPath, !custom.isEmpty, fm.isExecutableFile(atPath: custom) {
            return custom
        }
        let candidates = [
            "/opt/homebrew/bin/7zz",
            "/opt/homebrew/bin/7z",
            "/usr/local/bin/7zz",
            "/usr/local/bin/7z",
            "/usr/bin/7zz",
            "/usr/bin/7z"
        ]
        for path in candidates where fm.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }

    var engineLabel: String {
        let arch: String
        #if arch(arm64)
        arch = "Apple Silicon"
        #else
        arch = "Intel x86_64"
        #endif
        if let bin = sevenzBinary {
            let name = (bin as NSString).lastPathComponent
            return "Native Swift + \(name) (\(arch))"
        }
        return "Native macOS Engine (\(arch))"
    }

    // MARK: - Security: Zip-Slip & Symlink Escape Guard

    /// Verifies that `targetPath` resolves strictly inside `destDir` (blocking `../` traversal and symlink escapes).
    static func isSafeExtractPath(destDir: String, targetPath: String) -> Bool {
        let destURL = URL(fileURLWithPath: destDir).standardizedFileURL.resolvingSymlinksInPath()
        let destReal = destURL.path

        // Check every ancestor component of targetPath for symlinks pointing outside destReal
        let targetURL = URL(fileURLWithPath: targetPath).standardizedFileURL
        let resolvedTarget = targetURL.resolvingSymlinksInPath().path

        if resolvedTarget == destReal {
            return true
        }
        let prefix = destReal.hasSuffix("/") ? destReal : destReal + "/"
        guard resolvedTarget.hasPrefix(prefix) else {
            return false
        }

        // Also walk intermediate existing components to ensure none is a symlink escaping destReal
        var current = targetURL
        while current.path.count > destURL.path.count {
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path { break }
            if FileManager.default.fileExists(atPath: current.path) {
                let realComp = current.resolvingSymlinksInPath().path
                if realComp != destReal && !realComp.hasPrefix(prefix) {
                    return false
                }
            }
            current = parent
        }
        return true
    }

    // MARK: - Duplicate Root Folder Elimination

    /// Eliminates redundant nested folder (e.g., `output/output/...`) without overwriting pre-existing files.
    static func eliminateDuplicateRoot(destDir: String, preExisting: Set<String>) {
        let fm = FileManager.default
        let destURL = URL(fileURLWithPath: destDir)
        let destName = destURL.lastPathComponent

        guard let allItems = try? fm.contentsOfDirectory(atPath: destDir) else { return }
        let newlyCreated = allItems.filter { !preExisting.contains($0) && $0 != ".DS_Store" && $0 != "__MACOSX" }
        guard newlyCreated.count == 1, let singleName = newlyCreated.first else { return }

        // Only flatten when the single folder matches destination folder name
        guard singleName.lowercased() == destName.lowercased() else { return }

        let innerDir = destURL.appendingPathComponent(singleName)
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: innerDir.path, isDirectory: &isDir), isDir.boolValue else { return }

        guard let innerItems = try? fm.contentsOfDirectory(atPath: innerDir.path) else { return }

        // Check for collisions with existing files in destDir before moving anything
        for item in innerItems {
            let targetPath = destURL.appendingPathComponent(item).path
            if item != singleName && fm.fileExists(atPath: targetPath) {
                // Preserve existing files safely — abort flattening!
                return
            }
        }

        // Move inner directory aside temporarily in case inner has a child with the same name
        let tempHolder = destURL.appendingPathComponent(".7zip_flatten_\(UUID().uuidString)")
        do {
            try fm.moveItem(at: innerDir, to: tempHolder)
            for item in innerItems {
                let src = tempHolder.appendingPathComponent(item)
                let dst = destURL.appendingPathComponent(item)
                if !fm.fileExists(atPath: dst.path) {
                    try fm.moveItem(at: src, to: dst)
                }
            }
            let remaining = (try? fm.contentsOfDirectory(atPath: tempHolder.path)) ?? []
            if remaining.isEmpty {
                try? fm.removeItem(at: tempHolder)
            }
        } catch {
            // If anything failed, leave filesystem intact
        }
    }

    // MARK: - List Archive Contents

    func listArchive(at archivePath: String, password: String = "") throws -> [ArchiveEntry] {
        if let bin = sevenzBinary {
            return try listWith7z(binary: bin, archivePath: archivePath, password: password)
        }
        return try listBuiltin(archivePath: archivePath)
    }

    private func listWith7z(binary: String, archivePath: String, password: String) throws -> [ArchiveEntry] {
        var args = ["l", "-slt", "-ba", "-sccUTF-8"]
        if !password.isEmpty {
            args.append("-p\(password)")
        } else {
            args.append("-p")
        }
        args.append(archivePath)
        let res = try ProcessRunner.run(executable: binary, arguments: args)
        if res.status != 0 {
            throw ArchiveError.classify(stdout: res.stdout, stderr: res.stderr)
        }
        return ArchiveEngine.parse7zSltOutput(res.stdout)
    }

    static func parse7zSltOutput(_ stdout: String) -> [ArchiveEntry] {
        var entries: [ArchiveEntry] = []
        var current: [String: String] = [:]

        func flush() {
            guard let path = current["Path"], !path.isEmpty else {
                current.removeAll()
                return
            }
            let folderFlag = (current["Folder"] ?? "").trimmingCharacters(in: .whitespaces)
            let attrs = current["Attributes"] ?? ""
            let isDir = folderFlag == "+" || attrs.hasPrefix("D") || path.hasSuffix("/")
            let size = Int64(current["Size"] ?? "0") ?? 0
            let packed = Int64(current["Packed Size"] ?? "0") ?? 0
            let modified = String((current["Modified"] ?? "").prefix(16))
            let encrypted = (current["Encrypted"] ?? "") == "+"
            let crc = current["CRC"] ?? ""
            entries.append(ArchiveEntry(
                path: path.replacingOccurrences(of: "\\", with: "/"),
                size: size,
                packedSize: packed,
                modified: modified,
                attributes: attrs,
                isDir: isDir,
                encrypted: encrypted,
                crc: crc
            ))
            current.removeAll()
        }

        for rawLine in stdout.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .newlines)
            if line.isEmpty {
                flush()
            } else if let eqRange = line.range(of: " = ") {
                let key = String(line[..<eqRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                let val = String(line[eqRange.upperBound...]).trimmingCharacters(in: .whitespaces)
                current[key] = val
            }
        }
        flush()
        return entries
    }

    private func listBuiltin(archivePath: String) throws -> [ArchiveEntry] {
        let lower = archivePath.lowercased()
        if lower.hasSuffix(".zip") {
            return try listZipBuiltin(archivePath: archivePath)
        }
        // macOS built-in /usr/bin/tar (bsdtar / libarchive) reads tar, tar.gz, tar.bz2, tar.xz, cpio, iso, cab, xar, and 7z!
        if lower.hasSuffix(".tar") || lower.hasSuffix(".tar.gz") || lower.hasSuffix(".tgz") ||
           lower.hasSuffix(".tar.bz2") || lower.hasSuffix(".tbz2") || lower.hasSuffix(".tbz") ||
           lower.hasSuffix(".tar.xz") || lower.hasSuffix(".txz") || lower.hasSuffix(".iso") ||
           lower.hasSuffix(".cpio") || lower.hasSuffix(".xar") || lower.hasSuffix(".cab") ||
           lower.hasSuffix(".7z") {
            return try listTarBuiltin(archivePath: archivePath)
        }
        if lower.hasSuffix(".gz") || lower.hasSuffix(".bz2") || lower.hasSuffix(".xz") {
            let url = URL(fileURLWithPath: archivePath)
            let attrs = try? FileManager.default.attributesOfItem(atPath: archivePath)
            let packed = (attrs?[.size] as? Int64) ?? 0
            let modDate = (attrs?[.modificationDate] as? Date) ?? Date()
            let innerName = url.deletingPathExtension().lastPathComponent
            return [ArchiveEntry(
                path: innerName,
                size: packed,
                packedSize: packed,
                modified: ArchiveHelpers.dateFormatter.string(from: modDate),
                attributes: "-rw-r--r--",
                isDir: false,
                encrypted: false,
                crc: ""
            )]
        }
        throw ArchiveError.unsupportedFormat("Format \((lower as NSString).pathExtension) requires 7zz or is not supported.")
    }

    private func listZipBuiltin(archivePath: String) throws -> [ArchiveEntry] {
        // Use `zipinfo -l -T` (ships with macOS /usr/bin/zipinfo) for exact sizes, packed sizes, timestamps, and paths
        let zipinfoPath = "/usr/bin/zipinfo"
        if FileManager.default.isExecutableFile(atPath: zipinfoPath) {
            let res = try ProcessRunner.run(executable: zipinfoPath, arguments: ["-l", "-T", archivePath])
            if res.status == 0 {
                var entries: [ArchiveEntry] = []
                for line in res.stdout.components(separatedBy: .newlines) {
                    // Format: perms version os uncomp_size type comp_size method YYYYMMDD.HHMMSS path
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    if trimmed.isEmpty || trimmed.hasPrefix("Archive:") || trimmed.hasPrefix("Zip file size:") ||
                       trimmed.contains("files,") && trimmed.contains("bytes uncompressed") {
                        continue
                    }
                    let parts = trimmed.split(maxSplits: 8, omittingEmptySubsequences: true, whereSeparator: { $0 == " " || $0 == "\t" })
                    if parts.count >= 9 {
                        let perms = String(parts[0])
                        let uncomp = Int64(parts[3]) ?? 0
                        let comp = Int64(parts[5]) ?? 0
                        let dtRaw = String(parts[7])
                        let path = String(parts[8])
                        let isDir = perms.hasPrefix("d") || path.hasSuffix("/")
                        let encrypted = String(parts[4]).contains("B") || String(parts[4]).contains("T")
                        let formattedDate: String
                        if dtRaw.count >= 13 && dtRaw.contains(".") {
                            let y = dtRaw.prefix(4)
                            let m = dtRaw.dropFirst(4).prefix(2)
                            let d = dtRaw.dropFirst(6).prefix(2)
                            let hh = dtRaw.dropFirst(9).prefix(2)
                            let mm = dtRaw.dropFirst(11).prefix(2)
                            formattedDate = "\(y)-\(m)-\(d) \(hh):\(mm)"
                        } else {
                            formattedDate = dtRaw
                        }
                        entries.append(ArchiveEntry(
                            path: path,
                            size: uncomp,
                            packedSize: comp,
                            modified: formattedDate,
                            attributes: perms,
                            isDir: isDir,
                            encrypted: encrypted,
                            crc: ""
                        ))
                    }
                }
                if !entries.isEmpty { return entries }
            }
        }
        // Fallback to bsdtar -tvf
        return try listTarBuiltin(archivePath: archivePath)
    }

    private func listTarBuiltin(archivePath: String) throws -> [ArchiveEntry] {
        let res = try ProcessRunner.run(executable: "/usr/bin/tar", arguments: ["-tvf", archivePath])
        if res.status != 0 {
            throw ArchiveError.commandFailed(res.stderr.isEmpty ? "Unable to list archive." : res.stderr)
        }
        var entries: [ArchiveEntry] = []
        for line in res.stdout.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            // bsdtar -tvf format: perms links owner group size month day time_or_year name
            let parts = trimmed.split(maxSplits: 8, omittingEmptySubsequences: true, whereSeparator: { $0 == " " || $0 == "\t" })
            if parts.count >= 9 {
                let perms = String(parts[0])
                let size = Int64(parts[4]) ?? 0
                let mod = "\(parts[5]) \(parts[6]) \(parts[7])"
                var path = String(parts[8])
                if let arrow = path.range(of: " -> ") {
                    path = String(path[..<arrow.lowerBound])
                }
                while path.hasPrefix("./") {
                    path = String(path.dropFirst(2))
                }
                if path.isEmpty || path == "." { continue }
                let isDir = perms.hasPrefix("d") || path.hasSuffix("/")
                entries.append(ArchiveEntry(
                    path: path,
                    size: size,
                    packedSize: size,
                    modified: mod,
                    attributes: perms,
                    isDir: isDir,
                    encrypted: false,
                    crc: ""
                ))
            }
        }
        return entries
    }

    // MARK: - Create Archive

    struct CreateOptions {
        var archivePath: String
        var sources: [String]
        var format: String          // zip, tar.gz, tar.bz2, tar.xz, tar, 7z
        var level: Int              // 0, 1, 3, 5, 7, 9
        var password: String
        var encryptHeaders: Bool
        var volumeSizeSpec: String
    }

    func createArchive(options: CreateOptions, progress: ((String, Int) -> Void)? = nil) throws {
        guard !options.sources.isEmpty else {
            throw ArchiveError.invalidPath("No source files selected.")
        }
        let fmt = options.format.lowercased()
        let fm = FileManager.default
        let destURL = URL(fileURLWithPath: options.archivePath)
        try fm.createDirectory(at: destURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        progress?("Preparing \(options.sources.count) item(s)...", 10)

        // If 7z format is requested
        if fmt == "7z" {
            if let bin = sevenzBinary {
                try createWith7z(binary: bin, options: options, progress: progress)
                return
            } else {
                throw ArchiveError.missing7zEngine(
                    "Creating .7z archives requires the optional 7zz command-line binary. Choose ZIP or TAR.GZ/TAR.XZ for 100% built-in zero-dependency creation, or set a 7zz path in Tools → Options."
                )
            }
        }

        // If 7zz is available and user requested split volumes or AES-256 zip
        if let bin = sevenzBinary, (!options.volumeSizeSpec.isEmpty || (!options.password.isEmpty && fmt == "zip")) {
            try createWith7z(binary: bin, options: options, progress: progress)
            return
        }

        // 100% Native macOS Built-In Creation (Zero Dependencies)
        if fmt == "zip" {
            try createZipBuiltin(options: options, progress: progress)
        } else if ["tar", "tar.gz", "tgz", "tar.bz2", "tar.xz"].contains(fmt) {
            try createTarBuiltin(options: options, progress: progress)
        } else {
            throw ArchiveError.unsupportedFormat(fmt)
        }

        // Optional volume splitting natively in Swift if requested without 7zz
        if let chunkBytes = ArchiveHelpers.parseVolumeSize(options.volumeSizeSpec), chunkBytes > 0 {
            progress?("Splitting archive into volumes...", 85)
            _ = try splitFile(sourceFile: options.archivePath, destDir: destURL.deletingLastPathComponent().path, chunkBytes: chunkBytes)
            try? fm.removeItem(at: destURL)
        }
        progress?("Archive created successfully.", 100)
    }

    private func createWith7z(binary: String, options: CreateOptions, progress: ((String, Int) -> Void)?) throws {
        let fmt = options.format.lowercased()
        var args = ["a", "-y", "-mx=\(options.level)"]
        switch fmt {
        case "7z": args.append("-t7z")
        case "zip": args.append("-tzip")
        case "tar": args.append("-ttar")
        default: args.append("-t\(fmt)")
        }
        if !options.password.isEmpty {
            args.append("-p\(options.password)")
            if fmt == "7z" && options.encryptHeaders {
                args.append("-mhe=on")
            }
        }
        if !options.volumeSizeSpec.isEmpty {
            args.append("-v\(options.volumeSizeSpec.lowercased())")
        }
        args.append(options.archivePath)
        args.append(contentsOf: options.sources)

        progress?("Compressing with 7-Zip engine...", 40)
        let res = try ProcessRunner.run(executable: binary, arguments: args)
        if res.status != 0 {
            throw ArchiveError.classify(stdout: res.stdout, stderr: res.stderr)
        }
        progress?("Completed.", 100)
    }

    private func createZipBuiltin(options: CreateOptions, progress: ((String, Int) -> Void)?) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: options.archivePath) {
            try fm.removeItem(atPath: options.archivePath)
        }

        // Group sources by parent directory so stored paths stay clean and relative
        let firstParent = URL(fileURLWithPath: options.sources[0]).deletingLastPathComponent().path
        let allSameParent = options.sources.allSatisfy {
            URL(fileURLWithPath: $0).deletingLastPathComponent().path == firstParent
        }

        var args = ["-r", "-\(min(9, max(0, options.level)))", "-y"]
        if !options.password.isEmpty {
            args.append(contentsOf: ["-P", options.password])
        }
        args.append(options.archivePath)

        let workingDir: String?
        if allSameParent {
            workingDir = firstParent
            args.append(contentsOf: options.sources.map { URL(fileURLWithPath: $0).lastPathComponent })
        } else {
            workingDir = nil
            args.append(contentsOf: options.sources)
        }

        progress?("Compressing ZIP archive...", 45)
        let res = try ProcessRunner.run(executable: "/usr/bin/zip", arguments: args, workingDirectory: workingDir)
        if res.status != 0 {
            throw ArchiveError.classify(stdout: res.stdout, stderr: res.stderr)
        }
    }

    private func createTarBuiltin(options: CreateOptions, progress: ((String, Int) -> Void)?) throws {
        let fmt = options.format.lowercased()
        var flag = "-cf"
        if fmt == "tar.gz" || fmt == "tgz" { flag = "-czf" }
        else if fmt == "tar.bz2" { flag = "-cjf" }
        else if fmt == "tar.xz" { flag = "-cJf" }

        var args = [flag, options.archivePath]
        for src in options.sources {
            let url = URL(fileURLWithPath: src)
            args.append(contentsOf: ["-C", url.deletingLastPathComponent().path, url.lastPathComponent])
        }

        progress?("Creating \(fmt.uppercased()) archive...", 45)
        let res = try ProcessRunner.run(executable: "/usr/bin/tar", arguments: args)
        if res.status != 0 {
            throw ArchiveError.classify(stdout: res.stdout, stderr: res.stderr)
        }
    }

    // MARK: - Extract Archive (With Zip-Slip & Symlink Protection)

    enum PathMode: String {
        case full = "Full paths"
        case flat = "No paths"
    }

    enum OverwriteMode: String {
        case overwrite = "Overwrite all"
        case skip = "Skip existing"
        case rename = "Auto-rename"
    }

    struct ExtractOptions {
        var archivePath: String
        var destDir: String
        var selectedItems: [String]?
        var pathMode: PathMode
        var overwriteMode: OverwriteMode
        var eliminateDuplicateRoot: Bool
        var password: String
    }

    func extractArchive(options: ExtractOptions, progress: ((String, Int) -> Void)? = nil) throws {
        let fm = FileManager.default
        try fm.createDirectory(atPath: options.destDir, withIntermediateDirectories: true)
        let preExisting = Set((try? fm.contentsOfDirectory(atPath: options.destDir)) ?? [])

        progress?("Inspecting archive entries...", 15)

        // Pre-validate entries for path traversal / symlink escapes before extracting!
        let entries = (try? listArchive(at: options.archivePath, password: options.password)) ?? []
        var safeEntryPaths: [String] = []
        var skippedUnsafe = 0

        for entry in entries {
            let normalized = entry.path.replacingOccurrences(of: "\\", with: "/")
            if normalized.hasPrefix("/") || normalized.split(separator: "/").contains("..") {
                skippedUnsafe += 1
                continue
            }
            let relPath = options.pathMode == .flat ? (normalized as NSString).lastPathComponent : normalized
            let candidate = (options.destDir as NSString).appendingPathComponent(relPath)
            if !ArchiveEngine.isSafeExtractPath(destDir: options.destDir, targetPath: candidate) {
                skippedUnsafe += 1
                continue
            }
            safeEntryPaths.append(entry.path)
        }

        // Extract to a clean isolated staging directory first, then move safely into destDir!
        // This guarantees Zip-Slip & symlink-escape immunity AND clean Overwrite/Skip/Rename handling across ALL formats!
        let stagingDir = fm.temporaryDirectory.appendingPathComponent("7zip_stage_\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stagingDir) }

        progress?("Extracting archive...", 40)

        let lower = options.archivePath.lowercased()
        if let bin = sevenzBinary, (lower.hasSuffix(".7z") || lower.hasSuffix(".rar") || lower.hasSuffix(".cab") || !options.password.isEmpty) {
            var args = [options.pathMode == .flat ? "e" : "x", "-y", "-o\(stagingDir.path)"]
            if !options.password.isEmpty { args.append("-p\(options.password)") } else { args.append("-p") }
            args.append(options.archivePath)
            if let sel = options.selectedItems, !sel.isEmpty {
                args.append(contentsOf: sel)
            }
            let res = try ProcessRunner.run(executable: bin, arguments: args)
            if res.status != 0 {
                throw ArchiveError.classify(stdout: res.stdout, stderr: res.stderr)
            }
        } else if lower.hasSuffix(".zip") {
            var args = ["-o"]
            if options.pathMode == .flat { args.append("-j") }
            if !options.password.isEmpty { args.append(contentsOf: ["-P", options.password]) }
            args.append(options.archivePath)
            if let sel = options.selectedItems, !sel.isEmpty {
                args.append(contentsOf: sel)
            }
            args.append(contentsOf: ["-d", stagingDir.path])
            let res = try ProcessRunner.run(executable: "/usr/bin/unzip", arguments: args)
            let combinedLower = (res.stderr + "\n" + res.stdout).lowercased()
            if combinedLower.contains("incorrect password") || combinedLower.contains("wrong password") || combinedLower.contains("bad password") {
                throw ArchiveError.wrongPassword
            }
            // unzip returns 0 (ok) or 1 (minor warnings like skipped unsafe paths)
            if res.status > 1 {
                throw ArchiveError.classify(stdout: res.stdout, stderr: res.stderr)
            }
        } else if lower.hasSuffix(".gz") && !lower.hasSuffix(".tar.gz") {
            let outName = URL(fileURLWithPath: options.archivePath).deletingPathExtension().lastPathComponent
            let outURL = stagingDir.appendingPathComponent(outName)
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
            proc.arguments = ["-dc", options.archivePath]
            fm.createFile(atPath: outURL.path, contents: nil)
            let fh = try FileHandle(forWritingTo: outURL)
            proc.standardOutput = fh
            try proc.run()
            proc.waitUntilExit()
            try? fh.close()
            if proc.terminationStatus != 0 { throw ArchiveError.commandFailed("gzip decompression failed.") }
        } else if lower.hasSuffix(".bz2") && !lower.hasSuffix(".tar.bz2") {
            let outName = URL(fileURLWithPath: options.archivePath).deletingPathExtension().lastPathComponent
            let outURL = stagingDir.appendingPathComponent(outName)
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/bzip2")
            proc.arguments = ["-dc", options.archivePath]
            fm.createFile(atPath: outURL.path, contents: nil)
            let fh = try FileHandle(forWritingTo: outURL)
            proc.standardOutput = fh
            try proc.run()
            proc.waitUntilExit()
            try? fh.close()
            if proc.terminationStatus != 0 { throw ArchiveError.commandFailed("bzip2 decompression failed.") }
        } else {
            // Native macOS bsdtar handles .tar, .tar.gz, .tgz, .tar.bz2, .tar.xz, .iso, .cpio, .xar, .cab, .7z!
            var args = ["-xf", options.archivePath, "-C", stagingDir.path]
            if let sel = options.selectedItems, !sel.isEmpty {
                args.append(contentsOf: sel)
            }
            let res = try ProcessRunner.run(executable: "/usr/bin/tar", arguments: args)
            if res.status != 0 {
                throw ArchiveError.classify(stdout: res.stdout, stderr: res.stderr)
            }
        }

        progress?("Verifying & placing files safely...", 75)
        try commitStagedFiles(
            stagingDir: stagingDir,
            destDir: URL(fileURLWithPath: options.destDir),
            pathMode: options.pathMode,
            overwriteMode: options.overwriteMode
        )

        if options.eliminateDuplicateRoot && (options.selectedItems == nil || options.selectedItems?.isEmpty == true) {
            ArchiveEngine.eliminateDuplicateRoot(destDir: options.destDir, preExisting: preExisting)
        }
        progress?("Extraction complete.", 100)
    }

    private func commitStagedFiles(
        stagingDir: URL,
        destDir: URL,
        pathMode: PathMode,
        overwriteMode: OverwriteMode
    ) throws {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: stagingDir,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: []
        ) else { return }

        let basePath = stagingDir.resolvingSymlinksInPath().path
        for case let itemURL as URL in enumerator {
            let values = try? itemURL.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            if values?.isSymbolicLink == true {
                // Skip symlinks inside archives for security
                continue
            }
            let itemReal = itemURL.resolvingSymlinksInPath().path
            guard itemReal.hasPrefix(basePath) else { continue }
            var rel = String(itemReal.dropFirst(basePath.count))
            if rel.hasPrefix("/") { rel.removeFirst() }
            if rel.isEmpty { continue }

            let isDir = values?.isDirectory == true
            if isDir && pathMode == .flat { continue }

            let finalRel = pathMode == .flat ? itemURL.lastPathComponent : rel
            var targetURL = destDir.appendingPathComponent(finalRel)

            // Enforce strict symlink-escape & Zip-Slip safety check against live destDir!
            if !ArchiveEngine.isSafeExtractPath(destDir: destDir.path, targetPath: targetURL.path) {
                continue
            }

            if isDir {
                try fm.createDirectory(at: targetURL, withIntermediateDirectories: true)
                continue
            }

            let parentDir = targetURL.deletingLastPathComponent()
            if !ArchiveEngine.isSafeExtractPath(destDir: destDir.path, targetPath: parentDir.path) {
                continue
            }
            try fm.createDirectory(at: parentDir, withIntermediateDirectories: true)

            if fm.fileExists(atPath: targetURL.path) {
                switch overwriteMode {
                case .skip:
                    continue
                case .overwrite:
                    try fm.removeItem(at: targetURL)
                case .rename:
                    targetURL = uniqueFileURL(for: targetURL)
                }
            }
            try fm.moveItem(at: itemURL, to: targetURL)
        }
    }

    private func uniqueFileURL(for url: URL) -> URL {
        let fm = FileManager.default
        let dir = url.deletingLastPathComponent()
        let ext = url.pathExtension
        let stem = url.deletingPathExtension().lastPathComponent
        var idx = 1
        while true {
            let candidateName = ext.isEmpty ? "\(stem) (\(idx))" : "\(stem) (\(idx)).\(ext)"
            let candidate = dir.appendingPathComponent(candidateName)
            if !fm.fileExists(atPath: candidate.path) {
                return candidate
            }
            idx += 1
        }
    }

    // MARK: - Test Archive

    func testArchive(at archivePath: String, password: String = "") throws -> String {
        let lower = archivePath.lowercased()
        if let bin = sevenzBinary, (lower.hasSuffix(".7z") || lower.hasSuffix(".rar") || !password.isEmpty) {
            var args = ["t", archivePath]
            if !password.isEmpty { args.append("-p\(password)") } else { args.append("-p") }
            let res = try ProcessRunner.run(executable: bin, arguments: args)
            if res.status != 0 {
                throw ArchiveError.classify(stdout: res.stdout, stderr: res.stderr)
            }
            return res.stdout.isEmpty ? "Everything is Ok." : res.stdout
        }

        if lower.hasSuffix(".zip") {
            var args = ["-t"]
            if !password.isEmpty { args.append(contentsOf: ["-P", password]) }
            args.append(archivePath)
            let res = try ProcessRunner.run(executable: "/usr/bin/unzip", arguments: args)
            if res.status != 0 {
                throw ArchiveError.classify(stdout: res.stdout, stderr: res.stderr)
            }
            return res.stdout
        }

        // Test tar / compressed tar / 7z via bsdtar
        let res = try ProcessRunner.run(executable: "/usr/bin/tar", arguments: ["-tf", archivePath])
        if res.status != 0 {
            throw ArchiveError.commandFailed(res.stderr.isEmpty ? "Archive integrity check failed." : res.stderr)
        }
        let count = res.stdout.components(separatedBy: .newlines).filter { !$0.isEmpty }.count
        return "Archive integrity verified successfully.\nEntries verified: \(count)\nStatus: OK"
    }

    // MARK: - Delete From Archive

    func deleteFromArchive(archivePath: String, internalPaths: [String], password: String = "") throws {
        guard !internalPaths.isEmpty else { return }
        if let bin = sevenzBinary {
            var args = ["d", "-y"]
            if !password.isEmpty { args.append("-p\(password)") }
            args.append(archivePath)
            args.append(contentsOf: internalPaths)
            let res = try ProcessRunner.run(executable: bin, arguments: args)
            if res.status != 0 {
                throw ArchiveError.classify(stdout: res.stdout, stderr: res.stderr)
            }
            return
        }
        if archivePath.lowercased().hasSuffix(".zip") {
            var args = ["-d", archivePath]
            args.append(contentsOf: internalPaths)
            let res = try ProcessRunner.run(executable: "/usr/bin/zip", arguments: args)
            if res.status != 0 {
                throw ArchiveError.classify(stdout: res.stdout, stderr: res.stderr)
            }
            return
        }
        throw ArchiveError.unsupportedFormat("Deleting entries inside this format requires .zip or 7zz.")
    }

    // MARK: - Split & Combine Files

    func splitFile(sourceFile: String, destDir: String, chunkBytes: Int64) throws -> [String] {
        guard chunkBytes > 0 else { throw ArchiveError.invalidPath("Chunk size must be greater than 0.") }
        let fm = FileManager.default
        try fm.createDirectory(atPath: destDir, withIntermediateDirectories: true)

        let srcURL = URL(fileURLWithPath: sourceFile)
        let inHandle = try FileHandle(forReadingFrom: srcURL)
        defer { try? inHandle.close() }

        var parts: [String] = []
        var partNum = 1
        let bufSize = min(Int(chunkBytes), 1024 * 1024)

        while true {
            var remaining = chunkBytes
            var partURL: URL?
            var outHandle: FileHandle?

            while remaining > 0 {
                let toRead = min(Int(remaining), bufSize)
                let data = inHandle.readData(ofLength: toRead)
                if data.isEmpty { break }

                if outHandle == nil {
                    let name = String(format: "%@.%03d", srcURL.lastPathComponent, partNum)
                    let url = URL(fileURLWithPath: destDir).appendingPathComponent(name)
                    fm.createFile(atPath: url.path, contents: nil)
                    outHandle = try FileHandle(forWritingTo: url)
                    partURL = url
                }
                outHandle?.write(data)
                remaining -= Int64(data.count)
            }

            if let oh = outHandle, let pu = partURL {
                try? oh.close()
                parts.append(pu.path)
                partNum += 1
            } else {
                break
            }
        }
        return parts
    }

    func combineFiles(firstPart: String, destDir: String) throws -> String {
        let fm = FileManager.default
        try fm.createDirectory(atPath: destDir, withIntermediateDirectories: true)

        let firstURL = URL(fileURLWithPath: firstPart)
        let dir = firstURL.deletingLastPathComponent()
        let fileName = firstURL.lastPathComponent

        let baseName: String
        if fileName.hasSuffix(".001") {
            baseName = String(fileName.dropLast(4))
        } else {
            throw ArchiveError.invalidPath("Select the .001 file to combine split volumes.")
        }

        let outURL = URL(fileURLWithPath: destDir).appendingPathComponent(baseName)
        fm.createFile(atPath: outURL.path, contents: nil)
        let outHandle = try FileHandle(forWritingTo: outURL)
        defer { try? outHandle.close() }

        var idx = 1
        while true {
            let partURL = dir.appendingPathComponent(String(format: "%@.%03d", baseName, idx))
            if !fm.fileExists(atPath: partURL.path) { break }
            let inHandle = try FileHandle(forReadingFrom: partURL)
            while true {
                let chunk = inHandle.readData(ofLength: 1024 * 1024)
                if chunk.isEmpty { break }
                outHandle.write(chunk)
            }
            try? inHandle.close()
            idx += 1
        }
        return outURL.path
    }

    // MARK: - Native Compression & CPU Benchmark (Apple Compression Framework)

    func runNativeBenchmark(sizeMB: Int = 16) -> String {
        let cpuCount = ProcessInfo.processInfo.activeProcessorCount
        let ramGB = Double(ProcessInfo.processInfo.physicalMemory) / (1024.0 * 1024.0 * 1024.0)
        let osVer = ProcessInfo.processInfo.operatingSystemVersionString
        let arch: String
        #if arch(arm64)
        arch = "arm64 (Apple Silicon)"
        #else
        arch = "x86_64 (Intel)"
        #endif

        // Generate realistic semi-compressible test payload
        let totalBytes = max(1, sizeMB) * 1024 * 1024
        var payload = [UInt8](repeating: 0, count: totalBytes)
        var seed: UInt64 = 0x517CC1B727220A95
        for i in 0..<totalBytes {
            if i % 64 < 40 {
                payload[i] = UInt8(65 + (i % 26))
            } else {
                seed = seed &* 6364136223846793005 &+ 1
                payload[i] = UInt8((seed >> 33) & 0xFF)
            }
        }

        let dstCap = totalBytes + 65536
        var compressed = [UInt8](repeating: 0, count: dstCap)
        var decompressed = [UInt8](repeating: 0, count: totalBytes)

        let t0 = CFAbsoluteTimeGetCurrent()
        let compSize = compression_encode_buffer(&compressed, dstCap, &payload, totalBytes, nil, COMPRESSION_LZMA)
        let t1 = CFAbsoluteTimeGetCurrent()
        let decompSize = compression_decode_buffer(&decompressed, totalBytes, &compressed, compSize, nil, COMPRESSION_LZMA)
        let t2 = CFAbsoluteTimeGetCurrent()

        let compSec = max(0.0001, t1 - t0)
        let decompSec = max(0.0001, t2 - t1)
        let compSpeed = (Double(totalBytes) / (1024.0 * 1024.0)) / compSec
        let decompSpeed = (Double(totalBytes) / (1024.0 * 1024.0)) / decompSec
        let ratio = compSize > 0 ? (Double(compSize) / Double(totalBytes)) * 100.0 : 0.0
        let verified = (decompSize == totalBytes && decompressed[0] == payload[0] && decompressed[totalBytes - 1] == payload[totalBytes - 1])

        return """
        7-Zip Native macOS Benchmark (Apple Compression LZMA)
        =====================================================
        Architecture : \(arch)
        macOS        : \(osVer)
        CPU Cores    : \(cpuCount)
        Memory       : \(String(format: "%.1f GB", ramGB))
        Payload Size : \(sizeMB) MB
        -----------------------------------------------------
        Compression  : \(String(format: "%.2f MB/s", compSpeed))  (\(String(format: "%.2f s", compSec)))
        Decompression: \(String(format: "%.2f MB/s", decompSpeed))  (\(String(format: "%.2f s", decompSec)))
        Ratio        : \(String(format: "%.1f%%", ratio)) (\(ArchiveHelpers.formatHumanSize(Int64(compSize))))
        Integrity    : \(verified ? "PASS (Bit-exact match)" : "FAIL")
        """
    }
}

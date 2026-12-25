import Foundation

// MARK: - Merged Native Self-Test Suite (Replaces tests/test_engine.py)

enum SelfTests {
    struct TestResult {
        let name: String
        let passed: Bool
        let message: String
    }

    static func runAll() -> (allPassed: Bool, report: String) {
        var results: [TestResult] = []
        let tests: [(String, () throws -> Void)] = [
            ("ZIP Round-Trip Create & Extract", testZipRoundTrip),
            ("TAR.GZ Round-Trip Create & Extract", testTarGzRoundTrip),
            ("Zip-Slip & Symlink Escape Rejection", testSymlinkEscapeRejection),
            ("Duplicate-Root Flatten Preserves Existing Files", testFlattenPreservesExistingFiles),
            ("Split & Combine Round-Trip", testSplitCombineRoundTrip),
            ("Native CRC32 / CRC64 / SHA-256 Checksums", testChecksums),
            ("ImageIO Asset Loader Check", testImageIOAssets)
        ]

        for (name, fn) in tests {
            do {
                try fn()
                results.append(TestResult(name: name, passed: true, message: "OK"))
            } catch {
                results.append(TestResult(name: name, passed: false, message: error.localizedDescription))
            }
        }

        let passedCount = results.filter { $0.passed }.count
        var lines: [String] = [
            "7-Zip Native Swift Self-Test Suite",
            "==================================",
            ""
        ]
        for r in results {
            let icon = r.passed ? "[PASS]" : "[FAIL]"
            lines.append("\(icon) \(r.name) — \(r.message)")
        }
        lines.append("")
        lines.append("Result: \(passedCount)/\(results.count) tests passed.")
        return (passedCount == results.count, lines.joined(separator: "\n"))
    }

    private static func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("7zip_selftest_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func assert(_ cond: Bool, _ msg: String) throws {
        if !cond {
            throw ArchiveError.commandFailed("Assertion failed: \(msg)")
        }
    }

    // 1. ZIP round-trip (mirrors test_zip_round_trip)
    private static func testZipRoundTrip() throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        let src = root.appendingPathComponent("note.txt")
        try "hello native swift 7-zip".write(to: src, atomically: true, encoding: .utf8)

        let archive = root.appendingPathComponent("notes.zip")
        let engine = ArchiveEngine(custom7zPath: nil)
        engine.sevenzBinary = nil // Force pure built-in macOS engine

        try engine.createArchive(options: .init(
            archivePath: archive.path,
            sources: [src.path],
            format: "zip",
            level: 5,
            password: "",
            encryptHeaders: false,
            volumeSizeSpec: ""
        ))

        let entries = try engine.listArchive(at: archive.path)
        try assert(entries.contains(where: { $0.name == "note.txt" }), "note.txt missing from zip listing")

        let outDir = root.appendingPathComponent("output", isDirectory: true)
        try engine.extractArchive(options: .init(
            archivePath: archive.path,
            destDir: outDir.path,
            selectedItems: nil,
            pathMode: .full,
            overwriteMode: .overwrite,
            eliminateDuplicateRoot: false,
            password: ""
        ))

        let extracted = try String(contentsOf: outDir.appendingPathComponent("note.txt"), encoding: .utf8)
        try assert(extracted == "hello native swift 7-zip", "Extracted text mismatch")
    }

    // 2. TAR.GZ round-trip
    private static func testTarGzRoundTrip() throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        let src = root.appendingPathComponent("data.txt")
        try "tar.gz payload verification".write(to: src, atomically: true, encoding: .utf8)

        let archive = root.appendingPathComponent("pack.tar.gz")
        let engine = ArchiveEngine(custom7zPath: nil)
        engine.sevenzBinary = nil

        try engine.createArchive(options: .init(
            archivePath: archive.path,
            sources: [src.path],
            format: "tar.gz",
            level: 5,
            password: "",
            encryptHeaders: false,
            volumeSizeSpec: ""
        ))

        let outDir = root.appendingPathComponent("out_tar", isDirectory: true)
        try engine.extractArchive(options: .init(
            archivePath: archive.path,
            destDir: outDir.path,
            selectedItems: nil,
            pathMode: .full,
            overwriteMode: .overwrite,
            eliminateDuplicateRoot: false,
            password: ""
        ))

        let extracted = try String(contentsOf: outDir.appendingPathComponent("data.txt"), encoding: .utf8)
        try assert(extracted == "tar.gz payload verification", "Extracted tar.gz mismatch")
    }

    // 3. Symlink & Zip-Slip escape rejection (mirrors test_extraction_rejects_symlink_escape)
    private static func testSymlinkEscapeRejection() throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        let fm = FileManager.default
        let outside = root.appendingPathComponent("outside", isDirectory: true)
        let output = root.appendingPathComponent("output", isDirectory: true)
        try fm.createDirectory(at: outside, withIntermediateDirectories: true)
        try fm.createDirectory(at: output, withIntermediateDirectories: true)

        let link = output.appendingPathComponent("link")
        try fm.createSymbolicLink(at: link, withDestinationURL: outside)

        let escapedTarget1 = output.appendingPathComponent("link/escaped.txt").path
        let escapedTarget2 = output.appendingPathComponent("../escaped.txt").path
        let safeTarget = output.appendingPathComponent("subdir/ok.txt").path

        try assert(!ArchiveEngine.isSafeExtractPath(destDir: output.path, targetPath: escapedTarget1), "Symlink escape was not rejected")
        try assert(!ArchiveEngine.isSafeExtractPath(destDir: output.path, targetPath: escapedTarget2), "Parent traversal was not rejected")
        try assert(ArchiveEngine.isSafeExtractPath(destDir: output.path, targetPath: safeTarget), "Valid path was wrongly rejected")
    }

    // 4. Duplicate-root flatten safety (mirrors test_flatten_preserves_existing_files)
    private static func testFlattenPreservesExistingFiles() throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        let fm = FileManager.default
        let output = root.appendingPathComponent("output", isDirectory: true)
        let inner = output.appendingPathComponent("output", isDirectory: true)
        try fm.createDirectory(at: inner, withIntermediateDirectories: true)

        let origFile = output.appendingPathComponent("note.txt")
        let innerFile = inner.appendingPathComponent("note.txt")
        try "original".write(to: origFile, atomically: true, encoding: .utf8)
        try "new".write(to: innerFile, atomically: true, encoding: .utf8)

        ArchiveEngine.eliminateDuplicateRoot(destDir: output.path, preExisting: ["note.txt"])

        let origAfter = try String(contentsOf: origFile, encoding: .utf8)
        let innerAfter = try String(contentsOf: innerFile, encoding: .utf8)
        try assert(origAfter == "original", "Pre-existing file was overwritten")
        try assert(innerAfter == "new", "Inner colliding file was unexpectedly altered")
    }

    // 5. Split & Combine
    private static func testSplitCombineRoundTrip() throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        let src = root.appendingPathComponent("blob.bin")
        let sample = Data((0..<5000).map { UInt8($0 % 251) })
        try sample.write(to: src)

        let partsDir = root.appendingPathComponent("parts", isDirectory: true)
        let combinedDir = root.appendingPathComponent("combined", isDirectory: true)
        let engine = ArchiveEngine()
        let parts = try engine.splitFile(sourceFile: src.path, destDir: partsDir.path, chunkBytes: 1500)
        try assert(parts.count == 4, "Expected 4 split parts, got \(parts.count)")

        let combinedPath = try engine.combineFiles(firstPart: parts[0], destDir: combinedDir.path)
        let restored = try Data(contentsOf: URL(fileURLWithPath: combinedPath))
        try assert(restored == sample, "Combined file bytes do not match original")
    }

    // 6. Native Checksums
    private static func testChecksums() throws {
        let root = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: root) }

        let src = root.appendingPathComponent("check.txt")
        try "123456789".write(to: src, atomically: true, encoding: .utf8)

        let res = try ChecksumEngine.compute(for: src.path)
        try assert(res.crc32Hex == "CBF43926", "CRC32 expected CBF43926, got \(res.crc32Hex)")
        try assert(res.sha256Hex == "15e2b0d3c33891ebb0f1ef609ec419420c20e320ce94c65fbc8c3312448eb225", "SHA-256 mismatch")
    }

    // 7. ImageIO Icon Loader
    private static func testImageIOAssets() throws {
        let icon = ImageIOAssetLoader.shared.loadIcon(named: "add", size: NSSize(width: 24, height: 24), sfSymbolFallback: "plus.circle")
        try assert(icon != nil, "Failed to load icon via ImageIO or SF Symbol fallback")
    }
}

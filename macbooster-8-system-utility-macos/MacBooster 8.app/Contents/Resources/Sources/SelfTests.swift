import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// MARK: - Merged Native Self-Test Suite (--self-test)

enum SelfTests {
    struct TestResult {
        let allPassed: Bool
        let report: String
    }

    static func runAll() -> TestResult {
        var lines: [String] = []
        var passed = 0
        var failed = 0

        func check(_ name: String, _ block: () throws -> Void) {
            do {
                try block()
                passed += 1
                lines.append("  [PASS] \(name)")
            } catch {
                failed += 1
                lines.append("  [FAIL] \(name): \(error.localizedDescription)")
            }
        }

        func expect(_ cond: Bool, _ msg: String) throws {
            if !cond {
                throw NSError(domain: "SelfTests", code: 1, userInfo: [NSLocalizedDescriptionKey: msg])
            }
        }

        let fm = FileManager.default
        let sandbox = fm.temporaryDirectory.appendingPathComponent("mb8_selftest_\(UUID().uuidString)", isDirectory: true)
        try? fm.createDirectory(at: sandbox, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: sandbox) }

        check("Constants: formatSize & detectCategory") {
            try expect(MBConstants.formatSize(0) == "0 B", "0 B mismatch")
            try expect(MBConstants.formatSize(1024) == "1.00 KB", "1 KB mismatch")
            try expect(MBConstants.detectCategory("photo.heic") == "Images", "Images category mismatch")
            try expect(MBConstants.detectCategory("archive.7z") == "Archives", "Archives category mismatch")
            try expect(MBConstants.isCriticalPath("/") && MBConstants.isCriticalPath("/System"), "Critical path guard failed")
        }

        check("AppStore: Settings, Ignore List, & History") {
            let store = AppStore(fileURL: sandbox.appendingPathComponent("state.json"))
            var s = store.getSettings()
            s.minLargeMB = 75
            store.updateSettings(s)
            try expect(store.getSettings().minLargeMB == 75, "Settings update failed")
            let ig = store.addIgnore(path: sandbox.appendingPathComponent("keep").path)
            try expect(store.listIgnores().contains { $0.id == ig.id }, "Ignore add failed")
            store.removeIgnore(id: ig.id)
            try expect(store.listIgnores().isEmpty, "Ignore remove failed")
        }

        check("System Junk + Safe Trash + 1-Click Restore") {
            let fakeHome = sandbox.appendingPathComponent("home1", isDirectory: true)
            let caches = fakeHome.appendingPathComponent("Library/Caches", isDirectory: true)
            try fm.createDirectory(at: caches, withIntermediateDirectories: true)
            let junkFile = caches.appendingPathComponent("demo_cache.bin")
            try Data(repeating: 0x41, count: 4096).write(to: junkFile)

            let scan = SystemEngine.scanSystemJunk(homeDir: fakeHome)
            try expect(scan.totalItems >= 1 && scan.totalBytes >= 4096, "Junk scan did not detect test cache")

            let store = AppStore(fileURL: sandbox.appendingPathComponent("state_junk.json"))
            let rem = SystemEngine.safeRemoveItems(paths: [junkFile.path], module: "System Junk", store: store, permanent: false, homeDir: fakeHome)
            try expect(rem.succeededCount == 1 && !fm.fileExists(atPath: junkFile.path), "Safe trash move failed")

            let actions = store.listActions()
            try expect(!actions.isEmpty, "Action history empty")
            let restored = SystemEngine.restoreItem(actionId: actions[0].id, store: store)
            try expect(restored.ok && fm.fileExists(atPath: junkFile.path), "1-click restore failed")
        }

        check("Malware Scanner: Adware & EICAR Signature Detection") {
            let scanDir = sandbox.appendingPathComponent("mal_scan", isDirectory: true)
            try fm.createDirectory(at: scanDir, withIntermediateDirectories: true)
            try Data("test".utf8).write(to: scanDir.appendingPathComponent("com.genieo.agent.plist"))
            try MBConstants.eicarSignature.write(to: scanDir.appendingPathComponent("eicar_sample.txt"))

            let res = SystemEngine.scanMalwareAndVirus(scanPaths: [scanDir.path])
            try expect(res.threatCount == 2 && res.status == "Dangerous", "Expected 2 threats, got \(res.threatCount)")
        }

        check("Duplicate Finder: 4-Stage CryptoKit SHA-256") {
            let dupDir = sandbox.appendingPathComponent("dups", isDirectory: true)
            try fm.createDirectory(at: dupDir, withIntermediateDirectories: true)
            let payload = Data(repeating: 0x5A, count: 32768)
            try payload.write(to: dupDir.appendingPathComponent("copy1.dat"))
            try payload.write(to: dupDir.appendingPathComponent("copy2.dat"))
            try Data(repeating: 0x11, count: 1024).write(to: dupDir.appendingPathComponent("unique.dat"))

            let res = DuplicateEngine.scanDuplicates(paths: [dupDir.path], minSizeBytes: 1)
            try expect(res.groupCount == 1 && res.duplicateCopies == 1 && res.wastedBytes == 32768, "Duplicate detection mismatch")
        }

        check("Photo Sweeper: Native ImageIO 64-bit dHash") {
            let photoDir = sandbox.appendingPathComponent("photos", isDirectory: true)
            try fm.createDirectory(at: photoDir, withIntermediateDirectories: true)

            func writeGradientPNG(to url: URL, width: Int, height: Int) throws {
                var pixels = [UInt8](repeating: 0, count: width * height * 4)
                for y in 0..<height {
                    for x in 0..<width {
                        let idx = (y * width + x) * 4
                        pixels[idx] = UInt8((x * 255) / max(1, width - 1))
                        pixels[idx + 1] = UInt8((y * 255) / max(1, height - 1))
                        pixels[idx + 2] = 120
                        pixels[idx + 3] = 255
                    }
                }
                let cs = CGColorSpaceCreateDeviceRGB()
                guard let ctx = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
                      let cg = ctx.makeImage(),
                      let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
                    throw NSError(domain: "SelfTests", code: 2, userInfo: [NSLocalizedDescriptionKey: "Could not write test PNG"])
                }
                CGImageDestinationAddImage(dest, cg, nil)
                CGImageDestinationFinalize(dest)
            }

            try writeGradientPNG(to: photoDir.appendingPathComponent("img_hi.png"), width: 64, height: 64)
            try writeGradientPNG(to: photoDir.appendingPathComponent("img_lo.png"), width: 32, height: 32)

            let res = DuplicateEngine.findSimilarPhotos(paths: [photoDir.path], similarityThreshold: 90.0)
            try expect(res.groupCount == 1 && res.imagesHashed == 2, "ImageIO dHash photo grouping mismatch (groups=\(res.groupCount))")
        }

        let header = "MacBooster 8 Native Self-Tests: \(passed) passed, \(failed) failed"
        return TestResult(allPassed: failed == 0, report: ([header] + lines).joined(separator: "\n"))
    }
}

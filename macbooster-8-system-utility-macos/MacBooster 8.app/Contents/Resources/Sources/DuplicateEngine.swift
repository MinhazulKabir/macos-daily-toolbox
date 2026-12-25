import Foundation
import CryptoKit

// MARK: - High-Speed 4-Stage CryptoKit SHA-256 Duplicate Finder & ImageIO dHash Photo Sweeper

enum DuplicateEngine {

    private struct CandidateFile {
        let path: String
        let name: String
        let size: Int64
        let mtime: TimeInterval
    }

    private static func hexString(_ digest: SHA256Digest) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }

    static func computePartialHash(path: String, size: Int64) -> String? {
        guard let fh = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? fh.close() }
        var hasher = SHA256()
        let chunk = MBConstants.partialHashBytes
        if size <= Int64(chunk * 3) {
            while let data = try? fh.read(upToCount: chunk), !data.isEmpty {
                hasher.update(data: data)
            }
        } else {
            if let d1 = try? fh.read(upToCount: chunk), !d1.isEmpty { hasher.update(data: d1) }
            try? fh.seek(toOffset: UInt64(size / 2))
            if let d2 = try? fh.read(upToCount: chunk), !d2.isEmpty { hasher.update(data: d2) }
            try? fh.seek(toOffset: UInt64(max(0, size - Int64(chunk))))
            if let d3 = try? fh.read(upToCount: chunk), !d3.isEmpty { hasher.update(data: d3) }
        }
        return hexString(hasher.finalize())
    }

    static func computeFullHash(path: String) -> String? {
        guard let fh = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? fh.close() }
        var hasher = SHA256()
        let chunk = MBConstants.fullHashChunkBytes
        while true {
            guard let data = try? fh.read(upToCount: chunk), !data.isEmpty else { break }
            hasher.update(data: data)
        }
        return hexString(hasher.finalize())
    }

    static func scanDuplicates(
        paths: [String],
        minSizeBytes: Int64 = 1,
        ignoreSet: Set<String> = []
    ) -> DuplicateScanResult {
        let t0 = CFAbsoluteTimeGetCurrent()
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]

        // Stage 1: Group by exact byte size
        var bySize: [Int64: [CandidateFile]] = [:]
        var seenReal = Set<String>()
        var totalScanned = 0

        for raw in paths {
            let root = URL(fileURLWithPath: (raw as NSString).expandingTildeInPath)
            guard fm.fileExists(atPath: root.path) else { continue }
            guard let en = fm.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsPackageDescendants]) else { continue }
            for case let url as URL in en {
                let name = url.lastPathComponent
                if MBConstants.defaultExcludeDirs.contains(name) || name.hasPrefix(".") {
                    en.skipDescendants()
                    continue
                }
                if SystemEngine.isIgnored(url.path, ignoreSet: ignoreSet) { continue }
                guard let rv = try? url.resourceValues(forKeys: Set(keys)) else { continue }
                if rv.isSymbolicLink == true || rv.isDirectory == true { continue }
                let sz = Int64(rv.fileSize ?? 0)
                if sz < minSizeBytes { continue }
                let real = url.resolvingSymlinksInPath().path
                if seenReal.contains(real) { continue }
                seenReal.insert(real)
                totalScanned += 1
                let mtime = rv.contentModificationDate?.timeIntervalSince1970 ?? 0
                bySize[sz, default: []].append(CandidateFile(path: url.path, name: name, size: sz, mtime: mtime))
            }
        }

        // Stage 2: Concurrent partial SHA-256 hash (first 8KB + middle 8KB + last 8KB)
        let stage2Candidates = bySize.values.filter { $0.count >= 2 }.flatMap { $0 }
        var partialResults = [String?](repeating: nil, count: stage2Candidates.count)
        if !stage2Candidates.isEmpty {
            DispatchQueue.concurrentPerform(iterations: stage2Candidates.count) { i in
                let c = stage2Candidates[i]
                partialResults[i] = computePartialHash(path: c.path, size: c.size)
            }
        }

        var byPartial: [String: [CandidateFile]] = [:]
        for (i, c) in stage2Candidates.enumerated() {
            if let ph = partialResults[i] {
                byPartial["\(c.size):\(ph)", default: []].append(c)
            }
        }

        // Stage 3: Full 4MB-chunk CryptoKit SHA-256 (files <= 24KB already fully hashed in Stage 2)
        var byFull: [String: [CandidateFile]] = [:]
        var largeCandidates: [CandidateFile] = []
        let smallLimit = Int64(MBConstants.partialHashBytes * 3)

        for (key, list) in byPartial where list.count >= 2 {
            if list[0].size <= smallLimit {
                byFull[key, default: []].append(contentsOf: list)
            } else {
                largeCandidates.append(contentsOf: list)
            }
        }

        if !largeCandidates.isEmpty {
            var fullResults = [String?](repeating: nil, count: largeCandidates.count)
            DispatchQueue.concurrentPerform(iterations: largeCandidates.count) { i in
                fullResults[i] = computeFullHash(path: largeCandidates[i].path)
            }
            for (i, c) in largeCandidates.enumerated() {
                if let fh = fullResults[i] {
                    byFull["\(c.size):\(fh)", default: []].append(c)
                }
            }
        }

        // Stage 4: Build groups with Smart Select default (keep newest unselected)
        var groups: [DuplicateGroup] = []
        var totalWasted: Int64 = 0
        var dupCopies = 0
        var idx = 1

        for (key, rawList) in byFull where rawList.count >= 2 {
            let sorted = rawList.sorted {
                if $0.mtime != $1.mtime { return $0.mtime > $1.mtime }
                if $0.path.count != $1.path.count { return $0.path.count < $1.path.count }
                return $0.path < $1.path
            }
            let sz = sorted[0].size
            let wasted = sz * Int64(sorted.count - 1)
            totalWasted += wasted
            dupCopies += sorted.count - 1
            let digest = key.split(separator: ":").last.map(String.init) ?? ""

            let files = sorted.enumerated().map { (i, c) in
                DuplicateFile(path: c.path, name: c.name, size: c.size, mtime: c.mtime, selected: i > 0)
            }
            groups.append(DuplicateGroup(
                id: "dup_\(idx)",
                name: files[0].name,
                category: MBConstants.detectCategory(files[0].name),
                size: sz,
                wastedBytes: wasted,
                sha256: digest,
                files: files
            ))
            idx += 1
        }

        groups.sort { $0.wastedBytes > $1.wastedBytes }
        let elapsed = ((CFAbsoluteTimeGetCurrent() - t0) * 1000.0).rounded() / 1000.0

        return DuplicateScanResult(
            elapsedSec: elapsed,
            totalFilesScanned: totalScanned,
            groupCount: groups.count,
            duplicateCopies: dupCopies,
            wastedBytes: totalWasted,
            groups: groups
        )
    }

    // MARK: - Perceptual 64-bit dHash Photo Sweeper (Pure Apple ImageIO)

    private struct HashedPhoto {
        let path: String
        let name: String
        let size: Int64
        let width: Int
        let height: Int
        let dhash: UInt64
    }

    static func findSimilarPhotos(paths: [String], similarityThreshold: Double = 88.0) -> PhotoScanResult {
        let maxDist = max(0, min(20, Int(((100.0 - similarityThreshold) * 64.0 / 100.0).rounded())))
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey]

        var imgURLs: [(url: URL, size: Int64)] = []
        for raw in paths {
            let root = URL(fileURLWithPath: (raw as NSString).expandingTildeInPath)
            guard fm.fileExists(atPath: root.path) else { continue }
            guard let en = fm.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsPackageDescendants]) else { continue }
            for case let url as URL in en {
                let name = url.lastPathComponent
                if MBConstants.defaultExcludeDirs.contains(name) || name.hasPrefix(".") {
                    en.skipDescendants()
                    continue
                }
                guard let rv = try? url.resourceValues(forKeys: Set(keys)) else { continue }
                if rv.isSymbolicLink == true || rv.isDirectory == true { continue }
                let ext = "." + url.pathExtension.lowercased()
                if MBConstants.imageExts.contains(ext) {
                    imgURLs.append((url, Int64(rv.fileSize ?? 0)))
                }
            }
        }

        var hashedSlots = [HashedPhoto?](repeating: nil, count: imgURLs.count)
        if !imgURLs.isEmpty {
            DispatchQueue.concurrentPerform(iterations: imgURLs.count) { i in
                let (url, sz) = imgURLs[i]
                if let res = ImageIOHelper.shared.computeDHash(at: url) {
                    hashedSlots[i] = HashedPhoto(
                        path: url.path,
                        name: url.lastPathComponent,
                        size: sz,
                        width: res.width,
                        height: res.height,
                        dhash: res.hash
                    )
                }
            }
        }

        let entries = hashedSlots.compactMap { $0 }
        let n = entries.count
        var parent = Array(0..<n)

        func find(_ x: Int) -> Int {
            var cur = x
            while parent[cur] != cur {
                parent[cur] = parent[parent[cur]]
                cur = parent[cur]
            }
            return cur
        }

        for i in 0..<n {
            let hi = entries[i].dhash
            for j in (i + 1)..<n {
                if (hi ^ entries[j].dhash).nonzeroBitCount <= maxDist {
                    let ri = find(i)
                    let rj = find(j)
                    if ri != rj { parent[rj] = ri }
                }
            }
        }

        var buckets: [Int: [HashedPhoto]] = [:]
        for i in 0..<n {
            buckets[find(i), default: []].append(entries[i])
        }

        var groups: [SimilarPhotoGroup] = []
        var idx = 1
        for grp in buckets.values where grp.count >= 2 {
            let sorted = grp.sorted {
                let a1 = $0.width * $0.height
                let a2 = $1.width * $1.height
                if a1 != a2 { return a1 > a2 }
                return $0.size > $1.size
            }
            let refH = sorted[0].dhash
            let sims = sorted.dropFirst().map { 100.0 * Double(64 - (refH ^ $0.dhash).nonzeroBitCount) / 64.0 }
            let avgSim = ((sims.reduce(0, +) / Double(max(1, sims.count))) * 10.0).rounded() / 10.0
            let wasted = sorted.dropFirst().reduce(0) { $0 + $1.size }
            let files = sorted.enumerated().map { (k, x) in
                SimilarPhotoFile(path: x.path, name: x.name, size: x.size, width: x.width, height: x.height, selected: k > 0)
            }
            groups.append(SimilarPhotoGroup(id: "photo_\(idx)", similarity: avgSim, wastedBytes: wasted, files: files))
            idx += 1
        }

        groups.sort { $0.wastedBytes > $1.wastedBytes }
        let totalWasted = groups.reduce(0) { $0 + $1.wastedBytes }
        return PhotoScanResult(
            imagesScanned: imgURLs.count,
            imagesHashed: entries.count,
            groupCount: groups.count,
            wastedBytes: totalWasted,
            groups: groups
        )
    }
}

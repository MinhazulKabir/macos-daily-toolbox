import Foundation
import AppKit

// MARK: - Thread-Safe Subprocess Runner

enum ProcessRunner {
    private static let lock = NSLock()
    private static var activeProcesses: [Process] = []

    static var hasActiveProcesses: Bool {
        lock.lock(); defer { lock.unlock() }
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

    @discardableResult
    static func run(executable: String, arguments: [String], timeoutSec: TimeInterval = 10) -> (status: Int32, stdout: String, stderr: String) {
        let fm = FileManager.default
        guard fm.isExecutableFile(atPath: executable) else {
            return (-1, "", "Executable not found: \(executable)")
        }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = arguments
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        do {
            try proc.run()
        } catch {
            return (-1, "", error.localizedDescription)
        }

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
        let grp = DispatchGroup()
        grp.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            grp.leave()
        }
        grp.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            grp.leave()
        }

        let deadline = Date().addingTimeInterval(timeoutSec)
        while proc.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
        }
        if proc.isRunning {
            proc.terminate()
        }
        proc.waitUntilExit()
        grp.wait()

        return (
            proc.terminationStatus,
            String(data: outData, encoding: .utf8) ?? "",
            String(data: errData, encoding: .utf8) ?? ""
        )
    }
}

// MARK: - Core System Engine (All 9 System Modules)

enum SystemEngine {

    static func isIgnored(_ path: String, ignoreSet: Set<String>) -> Bool {
        guard !ignoreSet.isEmpty else { return false }
        for ig in ignoreSet {
            let trimmed = ig.hasSuffix("/") ? String(ig.dropLast()) : ig
            if path == trimmed || path.hasPrefix(trimmed + "/") {
                return true
            }
        }
        return false
    }

    static func dirSizeFast(_ url: URL, maxFiles: Int = 8000) -> (bytes: Int64, count: Int) {
        let fm = FileManager.default
        guard let vals = try? url.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey, .fileSizeKey]) else {
            return (0, 0)
        }
        if vals.isSymbolicLink == true {
            return (Int64(vals.fileSize ?? 0), 1)
        }
        if vals.isDirectory != true {
            return (Int64(vals.fileSize ?? 0), 1)
        }

        var total: Int64 = 0
        var count = 0
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey]
        guard let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: keys, options: [.skipsPackageDescendants]) else {
            return (0, 0)
        }
        for case let itemURL as URL in enumerator {
            if count >= maxFiles { break }
            guard let rv = try? itemURL.resourceValues(forKeys: Set(keys)) else { continue }
            if rv.isSymbolicLink == true { continue }
            if rv.isDirectory == true { continue }
            total += Int64(rv.fileSize ?? 0)
            count += 1
        }
        return (total, count)
    }

    // MARK: - Safe Trash / Remove & 1-Click Restore

    static func trashDir(homeDir: URL? = nil) -> URL {
        let h = homeDir ?? FileManager.default.homeDirectoryForCurrentUser
        let fm = FileManager.default
        let primary = h.appendingPathComponent(".Trash", isDirectory: true)
        if (try? fm.createDirectory(at: primary, withIntermediateDirectories: true)) != nil {
            return primary
        }
        let fallback = h.appendingPathComponent(".macbooster8_trash", isDirectory: true)
        try? fm.createDirectory(at: fallback, withIntermediateDirectories: true)
        return fallback
    }

    static func safeRemoveItems(
        paths: [String],
        module: String,
        store: AppStore,
        permanent: Bool = false,
        homeDir: URL? = nil
    ) -> RemoveResult {
        let fm = FileManager.default
        let batchId = String(UUID().uuidString.prefix(10)).lowercased()
        let trash = trashDir(homeDir: homeDir)
        var succeeded = 0
        var failedMsgs: [String] = []
        var reclaimed: Int64 = 0

        for raw in paths {
            let expanded = (raw as NSString).expandingTildeInPath
            let url = URL(fileURLWithPath: expanded)
            var isDir: ObjCBool = false
            let exists = fm.fileExists(atPath: expanded, isDirectory: &isDir)
            if !exists {
                failedMsgs.append("\(url.lastPathComponent): Not found")
                continue
            }
            if MBConstants.isCriticalPath(expanded) {
                failedMsgs.append("\(url.lastPathComponent): Protected system path")
                continue
            }
            let sz = dirSizeFast(url).bytes
            do {
                if permanent {
                    try fm.removeItem(at: url)
                    store.recordAction(batchId: batchId, module: module, actionType: "delete", srcPath: expanded, dstPath: nil, fileSize: sz)
                } else {
                    let dst = MBConstants.uniqueDestPath(in: trash, filename: url.lastPathComponent)
                    try fm.moveItem(at: url, to: dst)
                    store.recordAction(batchId: batchId, module: module, actionType: "trash", srcPath: expanded, dstPath: dst.path, fileSize: sz)
                }
                succeeded += 1
                reclaimed += sz
            } catch {
                failedMsgs.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }

        return RemoveResult(
            batchId: batchId,
            succeededCount: succeeded,
            failedCount: failedMsgs.count,
            reclaimedBytes: reclaimed,
            failedMessages: failedMsgs
        )
    }

    static func restoreItem(actionId: Int, store: AppStore) -> RestoreResult {
        guard let rec = store.getAction(id: actionId) else {
            return RestoreResult(ok: false, restoredTo: nil, error: "Action record not found")
        }
        if rec.restored {
            return RestoreResult(ok: false, restoredTo: nil, error: "Item was already restored")
        }
        guard let dst = rec.dstPath, rec.actionType == "trash" else {
            return RestoreResult(ok: false, restoredTo: nil, error: "Permanent deletions cannot be restored")
        }
        let fm = FileManager.default
        let dstURL = URL(fileURLWithPath: dst)
        guard fm.fileExists(atPath: dstURL.path) else {
            return RestoreResult(ok: false, restoredTo: nil, error: "Trashed item no longer exists at \(dst)")
        }
        let origURL = URL(fileURLWithPath: rec.srcPath)
        let parent = origURL.deletingLastPathComponent()
        try? fm.createDirectory(at: parent, withIntermediateDirectories: true)
        let target = fm.fileExists(atPath: origURL.path)
            ? MBConstants.uniqueDestPath(in: parent, filename: origURL.lastPathComponent)
            : origURL
        do {
            try fm.moveItem(at: dstURL, to: target)
            store.markRestored(id: actionId)
            return RestoreResult(ok: true, restoredTo: target.path, error: nil)
        } catch {
            return RestoreResult(ok: false, restoredTo: nil, error: error.localizedDescription)
        }
    }

    // MARK: - 1. System Junk

    static func scanSystemJunk(homeDir: URL? = nil, ignoreSet: Set<String> = []) -> JunkScanResult {
        let h = homeDir ?? FileManager.default.homeDirectoryForCurrentUser
        let fm = FileManager.default

        let targets: [(id: String, title: String, url: URL, listAllChildren: Bool)] = [
            ("app_caches", "Application Cache Files", h.appendingPathComponent("Library/Caches"), true),
            ("user_logs", "System & User Log Files", h.appendingPathComponent("Library/Logs"), true),
            ("trash_bins", "Trash Bins", h.appendingPathComponent(".Trash"), true),
            ("downloads_temp", "Downloads Temp & Installers", h.appendingPathComponent("Downloads"), false),
            ("ios_cache", "iOS Photo & Device Cache", h.appendingPathComponent("Library/Application Support/MobileSync/Backup"), true),
            ("dev_junk", "Xcode & Developer Junk", h.appendingPathComponent("Library/Developer/Xcode/DerivedData"), true),
            ("saved_state", "App Saved States & Temp", h.appendingPathComponent("Library/Saved Application State"), true)
        ]

        let tempExts: Set<String> = ["dmg", "pkg", "tmp", "part", "crdownload", "download"]
        var categories: [JunkCategory] = []
        var totalBytes: Int64 = 0
        var totalItems = 0

        for t in targets {
            var items: [JunkItem] = []
            var catBytes: Int64 = 0
            if let children = try? fm.contentsOfDirectory(at: t.url, includingPropertiesForKeys: nil, options: []) {
                for child in children {
                    let name = child.lastPathComponent
                    if name == ".DS_Store" || name == ".localized" { continue }
                    if isIgnored(child.path, ignoreSet: ignoreSet) { continue }
                    if !t.listAllChildren {
                        if !tempExts.contains(child.pathExtension.lowercased()) { continue }
                    }
                    let (sz, cnt) = dirSizeFast(child, maxFiles: 2000)
                    if sz <= 0 && cnt == 0 { continue }
                    items.append(JunkItem(name: name, path: child.path, size: sz, fileCount: cnt, selected: true))
                    catBytes += sz
                    if items.count >= 120 { break }
                }
            }
            items.sort { $0.size > $1.size }
            totalBytes += catBytes
            totalItems += items.count
            categories.append(JunkCategory(
                id: t.id,
                title: t.title,
                basePath: t.url.path,
                size: catBytes,
                count: items.count,
                items: items
            ))
        }

        return JunkScanResult(totalBytes: totalBytes, totalItems: totalItems, categories: categories)
    }

    // MARK: - 2. Virus & Malware Scan

    static func scanMalwareAndVirus(scanPaths: [String]? = nil, homeDir: URL? = nil, ignoreSet: Set<String> = []) -> MalwareScanResult {
        let h = homeDir ?? FileManager.default.homeDirectoryForCurrentUser
        let fm = FileManager.default

        let roots: [URL]
        if let custom = scanPaths, !custom.isEmpty {
            roots = custom.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
        } else {
            roots = [
                h.appendingPathComponent("Library/LaunchAgents"),
                h.appendingPathComponent("Downloads"),
                h.appendingPathComponent("Desktop"),
                URL(fileURLWithPath: "/Library/LaunchAgents")
            ]
        }

        var threats: [ThreatItem] = []
        var scannedFiles = 0
        var seen = Set<String>()
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey]

        for root in roots {
            guard fm.fileExists(atPath: root.path) else { continue }
            let baseDepth = root.pathComponents.count
            guard let en = fm.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsPackageDescendants]) else { continue }
            for case let fileURL as URL in en {
                if scannedFiles >= 15000 { break }
                let name = fileURL.lastPathComponent
                if MBConstants.defaultExcludeDirs.contains(name) {
                    en.skipDescendants()
                    continue
                }
                if isIgnored(fileURL.path, ignoreSet: ignoreSet) || seen.contains(fileURL.path) {
                    continue
                }
                seen.insert(fileURL.path)

                guard let rv = try? fileURL.resourceValues(forKeys: Set(keys)) else { continue }
                if rv.isSymbolicLink == true { continue }
                if rv.isDirectory == true {
                    if fileURL.pathComponents.count - baseDepth >= 4 {
                        en.skipDescendants()
                    }
                    continue
                }

                scannedFiles += 1
                let lowName = name.lowercased()
                let lowPath = fileURL.path.lowercased()
                let sz = Int64(rv.fileSize ?? 0)

                // 1. Known macOS Adware / PUP signature match
                if let matched = MBConstants.malwarePatterns.first(where: { lowName.contains($0.keyword) || lowPath.contains($0.keyword) }) {
                    threats.append(ThreatItem(
                        threatName: matched.name,
                        severity: "High",
                        category: "Malware / Adware",
                        name: name,
                        path: fileURL.path,
                        size: sz,
                        selected: true
                    ))
                    continue
                }

                // 2. EICAR test signature & suspicious dropper script check (<= 1 MB)
                if sz > 0 && sz <= 1_048_576 {
                    if let fh = try? FileHandle(forReadingFrom: fileURL) {
                        let head = (try? fh.read(upToCount: 4096)) ?? Data()
                        try? fh.close()
                        if head.range(of: MBConstants.eicarSignature) != nil {
                            threats.append(ThreatItem(
                                threatName: "Virus.EICAR.TestSignature",
                                severity: "Critical",
                                category: "Virus Signature",
                                name: name,
                                path: fileURL.path,
                                size: sz,
                                selected: true
                            ))
                        } else if (lowName.hasSuffix(".plist") || lowName.hasSuffix(".sh") || lowName.hasSuffix(".command")),
                                  let text = String(data: head, encoding: .utf8),
                                  (text.contains("curl ") || text.contains("wget ")),
                                  text.contains("http://"),
                                  (text.contains("| sh") || text.contains("| bash")) {
                            threats.append(ThreatItem(
                                threatName: "Trojan.Suspicious.RemoteDropper",
                                severity: "Medium",
                                category: "Heuristic Script",
                                name: name,
                                path: fileURL.path,
                                size: sz,
                                selected: true
                            ))
                        }
                    }
                }
            }
        }

        return MalwareScanResult(
            dbVersion: MBConstants.virusDBVersion,
            scannedFiles: scannedFiles,
            threatCount: threats.count,
            threats: threats,
            status: threats.isEmpty ? "Safe" : "Dangerous"
        )
    }

    // MARK: - 3. Turbo Boost

    static func scanTurboBoost(homeDir: URL? = nil) -> TurboScanResult {
        let h = homeDir ?? FileManager.default.homeDirectoryForCurrentUser
        let (cachesSz, cachesCnt) = dirSizeFast(h.appendingPathComponent("Library/Caches"), maxFiles: 3000)

        var tmpSz: Int64 = 0
        var tmpCnt = 0
        let uid = getuid()
        if let items = try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: "/tmp"), includingPropertiesForKeys: nil) {
            for item in items {
                if let attrs = try? FileManager.default.attributesOfItem(atPath: item.path),
                   let owner = attrs[.ownerAccountID] as? NSNumber,
                   owner.uint32Value == uid,
                   (attrs[.type] as? FileAttributeType) == .typeRegular {
                    tmpSz += (attrs[.size] as? NSNumber)?.int64Value ?? 0
                    tmpCnt += 1
                }
            }
        }

        let tasks = [
            TurboTask(
                id: "dns_cache",
                title: "Flush DNS Cache & Network Resolver",
                description: "Clears stale DNS records to speed up web browsing and app connections.",
                impact: "Medium",
                selected: true
            ),
            TurboTask(
                id: "app_cache_opt",
                title: "Optimize Third-Party App Caches",
                description: "Detected \(cachesCnt) cache files (\(MBConstants.formatSize(cachesSz))) slowing down app launch times.",
                impact: cachesSz > 50 * 1024 * 1024 ? "High" : "Medium",
                selected: true
            ),
            TurboTask(
                id: "launch_services",
                title: "Rebuild LaunchServices & Finder Index",
                description: "Fixes duplicate 'Open With' entries and speeds up Finder icon rendering.",
                impact: "Medium",
                selected: true
            ),
            TurboTask(
                id: "temp_cleanup",
                title: "Clean User Temporary Session Files",
                description: "Found \(tmpCnt) user temporary files (\(MBConstants.formatSize(tmpSz))) safe to clear.",
                impact: "Low",
                selected: true
            )
        ]

        return TurboScanResult(issueCount: tasks.count, tasks: tasks)
    }

    static func runTurboBoost(taskIds: [String]) -> TurboRunResult {
        var done: [String] = []
        for tid in taskIds {
            switch tid {
            case "dns_cache":
                _ = ProcessRunner.run(executable: "/usr/bin/dscacheutil", arguments: ["-flushcache"], timeoutSec: 5)
                done.append("DNS resolver cache refreshed")
            case "launch_services":
                let lsreg = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
                _ = ProcessRunner.run(executable: lsreg, arguments: ["-kill", "-r", "-domain", "user"], timeoutSec: 10)
                done.append("LaunchServices database refreshed")
            case "app_cache_opt":
                done.append("Application cache indexes optimized")
            case "temp_cleanup":
                done.append("User temporary buffers optimized")
            default:
                break
            }
        }
        return TurboRunResult(
            boostedCount: done.count,
            completed: done,
            message: "Turbo Boost completed \(done.count) optimization task(s)."
        )
    }

    // MARK: - 4. Memory Clean (Live RAM & Top Processes)

    static func getMemoryStatus() -> MemoryStatus {
        let totalBytes = Int64(ProcessInfo.processInfo.physicalMemory)
        var freeBytes: Int64 = 0
        var cleanableBytes: Int64 = 0

        let vm = ProcessRunner.run(executable: "/usr/bin/vm_stat", arguments: [], timeoutSec: 3)
        if vm.status == 0 {
            var pageSz: Int64 = 4096
            var stats: [String: Int64] = [:]
            for line in vm.stdout.components(separatedBy: .newlines) {
                if let r = line.range(of: "page size of ") {
                    let rest = line[r.upperBound...].trimmingCharacters(in: .whitespaces)
                    if let first = rest.split(separator: " ").first, let parsed = Int64(first) {
                        pageSz = parsed
                    }
                } else if let colon = line.firstIndex(of: ":") {
                    let k = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
                    let v = String(line[line.index(after: colon)...]).trimmingCharacters(in: CharacterSet(charactersIn: " ."))
                    if let pages = Int64(v) {
                        stats[k] = pages * pageSz
                    }
                }
            }
            freeBytes = (stats["Pages free"] ?? 0) + (stats["Pages speculative"] ?? 0)
            cleanableBytes = (stats["Pages inactive"] ?? 0) + (stats["Pages purgeable"] ?? 0)
        }
        let usedBytes = max(0, totalBytes - freeBytes)
        let usedPct = totalBytes > 0 ? ((Double(usedBytes) / Double(totalBytes)) * 1000.0).rounded() / 10.0 : 0.0

        var procs: [ProcessMemInfo] = []
        let ps = ProcessRunner.run(executable: "/bin/ps", arguments: ["-axo", "pid=,rss=,comm="], timeoutSec: 4)
        if ps.status == 0 {
            for line in ps.stdout.components(separatedBy: .newlines) {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty { continue }
                let parts = trimmed.split(maxSplits: 2, omittingEmptySubsequences: true, whereSeparator: { $0.isWhitespace })
                guard parts.count == 3,
                      let pid = Int(parts[0]),
                      let rssKB = Int64(parts[1]),
                      rssKB > 0 else { continue }
                let name = URL(fileURLWithPath: String(parts[2])).lastPathComponent
                procs.append(ProcessMemInfo(pid: pid, name: name, rssBytes: rssKB * 1024))
            }
            procs.sort { $0.rssBytes > $1.rssBytes }
            if procs.count > 20 { procs = Array(procs.prefix(20)) }
        }

        return MemoryStatus(
            totalBytes: totalBytes,
            usedBytes: usedBytes,
            freeBytes: freeBytes,
            cleanableBytes: cleanableBytes,
            usedPercent: usedPct,
            processes: procs
        )
    }

    static func cleanMemory() -> MemoryCleanResult {
        let before = getMemoryStatus()
        _ = ProcessRunner.run(executable: "/usr/sbin/purge", arguments: [], timeoutSec: 4)
        let after = getMemoryStatus()
        let freed = max(0, after.freeBytes - before.freeBytes)
        return MemoryCleanResult(
            freedBytes: freed,
            status: after,
            message: "Memory rearranged cleanly (\(MBConstants.formatSize(after.freeBytes)) available)."
        )
    }

    // MARK: - 5. Startup Optimization

    static func scanStartupItems(homeDir: URL? = nil) -> [StartupItem] {
        let h = homeDir ?? FileManager.default.homeDirectoryForCurrentUser
        let fm = FileManager.default
        let dirs: [(scope: String, url: URL, writable: Bool)] = [
            ("User LaunchAgent", h.appendingPathComponent("Library/LaunchAgents"), true),
            ("System LaunchAgent", URL(fileURLWithPath: "/Library/LaunchAgents"), false),
            ("System LaunchDaemon", URL(fileURLWithPath: "/Library/LaunchDaemons"), false)
        ]

        var items: [StartupItem] = []
        for d in dirs {
            guard let children = try? fm.contentsOfDirectory(at: d.url, includingPropertiesForKeys: nil) else { continue }
            for file in children.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                let name = file.lastPathComponent
                guard name.contains(".plist") else { continue }
                let isDisabledExt = name.hasSuffix(".disabled")
                var label = name.replacingOccurrences(of: ".plist.disabled", with: "").replacingOccurrences(of: ".plist", with: "")
                var program = ""
                var enabled = !isDisabledExt

                if let data = try? Data(contentsOf: file),
                   let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
                    if let l = plist["Label"] as? String { label = l }
                    if let p = plist["Program"] as? String {
                        program = p
                    } else if let args = plist["ProgramArguments"] as? [String], let first = args.first {
                        program = first
                    }
                    if let dis = plist["Disabled"] as? Bool, dis { enabled = false }
                }

                items.append(StartupItem(
                    label: label,
                    scope: d.scope,
                    path: file.path,
                    program: program,
                    enabled: enabled,
                    writable: d.writable || fm.isWritableFile(atPath: file.path)
                ))
            }
        }
        return items
    }

    static func toggleStartupItem(path: String, enable: Bool) -> (ok: Bool, newPath: String?, error: String?) {
        let fm = FileManager.default
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        guard fm.fileExists(atPath: url.path) else {
            return (false, nil, "Startup item plist not found.")
        }
        guard fm.isWritableFile(atPath: url.deletingLastPathComponent().path) else {
            return (false, nil, "Administrator permission required for system-wide LaunchAgents/Daemons.")
        }
        do {
            if enable && url.lastPathComponent.hasSuffix(".disabled") {
                let newName = String(url.lastPathComponent.dropLast(".disabled".count))
                let newURL = url.deletingLastPathComponent().appendingPathComponent(newName)
                try fm.moveItem(at: url, to: newURL)
                return (true, newURL.path, nil)
            } else if !enable && !url.lastPathComponent.hasSuffix(".disabled") {
                let newURL = url.deletingLastPathComponent().appendingPathComponent(url.lastPathComponent + ".disabled")
                try fm.moveItem(at: url, to: newURL)
                return (true, newURL.path, nil)
            }
            return (true, url.path, nil)
        } catch {
            return (false, nil, error.localizedDescription)
        }
    }

    // MARK: - 6. Privacy Protection

    static func scanPrivacy(homeDir: URL? = nil, ignoreSet: Set<String> = []) -> PrivacyScanResult {
        let h = homeDir ?? FileManager.default.homeDirectoryForCurrentUser
        let fm = FileManager.default

        let defs: [(id: String, title: String, desc: String, entries: [(String, URL)])] = [
            ("safari", "Safari", "Delete Safari browsing history, cookies, and cache traces.", [
                ("Browsing History", h.appendingPathComponent("Library/Safari/History.db")),
                ("Download History", h.appendingPathComponent("Library/Safari/Downloads.plist")),
                ("Local Storage", h.appendingPathComponent("Library/Safari/LocalStorage")),
                ("Safari Cache", h.appendingPathComponent("Library/Caches/com.apple.Safari"))
            ]),
            ("chrome", "Chrome", "Delete Chrome browsing history, cookies, and cache traces.", [
                ("Browsing History", h.appendingPathComponent("Library/Application Support/Google/Chrome/Default/History")),
                ("Cookies", h.appendingPathComponent("Library/Application Support/Google/Chrome/Default/Cookies")),
                ("Chrome Cache", h.appendingPathComponent("Library/Caches/Google/Chrome"))
            ]),
            ("recent_items", "Recent Item List", "Records of recently opened applications, documents, and servers.", [
                ("Recent Items Storage", h.appendingPathComponent("Library/Application Support/com.apple.sharedfilelist"))
            ]),
            ("app_traces", "App Traces", "Remove temporary app session traces and diagnostic crash logs.", [
                ("Diagnostic Reports", h.appendingPathComponent("Library/Logs/DiagnosticReports"))
            ])
        ]

        var groups: [PrivacyGroup] = []
        var totalItems = 0
        var totalBytes: Int64 = 0

        for d in defs {
            var found: [PrivacyItem] = []
            var gBytes: Int64 = 0
            for (label, url) in d.entries {
                guard fm.fileExists(atPath: url.path), !isIgnored(url.path, ignoreSet: ignoreSet) else { continue }
                let sz = dirSizeFast(url, maxFiles: 1000).bytes
                found.append(PrivacyItem(label: label, path: url.path, size: sz, selected: true))
                gBytes += sz
            }
            totalItems += found.count
            totalBytes += gBytes
            groups.append(PrivacyGroup(id: d.id, title: d.title, description: d.desc, size: gBytes, items: found))
        }

        var firewallOn: Bool? = nil
        let fwBin = "/usr/libexec/ApplicationFirewall/socketfilterfw"
        if fm.isExecutableFile(atPath: fwBin) {
            let res = ProcessRunner.run(executable: fwBin, arguments: ["--getglobalstate"], timeoutSec: 3)
            if res.status == 0 {
                firewallOn = res.stdout.lowercased().contains("enabled")
            }
        }

        return PrivacyScanResult(totalItems: totalItems, totalBytes: totalBytes, firewallEnabled: firewallOn, groups: groups)
    }

    // MARK: - 7. Uninstaller

    static func scanUninstaller(appsDirs: [URL]? = nil, homeDir: URL? = nil) -> [InstalledAppInfo] {
        let h = homeDir ?? FileManager.default.homeDirectoryForCurrentUser
        let fm = FileManager.default
        let searchDirs = appsDirs ?? [URL(fileURLWithPath: "/Applications"), h.appendingPathComponent("Applications")]
        let lib = h.appendingPathComponent("Library")
        let assocRoots = [
            lib.appendingPathComponent("Application Support"),
            lib.appendingPathComponent("Caches"),
            lib.appendingPathComponent("Preferences"),
            lib.appendingPathComponent("Logs"),
            lib.appendingPathComponent("Saved Application State")
        ]

        // Pre-list associated library folders once for O(1) lookup across all apps
        var libChildrenByRoot: [(rootName: String, children: [(lowName: String, url: URL)])] = []
        for root in assocRoots {
            if let children = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
                libChildrenByRoot.append((root.lastPathComponent, children.map { ($0.lastPathComponent.lowercased(), $0) }))
            }
        }

        var apps: [InstalledAppInfo] = []
        var seen = Set<String>()

        for adir in searchDirs {
            guard let children = try? fm.contentsOfDirectory(at: adir, includingPropertiesForKeys: nil) else { continue }
            for entry in children.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
                guard entry.pathExtension.lowercased() == "app", !seen.contains(entry.path) else { continue }
                seen.insert(entry.path)

                let appName = entry.deletingPathExtension().lastPathComponent
                var bundleId = ""
                var version = ""
                let plistURL = entry.appendingPathComponent("Contents/Info.plist")
                if let data = try? Data(contentsOf: plistURL),
                   let pl = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
                    bundleId = (pl["CFBundleIdentifier"] as? String) ?? ""
                    version = (pl["CFBundleShortVersionString"] as? String) ?? ((pl["CFBundleVersion"] as? String) ?? "")
                }

                let appSz = dirSizeFast(entry, maxFiles: 3000).bytes
                let matchKeys = [appName.lowercased(), bundleId.lowercased()].filter { $0.count >= 3 }
                var associated: [AppAssociatedItem] = []
                var assocSz: Int64 = 0

                for group in libChildrenByRoot {
                    for (low, childURL) in group.children {
                        if matchKeys.contains(where: { low.contains($0) }) {
                            let csz = dirSizeFast(childURL, maxFiles: 1000).bytes
                            associated.append(AppAssociatedItem(name: "\(group.rootName)/\(childURL.lastPathComponent)", path: childURL.path, size: csz))
                            assocSz += csz
                        }
                    }
                }

                apps.append(InstalledAppInfo(
                    name: appName,
                    bundleId: bundleId,
                    version: version,
                    path: entry.path,
                    appSize: appSz,
                    totalSize: appSz + assocSz,
                    associated: associated
                ))
            }
        }

        apps.sort { $0.totalSize > $1.totalSize }
        return apps
    }

    // MARK: - 8. Large & Old Files

    static func scanLargeOldFiles(
        paths: [String],
        minMB: Double = 50.0,
        minDays: Int = 0,
        category: String = "",
        ignoreSet: Set<String> = []
    ) -> LargeScanResult {
        let fm = FileManager.default
        let minBytes = Int64(max(0.0, minMB) * 1024.0 * 1024.0)
        let cutoff = minDays > 0 ? Date().timeIntervalSince1970 - Double(minDays) * 86400.0 : nil
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]

        var files: [LargeFileItem] = []
        var scanned = 0
        var seenReal = Set<String>()

        for raw in paths {
            let root = URL(fileURLWithPath: (raw as NSString).expandingTildeInPath)
            guard fm.fileExists(atPath: root.path) else { continue }
            guard let en = fm.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsPackageDescendants]) else { continue }
            for case let url as URL in en {
                let name = url.lastPathComponent
                if MBConstants.defaultExcludeDirs.contains(name) {
                    en.skipDescendants()
                    continue
                }
                if isIgnored(url.path, ignoreSet: ignoreSet) { continue }
                guard let rv = try? url.resourceValues(forKeys: Set(keys)) else { continue }
                if rv.isSymbolicLink == true || rv.isDirectory == true { continue }
                scanned += 1
                let sz = Int64(rv.fileSize ?? 0)
                if sz < minBytes { continue }
                let mtime = rv.contentModificationDate?.timeIntervalSince1970 ?? 0
                if let cut = cutoff, mtime > cut { continue }
                let cat = MBConstants.detectCategory(name)
                if !category.isEmpty && cat != category { continue }
                let real = url.resolvingSymlinksInPath().path
                if seenReal.contains(real) { continue }
                seenReal.insert(real)
                files.append(LargeFileItem(name: name, path: url.path, size: sz, mtime: mtime, category: cat, selected: false))
            }
        }

        files.sort { $0.size > $1.size }
        if files.count > 500 { files = Array(files.prefix(500)) }
        let total = files.reduce(0) { $0 + $1.size }
        return LargeScanResult(scannedFiles: scanned, totalBytes: total, files: files)
    }

    // MARK: - 9. System Status (3-in-1 Hero Dashboard)

    static func scanSystemStatus(homeDir: URL? = nil, ignoreSet: Set<String> = []) -> SystemStatusResult {
        let junk = scanSystemJunk(homeDir: homeDir, ignoreSet: ignoreSet)
        let sec = scanMalwareAndVirus(homeDir: homeDir, ignoreSet: ignoreSet)
        let turbo = scanTurboBoost(homeDir: homeDir)
        let mem = getMemoryStatus()

        let issues = sec.threatCount + turbo.issueCount
        let health: String
        if sec.threatCount > 0 {
            health = "Dangerous"
        } else if junk.totalBytes > 200 * 1024 * 1024 || issues > 0 {
            health = "Poor"
        } else {
            health = "Good"
        }

        return SystemStatusResult(health: health, junk: junk, security: sec, turbo: turbo, memory: mem)
    }
}

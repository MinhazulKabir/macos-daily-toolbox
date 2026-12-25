import Foundation

// MARK: - Queue Manager & Persistent Time-Based Scheduler

final class QueueScheduler {
    private let storage: AppStorage
    private let manager: DownloadManager
    private let lock = NSLock()
    private var runningQueues = Set<String>()
    private var timer: DispatchSourceTimer?
    private var lastMinute = ""

    var onQueueStateChanged: ((String, Bool) -> Void)?

    init(storage: AppStorage, manager: DownloadManager) {
        self.storage = storage
        self.manager = manager
        startTimer()
    }

    private func startTimer() {
        let t = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
        t.schedule(deadline: .now() + 0.8, repeating: 0.9)
        t.setEventHandler { [weak self] in
            self?.tick()
        }
        t.resume()
        timer = t
    }

    func shutdown() {
        timer?.cancel()
        timer = nil
    }

    func startQueue(_ queueName: String = "Main Download Queue") {
        lock.lock()
        runningQueues.insert(queueName)
        lock.unlock()
        onQueueStateChanged?(queueName, true)
    }

    func stopQueue(_ queueName: String? = nil) {
        lock.lock()
        let targets: Set<String>
        if let q = queueName {
            targets = [q]
            runningQueues.remove(q)
        } else {
            targets = runningQueues
            runningQueues.removeAll()
        }
        lock.unlock()

        for rec in storage.listDownloads() {
            if targets.contains(rec.queueName) && IDMConstants.activeStatuses.contains(rec.status) {
                manager.pauseDownload(id: rec.id)
            }
        }
        for q in targets {
            onQueueStateChanged?(q, false)
        }
    }

    func isQueueRunning(_ queueName: String = "Main Download Queue") -> Bool {
        lock.lock(); defer { lock.unlock() }
        return runningQueues.contains(queueName)
    }

    func anyQueueRunning() -> Bool {
        lock.lock(); defer { lock.unlock() }
        return !runningQueues.isEmpty
    }

    func setSchedule(queueName: String, startHHMM: String, stopHHMM: String) {
        storage.updateSettings {
            $0.schedQueue = queueName
            $0.schedStart = startHHMM
            $0.schedStop = stopHHMM
        }
    }

    func getSchedule() -> (queue: String, start: String, stop: String) {
        let s = storage.getSettings()
        return (s.schedQueue, s.schedStart, s.schedStop)
    }

    private func tick() {
        let df = DateFormatter()
        df.dateFormat = "HH:mm"
        let nowHHMM = df.string(from: Date())
        if nowHHMM != lastMinute {
            lastMinute = nowHHMM
            let sched = getSchedule()
            if !sched.start.isEmpty && nowHHMM == sched.start {
                startQueue(sched.queue)
            }
            if !sched.stop.isEmpty && nowHHMM == sched.stop {
                stopQueue(sched.queue)
            }
        }

        lock.lock()
        let queues = Array(runningQueues)
        lock.unlock()
        guard !queues.isEmpty else { return }

        let maxSim = max(1, storage.getSettings().maxSimultaneous)
        let allDownloads = storage.listDownloads().reversed()
        let skipStatuses: Set<String> = [
            IDMConstants.statusDownloading,
            IDMConstants.statusConnecting,
            IDMConstants.statusMerging,
            IDMConstants.statusComplete,
            IDMConstants.statusError
        ]

        for q in queues {
            let qItems = allDownloads.filter { $0.queueName == q }
            let activeIds = Set(qItems.filter { manager.getTask(id: $0.id)?.isRunning == true }.map { $0.id })
            let slots = maxSim - activeIds.count
            let pending = qItems.filter { !skipStatuses.contains($0.status) && !activeIds.contains($0.id) }
            if slots > 0 {
                for item in pending.prefix(slots) {
                    manager.startDownload(id: item.id)
                }
            }
            if activeIds.isEmpty && pending.isEmpty {
                lock.lock()
                runningQueues.remove(q)
                lock.unlock()
                onQueueStateChanged?(q, false)
            }
        }
    }
}

// MARK: - Site Grabber (Pure Apple URLSession HTML Link Extractor)

enum SiteGrabber {
    static func grabLinks(
        pageURLString: String,
        categories: Set<String>,
        timeoutSec: TimeInterval = 20,
        completion: @escaping ([GrabbedLink], String?) -> Void
    ) {
        guard let url = URL(string: pageURLString),
              let scheme = url.scheme?.lowercased(),
              (scheme == "http" || scheme == "https") else {
            completion([], "Please enter a valid HTTP or HTTPS webpage URL.")
            return
        }

        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = timeoutSec
        cfg.timeoutIntervalForResource = timeoutSec
        let session = URLSession(configuration: cfg)

        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeoutSec)
        req.setValue(IDMConstants.userAgent, forHTTPHeaderField: "User-Agent")

        session.dataTask(with: req) { data, response, error in
            defer { session.invalidateAndCancel() }
            if let err = error {
                completion([], err.localizedDescription)
                return
            }
            guard let data = data,
                  let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                completion([], "Could not decode webpage HTML.")
                return
            }

            let baseURL = response?.url ?? url
            var allowedExts = Set<String>()
            if categories.isEmpty {
                allowedExts = IDMConstants.allDownloadableExtensions
            } else {
                for c in categories {
                    if let exts = IDMConstants.categoryExtensions[c] {
                        allowedExts.formUnion(exts)
                    }
                }
            }

            // Extract href="..." and src="..." values cleanly via NSRegularExpression
            let pattern = #"(?:href|src)\s*=\s*(?:"([^"]+)"|'([^']+)'|([^\s>]+))"#
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
                completion([], nil)
                return
            }

            let nsHTML = html as NSString
            let matches = regex.matches(in: html, range: NSRange(location: 0, length: nsHTML.length))
            var seen = Set<String>()
            var links: [GrabbedLink] = []

            for m in matches {
                var raw = ""
                for g in 1...3 {
                    let r = m.range(at: g)
                    if r.location != NSNotFound {
                        raw = nsHTML.substring(with: r).trimmingCharacters(in: .whitespacesAndNewlines)
                        break
                    }
                }
                if raw.isEmpty || raw.hasPrefix("#") || raw.lowercased().hasPrefix("javascript:") || raw.lowercased().hasPrefix("mailto:") || raw.lowercased().hasPrefix("data:") {
                    continue
                }
                guard let resolved = URL(string: raw, relativeTo: baseURL)?.absoluteURL else { continue }
                let fullStr = resolved.absoluteString
                if seen.contains(fullStr) { continue }
                guard let s = resolved.scheme?.lowercased(), (s == "http" || s == "https") else { continue }

                let fname = resolved.lastPathComponent
                if fname.isEmpty || !fname.contains(".") { continue }
                let ext = "." + resolved.pathExtension.lowercased()
                if !allowedExts.isEmpty && !allowedExts.contains(ext) { continue }

                seen.insert(fullStr)
                links.append(GrabbedLink(
                    url: fullStr,
                    filename: IDMConstants.sanitizeFilename(fname),
                    category: IDMConstants.detectCategory(filename: fname),
                    selected: true
                ))
            }

            completion(links, nil)
        }.resume()
    }
}

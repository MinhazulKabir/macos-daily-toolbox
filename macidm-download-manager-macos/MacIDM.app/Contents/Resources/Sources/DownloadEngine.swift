import Foundation

// MARK: - Token-Bucket Speed Limiter (Global & Per-Task)

final class SpeedLimiter {
    private let lock = NSLock()
    private var limitBps: Double = 0
    private var tokens: Double = 0
    private var lastTime: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()

    init(limitKBps: Int = 0) {
        setLimitKBps(limitKBps)
    }

    func setLimitKBps(_ kbps: Int) {
        lock.lock(); defer { lock.unlock() }
        limitBps = kbps > 0 ? Double(kbps) * 1024.0 : 0
        tokens = limitBps
        lastTime = CFAbsoluteTimeGetCurrent()
    }

    func getLimitKBps() -> Int {
        lock.lock(); defer { lock.unlock() }
        return Int(limitBps / 1024.0)
    }

    func consume(bytes: Int, isCancelled: () -> Bool) {
        while !isCancelled() {
            var sleepSec: Double = 0
            lock.lock()
            if limitBps <= 0 {
                lock.unlock()
                return
            }
            let now = CFAbsoluteTimeGetCurrent()
            let elapsed = max(0, now - lastTime)
            lastTime = now
            tokens = min(limitBps, tokens + elapsed * limitBps)
            let needed = Double(bytes)
            if tokens >= needed {
                tokens -= needed
                lock.unlock()
                return
            }
            sleepSec = min(0.25, max(0.01, (needed - tokens) / limitBps))
            lock.unlock()
            Thread.sleep(forTimeInterval: sleepSec)
        }
    }
}

// MARK: - URL Prober (HEAD + Range Fallback via Apple URLSession)

enum URLProber {
    static func applyAuth(to req: inout URLRequest, user: String, pass: String) {
        guard !user.isEmpty else { return }
        let raw = "\(user):\(pass)"
        if let data = raw.data(using: .utf8) {
            req.setValue("Basic \(data.base64EncodedString())", forHTTPHeaderField: "Authorization")
        }
    }

    static func extractFilename(from url: URL, headers: [AnyHashable: Any]) -> String {
        for (k, v) in headers {
            if let ks = k as? String, ks.lowercased() == "content-disposition", let vs = v as? String {
                if let range = vs.range(of: "filename*=", options: .caseInsensitive) {
                    var part = String(vs[range.upperBound...]).components(separatedBy: ";").first ?? ""
                    part = part.trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
                    if let idx = part.range(of: "''") {
                        part = String(part[idx.upperBound...])
                    }
                    if let dec = part.removingPercentEncoding, !dec.isEmpty {
                        return IDMConstants.sanitizeFilename(dec)
                    }
                }
                if let range = vs.range(of: "filename=", options: .caseInsensitive) {
                    var part = String(vs[range.upperBound...]).components(separatedBy: ";").first ?? ""
                    part = part.trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
                    if let dec = part.removingPercentEncoding, !dec.isEmpty {
                        return IDMConstants.sanitizeFilename(dec)
                    }
                }
            }
        }
        let last = url.lastPathComponent
        if !last.isEmpty && last != "/" {
            return IDMConstants.sanitizeFilename(last)
        }
        return "download.bin"
    }

    static func headerValue(_ headers: [AnyHashable: Any], name: String) -> String? {
        let lower = name.lowercased()
        for (k, v) in headers {
            if let ks = k as? String, ks.lowercased() == lower {
                return "\(v)"
            }
        }
        return nil
    }

    static func probe(
        urlString: String,
        authUser: String = "",
        authPass: String = "",
        userAgent: String = IDMConstants.userAgent,
        timeoutSec: TimeInterval = 20,
        completion: @escaping (ProbeResult) -> Void
    ) {
        guard let url = URL(string: urlString), let scheme = url.scheme?.lowercased(), (scheme == "http" || scheme == "https") else {
            completion(ProbeResult(finalURL: urlString, filename: "download.bin", totalSize: -1, resumable: false, contentType: "", category: "General", error: "Invalid HTTP/HTTPS URL"))
            return
        }

        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = timeoutSec
        cfg.timeoutIntervalForResource = timeoutSec
        let session = URLSession(configuration: cfg)

        func finishWith(resp: HTTPURLResponse?, finalURL: URL, error: Error?) {
            session.invalidateAndCancel()
            if let err = error {
                let fallbackName = extractFilename(from: finalURL, headers: [:])
                completion(ProbeResult(
                    finalURL: finalURL.absoluteString,
                    filename: fallbackName,
                    totalSize: -1,
                    resumable: false,
                    contentType: "",
                    category: IDMConstants.detectCategory(filename: fallbackName),
                    error: err.localizedDescription
                ))
                return
            }

            let headers = resp?.allHeaderFields ?? [:]
            let contentType = headerValue(headers, name: "Content-Type") ?? ""
            let acceptRanges = (headerValue(headers, name: "Accept-Ranges") ?? "").lowercased()
            let contentRange = headerValue(headers, name: "Content-Range") ?? ""
            let contentLength = Int64(headerValue(headers, name: "Content-Length") ?? "") ?? -1

            var totalSize: Int64 = contentLength
            var resumable = acceptRanges.contains("bytes")
            if resp?.statusCode == 206 {
                resumable = true
                if let slash = contentRange.lastIndex(of: "/") {
                    let tail = String(contentRange[contentRange.index(after: slash)...]).trimmingCharacters(in: .whitespaces)
                    if let parsed = Int64(tail) { totalSize = parsed }
                }
            }

            let fname = extractFilename(from: finalURL, headers: headers)
            let cat = IDMConstants.detectCategory(filename: fname, contentType: contentType)
            completion(ProbeResult(
                finalURL: finalURL.absoluteString,
                filename: fname,
                totalSize: totalSize,
                resumable: resumable && totalSize > 0,
                contentType: contentType,
                category: cat,
                error: nil
            ))
        }

        var headReq = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeoutSec)
        headReq.httpMethod = "HEAD"
        headReq.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        applyAuth(to: &headReq, user: authUser, pass: authPass)

        session.dataTask(with: headReq) { _, response, error in
            if let http = response as? HTTPURLResponse, http.statusCode >= 200 && http.statusCode < 400 {
                let finalURL = http.url ?? url
                let cl = Int64(headerValue(http.allHeaderFields, name: "Content-Length") ?? "") ?? -1
                let ar = (headerValue(http.allHeaderFields, name: "Accept-Ranges") ?? "").lowercased()
                if cl > 0 && ar.contains("bytes") {
                    finishWith(resp: http, finalURL: finalURL, error: nil)
                    return
                }
            }

            // Fallback: GET Range: bytes=0-0
            var rangeReq = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeoutSec)
            rangeReq.httpMethod = "GET"
            rangeReq.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            rangeReq.setValue("bytes=0-0", forHTTPHeaderField: "Range")
            applyAuth(to: &rangeReq, user: authUser, pass: authPass)

            session.dataTask(with: rangeReq) { _, resp2, err2 in
                let http2 = resp2 as? HTTPURLResponse
                finishWith(resp: http2, finalURL: http2?.url ?? url, error: err2)
            }.resume()
        }.resume()
    }
}

// MARK: - Streaming Segment Worker (Pure Apple URLSessionDataDelegate)

private final class SegmentWorker: NSObject, URLSessionDataDelegate {
    private let fileHandle: FileHandle
    private let expectedMaxBytes: Int64?
    private let globalLimiter: SpeedLimiter
    private let taskLimiter: SpeedLimiter
    private let onBytes: (Int64) -> Void
    private let isCancelled: () -> Bool

    private var statusCode: Int = 0
    private var responseError: Error?
    private var bytesWritten: Int64 = 0
    private let sem = DispatchSemaphore(value: 0)
    private var session: URLSession?
    private var dataTask: URLSessionDataTask?

    init(
        fileHandle: FileHandle,
        expectedMaxBytes: Int64?,
        globalLimiter: SpeedLimiter,
        taskLimiter: SpeedLimiter,
        onBytes: @escaping (Int64) -> Void,
        isCancelled: @escaping () -> Bool
    ) {
        self.fileHandle = fileHandle
        self.expectedMaxBytes = expectedMaxBytes
        self.globalLimiter = globalLimiter
        self.taskLimiter = taskLimiter
        self.onBytes = onBytes
        self.isCancelled = isCancelled
    }

    func run(request: URLRequest, timeoutSec: TimeInterval) -> (statusCode: Int, error: Error?, bytesWritten: Int64) {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = timeoutSec
        cfg.timeoutIntervalForResource = 86400
        let opQueue = OperationQueue()
        opQueue.maxConcurrentOperationCount = 1
        let sess = URLSession(configuration: cfg, delegate: self, delegateQueue: opQueue)
        self.session = sess
        let task = sess.dataTask(with: request)
        self.dataTask = task
        task.resume()
        sem.wait()
        sess.invalidateAndCancel()
        return (statusCode, responseError, bytesWritten)
    }

    func cancel() {
        dataTask?.cancel()
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if let http = response as? HTTPURLResponse {
            statusCode = http.statusCode
        }
        if isCancelled() {
            completionHandler(.cancel)
            return
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        if isCancelled() {
            dataTask.cancel()
            return
        }
        var chunk = data
        if let maxB = expectedMaxBytes {
            let remaining = maxB - bytesWritten
            if remaining <= 0 {
                dataTask.cancel()
                return
            }
            if Int64(chunk.count) > remaining {
                chunk = chunk.prefix(Int(remaining))
            }
        }
        do {
            try fileHandle.write(contentsOf: chunk)
            let n = Int64(chunk.count)
            bytesWritten += n
            onBytes(n)
            globalLimiter.consume(bytes: chunk.count, isCancelled: isCancelled)
            taskLimiter.consume(bytes: chunk.count, isCancelled: isCancelled)
        } catch {
            responseError = error
            dataTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if responseError == nil { responseError = error }
        sem.signal()
    }
}

// MARK: - Unified Task Protocol (HTTP Multi-Segment + Native BitTorrent)

protocol ManagedTask: AnyObject {
    var downloadId: Int { get }
    var isRunning: Bool { get }
    var speedBps: Double { get }
    func start()
    func pause()
    func setTaskSpeedLimit(kbps: Int)
    func getTaskSpeedLimit() -> Int
    func cleanupTemp()
}

// MARK: - Multi-Segment Parallel Download Task

final class DownloadTask: ManagedTask {
    let downloadId: Int
    private let storage: AppStorage
    private let globalLimiter: SpeedLimiter
    private let taskLimiter = SpeedLimiter(limitKBps: 0)
    private let onProgress: (ProgressPayload) -> Void
    private let onComplete: (Int, String) -> Void
    private let onError: (Int, String) -> Void

    private let lock = NSLock()
    private var _isRunning = false
    private var _cancelled = false
    private var activeWorkers: [SegmentWorker] = []
    private var currentSpeedBps: Double = 0
    private var segments: [SegmentState] = []
    private var totalSize: Int64 = -1
    private var resumable: Bool = false

    var isRunning: Bool {
        lock.lock(); defer { lock.unlock() }
        return _isRunning
    }

    var speedBps: Double {
        lock.lock(); defer { lock.unlock() }
        return _isRunning ? currentSpeedBps : 0
    }

    var tempDir: URL {
        IDMConstants.tempSegmentsDir.appendingPathComponent("dl_\(downloadId)", isDirectory: true)
    }

    init(
        downloadId: Int,
        storage: AppStorage,
        globalLimiter: SpeedLimiter,
        onProgress: @escaping (ProgressPayload) -> Void,
        onComplete: @escaping (Int, String) -> Void,
        onError: @escaping (Int, String) -> Void
    ) {
        self.downloadId = downloadId
        self.storage = storage
        self.globalLimiter = globalLimiter
        self.onProgress = onProgress
        self.onComplete = onComplete
        self.onError = onError
    }

    func setTaskSpeedLimit(kbps: Int) {
        taskLimiter.setLimitKBps(kbps)
    }

    func getTaskSpeedLimit() -> Int {
        taskLimiter.getLimitKBps()
    }

    func start() {
        lock.lock()
        if _isRunning { lock.unlock(); return }
        _isRunning = true
        _cancelled = false
        lock.unlock()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.runDownload()
        }
    }

    func pause() {
        lock.lock()
        _cancelled = true
        let workers = activeWorkers
        lock.unlock()
        for w in workers { w.cancel() }
    }

    func cleanupTemp() {
        try? FileManager.default.removeItem(at: tempDir)
    }

    private func isCancelled() -> Bool {
        lock.lock(); defer { lock.unlock() }
        return _cancelled
    }

    private func runDownload() {
        defer {
            lock.lock()
            _isRunning = false
            currentSpeedBps = 0
            activeWorkers.removeAll()
            lock.unlock()
        }

        guard var rec = storage.getDownload(id: downloadId) else { return }
        let settings = storage.getSettings()

        storage.updateDownload(id: downloadId) {
            $0.status = IDMConstants.statusConnecting
            $0.errorMessage = ""
            $0.lastTryDate = IDMConstants.nowDisplayString()
        }
        emitProgress(status: IDMConstants.statusConnecting, forceSave: false)

        // Probe URL if size unknown or no existing segments
        if rec.totalSize <= 0 || rec.segments.isEmpty {
            let sem = DispatchSemaphore(value: 0)
            var probed: ProbeResult?
            URLProber.probe(
                urlString: rec.url,
                authUser: rec.authUser,
                authPass: rec.authPass,
                userAgent: settings.userAgent,
                timeoutSec: TimeInterval(settings.timeoutSec)
            ) { res in
                probed = res
                sem.signal()
            }
            sem.wait()

            if isCancelled() { markPaused(); return }
            if let p = probed {
                if let err = p.error, p.totalSize < 0 {
                    // Continue anyway for servers that reject HEAD/Range but allow normal GET
                    _ = err
                } else {
                    rec.url = p.finalURL
                    rec.totalSize = p.totalSize
                    rec.resumable = p.resumable
                    storage.updateDownload(id: downloadId) {
                        $0.url = p.finalURL
                        $0.totalSize = p.totalSize
                        $0.resumable = p.resumable
                    }
                }
            }
        }

        if isCancelled() { markPaused(); return }

        let fm = FileManager.default
        try? fm.createDirectory(at: tempDir, withIntermediateDirectories: true)

        totalSize = rec.totalSize
        resumable = rec.resumable

        // Build or restore segments
        if !rec.segments.isEmpty && rec.resumable && rec.totalSize > 0 {
            segments = rec.segments
            // Verify actual part file sizes on disk
            for i in segments.indices {
                let partURL = tempDir.appendingPathComponent("seg_\(i).part")
                let onDisk = Int64((try? fm.attributesOfItem(atPath: partURL.path)[.size] as? NSNumber)?.int64Value ?? 0)
                let segLen = segments[i].end - segments[i].start + 1
                segments[i].downloaded = min(onDisk, segLen)
                if segments[i].downloaded >= segLen {
                    segments[i].status = "Complete"
                } else {
                    segments[i].status = "Connecting..."
                }
            }
        } else {
            let nSegs = (rec.resumable && rec.totalSize >= 512 * 1024) ? max(1, min(16, rec.numSegments)) : 1
            segments = buildSegments(totalSize: rec.totalSize, resumable: rec.resumable, count: nSegs)
        }

        storage.updateDownload(id: downloadId) {
            $0.status = IDMConstants.statusDownloading
            $0.segments = self.segments
        }

        // Start progress ticker
        var lastBytes = totalDownloadedBytes()
        var lastTick = CFAbsoluteTimeGetCurrent()
        var lastSaveTick = lastTick
        let tickerStopped = NSLock()
        var stopTicker = false

        DispatchQueue.global(qos: .utility).async { [weak self] in
            while true {
                Thread.sleep(forTimeInterval: 0.35)
                tickerStopped.lock()
                let done = stopTicker
                tickerStopped.unlock()
                if done { break }
                guard let self = self else { break }

                let now = CFAbsoluteTimeGetCurrent()
                let curBytes = self.totalDownloadedBytes()
                let dt = max(0.05, now - lastTick)
                let instSpeed = Double(max(0, curBytes - lastBytes)) / dt
                self.lock.lock()
                self.currentSpeedBps = self.currentSpeedBps == 0 ? instSpeed : (self.currentSpeedBps * 0.65 + instSpeed * 0.35)
                self.lock.unlock()
                lastBytes = curBytes
                lastTick = now

                let shouldSave = (now - lastSaveTick) >= 2.0
                if shouldSave { lastSaveTick = now }
                self.emitProgress(status: IDMConstants.statusDownloading, forceSave: shouldSave)
            }
        }

        let errMsg = executeAllSegments(rec: rec, settings: settings)

        tickerStopped.lock()
        stopTicker = true
        tickerStopped.unlock()

        if isCancelled() {
            markPaused()
            return
        }

        if let err = errMsg {
            fail(message: err)
            return
        }

        // Merge segments into final savePath
        storage.updateDownload(id: downloadId) { $0.status = IDMConstants.statusMerging }
        emitProgress(status: IDMConstants.statusMerging, forceSave: true)

        do {
            let finalPath = try mergeSegments(savePath: rec.savePath)
            cleanupTemp()
            let finalSize = Int64((try? fm.attributesOfItem(atPath: finalPath)[.size] as? NSNumber)?.int64Value ?? totalDownloadedBytes())
            storage.updateDownload(id: downloadId) {
                $0.savePath = finalPath
                $0.totalSize = finalSize
                $0.downloadedSize = finalSize
                $0.status = IDMConstants.statusComplete
                $0.segments = self.segments.map {
                    SegmentState(index: $0.index, start: $0.start, end: $0.end, downloaded: $0.downloaded, status: "Complete")
                }
                $0.errorMessage = ""
            }
            emitProgress(status: IDMConstants.statusComplete, forceSave: false)
            onComplete(downloadId, finalPath)
        } catch {
            fail(message: "Failed to rebuild file: \(error.localizedDescription)")
        }
    }

    private func buildSegments(totalSize: Int64, resumable: Bool, count: Int) -> [SegmentState] {
        if !resumable || totalSize <= 0 || count <= 1 {
            return [SegmentState(index: 0, start: 0, end: max(0, totalSize - 1), downloaded: 0, status: "Connecting...")]
        }
        var result: [SegmentState] = []
        let chunk = totalSize / Int64(count)
        for i in 0..<count {
            let start = Int64(i) * chunk
            let end = (i == count - 1) ? (totalSize - 1) : (start + chunk - 1)
            result.append(SegmentState(index: i, start: start, end: end, downloaded: 0, status: "Connecting..."))
        }
        return result
    }

    private func executeAllSegments(rec: DownloadRecord, settings: AppSettings) -> String? {
        let group = DispatchGroup()
        let errLock = NSLock()
        var firstError: String?

        for idx in segments.indices {
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                defer { group.leave() }
                guard let self = self else { return }
                if let err = self.downloadSegment(index: idx, rec: rec, settings: settings) {
                    errLock.lock()
                    if firstError == nil { firstError = err }
                    errLock.unlock()
                }
            }
        }

        group.wait()
        return firstError
    }

    private func downloadSegment(index: Int, rec: DownloadRecord, settings: AppSettings) -> String? {
        let fm = FileManager.default
        let partURL = tempDir.appendingPathComponent("seg_\(index).part")

        var attempt = 0
        let maxRetries = max(1, settings.retries)

        while attempt < maxRetries && !isCancelled() {
            attempt += 1

            lock.lock()
            let seg = segments[index]
            let isMulti = resumable && totalSize > 0
            let expectedTotal: Int64? = isMulti ? (seg.end - seg.start + 1) : nil
            if let exp = expectedTotal, seg.downloaded >= exp {
                segments[index].status = "Complete"
                lock.unlock()
                return nil
            }
            segments[index].status = "Connecting..."
            lock.unlock()

            let resumeOffset: Int64 = isMulti ? seg.downloaded : 0
            if !isMulti {
                try? fm.removeItem(at: partURL)
            }
            if !fm.fileExists(atPath: partURL.path) {
                fm.createFile(atPath: partURL.path, contents: nil)
            }

            guard let handle = try? FileHandle(forWritingTo: partURL) else {
                return "Cannot open temporary segment file"
            }
            if resumeOffset > 0 {
                _ = try? handle.seek(toOffset: UInt64(resumeOffset))
            } else {
                try? handle.truncate(atOffset: 0)
            }

            guard let url = URL(string: rec.url) else {
                try? handle.close()
                return "Invalid download URL"
            }

            var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: TimeInterval(settings.timeoutSec))
            req.httpMethod = "GET"
            req.setValue(settings.userAgent, forHTTPHeaderField: "User-Agent")
            URLProber.applyAuth(to: &req, user: rec.authUser, pass: rec.authPass)

            if isMulti {
                let reqStart = seg.start + resumeOffset
                req.setValue("bytes=\(reqStart)-\(seg.end)", forHTTPHeaderField: "Range")
            }

            let expectedRemaining: Int64? = expectedTotal.map { max(0, $0 - resumeOffset) }

            let worker = SegmentWorker(
                fileHandle: handle,
                expectedMaxBytes: expectedRemaining,
                globalLimiter: globalLimiter,
                taskLimiter: taskLimiter,
                onBytes: { [weak self] delta in
                    guard let self = self else { return }
                    self.lock.lock()
                    if index < self.segments.count {
                        self.segments[index].downloaded += delta
                        self.segments[index].status = "Receiving data..."
                    }
                    self.lock.unlock()
                },
                isCancelled: { [weak self] in
                    self?.isCancelled() ?? true
                }
            )

            lock.lock()
            activeWorkers.append(worker)
            lock.unlock()

            let result = worker.run(request: req, timeoutSec: TimeInterval(settings.timeoutSec))
            try? handle.close()

            if isCancelled() { return nil }

            if result.error == nil && (result.statusCode == 200 || result.statusCode == 206 || result.statusCode == 0) {
                lock.lock()
                if index < segments.count {
                    segments[index].status = "Complete"
                }
                lock.unlock()
                return nil
            }

            if attempt >= maxRetries {
                let msg = result.error?.localizedDescription ?? "HTTP \(result.statusCode)"
                lock.lock()
                if index < segments.count { segments[index].status = "Error" }
                lock.unlock()
                return msg
            }

            Thread.sleep(forTimeInterval: Double(attempt) * 0.8)
        }
        return nil
    }

    private func mergeSegments(savePath: String) throws -> String {
        let fm = FileManager.default
        let finalPath = IDMConstants.uniqueSavePath(savePath)
        let destURL = URL(fileURLWithPath: finalPath)
        try fm.createDirectory(at: destURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        if segments.count == 1 {
            let singlePart = tempDir.appendingPathComponent("seg_0.part")
            if fm.fileExists(atPath: destURL.path) { try? fm.removeItem(at: destURL) }
            try fm.moveItem(at: singlePart, to: destURL)
            return finalPath
        }

        fm.createFile(atPath: destURL.path, contents: nil)
        let outHandle = try FileHandle(forWritingTo: destURL)
        defer { try? outHandle.close() }

        for i in 0..<segments.count {
            let partURL = tempDir.appendingPathComponent("seg_\(i).part")
            let inHandle = try FileHandle(forReadingFrom: partURL)
            defer { try? inHandle.close() }
            while true {
                let chunk = try inHandle.read(upToCount: 1024 * 1024) ?? Data()
                if chunk.isEmpty { break }
                try outHandle.write(contentsOf: chunk)
            }
        }
        return finalPath
    }

    private func totalDownloadedBytes() -> Int64 {
        lock.lock(); defer { lock.unlock() }
        return segments.reduce(0) { $0 + $1.downloaded }
    }

    private func emitProgress(status: String, forceSave: Bool) {
        lock.lock()
        let segSnap = segments
        let tSize = totalSize
        let res = resumable
        let spd = currentSpeedBps
        lock.unlock()

        let dlBytes = segSnap.reduce(0) { $0 + $1.downloaded }
        let eta: Double? = (tSize > 0 && spd > 1.0) ? Double(max(0, tSize - dlBytes)) / spd : nil

        if forceSave {
            storage.updateDownload(id: downloadId) {
                $0.downloadedSize = dlBytes
                $0.segments = segSnap
                $0.status = status
            }
        }

        let payload = ProgressPayload(
            downloadId: downloadId,
            status: status,
            totalSize: tSize,
            downloadedSize: dlBytes,
            speedBps: spd,
            etaSec: eta,
            resumable: res,
            segments: segSnap,
            errorMessage: ""
        )
        onProgress(payload)
    }

    private func markPaused() {
        lock.lock()
        for i in segments.indices where segments[i].status != "Complete" {
            segments[i].status = "Paused"
        }
        let segSnap = segments
        let tSize = totalSize
        let res = resumable
        lock.unlock()

        let dlBytes = segSnap.reduce(0) { $0 + $1.downloaded }
        storage.updateDownload(id: downloadId) {
            $0.status = IDMConstants.statusPaused
            $0.downloadedSize = dlBytes
            $0.segments = segSnap
        }
        onProgress(ProgressPayload(
            downloadId: downloadId,
            status: IDMConstants.statusPaused,
            totalSize: tSize,
            downloadedSize: dlBytes,
            speedBps: 0,
            etaSec: nil,
            resumable: res,
            segments: segSnap,
            errorMessage: ""
        ))
    }

    private func fail(message: String) {
        lock.lock()
        let segSnap = segments
        let tSize = totalSize
        let res = resumable
        lock.unlock()
        let dlBytes = segSnap.reduce(0) { $0 + $1.downloaded }
        storage.updateDownload(id: downloadId) {
            $0.status = IDMConstants.statusError
            $0.downloadedSize = dlBytes
            $0.segments = segSnap
            $0.errorMessage = message
        }
        onProgress(ProgressPayload(
            downloadId: downloadId,
            status: IDMConstants.statusError,
            totalSize: tSize,
            downloadedSize: dlBytes,
            speedBps: 0,
            etaSec: nil,
            resumable: res,
            segments: segSnap,
            errorMessage: message
        ))
        onError(downloadId, message)
    }
}

// MARK: - Download Manager Coordinator

final class DownloadManager {
    private let storage: AppStorage
    private let lock = NSLock()
    private var tasks: [Int: ManagedTask] = [:]
    let globalLimiter: SpeedLimiter

    var onProgress: ((ProgressPayload) -> Void)?
    var onComplete: ((Int, String) -> Void)?
    var onError: ((Int, String) -> Void)?

    init(storage: AppStorage) {
        self.storage = storage
        let s = storage.getSettings()
        self.globalLimiter = SpeedLimiter(limitKBps: s.speedLimitEnabled ? s.speedLimitKBps : 0)
    }

    func getTask(id: Int) -> ManagedTask? {
        lock.lock(); defer { lock.unlock() }
        return tasks[id]
    }

    @discardableResult
    func startDownload(id: Int) -> ManagedTask {
        lock.lock()
        if let existing = tasks[id] {
            lock.unlock()
            existing.start()
            return existing
        }
        let isTorrent = storage.getDownload(id: id).map { IDMConstants.isTorrentSource($0.url) } ?? false
        let task: ManagedTask
        if isTorrent {
            task = TorrentTask(
                downloadId: id,
                storage: storage,
                globalLimiter: globalLimiter,
                onProgress: { [weak self] payload in self?.onProgress?(payload) },
                onComplete: { [weak self] dlId, path in self?.onComplete?(dlId, path) },
                onError: { [weak self] dlId, msg in self?.onError?(dlId, msg) }
            )
        } else {
            task = DownloadTask(
                downloadId: id,
                storage: storage,
                globalLimiter: globalLimiter,
                onProgress: { [weak self] payload in self?.onProgress?(payload) },
                onComplete: { [weak self] dlId, path in self?.onComplete?(dlId, path) },
                onError: { [weak self] dlId, msg in self?.onError?(dlId, msg) }
            )
        }
        tasks[id] = task
        lock.unlock()
        task.start()
        return task
    }

    func pauseDownload(id: Int) {
        lock.lock()
        let task = tasks[id]
        lock.unlock()
        task?.pause()
        if task == nil {
            storage.updateDownload(id: id) {
                if IDMConstants.activeStatuses.contains($0.status) || $0.status == IDMConstants.statusQueued {
                    $0.status = IDMConstants.statusPaused
                }
            }
        }
    }

    func stopAll() {
        lock.lock()
        let all = Array(tasks.values)
        lock.unlock()
        for t in all { t.pause() }
    }

    func removeDownload(id: Int, deleteFile: Bool) {
        pauseDownload(id: id)
        lock.lock()
        let t = tasks.removeValue(forKey: id)
        lock.unlock()
        t?.cleanupTemp()
        try? FileManager.default.removeItem(at: IDMConstants.tempSegmentsDir.appendingPathComponent("dl_\(id)", isDirectory: true))
        if deleteFile, let rec = storage.getDownload(id: id) {
            try? FileManager.default.removeItem(atPath: rec.savePath)
        }
        storage.deleteDownload(id: id)
    }

    func activeCount() -> Int {
        lock.lock(); defer { lock.unlock() }
        return tasks.values.filter { $0.isRunning }.count
    }

    func totalSpeedBps() -> Double {
        lock.lock(); defer { lock.unlock() }
        return tasks.values.reduce(0.0) { $0 + $1.speedBps }
    }

    func setGlobalSpeedLimit(enabled: Bool, kbps: Int) {
        globalLimiter.setLimitKBps(enabled ? kbps : 0)
    }
}

import Foundation
import CryptoKit
import Darwin

// MARK: - Pure-Swift Bencode Parser & Encoder (BEP 3)

enum BencodeValue {
    case int(Int64)
    case bytes(Data)
    case list([BencodeValue])
    case dict([String: BencodeValue])

    var stringValue: String? {
        if case .bytes(let d) = self { return String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1) }
        return nil
    }
    var intValue: Int64? {
        if case .int(let v) = self { return v }
        return nil
    }
    var bytesValue: Data? {
        if case .bytes(let d) = self { return d }
        return nil
    }
    var listValue: [BencodeValue]? {
        if case .list(let arr) = self { return arr }
        return nil
    }
    var dictValue: [String: BencodeValue]? {
        if case .dict(let d) = self { return d }
        return nil
    }
}

enum Bencode {
    struct DecodeOutput {
        let value: BencodeValue
        let nextIndex: Int
        let rawInfoBytes: Data?
    }

    static func decode(_ data: Data) -> DecodeOutput? {
        let bytes = [UInt8](data)
        var rawInfo: Data? = nil
        guard let (val, next) = parse(bytes, at: 0, captureInfoRange: true, rawData: data, rawInfo: &rawInfo) else {
            return nil
        }
        return DecodeOutput(value: val, nextIndex: next, rawInfoBytes: rawInfo)
    }

    static func encode(_ value: BencodeValue) -> Data {
        var out = Data()
        switch value {
        case .int(let n):
            out.append(contentsOf: "i\(n)e".utf8)
        case .bytes(let d):
            out.append(contentsOf: "\(d.count):".utf8)
            out.append(d)
        case .list(let arr):
            out.append(UInt8(ascii: "l"))
            for item in arr { out.append(encode(item)) }
            out.append(UInt8(ascii: "e"))
        case .dict(let dict):
            out.append(UInt8(ascii: "d"))
            for key in dict.keys.sorted() {
                let kd = Data(key.utf8)
                out.append(contentsOf: "\(kd.count):".utf8)
                out.append(kd)
                if let v = dict[key] { out.append(encode(v)) }
            }
            out.append(UInt8(ascii: "e"))
        }
        return out
    }

    private static func parse(_ b: [UInt8], at idx: Int, captureInfoRange: Bool, rawData: Data, rawInfo: inout Data?) -> (BencodeValue, Int)? {
        guard idx < b.count else { return nil }
        let ch = b[idx]
        if ch == UInt8(ascii: "i") {
            var j = idx + 1
            while j < b.count && b[j] != UInt8(ascii: "e") { j += 1 }
            guard j < b.count else { return nil }
            let s = String(bytes: b[(idx + 1)..<j], encoding: .ascii) ?? ""
            guard let n = Int64(s) else { return nil }
            return (.int(n), j + 1)
        } else if ch == UInt8(ascii: "l") {
            var j = idx + 1
            var arr: [BencodeValue] = []
            while j < b.count && b[j] != UInt8(ascii: "e") {
                guard let (item, next) = parse(b, at: j, captureInfoRange: false, rawData: rawData, rawInfo: &rawInfo) else { return nil }
                arr.append(item)
                j = next
            }
            guard j < b.count else { return nil }
            return (.list(arr), j + 1)
        } else if ch == UInt8(ascii: "d") {
            var j = idx + 1
            var dict: [String: BencodeValue] = [:]
            while j < b.count && b[j] != UInt8(ascii: "e") {
                guard let (kVal, afterKey) = parse(b, at: j, captureInfoRange: false, rawData: rawData, rawInfo: &rawInfo),
                      let key = kVal.stringValue else { return nil }
                let valStart = afterKey
                guard let (vVal, afterVal) = parse(b, at: afterKey, captureInfoRange: false, rawData: rawData, rawInfo: &rawInfo) else { return nil }
                if captureInfoRange && key == "info" && rawInfo == nil {
                    rawInfo = rawData.subdata(in: valStart..<afterVal)
                }
                dict[key] = vVal
                j = afterVal
            }
            guard j < b.count else { return nil }
            return (.dict(dict), j + 1)
        } else if ch >= UInt8(ascii: "0") && ch <= UInt8(ascii: "9") {
            var j = idx
            while j < b.count && b[j] != UInt8(ascii: ":") { j += 1 }
            guard j < b.count else { return nil }
            let lenStr = String(bytes: b[idx..<j], encoding: .ascii) ?? ""
            guard let len = Int(lenStr), len >= 0, j + 1 + len <= b.count else { return nil }
            let start = j + 1
            let d = Data(b[start..<(start + len)])
            return (.bytes(d), start + len)
        }
        return nil
    }
}

// MARK: - Torrent Metadata & Magnet Link Models

struct TorrentFileEntry {
    let relativePath: String
    let length: Int64
    let offset: Int64
}

struct TorrentMeta {
    let infoHash: Data          // 20-byte SHA-1
    let infoHashHex: String
    let name: String
    let pieceLength: Int64
    let pieceHashes: [Data]     // 20-byte SHA-1 per piece
    let totalSize: Int64
    let files: [TorrentFileEntry]
    let trackers: [String]
    let isMultiFile: Bool
}

struct MagnetInfo {
    let infoHash: Data
    let infoHashHex: String
    let displayName: String
    let trackers: [String]
}

struct PeerEndpoint: Hashable {
    let host: String
    let port: UInt16
}

enum TorrentParser {
    static let defaultPublicTrackers: [String] = [
        "udp://tracker.opentrackr.org:1337/announce",
        "udp://open.stealth.si:80/announce",
        "udp://tracker.torrent.eu.org:451/announce",
        "udp://exodus.desync.com:6969/announce",
        "http://tracker.opentrackr.org:1337/announce"
    ]

    static func sha1(_ data: Data) -> Data {
        Data(Insecure.SHA1.hash(data: data))
    }

    static func hexString(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    static func dataFromHex(_ hex: String) -> Data? {
        let chars = Array(hex.lowercased())
        guard chars.count % 2 == 0 else { return nil }
        var out = Data(capacity: chars.count / 2)
        for i in stride(from: 0, to: chars.count, by: 2) {
            guard let b = UInt8(String(chars[i...(i + 1)]), radix: 16) else { return nil }
            out.append(b)
        }
        return out
    }

    static func dataFromBase32(_ b32: String) -> Data? {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
        var lookup: [Character: UInt8] = [:]
        for (i, c) in alphabet.enumerated() { lookup[c] = UInt8(i) }
        let cleaned = b32.uppercased().filter { $0 != "=" && !$0.isWhitespace }
        var buffer: UInt32 = 0
        var bitsLeft = 0
        var out = Data()
        for ch in cleaned {
            guard let val = lookup[ch] else { return nil }
            buffer = (buffer << 5) | UInt32(val)
            bitsLeft += 5
            if bitsLeft >= 8 {
                bitsLeft -= 8
                out.append(UInt8((buffer >> bitsLeft) & 0xFF))
            }
        }
        return out
    }

    static func parseMagnet(_ uri: String) -> MagnetInfo? {
        let trimmed = uri.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("magnet:?"),
              let comps = URLComponents(string: trimmed),
              let items = comps.queryItems else { return nil }

        var hashData: Data?
        var dn = ""
        var trackers: [String] = []

        for item in items {
            let k = item.name.lowercased()
            let v = item.value ?? ""
            if k == "xt" {
                let lower = v.lowercased()
                if lower.hasPrefix("urn:btih:") {
                    let raw = String(v.dropFirst("urn:btih:".count))
                    if raw.count == 40 {
                        hashData = dataFromHex(raw)
                    } else if raw.count == 32 {
                        hashData = dataFromBase32(raw)
                    }
                }
            } else if k == "dn", !v.isEmpty {
                dn = v.replacingOccurrences(of: "+", with: " ")
            } else if k == "tr", !v.isEmpty {
                trackers.append(v)
            }
        }

        guard let h = hashData, h.count == 20 else { return nil }
        let hex = hexString(h)
        let name = dn.isEmpty ? "torrent_\(hex.prefix(10))" : IDMConstants.sanitizeFilename(dn)
        var allTrackers = trackers
        for t in defaultPublicTrackers where !allTrackers.contains(t) {
            allTrackers.append(t)
        }
        return MagnetInfo(infoHash: h, infoHashHex: hex, displayName: name, trackers: allTrackers)
    }

    static func parseTorrentData(_ data: Data) -> TorrentMeta? {
        guard let decoded = Bencode.decode(data),
              let root = decoded.value.dictValue,
              let infoVal = root["info"],
              let infoDict = infoVal.dictValue else { return nil }

        let rawInfo = decoded.rawInfoBytes ?? Bencode.encode(infoVal)
        let infoHash = sha1(rawInfo)
        let trackers = extractTrackers(from: root)
        return buildMeta(infoHash: infoHash, infoDict: infoDict, trackers: trackers)
    }

    static func parseInfoDictionary(_ rawInfoBytes: Data, expectedHash: Data, trackers: [String]) -> TorrentMeta? {
        guard sha1(rawInfoBytes) == expectedHash,
              let decoded = Bencode.decode(rawInfoBytes),
              let infoDict = decoded.value.dictValue else { return nil }
        return buildMeta(infoHash: expectedHash, infoDict: infoDict, trackers: trackers)
    }

    private static func extractTrackers(from root: [String: BencodeValue]) -> [String] {
        var list: [String] = []
        if let ann = root["announce"]?.stringValue, !ann.isEmpty {
            list.append(ann)
        }
        if let tiers = root["announce-list"]?.listValue {
            for tier in tiers {
                if let urls = tier.listValue {
                    for u in urls {
                        if let s = u.stringValue, !s.isEmpty, !list.contains(s) {
                            list.append(s)
                        }
                    }
                }
            }
        }
        for t in defaultPublicTrackers where !list.contains(t) {
            list.append(t)
        }
        return list
    }

    private static func buildMeta(infoHash: Data, infoDict: [String: BencodeValue], trackers: [String]) -> TorrentMeta? {
        let name = IDMConstants.sanitizeFilename(infoDict["name"]?.stringValue ?? "torrent_download")
        guard let pieceLength = infoDict["piece length"]?.intValue, pieceLength > 0,
              let piecesRaw = infoDict["pieces"]?.bytesValue, piecesRaw.count >= 20, piecesRaw.count % 20 == 0 else {
            return nil
        }

        var pieceHashes: [Data] = []
        pieceHashes.reserveCapacity(piecesRaw.count / 20)
        for i in stride(from: 0, to: piecesRaw.count, by: 20) {
            pieceHashes.append(piecesRaw.subdata(in: i..<(i + 20)))
        }

        var files: [TorrentFileEntry] = []
        var totalSize: Int64 = 0
        let isMulti: Bool

        if let fileList = infoDict["files"]?.listValue, !fileList.isEmpty {
            isMulti = true
            var offset: Int64 = 0
            for fVal in fileList {
                guard let fd = fVal.dictValue,
                      let length = fd["length"]?.intValue,
                      let pathParts = fd["path"]?.listValue else { continue }
                let rel = pathParts.compactMap { $0.stringValue }.map { IDMConstants.sanitizeFilename($0) }.joined(separator: "/")
                if !rel.isEmpty {
                    files.append(TorrentFileEntry(relativePath: rel, length: length, offset: offset))
                    offset += length
                }
            }
            totalSize = offset
        } else if let length = infoDict["length"]?.intValue, length >= 0 {
            isMulti = false
            files.append(TorrentFileEntry(relativePath: name, length: length, offset: 0))
            totalSize = length
        } else {
            return nil
        }

        return TorrentMeta(
            infoHash: infoHash,
            infoHashHex: hexString(infoHash),
            name: name,
            pieceLength: pieceLength,
            pieceHashes: pieceHashes,
            totalSize: totalSize,
            files: files,
            trackers: trackers,
            isMultiFile: isMulti
        )
    }
}

// MARK: - HTTP/HTTPS & UDP (BEP 15) Tracker Client

enum TrackerClient {
    static func percentEncodeBytes(_ data: Data) -> String {
        var out = ""
        for b in data {
            if (b >= 0x30 && b <= 0x39) || (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A) || b == 0x2D || b == 0x2E || b == 0x5F || b == 0x7E {
                out.append(Character(UnicodeScalar(b)))
            } else {
                out += String(format: "%%%02X", b)
            }
        }
        return out
    }

    static func announceAll(
        trackers: [String],
        infoHash: Data,
        peerId: Data,
        left: Int64,
        isCancelled: @escaping () -> Bool
    ) -> [PeerEndpoint] {
        let group = DispatchGroup()
        let lock = NSLock()
        var found = Set<PeerEndpoint>()

        for tracker in trackers.prefix(8) {
            if isCancelled() { break }
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                defer { group.leave() }
                let lower = tracker.lowercased()
                let peers: [PeerEndpoint]
                if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
                    peers = announceHTTP(urlStr: tracker, infoHash: infoHash, peerId: peerId, left: left)
                } else if lower.hasPrefix("udp://") {
                    peers = announceUDP(urlStr: tracker, infoHash: infoHash, peerId: peerId, left: left)
                } else {
                    peers = []
                }
                if !peers.isEmpty {
                    lock.lock()
                    found.formUnion(peers)
                    lock.unlock()
                }
            }
        }
        _ = group.wait(timeout: .now() + 7.0)
        lock.lock()
        let result = Array(found)
        lock.unlock()
        return result
    }

    private static func announceHTTP(urlStr: String, infoHash: Data, peerId: Data, left: Int64) -> [PeerEndpoint] {
        let sep = urlStr.contains("?") ? "&" : "?"
        let full = "\(urlStr)\(sep)info_hash=\(percentEncodeBytes(infoHash))&peer_id=\(percentEncodeBytes(peerId))&port=6881&uploaded=0&downloaded=0&left=\(max(0, left))&compact=1&numwant=50&event=started"
        guard let url = URL(string: full) else { return [] }

        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 6
        cfg.timeoutIntervalForResource = 6
        let session = URLSession(configuration: cfg)
        let sem = DispatchSemaphore(value: 0)
        var respData: Data?
        var req = URLRequest(url: url)
        req.setValue("MacIDM/2.0", forHTTPHeaderField: "User-Agent")
        session.dataTask(with: req) { data, _, _ in
            respData = data
            sem.signal()
        }.resume()
        _ = sem.wait(timeout: .now() + 6.5)
        session.invalidateAndCancel()

        guard let d = respData, let dec = Bencode.decode(d), let dict = dec.value.dictValue else { return [] }
        if let compact = dict["peers"]?.bytesValue {
            return parseCompactPeers(compact)
        }
        if let list = dict["peers"]?.listValue {
            var res: [PeerEndpoint] = []
            for item in list {
                if let pd = item.dictValue, let ip = pd["ip"]?.stringValue, let port = pd["port"]?.intValue, port > 0 && port <= 65535 {
                    res.append(PeerEndpoint(host: ip, port: UInt16(port)))
                }
            }
            return res
        }
        return []
    }

    private static func announceUDP(urlStr: String, infoHash: Data, peerId: Data, left: Int64) -> [PeerEndpoint] {
        guard let url = URL(string: urlStr), let host = url.host else { return [] }
        let port = UInt16(url.port ?? 80)

        var hints = addrinfo()
        hints.ai_family = AF_INET
        hints.ai_socktype = SOCK_DGRAM
        var resPtr: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, "\(port)", &hints, &resPtr) == 0, let first = resPtr else { return [] }
        defer { freeaddrinfo(resPtr) }

        let sock = Darwin.socket(first.pointee.ai_family, SOCK_DGRAM, 0)
        guard sock >= 0 else { return [] }
        defer { Darwin.close(sock) }

        var tv = timeval(tv_sec: 3, tv_usec: 0)
        setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        // 1. BEP 15 Connect Request
        let txId = UInt32.random(in: 1...UInt32.max)
        var connectReq = Data()
        appendBE64(&connectReq, 0x41727101980)
        appendBE32(&connectReq, 0)
        appendBE32(&connectReq, txId)

        let sent1 = connectReq.withUnsafeBytes { ptr in
            Darwin.sendto(sock, ptr.baseAddress, connectReq.count, 0, first.pointee.ai_addr, first.pointee.ai_addrlen)
        }
        guard sent1 == connectReq.count else { return [] }

        var buf = [UInt8](repeating: 0, count: 2048)
        let n1 = Darwin.recv(sock, &buf, buf.count, 0)
        guard n1 >= 16 else { return [] }
        let rAction1 = readBE32(buf, 0)
        let rTx1 = readBE32(buf, 4)
        guard rAction1 == 0 && rTx1 == txId else { return [] }
        let connId = readBE64(buf, 8)

        // 2. BEP 15 Announce Request
        let txId2 = UInt32.random(in: 1...UInt32.max)
        var annReq = Data()
        appendBE64(&annReq, connId)
        appendBE32(&annReq, 1) // announce
        appendBE32(&annReq, txId2)
        annReq.append(infoHash)
        annReq.append(peerId)
        appendBE64(&annReq, 0) // downloaded
        appendBE64(&annReq, UInt64(max(0, left))) // left
        appendBE64(&annReq, 0) // uploaded
        appendBE32(&annReq, 2) // event: started
        appendBE32(&annReq, 0) // IP
        appendBE32(&annReq, UInt32.random(in: 1...UInt32.max)) // key
        appendBE32(&annReq, 50) // num_want
        appendBE16(&annReq, 6881) // port

        let sent2 = annReq.withUnsafeBytes { ptr in
            Darwin.sendto(sock, ptr.baseAddress, annReq.count, 0, first.pointee.ai_addr, first.pointee.ai_addrlen)
        }
        guard sent2 == annReq.count else { return [] }

        let n2 = Darwin.recv(sock, &buf, buf.count, 0)
        guard n2 >= 20 else { return [] }
        let rAction2 = readBE32(buf, 0)
        let rTx2 = readBE32(buf, 4)
        guard rAction2 == 1 && rTx2 == txId2 else { return [] }
        if n2 == 20 { return [] }
        return parseCompactPeers(Data(buf[20..<n2]))
    }

    static func parseCompactPeers(_ data: Data) -> [PeerEndpoint] {
        let bytes = [UInt8](data)
        var peers: [PeerEndpoint] = []
        var i = 0
        while i + 6 <= bytes.count {
            let ip = "\(bytes[i]).\(bytes[i+1]).\(bytes[i+2]).\(bytes[i+3])"
            let port = (UInt16(bytes[i+4]) << 8) | UInt16(bytes[i+5])
            if port > 0 && bytes[i] != 0 {
                peers.append(PeerEndpoint(host: ip, port: port))
            }
            i += 6
        }
        return peers
    }

    static func appendBE16(_ d: inout Data, _ v: UInt16) {
        var be = v.bigEndian
        withUnsafeBytes(of: &be) { d.append(contentsOf: $0) }
    }
    static func appendBE32(_ d: inout Data, _ v: UInt32) {
        var be = v.bigEndian
        withUnsafeBytes(of: &be) { d.append(contentsOf: $0) }
    }
    static func appendBE64(_ d: inout Data, _ v: UInt64) {
        var be = v.bigEndian
        withUnsafeBytes(of: &be) { d.append(contentsOf: $0) }
    }
    static func readBE32(_ b: [UInt8], _ o: Int) -> UInt32 {
        (UInt32(b[o]) << 24) | (UInt32(b[o+1]) << 16) | (UInt32(b[o+2]) << 8) | UInt32(b[o+3])
    }
    static func readBE64(_ b: [UInt8], _ o: Int) -> UInt64 {
        (UInt64(readBE32(b, o)) << 32) | UInt64(readBE32(b, o + 4))
    }
}

// MARK: - Low-Level TCP Peer Socket Helper

private final class PeerSocket {
    private var fd: Int32 = -1

    deinit { close() }

    func connect(host: String, port: UInt16, timeoutMs: Int32 = 4000) -> Bool {
        var hints = addrinfo()
        hints.ai_family = AF_INET
        hints.ai_socktype = SOCK_STREAM
        var resPtr: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, "\(port)", &hints, &resPtr) == 0, let first = resPtr else { return false }
        defer { freeaddrinfo(resPtr) }

        let s = Darwin.socket(first.pointee.ai_family, SOCK_STREAM, 0)
        guard s >= 0 else { return false }

        // Non-blocking connect with poll timeout
        let flags = fcntl(s, F_GETFL, 0)
        _ = fcntl(s, F_SETFL, flags | O_NONBLOCK)
        var noSigPipe: Int32 = 1
        setsockopt(s, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        let rc = Darwin.connect(s, first.pointee.ai_addr, first.pointee.ai_addrlen)
        if rc != 0 && errno != EINPROGRESS {
            Darwin.close(s)
            return false
        }

        if rc != 0 {
            var pfd = pollfd(fd: s, events: Int16(POLLOUT), revents: 0)
            let pr = Darwin.poll(&pfd, 1, timeoutMs)
            if pr <= 0 {
                Darwin.close(s)
                return false
            }
            var soErr: Int32 = 0
            var soLen = socklen_t(MemoryLayout<Int32>.size)
            getsockopt(s, SOL_SOCKET, SO_ERROR, &soErr, &soLen)
            if soErr != 0 {
                Darwin.close(s)
                return false
            }
        }

        // Back to blocking with read/write timeouts
        _ = fcntl(s, F_SETFL, flags)
        var tv = timeval(tv_sec: 8, tv_usec: 0)
        setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(s, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        self.fd = s
        return true
    }

    func close() {
        if fd >= 0 {
            Darwin.close(fd)
            fd = -1
        }
    }

    func sendAll(_ data: Data) -> Bool {
        guard fd >= 0 else { return false }
        let bytes = [UInt8](data)
        var sent = 0
        while sent < bytes.count {
            let n = bytes.withUnsafeBufferPointer { ptr in
                Darwin.send(fd, ptr.baseAddress! + sent, bytes.count - sent, 0)
            }
            if n <= 0 { return false }
            sent += n
        }
        return true
    }

    func readExact(_ count: Int, isCancelled: () -> Bool) -> Data? {
        guard fd >= 0 else { return nil }
        var buf = [UInt8](repeating: 0, count: count)
        var got = 0
        while got < count {
            if isCancelled() { return nil }
            let n = buf.withUnsafeMutableBufferPointer { ptr in
                Darwin.recv(fd, ptr.baseAddress! + got, count - got, 0)
            }
            if n <= 0 { return nil }
            got += n
        }
        return Data(buf)
    }

    func readMessage(isCancelled: () -> Bool) -> (id: UInt8?, payload: Data)? {
        guard let lenData = readExact(4, isCancelled: isCancelled) else { return nil }
        let len = Int(TrackerClient.readBE32([UInt8](lenData), 0))
        if len == 0 { return (nil, Data()) } // keep-alive
        guard len > 0 && len <= 4 * 1024 * 1024 else { return nil }
        guard let body = readExact(len, isCancelled: isCancelled) else { return nil }
        let msgId = body[0]
        let payload = len > 1 ? body.subdata(in: 1..<len) : Data()
        return (msgId, payload)
    }

    func sendMessage(id: UInt8, payload: Data = Data()) -> Bool {
        var msg = Data()
        TrackerClient.appendBE32(&msg, UInt32(1 + payload.count))
        msg.append(id)
        msg.append(payload)
        return sendAll(msg)
    }
}

// MARK: - Native BitTorrent Download Task (BEP 3 + BEP 9/10 Magnet + BEP 15 UDP)

final class TorrentTask: ManagedTask {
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
    private var currentSpeedBps: Double = 0
    private var connectedPeers: Int = 0
    private var totalSize: Int64 = -1
    private var downloadedBytes: Int64 = 0
    private var completedPieces = Set<Int>()
    private var inFlightPieces = Set<Int>()
    private var pieceCount: Int = 0

    private let peerId: Data = {
        let rand = (0..<12).map { _ in "\(Int.random(in: 0...9))" }.joined()
        return Data("-MI0200-\(rand)".utf8)
    }()

    var isRunning: Bool {
        lock.lock(); defer { lock.unlock() }
        return _isRunning
    }

    var speedBps: Double {
        lock.lock(); defer { lock.unlock() }
        return _isRunning ? currentSpeedBps : 0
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

    func setTaskSpeedLimit(kbps: Int) { taskLimiter.setLimitKBps(kbps) }
    func getTaskSpeedLimit() -> Int { taskLimiter.getLimitKBps() }
    func cleanupTemp() {}

    func start() {
        lock.lock()
        if _isRunning { lock.unlock(); return }
        _isRunning = true
        _cancelled = false
        lock.unlock()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.runTorrent()
        }
    }

    func pause() {
        lock.lock()
        _cancelled = true
        lock.unlock()
    }

    private func isCancelled() -> Bool {
        lock.lock(); defer { lock.unlock() }
        return _cancelled
    }

    private func runTorrent() {
        defer {
            lock.lock()
            _isRunning = false
            currentSpeedBps = 0
            connectedPeers = 0
            lock.unlock()
        }

        guard let rec = storage.getDownload(id: downloadId) else { return }

        storage.updateDownload(id: downloadId) {
            $0.status = IDMConstants.statusConnecting
            $0.errorMessage = ""
            $0.lastTryDate = IDMConstants.nowDisplayString()
        }
        emitProgress(status: "Connecting to trackers…", forceSave: false)

        // 1. Resolve TorrentMeta from .torrent file, .torrent URL, or magnet:? link
        guard let meta = resolveMetadata(source: rec.url) else {
            if isCancelled() { markPaused(); return }
            fail(message: "Could not fetch torrent metadata or no active peers found.")
            return
        }

        if isCancelled() { markPaused(); return }

        // Determine destination base folder
        let saveURL = URL(fileURLWithPath: rec.savePath)
        let destRoot: URL
        let finalTargetPath: String
        if meta.isMultiFile {
            let folder = saveURL.pathExtension.isEmpty ? saveURL : saveURL.deletingLastPathComponent().appendingPathComponent(meta.name, isDirectory: true)
            destRoot = folder
            finalTargetPath = folder.path
        } else {
            destRoot = saveURL.deletingLastPathComponent()
            finalTargetPath = destRoot.appendingPathComponent(meta.name).path
        }

        do {
            try preallocateFiles(meta: meta, destRoot: destRoot)
        } catch {
            fail(message: "Disk error: \(error.localizedDescription)")
            return
        }

        lock.lock()
        totalSize = meta.totalSize
        pieceCount = meta.pieceHashes.count
        completedPieces = verifyExistingPieces(meta: meta, destRoot: destRoot)
        downloadedBytes = computeCompletedBytes(meta: meta, completed: completedPieces)
        lock.unlock()

        storage.updateDownload(id: downloadId) {
            $0.filename = meta.name
            $0.savePath = finalTargetPath
            $0.totalSize = meta.totalSize
            $0.downloadedSize = self.downloadedBytes
            $0.resumable = true
            $0.status = IDMConstants.statusDownloading
        }

        if completedPieces.count == meta.pieceHashes.count {
            finishSuccess(meta: meta, finalPath: finalTargetPath)
            return
        }

        // 2. Announce to trackers to get peers
        emitProgress(status: "Announcing to trackers…", forceSave: false)
        let peers = TrackerClient.announceAll(
            trackers: meta.trackers,
            infoHash: meta.infoHash,
            peerId: peerId,
            left: max(0, meta.totalSize - downloadedBytes),
            isCancelled: { [weak self] in self?.isCancelled() ?? true }
        )

        if isCancelled() { markPaused(); return }
        if peers.isEmpty {
            fail(message: "No peers returned by trackers. Check network/VPN or try another torrent.")
            return
        }

        // 3. Background progress ticker
        let tickerLock = NSLock()
        var stopTicker = false
        var lastBytes = downloadedBytes
        var lastTick = CFAbsoluteTimeGetCurrent()
        var lastSave = lastTick

        DispatchQueue.global(qos: .utility).async { [weak self] in
            while true {
                Thread.sleep(forTimeInterval: 0.45)
                tickerLock.lock(); let stop = stopTicker; tickerLock.unlock()
                if stop { break }
                guard let self = self else { break }

                let now = CFAbsoluteTimeGetCurrent()
                self.lock.lock()
                let curB = self.downloadedBytes
                let pCount = self.connectedPeers
                self.lock.unlock()

                let dt = max(0.05, now - lastTick)
                let inst = Double(max(0, curB - lastBytes)) / dt
                self.lock.lock()
                self.currentSpeedBps = self.currentSpeedBps == 0 ? inst : (self.currentSpeedBps * 0.6 + inst * 0.4)
                self.lock.unlock()
                lastBytes = curB
                lastTick = now

                let shouldSave = (now - lastSave) >= 2.5
                if shouldSave { lastSave = now }
                let st = pCount > 0 ? IDMConstants.statusDownloading : "Connecting (\(peers.count) peers)…"
                self.emitProgress(status: st, forceSave: shouldSave)
            }
        }

        // 4. Spawn up to 12 concurrent peer workers
        let maxWorkers = min(12, peers.count)
        let peerQueueLock = NSLock()
        var peerIdx = 0
        let wg = DispatchGroup()

        for _ in 0..<maxWorkers {
            wg.enter()
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                defer { wg.leave() }
                guard let self = self else { return }
                while !self.isCancelled() && !self.allPiecesDone() {
                    peerQueueLock.lock()
                    if peerIdx >= peers.count {
                        peerQueueLock.unlock()
                        break
                    }
                    let ep = peers[peerIdx]
                    peerIdx += 1
                    peerQueueLock.unlock()

                    self.runPeerSession(endpoint: ep, meta: meta, destRoot: destRoot)
                }
            }
        }
        wg.wait()

        tickerLock.lock(); stopTicker = true; tickerLock.unlock()

        if isCancelled() {
            markPaused()
            return
        }

        if allPiecesDone() {
            finishSuccess(meta: meta, finalPath: finalTargetPath)
        } else {
            fail(message: "Peers disconnected before completion (\(completedPieces.count)/\(meta.pieceHashes.count) pieces). Click Resume to continue.")
        }
    }

    private func resolveMetadata(source: String) -> TorrentMeta? {
        // Case A: Local .torrent file
        if FileManager.default.fileExists(atPath: source) {
            if let data = try? Data(contentsOf: URL(fileURLWithPath: source)) {
                return TorrentParser.parseTorrentData(data)
            }
            return nil
        }
        // Case B: HTTP/HTTPS .torrent URL
        if source.lowercased().hasPrefix("http://") || source.lowercased().hasPrefix("https://"),
           let url = URL(string: source) {
            let sem = DispatchSemaphore(value: 0)
            var fetched: Data?
            URLSession.shared.dataTask(with: url) { d, _, _ in
                fetched = d
                sem.signal()
            }.resume()
            _ = sem.wait(timeout: .now() + 15)
            if let d = fetched {
                return TorrentParser.parseTorrentData(d)
            }
            return nil
        }
        // Case C: Magnet link -> announce to trackers + BEP 9 ut_metadata fetch from peers
        guard let magnet = TorrentParser.parseMagnet(source) else { return nil }
        emitProgress(status: "Fetching magnet metadata…", forceSave: false)
        let peers = TrackerClient.announceAll(
            trackers: magnet.trackers,
            infoHash: magnet.infoHash,
            peerId: peerId,
            left: 1,
            isCancelled: { [weak self] in self?.isCancelled() ?? true }
        )
        for ep in peers.prefix(18) {
            if isCancelled() { return nil }
            if let meta = fetchMagnetMetadata(from: ep, magnet: magnet) {
                return meta
            }
        }
        return nil
    }

    private func fetchMagnetMetadata(from ep: PeerEndpoint, magnet: MagnetInfo) -> TorrentMeta? {
        let sock = PeerSocket()
        guard sock.connect(host: ep.host, port: ep.port, timeoutMs: 3000) else { return nil }
        defer { sock.close() }

        guard performHandshake(sock: sock, infoHash: magnet.infoHash) else { return nil }

        // Send BEP 10 extended handshake advertising ut_metadata
        let extHandshake: BencodeValue = .dict([
            "m": .dict(["ut_metadata": .int(1)])
        ])
        var payload = Data([0])
        payload.append(Bencode.encode(extHandshake))
        guard sock.sendMessage(id: 20, payload: payload) else { return nil }

        var peerUtMetaId: UInt8?
        var metadataSize: Int?
        var pieces: [Int: Data] = [:]

        let deadline = CFAbsoluteTimeGetCurrent() + 10.0
        while CFAbsoluteTimeGetCurrent() < deadline && !isCancelled() {
            guard let msg = sock.readMessage(isCancelled: { [weak self] in self?.isCancelled() ?? true }) else { break }
            guard msg.id == 20, msg.payload.count >= 2 else { continue }
            let extId = msg.payload[0]
            let body = msg.payload.subdata(in: 1..<msg.payload.count)

            if extId == 0 {
                // Peer extended handshake
                if let dec = Bencode.decode(body), let d = dec.value.dictValue {
                    if let m = d["m"]?.dictValue, let utId = m["ut_metadata"]?.intValue, utId > 0 {
                        peerUtMetaId = UInt8(utId)
                    }
                    if let sz = d["metadata_size"]?.intValue, sz > 0 && sz <= 8 * 1024 * 1024 {
                        metadataSize = Int(sz)
                    }
                    if let targetId = peerUtMetaId, let mSize = metadataSize {
                        let numBlocks = (mSize + 16383) / 16384
                        for pIdx in 0..<numBlocks {
                            let reqDict: BencodeValue = .dict([
                                "msg_type": .int(0),
                                "piece": .int(Int64(pIdx))
                            ])
                            var reqPay = Data([targetId])
                            reqPay.append(Bencode.encode(reqDict))
                            _ = sock.sendMessage(id: 20, payload: reqPay)
                        }
                    }
                }
            } else if extId == 1, let dec = Bencode.decode(body), let d = dec.value.dictValue {
                if d["msg_type"]?.intValue == 1, let pIdx = d["piece"]?.intValue {
                    let rawChunk = body.subdata(in: dec.nextIndex..<body.count)
                    pieces[Int(pIdx)] = rawChunk
                    if let mSize = metadataSize {
                        let numBlocks = (mSize + 16383) / 16384
                        if pieces.count >= numBlocks {
                            var full = Data()
                            for i in 0..<numBlocks {
                                if let chunk = pieces[i] { full.append(chunk) }
                            }
                            if full.count >= mSize {
                                full = full.prefix(mSize)
                                if let meta = TorrentParser.parseInfoDictionary(full, expectedHash: magnet.infoHash, trackers: magnet.trackers) {
                                    return meta
                                }
                            }
                            return nil
                        }
                    }
                }
            }
        }
        return nil
    }

    private func performHandshake(sock: PeerSocket, infoHash: Data) -> Bool {
        var hs = Data([19])
        hs.append(contentsOf: "BitTorrent protocol".utf8)
        hs.append(contentsOf: [0, 0, 0, 0, 0, 0x10, 0, 0]) // BEP 10 extension bit
        hs.append(infoHash)
        hs.append(peerId)
        guard sock.sendAll(hs),
              let resp = sock.readExact(68, isCancelled: { [weak self] in self?.isCancelled() ?? true }),
              resp[0] == 19,
              resp.subdata(in: 28..<48) == infoHash else {
            return false
        }
        return true
    }

    private func runPeerSession(endpoint: PeerEndpoint, meta: TorrentMeta, destRoot: URL) {
        let sock = PeerSocket()
        guard sock.connect(host: endpoint.host, port: endpoint.port, timeoutMs: 3500) else { return }
        defer { sock.close() }

        guard performHandshake(sock: sock, infoHash: meta.infoHash) else { return }
        guard sock.sendMessage(id: 2) else { return } // interested

        lock.lock(); connectedPeers += 1; lock.unlock()
        defer { lock.lock(); connectedPeers = max(0, connectedPeers - 1); lock.unlock() }

        var peerChoking = true
        var peerPieces = Set<Int>()
        var currentPieceIdx: Int? = nil
        var currentPieceBuf = Data()
        var currentPieceLen = 0
        var receivedBytesInPiece = 0
        var nextReqOffset = 0
        var pendingBlocks = 0
        let blockSize = 16384

        defer {
            if let p = currentPieceIdx {
                lock.lock(); inFlightPieces.remove(p); lock.unlock()
            }
        }

        func requestMoreBlocks() -> Bool {
            guard !peerChoking, let pIdx = currentPieceIdx else { return true }
            while pendingBlocks < 5 && nextReqOffset < currentPieceLen {
                let len = min(blockSize, currentPieceLen - nextReqOffset)
                var pay = Data()
                TrackerClient.appendBE32(&pay, UInt32(pIdx))
                TrackerClient.appendBE32(&pay, UInt32(nextReqOffset))
                TrackerClient.appendBE32(&pay, UInt32(len))
                if !sock.sendMessage(id: 6, payload: pay) { return false }
                nextReqOffset += len
                pendingBlocks += 1
            }
            return true
        }

        while !isCancelled() && !allPiecesDone() {
            if !peerChoking && currentPieceIdx == nil {
                if let nextP = claimNextPiece(peerHas: peerPieces, totalPieces: meta.pieceHashes.count) {
                    currentPieceIdx = nextP
                    currentPieceLen = Int(pieceLengthFor(index: nextP, meta: meta))
                    currentPieceBuf = Data(count: currentPieceLen)
                    receivedBytesInPiece = 0
                    nextReqOffset = 0
                    pendingBlocks = 0
                    if !requestMoreBlocks() { break }
                } else if !peerPieces.isEmpty {
                    break
                }
            }

            guard let msg = sock.readMessage(isCancelled: { [weak self] in self?.isCancelled() ?? true }) else { break }
            guard let id = msg.id else { continue } // keep-alive

            switch id {
            case 0: // choke
                peerChoking = true
            case 1: // unchoke
                peerChoking = false
                if !requestMoreBlocks() { return }
            case 4: // have
                if msg.payload.count >= 4 {
                    let idx = Int(TrackerClient.readBE32([UInt8](msg.payload), 0))
                    if idx >= 0 && idx < meta.pieceHashes.count {
                        peerPieces.insert(idx)
                    }
                }
            case 5: // bitfield
                let bytes = [UInt8](msg.payload)
                for (byteIdx, byte) in bytes.enumerated() {
                    for bit in 0..<8 {
                        if (byte & (1 << (7 - bit))) != 0 {
                            let pIdx = byteIdx * 8 + bit
                            if pIdx < meta.pieceHashes.count {
                                peerPieces.insert(pIdx)
                            }
                        }
                    }
                }
            case 7: // piece
                guard msg.payload.count >= 8 else { continue }
                let pBytes = [UInt8](msg.payload)
                let pIdx = Int(TrackerClient.readBE32(pBytes, 0))
                let begin = Int(TrackerClient.readBE32(pBytes, 4))
                let block = msg.payload.subdata(in: 8..<msg.payload.count)
                guard pIdx == currentPieceIdx, begin >= 0, begin + block.count <= currentPieceLen else { continue }

                currentPieceBuf.replaceSubrange(begin..<(begin + block.count), with: block)
                receivedBytesInPiece += block.count
                pendingBlocks = max(0, pendingBlocks - 1)

                lock.lock()
                downloadedBytes += Int64(block.count)
                lock.unlock()

                globalLimiter.consume(bytes: block.count, isCancelled: { [weak self] in self?.isCancelled() ?? true })
                taskLimiter.consume(bytes: block.count, isCancelled: { [weak self] in self?.isCancelled() ?? true })

                if receivedBytesInPiece >= currentPieceLen {
                    if TorrentParser.sha1(currentPieceBuf) == meta.pieceHashes[pIdx] {
                        writePieceToDisk(index: pIdx, data: currentPieceBuf, meta: meta, destRoot: destRoot)
                        lock.lock()
                        completedPieces.insert(pIdx)
                        inFlightPieces.remove(pIdx)
                        lock.unlock()
                    } else {
                        // Hash mismatch: revert bytes and release piece for retry
                        lock.lock()
                        downloadedBytes = max(0, downloadedBytes - Int64(currentPieceLen))
                        inFlightPieces.remove(pIdx)
                        lock.unlock()
                    }
                    currentPieceIdx = nil
                } else {
                    if !requestMoreBlocks() { return }
                }
            default:
                break
            }
        }
    }

    private func claimNextPiece(peerHas: Set<Int>, totalPieces: Int) -> Int? {
        lock.lock(); defer { lock.unlock() }
        for i in 0..<totalPieces {
            if !completedPieces.contains(i) && !inFlightPieces.contains(i) && (peerHas.isEmpty || peerHas.contains(i)) {
                inFlightPieces.insert(i)
                return i
            }
        }
        return nil
    }

    private func allPiecesDone() -> Bool {
        lock.lock(); defer { lock.unlock() }
        return pieceCount > 0 && completedPieces.count >= pieceCount
    }

    private func pieceLengthFor(index: Int, meta: TorrentMeta) -> Int64 {
        let start = Int64(index) * meta.pieceLength
        return min(meta.pieceLength, max(0, meta.totalSize - start))
    }

    private func preallocateFiles(meta: TorrentMeta, destRoot: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: destRoot, withIntermediateDirectories: true)
        for entry in meta.files {
            let url = destRoot.appendingPathComponent(entry.relativePath)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !fm.fileExists(atPath: url.path) {
                fm.createFile(atPath: url.path, contents: nil)
            }
        }
    }

    private func verifyExistingPieces(meta: TorrentMeta, destRoot: URL) -> Set<Int> {
        var done = Set<Int>()
        // Quick resume check: only verify pieces if target file already has data
        let fm = FileManager.default
        let hasAnyBytes = meta.files.contains { entry in
            let p = destRoot.appendingPathComponent(entry.relativePath).path
            let sz = (try? fm.attributesOfItem(atPath: p)[.size] as? NSNumber)?.int64Value ?? 0
            return sz > 0
        }
        guard hasAnyBytes else { return done }

        for i in 0..<meta.pieceHashes.count {
            if let data = readPieceFromDisk(index: i, meta: meta, destRoot: destRoot),
               TorrentParser.sha1(data) == meta.pieceHashes[i] {
                done.insert(i)
            }
        }
        return done
    }

    private func computeCompletedBytes(meta: TorrentMeta, completed: Set<Int>) -> Int64 {
        var sum: Int64 = 0
        for i in completed { sum += pieceLengthFor(index: i, meta: meta) }
        return sum
    }

    private func readPieceFromDisk(index: Int, meta: TorrentMeta, destRoot: URL) -> Data? {
        let pieceStart = Int64(index) * meta.pieceLength
        let pieceLen = Int(pieceLengthFor(index: index, meta: meta))
        var out = Data()
        out.reserveCapacity(pieceLen)

        var remaining = Int64(pieceLen)
        var cursor = pieceStart
        for entry in meta.files {
            let fEnd = entry.offset + entry.length
            if cursor >= fEnd { continue }
            if cursor + remaining <= entry.offset { break }
            let localOff = max(0, cursor - entry.offset)
            let toRead = Int(min(remaining, entry.length - localOff))
            let url = destRoot.appendingPathComponent(entry.relativePath)
            guard let fh = try? FileHandle(forReadingFrom: url) else { return nil }
            defer { try? fh.close() }
            try? fh.seek(toOffset: UInt64(localOff))
            guard let chunk = try? fh.read(upToCount: toRead), chunk.count == toRead else { return nil }
            out.append(chunk)
            cursor += Int64(toRead)
            remaining -= Int64(toRead)
            if remaining <= 0 { break }
        }
        return out.count == pieceLen ? out : nil
    }

    private func writePieceToDisk(index: Int, data: Data, meta: TorrentMeta, destRoot: URL) {
        let pieceStart = Int64(index) * meta.pieceLength
        var dataOffset = 0
        var remaining = Int64(data.count)
        var cursor = pieceStart

        for entry in meta.files {
            let fEnd = entry.offset + entry.length
            if cursor >= fEnd { continue }
            if cursor + remaining <= entry.offset { break }
            let localOff = max(0, cursor - entry.offset)
            let toWrite = Int(min(remaining, entry.length - localOff))
            let url = destRoot.appendingPathComponent(entry.relativePath)
            if let fh = try? FileHandle(forWritingTo: url) {
                try? fh.seek(toOffset: UInt64(localOff))
                let slice = data.subdata(in: dataOffset..<(dataOffset + toWrite))
                try? fh.write(contentsOf: slice)
                try? fh.close()
            }
            dataOffset += toWrite
            cursor += Int64(toWrite)
            remaining -= Int64(toWrite)
            if remaining <= 0 { break }
        }
    }

    private func buildVisualSegments() -> [SegmentState] {
        lock.lock()
        let tSize = totalSize
        let pCount = pieceCount
        let done = completedPieces
        let peers = connectedPeers
        lock.unlock()

        guard tSize > 0, pCount > 0 else { return [] }
        let buckets = min(8, pCount)
        let perBucket = max(1, (pCount + buckets - 1) / buckets)
        var segs: [SegmentState] = []
        for b in 0..<buckets {
            let pStart = b * perBucket
            let pEnd = min(pCount - 1, pStart + perBucket - 1)
            if pStart > pEnd { break }
            let startByte = Int64(Double(pStart) / Double(pCount) * Double(tSize))
            let endByte = (b == buckets - 1) ? (tSize - 1) : max(startByte, Int64(Double(pEnd + 1) / Double(pCount) * Double(tSize)) - 1)
            var doneInBucket = 0
            for p in pStart...pEnd where done.contains(p) { doneInBucket += 1 }
            let ratio = Double(doneInBucket) / Double(pEnd - pStart + 1)
            let dlB = Int64(ratio * Double(endByte - startByte + 1))
            let st = (doneInBucket == pEnd - pStart + 1) ? "Verified" : (peers > 0 ? "Downloading (\(peers) peers)" : "Searching peers…")
            segs.append(SegmentState(index: b, start: startByte, end: endByte, downloaded: dlB, status: st))
        }
        return segs
    }

    private func emitProgress(status: String, forceSave: Bool) {
        lock.lock()
        let tSize = totalSize
        let dlB = downloadedBytes
        let spd = currentSpeedBps
        lock.unlock()
        let segs = buildVisualSegments()
        let eta: Double? = (tSize > 0 && spd > 1.0) ? Double(max(0, tSize - dlB)) / spd : nil

        if forceSave {
            storage.updateDownload(id: downloadId) {
                $0.downloadedSize = dlB
                $0.segments = segs
                $0.status = status
            }
        }
        onProgress(ProgressPayload(
            downloadId: downloadId,
            status: status,
            totalSize: tSize,
            downloadedSize: dlB,
            speedBps: spd,
            etaSec: eta,
            resumable: true,
            segments: segs,
            errorMessage: ""
        ))
    }

    private func markPaused() {
        let segs = buildVisualSegments()
        lock.lock()
        let tSize = totalSize
        let dlB = downloadedBytes
        lock.unlock()
        storage.updateDownload(id: downloadId) {
            $0.status = IDMConstants.statusPaused
            $0.downloadedSize = dlB
            $0.segments = segs
        }
        onProgress(ProgressPayload(
            downloadId: downloadId,
            status: IDMConstants.statusPaused,
            totalSize: tSize,
            downloadedSize: dlB,
            speedBps: 0,
            etaSec: nil,
            resumable: true,
            segments: segs,
            errorMessage: ""
        ))
    }

    private func finishSuccess(meta: TorrentMeta, finalPath: String) {
        let segs = buildVisualSegments()
        storage.updateDownload(id: downloadId) {
            $0.savePath = finalPath
            $0.totalSize = meta.totalSize
            $0.downloadedSize = meta.totalSize
            $0.status = IDMConstants.statusComplete
            $0.segments = segs
            $0.errorMessage = ""
        }
        onProgress(ProgressPayload(
            downloadId: downloadId,
            status: IDMConstants.statusComplete,
            totalSize: meta.totalSize,
            downloadedSize: meta.totalSize,
            speedBps: 0,
            etaSec: 0,
            resumable: true,
            segments: segs,
            errorMessage: ""
        ))
        onComplete(downloadId, finalPath)
    }

    private func fail(message: String) {
        let segs = buildVisualSegments()
        lock.lock()
        let tSize = totalSize
        let dlB = downloadedBytes
        lock.unlock()
        storage.updateDownload(id: downloadId) {
            $0.status = IDMConstants.statusError
            $0.downloadedSize = dlB
            $0.segments = segs
            $0.errorMessage = message
        }
        onProgress(ProgressPayload(
            downloadId: downloadId,
            status: IDMConstants.statusError,
            totalSize: tSize,
            downloadedSize: dlB,
            speedBps: 0,
            etaSec: nil,
            resumable: true,
            segments: segs,
            errorMessage: message
        ))
        onError(downloadId, message)
    }
}

// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import CoreFoundation
import Foundation
import Network
import Security
#if canImport(MarcoNativeBridges)
import MarcoNativeBridges
#endif

public struct PythonRuntimeStatus: Equatable, Sendable {
    public let ready: Bool
    public let backend: String
    public let version: String
    public let maxSessions: Int

    public init(ready: Bool, backend: String, version: String, maxSessions: Int = 2) {
        self.ready = ready
        self.backend = backend
        self.version = version
        self.maxSessions = maxSessions
    }
}

public struct PythonPackageDescriptor: Sendable {
    public let entryModule: String
    public let files: [String: Data]
    public let extensionValue: String
    public let remoteUrl: String?
    public let remoteHeaders: [String: String]

    public init(
        entryModule: String,
        files: [String: Data],
        extensionValue: String = "",
        remoteUrl: String? = nil,
        remoteHeaders: [String: String] = [:]
    ) throws {
        guard !files.isEmpty, files.count <= 256,
              files[entryModule] != nil,
              entryModule.hasSuffix(".py"),
              extensionValue.utf8.count <= 64 * 1024
        else {
            throw MarcoError.invalidFormat("无效的 Python 片源包结构")
        }
        var totalBytes = 0
        for (name, data) in files {
            guard !name.isEmpty, name.count <= 1024,
                  !name.hasPrefix("/"),
                  !name.contains("\\"),
                  !name.contains(":"),
                  data.count <= 2 * 1024 * 1024
            else {
                throw MarcoError.invalidFormat("Python 片源包内包含非法文件路径或过大文件")
            }
            let segs = name.split(separator: "/").map(String.init)
            if segs.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." }) {
                throw MarcoError.invalidFormat("Python 片源包路径包含非法目录跳转")
            }
            totalBytes += data.count
        }
        guard totalBytes <= 6 * 1024 * 1024 else {
            throw MarcoError.invalidFormat("Python 片源包总大小超过 6 MB 限制")
        }
        self.entryModule = entryModule
        self.files = files
        self.extensionValue = extensionValue
        self.remoteUrl = remoteUrl
        self.remoteHeaders = remoteHeaders
    }
}

public protocol PythonNativeBridgeTransport: Sendable {
    var isAvailable: Bool { get }
    func capabilities() -> PythonRuntimeStatus
    func openSession(
        sessionId: String,
        package: PythonPackageDescriptor,
        proxyBaseURL: String?
    ) async throws
    func callSession(
        sessionId: String,
        callId: String,
        method: String,
        argumentsJSON: String,
        timeoutMs: Int
    ) async throws -> String
    func cancelCall(sessionId: String, callId: String)
    func closeSession(sessionId: String) async
}

#if canImport(MarcoNativeBridges)
private final class NativeBridgePythonTransport: PythonNativeBridgeTransport {
    var isAvailable: Bool {
        MMPythonNativeBridge.isRuntimeAvailable()
    }

    func capabilities() -> PythonRuntimeStatus {
        guard isAvailable else {
            return PythonRuntimeStatus(ready: false, backend: "cpython-unavailable", version: "", maxSessions: 0)
        }
        let caps = MMPythonNativeBridge.capabilities()
        let runtime = (caps["runtime"] as? String) ?? "3.14"
        let maxSess = (caps["maxSessions"] as? NSNumber)?.intValue ?? 2
        return PythonRuntimeStatus(ready: true, backend: "cpython-3.14-ios", version: runtime, maxSessions: max(1, maxSess))
    }

    func openSession(
        sessionId: String,
        package: PythonPackageDescriptor,
        proxyBaseURL: String?
    ) async throws {
        guard isAvailable else {
            throw MarcoError.unsupported("当前轻量版未嵌入 CPython 运行库，请安装完整版 IPA")
        }
        var remoteDesc: [String: Any]?
        if let rUrl = package.remoteUrl, !rUrl.isEmpty {
            remoteDesc = ["url": rUrl, "headers": package.remoteHeaders]
        }
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            MMPythonNativeBridge.openSession(
                withSessionId: sessionId,
                packageFiles: package.files,
                entryModule: package.entryModule,
                extension: package.extensionValue,
                proxyBaseURL: proxyBaseURL,
                remoteDescriptor: remoteDesc
            ) { _, error in
                if let error = error {
                    cont.resume(throwing: MarcoError.scriptExecutionFailed(error.localizedDescription))
                } else {
                    cont.resume(returning: ())
                }
            }
        }
    }

    func callSession(
        sessionId: String,
        callId: String,
        method: String,
        argumentsJSON: String,
        timeoutMs: Int
    ) async throws -> String {
        guard isAvailable else {
            throw MarcoError.unsupported("当前轻量版未嵌入 CPython 运行库，请安装完整版 IPA")
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<String, Error>) in
                MMPythonNativeBridge.callSession(
                    withSessionId: sessionId,
                    callId: callId,
                    method: method,
                    argumentsJSON: argumentsJSON,
                    timeoutMs: timeoutMs
                ) { jsonResult, error in
                    if let error = error {
                        cont.resume(throwing: MarcoError.scriptExecutionFailed(error.localizedDescription))
                    } else {
                        cont.resume(returning: jsonResult ?? "{}")
                    }
                }
            }
        } onCancel: {
            MMPythonNativeBridge.cancelCall(withSessionId: sessionId, callId: callId)
        }
    }

    func cancelCall(sessionId: String, callId: String) {
        if isAvailable {
            MMPythonNativeBridge.cancelCall(withSessionId: sessionId, callId: callId)
        }
    }

    func closeSession(sessionId: String) async {
        guard isAvailable else { return }
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            MMPythonNativeBridge.closeSession(withSessionId: sessionId) {
                cont.resume()
            }
        }
    }
}
#endif

private final class UnavailablePythonTransport: PythonNativeBridgeTransport {
    var isAvailable: Bool { false }

    func capabilities() -> PythonRuntimeStatus {
        PythonRuntimeStatus(ready: false, backend: "cpython-unavailable", version: "", maxSessions: 0)
    }

    func openSession(sessionId: String, package: PythonPackageDescriptor, proxyBaseURL: String?) async throws {
        throw MarcoError.unsupported("当前构建未启用 CPython 运行时")
    }

    func callSession(sessionId: String, callId: String, method: String, argumentsJSON: String, timeoutMs: Int) async throws -> String {
        throw MarcoError.unsupported("当前构建未启用 CPython 运行时")
    }

    func cancelCall(sessionId: String, callId: String) {}
    func closeSession(sessionId: String) async {}
}

// MARK: - Embedded Loopback HTTP Proxy for Python Spiders

public struct PythonProxyDecodedResponse: Equatable, Sendable {
    public let statusCode: Int
    public let contentType: String
    public let body: Data
    public let headers: [String: String]

    public init(statusCode: Int, contentType: String, body: Data, headers: [String: String] = [:]) {
        self.statusCode = statusCode
        self.contentType = contentType
        self.body = body
        self.headers = headers
    }
}

/// Loopback-only (`127.0.0.1:0`) `NWListener` HTTP proxy serving Python Spider `localProxy` / `proxy`
/// callbacks at `/_spider/<43charToken>/proxy?do=py&siteKey=<token>`.
public final class PythonLocalProxyServer: @unchecked Sendable {
    public typealias ProxyRequestHandler = @Sendable (_ params: [String: String]) async throws -> String

    public static let maxResponseBytes = 6 * 1024 * 1024
    private static let maxHeaderBytes = 16 * 1024
    private static let hopHeaders: Set<String> = [
        "connection",
        "keep-alive",
        "proxy-authenticate",
        "proxy-authorization",
        "te",
        "trailer",
        "transfer-encoding",
        "upgrade",
        "content-length",
    ]
    private static let headerTokenRegex = try! NSRegularExpression(
        pattern: #"^[!#$%&'*+.^_`|~0-9A-Za-z-]+$"#
    )
    private static let mimeRegex = try! NSRegularExpression(
        pattern: #"^[!#$%&'*+.^_`|~0-9A-Za-z-]+/[!#$%&'*+.^_`|~0-9A-Za-z-]+(?: *;[^\r\n]*)?$"#
    )

    private let queue = DispatchQueue(label: "com.pilipala.marcoMovie.ios.python-proxy")
    private let lock = NSLock()
    private var listener: NWListener?
    private var port: UInt16 = 0
    private var handlersByToken: [String: ProxyRequestHandler] = [:]

    public init() {}

    deinit {
        stop()
    }

    public var listeningPort: UInt16 {
        lock.lock()
        defer { lock.unlock() }
        return port
    }

    /// Generates a 43-character URL-safe Base64 token (32 cryptographically random bytes, unpadded).
    public static func generateUrlSafeToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// Registers a per-session Python proxy callback and returns `(token, proxyBaseURL)`
    /// matching `MMPythonNativeBridge.mm` (`MMValidateProxyURL`) and `host.py` (`_validate_proxy`).
    public func register(handler: @escaping ProxyRequestHandler) async throws -> (token: String, proxyBaseURL: String) {
        let boundPort = try await startIfNeeded()
        var token = Self.generateUrlSafeToken()
        lock.lock()
        while handlersByToken[token] != nil {
            token = Self.generateUrlSafeToken()
        }
        handlersByToken[token] = handler
        lock.unlock()
        let urlString = "http://127.0.0.1:\(boundPort)/_spider/\(token)/proxy?do=py&siteKey=\(token)"
        return (token, urlString)
    }

    public func unregister(token: String) {
        lock.lock()
        handlersByToken.removeValue(forKey: token)
        lock.unlock()
    }

    public func stop() {
        lock.lock()
        let active = listener
        listener = nil
        port = 0
        handlersByToken.removeAll()
        lock.unlock()
        active?.cancel()
    }

    /// Decodes the TVBox/FongMi `[status, mime, body, headers?, isBase64?]` JSON tuple returned by `proxy`.
    public static func decodeProxyResponse(_ rawJson: String) throws -> PythonProxyDecodedResponse {
        guard let data = rawJson.data(using: .utf8),
              let arr = (try? JSONSerialization.jsonObject(with: data)) as? [Any],
              (3...5).contains(arr.count)
        else {
            throw MarcoError.invalidFormat("Python 代理响应不是有效的 [status, mime, body, ...] 元组")
        }

        guard let statusNum = arr[0] as? NSNumber,
              CFGetTypeID(statusNum) != CFBooleanGetTypeID()
        else {
            throw MarcoError.invalidFormat("Python 代理响应状态码无效")
        }
        let status = statusNum.intValue
        guard (200...599).contains(status) else {
            throw MarcoError.invalidFormat("Python 代理响应状态码越界 (\(status))")
        }

        guard let mime = arr[1] as? String,
              !mime.isEmpty,
              mime.count <= 256,
              !mime.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value >= 0x7F }),
              mimeRegex.firstMatch(in: mime, range: NSRange(mime.startIndex..., in: mime)) != nil
        else {
            throw MarcoError.invalidFormat("Python 代理响应 MIME 类型无效")
        }

        var isBase64 = false
        if arr.count == 5 {
            if let b = arr[4] as? Bool {
                isBase64 = b
            } else if let n = arr[4] as? NSNumber {
                let v = n.intValue
                guard v == 0 || v == 1 else {
                    throw MarcoError.invalidFormat("Python 代理响应 Base64 标记无效")
                }
                isBase64 = (v == 1)
            } else {
                throw MarcoError.invalidFormat("Python 代理响应 Base64 标记类型无效")
            }
        }

        var headers: [String: String] = [:]
        if arr.count >= 4, !(arr[3] is NSNull) {
            guard let rawHeaders = arr[3] as? [String: Any], rawHeaders.count <= 64 else {
                throw MarcoError.invalidFormat("Python 代理响应头格式无效")
            }
            var seenLower = Set<String>()
            var totalHeaderBytes = 0
            for (k, rawV) in rawHeaders {
                guard let v = rawV as? String,
                      headerTokenRegex.firstMatch(in: k, range: NSRange(k.startIndex..., in: k)) != nil,
                      !v.unicodeScalars.contains(where: { ($0.value < 0x20 && $0.value != 0x09) || $0.value == 0x7F || $0.value > 0xFF })
                else {
                    throw MarcoError.invalidFormat("Python 代理响应头包含非法字符")
                }
                let lk = k.lowercased()
                guard seenLower.insert(lk).inserted else {
                    throw MarcoError.invalidFormat("Python 代理响应头包含重复字段")
                }
                totalHeaderBytes += k.utf8.count + v.utf8.count
                guard totalHeaderBytes <= maxHeaderBytes else {
                    throw MarcoError.invalidFormat("Python 代理响应头体积超限")
                }
                headers[k] = v
            }
        }

        let bodyData: Data
        if let byteNums = arr[2] as? [NSNumber] {
            guard byteNums.count <= maxResponseBytes else {
                throw MarcoError.invalidFormat("Python 代理二进制响应过大")
            }
            var bytes = [UInt8]()
            bytes.reserveCapacity(byteNums.count)
            for num in byteNums {
                let iv = num.intValue
                guard CFGetTypeID(num) != CFBooleanGetTypeID(), (0...255).contains(iv) else {
                    throw MarcoError.invalidFormat("Python 代理字节数组包含非法字节值")
                }
                bytes.append(UInt8(iv))
            }
            bodyData = Data(bytes)
        } else if let strBody = arr[2] as? String {
            if isBase64 {
                var b64Text = strBody
                if b64Text.hasPrefix("data:"), let commaIdx = b64Text.firstIndex(of: ",") {
                    b64Text = String(b64Text[b64Text.index(after: commaIdx)...])
                }
                let cleaned = b64Text.replacingOccurrences(of: " ", with: "")
                    .replacingOccurrences(of: "\t", with: "")
                    .replacingOccurrences(of: "\r", with: "")
                    .replacingOccurrences(of: "\n", with: "")
                guard let decoded = Data(base64Encoded: cleaned), decoded.count <= maxResponseBytes else {
                    throw MarcoError.invalidFormat("Python 代理 Base64 正文无效或过大")
                }
                bodyData = decoded
            } else {
                let utf8Data = Data(strBody.utf8)
                guard utf8Data.count <= maxResponseBytes else {
                    throw MarcoError.invalidFormat("Python 代理文本正文过大")
                }
                bodyData = utf8Data
            }
        } else {
            throw MarcoError.invalidFormat("Python 代理正文必须是文本或字节数组")
        }

        return PythonProxyDecodedResponse(
            statusCode: status,
            contentType: mime,
            body: bodyData,
            headers: headers
        )
    }

    private func startIfNeeded() async throws -> UInt16 {
        lock.lock()
        let existing = (listener != nil && port > 0) ? port : nil
        lock.unlock()
        if let existing = existing {
            return existing
        }

        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)

        let nwListener = try NWListener(using: params)
        let boundPort: UInt16 = try await withCheckedThrowingContinuation { cont in
            let once = MarcoOnceFlag()
            nwListener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    guard once.tryClaim() else { return }
                    if let p = nwListener.port?.rawValue, p > 0 {
                        cont.resume(returning: p)
                    } else {
                        cont.resume(throwing: MarcoError.networkFailure("Python 本地代理未能分配端口"))
                    }
                case .failed(let err):
                    guard once.tryClaim() else { return }
                    cont.resume(throwing: MarcoError.networkFailure("Python 本地代理启动失败：\(err)"))
                case .cancelled:
                    guard once.tryClaim() else { return }
                    cont.resume(throwing: MarcoError.cancelled)
                default:
                    break
                }
            }
            nwListener.newConnectionHandler = { [weak self] conn in
                self?.handleConnection(conn)
            }
            nwListener.start(queue: queue)
        }

        lock.lock()
        if let prev = self.listener, prev !== nwListener {
            prev.cancel()
        }
        self.listener = nwListener
        self.port = boundPort
        lock.unlock()
        return boundPort
    }

    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: queue)
        receiveHeaders(connection: connection, buffer: Data())
    }

    private func receiveHeaders(connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, isComplete, error in
            guard let self = self else {
                connection.cancel()
                return
            }
            if error != nil {
                connection.cancel()
                return
            }
            var next = buffer
            if let data = data, !data.isEmpty {
                next.append(data)
            }
            let delimiter = Data("\r\n\r\n".utf8)
            if let range = next.range(of: delimiter) {
                let headerText = String(decoding: next.subdata(in: 0..<range.lowerBound), as: UTF8.self)
                Task {
                    await self.processRequest(headerText: headerText, connection: connection)
                }
                return
            }
            if isComplete || next.count > 65_536 {
                connection.cancel()
                return
            }
            self.receiveHeaders(connection: connection, buffer: next)
        }
    }

    private func processRequest(headerText: String, connection: NWConnection) async {
        let lines = headerText.components(separatedBy: "\r\n")
        guard let firstLine = lines.first else {
            sendError(connection: connection, status: "400 Bad Request")
            return
        }
        let parts = firstLine.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 2 else {
            sendError(connection: connection, status: "400 Bad Request")
            return
        }
        let method = String(parts[0]).uppercased()
        let rawTarget = String(parts[1])
        guard method == "GET" || method == "HEAD" else {
            sendError(connection: connection, status: "405 Method Not Allowed", extraHeaders: ["Allow": "GET, HEAD"])
            return
        }
        guard rawTarget.hasPrefix("/"), rawTarget.count <= 8192 else {
            sendError(connection: connection, status: "400 Bad Request")
            return
        }

        var rawHeaders: [String: String] = [:]
        var headerBytes = 0
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let k = String(line[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
            let v = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            headerBytes += k.utf8.count + v.utf8.count
            if rawHeaders.count >= 64 || headerBytes > Self.maxHeaderBytes {
                sendError(connection: connection, status: "431 Request Header Fields Too Large")
                return
            }
            if let existing = rawHeaders[k] {
                rawHeaders[k] = "\(existing), \(v)"
            } else {
                rawHeaders[k] = v
            }
        }

        if rawHeaders["origin"] != nil {
            sendError(connection: connection, status: "403 Forbidden")
            return
        }

        let currentPort = listeningPort
        if let hostHdr = rawHeaders["host"]?.lowercased(),
           hostHdr != "127.0.0.1:\(currentPort)" && hostHdr != "localhost:\(currentPort)"
        {
            sendError(connection: connection, status: "403 Forbidden")
            return
        }

        guard let comps = URLComponents(string: "http://127.0.0.1:\(currentPort)\(rawTarget)") else {
            sendError(connection: connection, status: "400 Bad Request")
            return
        }
        let segments = comps.path.split(separator: "/").map(String.init)
        if let firstSeg = segments.first?.lowercased(),
           firstSeg == "file",
           !segments.contains(where: { $0 == "." || $0 == ".." })
        {
            var virtualUrl = "http://127.0.0.1:9978\(comps.path)"
            if let query = comps.percentEncodedQuery, !query.isEmpty {
                virtualUrl += "?\(query)"
            }
            if let virtual = NetdiskCredentialSyncBridge.virtualLocalConfigResponse(for: virtualUrl) {
                let decoded = PythonProxyDecodedResponse(
                    statusCode: 200,
                    contentType: virtual.contentType,
                    body: virtual.data
                )
                sendDecodedResponse(
                    decoded,
                    method: method,
                    requestRange: rawHeaders["range"],
                    connection: connection
                )
                return
            }
        }
        guard segments.count >= 3,
              segments[0] == "_spider",
              !segments.contains(where: { $0 == "." || $0 == ".." })
        else {
            sendError(connection: connection, status: "404 Not Found")
            return
        }

        let token = segments[1]
        lock.lock()
        let handler = handlersByToken[token]
        lock.unlock()
        guard let handler = handler else {
            sendError(connection: connection, status: "404 Not Found")
            return
        }

        var params: [String: String] = [:]
        for item in comps.queryItems ?? [] {
            params[item.name] = item.value ?? ""
        }

        let connectionTokens = Set(
            (rawHeaders["connection"] ?? "")
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        )
        for (k, v) in rawHeaders {
            if Self.hopHeaders.contains(k) || connectionTokens.contains(k) || k == "host" {
                continue
            }
            params[k] = v
        }
        if let proxyOrigin = params.removeValue(forKey: "x-marcomovie-proxy-origin") {
            params["origin"] = proxyOrigin
        }
        params["method"] = method
        let subPath = "/" + segments.dropFirst(2).joined(separator: "/")
        if subPath != "/proxy" && params["path"] == nil {
            params["path"] = subPath
        }

        do {
            let rawResult = try await handler(params)
            let decoded = try Self.decodeProxyResponse(rawResult)
            sendDecodedResponse(
                decoded,
                method: method,
                requestRange: rawHeaders["range"],
                connection: connection
            )
        } catch {
            sendError(connection: connection, status: "502 Bad Gateway")
        }
    }

    private func sendDecodedResponse(
        _ decoded: PythonProxyDecodedResponse,
        method: String,
        requestRange: String?,
        connection: NWConnection
    ) {
        var outHeaders: [String: String] = [:]
        let respConnTokens = Set(
            decoded.headers
                .first(where: { $0.key.lowercased() == "connection" })?.value
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces).lowercased() } ?? []
        )
        for (k, v) in decoded.headers {
            let lk = k.lowercased()
            if Self.hopHeaders.contains(lk)
                || respConnTokens.contains(lk)
                || lk == "set-cookie"
                || lk == "set-cookie2"
                || lk == "content-type"
                || lk.hasPrefix("access-control-")
            {
                continue
            }
            outHeaders[lk] = v
        }

        var status = decoded.statusCode
        var body = decoded.body
        let isHead = (method == "HEAD")

        if status == 200,
           let rangeHeader = requestRange,
           rangeHeader.lowercased().hasPrefix("bytes="),
           outHeaders["content-encoding"] == nil,
           !decoded.contentType.lowercased().hasPrefix("text/"),
           !decoded.contentType.lowercased().contains("json"),
           !decoded.contentType.lowercased().contains("mpegurl")
        {
            let total = body.count
            let spec = String(rangeHeader.dropFirst(6)).components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces) ?? ""
            let bounds = spec.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            if bounds.count == 2, total > 0 {
                var start: Int?
                var end: Int?
                if !bounds[0].isEmpty, let s = Int(bounds[0]) {
                    start = s
                    end = bounds[1].isEmpty ? (total - 1) : Int(bounds[1])
                } else if bounds[0].isEmpty, let suffix = Int(bounds[1]), suffix > 0 {
                    start = max(0, total - suffix)
                    end = total - 1
                }
                if let s = start, let e = end, s >= 0, s < total, e >= s {
                    let clampedEnd = min(e, total - 1)
                    body = body.subdata(in: s..<(clampedEnd + 1))
                    status = 206
                    outHeaders["content-range"] = "bytes \(s)-\(clampedEnd)/\(total)"
                    outHeaders["accept-ranges"] = "bytes"
                } else {
                    status = 416
                    body = Data()
                    outHeaders["content-range"] = "bytes */\(total)"
                }
            }
        }

        if status == 204 || status == 304 {
            body = Data()
        }

        let reason = HTTPURLResponse.localizedString(forStatusCode: status)
        var lines = [
            "HTTP/1.1 \(status) \(reason.isEmpty ? "OK" : reason)",
            "Content-Type: \(decoded.contentType)",
            "Cache-Control: no-store",
            "Content-Length: \(body.count)",
            "Connection: close",
        ]
        for (k, v) in outHeaders.sorted(by: { $0.key < $1.key }) {
            lines.append("\(k): \(v)")
        }
        lines.append("")
        lines.append("")

        var wire = Data(lines.joined(separator: "\r\n").utf8)
        if !isHead && !body.isEmpty {
            wire.append(body)
        }
        connection.send(content: wire, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private func sendError(
        connection: NWConnection,
        status: String,
        extraHeaders: [String: String] = [:]
    ) {
        var lines = [
            "HTTP/1.1 \(status)",
            "Cache-Control: no-store",
            "Content-Length: 0",
            "Connection: close",
        ]
        for (k, v) in extraHeaders {
            lines.append("\(k): \(v)")
        }
        lines.append("")
        lines.append("")
        connection.send(content: Data(lines.joined(separator: "\r\n").utf8), completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
}

// MARK: - Native CPython 3.14 Source Host

/// Manages session-pooled native CPython 3.14 TVBox Spider execution on iOS (`MMPythonNativeBridge`)
/// with an embedded loopback HTTP `/proxy` server (`PythonLocalProxyServer`).
public actor PythonSourceHost {
    public static let shared = PythonSourceHost()

    private let transport: PythonNativeBridgeTransport
    private let proxyServer = PythonLocalProxyServer()
    private var openSessionsByKey: [String: String] = [:]
    private var proxyTokensBySessionId: [String: String] = [:]
    private var sessionAccessOrder: [String] = []

    public init(transport: PythonNativeBridgeTransport? = nil) {
        if let custom = transport {
            self.transport = custom
        } else {
            #if canImport(MarcoNativeBridges)
            self.transport = NativeBridgePythonTransport()
            #else
            self.transport = UnavailablePythonTransport()
            #endif
        }
    }

    public nonisolated var isRuntimeAvailable: Bool {
        transport.isAvailable
    }

    public nonisolated func runtimeStatus() -> PythonRuntimeStatus {
        transport.capabilities()
    }

    public static func virtualLocalConfigResponse(for urlString: String) -> VirtualLocalConfigPayload? {
        NetdiskCredentialSyncBridge.virtualLocalConfigResponse(for: urlString)
    }

    public func syncNetdiskSandboxFiles(from storage: IOSStorageManager? = nil) {
        let fm = FileManager.default
        guard let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            return
        }
        let stateDir = caches.appendingPathComponent("MarcoMovieIOS/python-state", isDirectory: true)
        let activeCreds: [String: String]
        let combinedObj: [String: Any]
        if let storage = storage {
            activeCreds = NetdiskCredentialSyncBridge.activeCredentialMap(storage: storage)
            combinedObj = NetdiskCredentialSyncBridge.buildCombinedConfigObject(storage: storage)
        } else {
            activeCreds = NetdiskCredentialSyncBridge.activeCredentialMap()
            combinedObj = NetdiskCredentialSyncBridge.buildCombinedConfigObject()
        }
        let tokenUrl = stateDir.appendingPathComponent("token.json")
        let wexUrl = stateDir.appendingPathComponent("wexfnwconfig.json")
        let centerUrl = stateDir.appendingPathComponent("config_center.json")
        let anyExisting = fm.fileExists(atPath: tokenUrl.path)
            || fm.fileExists(atPath: wexUrl.path)
            || fm.fileExists(atPath: centerUrl.path)
        guard !activeCreds.isEmpty || anyExisting else { return }

        try? fm.createDirectory(at: stateDir, withIntermediateDirectories: true)
        if JSONSerialization.isValidJSONObject(combinedObj),
           let data = try? JSONSerialization.data(withJSONObject: combinedObj, options: [.sortedKeys])
        {
            var lineData = data
            lineData.append(0x0A)
            try? lineData.write(to: tokenUrl, options: [.atomic])
            try? lineData.write(to: wexUrl, options: [.atomic])
            try? lineData.write(to: centerUrl, options: [.atomic])
        }
    }

    public func ensureSession(
        for site: CmsSite,
        scriptSource: String,
        proxyBaseURL: String? = nil
    ) async throws -> String {
        guard transport.isAvailable else {
            throw MarcoError.unsupported("当前轻量模式未嵌入 Python 运行库，请安装完整版 IPA")
        }
        let effectiveSite = NetdiskCredentialSyncBridge.injectNetdiskCredentials(into: site)
        let effectiveExt: String = {
            if let raw = effectiveSite.rawExtension, !raw.isEmpty {
                return (raw == site.rawExtension && effectiveSite.ext != site.ext) ? effectiveSite.ext : raw
            }
            return effectiveSite.ext
        }()

        let credFingerprint: String = {
            guard !effectiveSite.isEffectivelyPrivate else { return "private" }
            let map = NetdiskCredentialSyncBridge.activeCredentialMap()
            guard !map.isEmpty else { return "" }
            return map.keys.sorted().map { "\($0)=\(map[$0] ?? "")" }.joined(separator: "&")
        }()

        let sessionKey = "\(effectiveSite.subscriptionId)|\(effectiveSite.key)|\(effectiveSite.api)|\(effectiveExt.hashValue)|\(credFingerprint.hashValue)"
        if let existingId = openSessionsByKey[sessionKey] {
            touchSessionOrder(sessionKey)
            return existingId
        }

        let maxSessions = max(1, transport.capabilities().maxSessions)
        while openSessionsByKey.count >= maxSessions, let oldestKey = sessionAccessOrder.first {
            sessionAccessOrder.removeFirst()
            if let oldId = openSessionsByKey.removeValue(forKey: oldestKey) {
                if let oldToken = proxyTokensBySessionId.removeValue(forKey: oldId) {
                    proxyServer.unregister(token: oldToken)
                }
                await transport.closeSession(sessionId: oldId)
            }
        }

        let entryName = "spider.py"
        var packageFiles: [String: Data] = [entryName: Data(scriptSource.utf8)]
        if !effectiveSite.isEffectivelyPrivate {
            syncNetdiskSandboxFiles()
            if let tokenPayload = NetdiskCredentialSyncBridge.virtualLocalConfigResponse(
                for: "http://127.0.0.1:9978/file/token.json"
            ), !tokenPayload.data.isEmpty, tokenPayload.data.count <= 512 * 1024 {
                packageFiles["token.json"] = tokenPayload.data
            }
            if let wexPayload = NetdiskCredentialSyncBridge.virtualLocalConfigResponse(
                for: "http://127.0.0.1:9978/file/wexfnwconfig.json"
            ), !wexPayload.data.isEmpty, wexPayload.data.count <= 512 * 1024 {
                packageFiles["wexfnwconfig.json"] = wexPayload.data
            }
        }

        let pkg = try PythonPackageDescriptor(
            entryModule: entryName,
            files: packageFiles,
            extensionValue: effectiveExt,
            remoteUrl: effectiveSite.isHttpApi ? effectiveSite.api : nil,
            remoteHeaders: effectiveSite.headers
        )
        let sessionId = UUID().uuidString.lowercased()

        let resolvedProxyURL: String?
        var registeredToken: String?
        if let customProxy = proxyBaseURL?.trimmingCharacters(in: .whitespacesAndNewlines), !customProxy.isEmpty {
            resolvedProxyURL = customProxy
        } else {
            let transportRef = self.transport
            let sid = sessionId
            if let reg = try? await proxyServer.register(handler: { params in
                let argData = try JSONSerialization.data(withJSONObject: [params])
                let argsJson = String(decoding: argData, as: UTF8.self)
                let callId = PythonSourceHost.randomCallId()
                return try await transportRef.callSession(
                    sessionId: sid,
                    callId: callId,
                    method: "proxy",
                    argumentsJSON: argsJson,
                    timeoutMs: 18_000
                )
            }) {
                registeredToken = reg.token
                resolvedProxyURL = reg.proxyBaseURL
            } else {
                resolvedProxyURL = nil
            }
        }

        do {
            try await transport.openSession(sessionId: sessionId, package: pkg, proxyBaseURL: resolvedProxyURL)
        } catch {
            if let tok = registeredToken {
                proxyServer.unregister(token: tok)
            }
            throw error
        }

        openSessionsByKey[sessionKey] = sessionId
        if let tok = registeredToken {
            proxyTokensBySessionId[sessionId] = tok
        }
        touchSessionOrder(sessionKey)
        return sessionId
    }

    public func invoke(
        sessionId: String,
        method: String,
        arguments: [Any],
        timeoutMs: Int = 20_000
    ) async throws -> String {
        let argData = try JSONSerialization.data(withJSONObject: arguments)
        let argsJson = String(decoding: argData, as: UTF8.self)
        let callId = Self.randomCallId()
        return try await transport.callSession(
            sessionId: sessionId,
            callId: callId,
            method: method,
            argumentsJSON: argsJson,
            timeoutMs: min(max(1_000, timeoutMs), 45_000)
        )
    }

    public func homeContent(site: CmsSite, scriptSource: String) async throws -> SiteHomePayload {
        let sid = try await ensureSession(for: site, scriptSource: scriptSource)
        let rawHome = try await invoke(sessionId: sid, method: "home", arguments: [true])
        var categories = CmsParser.parseCategories(rawHome)
        var listing = try CmsParser.parseListing(rawHome)
        if listing.videos.isEmpty {
            if let rawVod = try? await invoke(sessionId: sid, method: "homeVod", arguments: []),
               let vodListing = try? CmsParser.parseListing(rawVod),
               !vodListing.videos.isEmpty
            {
                listing = vodListing
            } else if let firstCat = categories.first,
                      let catListing = try? await categoryContent(site: site, scriptSource: scriptSource, tid: firstCat.id, page: 1),
                      !catListing.videos.isEmpty
            {
                listing = catListing
            }
        }
        if categories.isEmpty && !listing.videos.isEmpty {
            categories = [CmsCategory(id: "all", name: "精选")]
        }
        return SiteHomePayload(categories: categories, listing: listing)
    }

    public func categoryContent(
        site: CmsSite,
        scriptSource: String,
        tid: String,
        page: Int = 1,
        extend: [String: String] = [:]
    ) async throws -> CmsListing {
        let sid = try await ensureSession(for: site, scriptSource: scriptSource)
        let raw = try await invoke(
            sessionId: sid,
            method: "category",
            arguments: [tid, "\(max(1, page))", true, extend]
        )
        return try CmsParser.parseListing(raw)
    }

    public func detailContent(site: CmsSite, scriptSource: String, ids: [String]) async throws -> CmsVideo? {
        let sid = try await ensureSession(for: site, scriptSource: scriptSource)
        let raw = try await invoke(sessionId: sid, method: "detail", arguments: [ids])
        return try CmsParser.parseListing(raw).videos.first
    }

    public func searchContent(site: CmsSite, scriptSource: String, keyword: String, page: Int = 1) async throws -> [CmsVideo] {
        let sid = try await ensureSession(for: site, scriptSource: scriptSource)
        let raw = try await invoke(sessionId: sid, method: "search", arguments: [keyword, false, "\(max(1, page))"])
        return try CmsParser.parseListing(raw).videos
    }

    public func playerContent(
        site: CmsSite,
        scriptSource: String,
        flag: String,
        id: String,
        vipFlags: [String] = []
    ) async throws -> JsResolvedPlayStream {
        let sid = try await ensureSession(for: site, scriptSource: scriptSource)
        let raw = try await invoke(sessionId: sid, method: "play", arguments: [flag, id, vipFlags])
        let cleaned = ConfigDecoder.stripJsonComments(raw)
        guard let obj = (try? JSONSerialization.jsonObject(with: Data(cleaned.utf8))) as? [String: Any] else {
            return JsResolvedPlayStream(url: id)
        }
        let url = (obj["url"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? id
        let rawParse = (obj["parse"] as? NSNumber)?.intValue
            ?? (obj["parse"] as? String).flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            ?? 0
        let rawJx = (obj["jx"] as? NSNumber)?.intValue
            ?? (obj["jx"] as? String).flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            ?? 0
        let parseFlag = rawParse != 0 ? rawParse : (rawJx != 0 ? 1 : 0)
        var hdrs: [String: String] = [:]
        if let hMap = (obj["header"] ?? obj["headers"]) as? [String: Any] {
            for (k, v) in hMap where !(v is NSNull) { hdrs[k] = String(describing: v) }
        } else if let hStr = (obj["header"] ?? obj["headers"]) as? String,
                  let hData = hStr.data(using: .utf8),
                  let hMap = (try? JSONSerialization.jsonObject(with: hData)) as? [String: Any]
        {
            for (k, v) in hMap where !(v is NSNull) { hdrs[k] = String(describing: v) }
        }
        return JsResolvedPlayStream(url: url, headers: hdrs, parse: parseFlag)
    }

    public func liveContent(site: CmsSite, scriptSource: String, url: String) async throws -> String {
        let sid = try await ensureSession(for: site, scriptSource: scriptSource)
        return try await invoke(sessionId: sid, method: "liveContent", arguments: [url])
    }

    public func closeAll() async {
        let allIds = Array(openSessionsByKey.values)
        openSessionsByKey.removeAll()
        proxyTokensBySessionId.removeAll()
        sessionAccessOrder.removeAll()
        proxyServer.stop()
        for sid in allIds {
            await transport.closeSession(sessionId: sid)
        }
    }

    private func touchSessionOrder(_ key: String) {
        if let idx = sessionAccessOrder.firstIndex(of: key) {
            sessionAccessOrder.remove(at: idx)
        }
        sessionAccessOrder.append(key)
    }

    private static func randomCallId() -> String {
        var bytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
}

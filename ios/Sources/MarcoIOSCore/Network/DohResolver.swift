// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import Darwin
import Foundation
import Network
import Security

/// System DNS first with bounded DoH fallback on resolution failure or DNS poisoning.
/// Preserves TLS SNI (`sec_protocol_options_set_tls_server_name`) and HTTP `Host` header
/// when dialing bootstrap DoH servers or resolved IP addresses directly.
public final class DohResolver: @unchecked Sendable {
    public typealias SystemLookupHandler = @Sendable (_ host: String) async throws -> [String]
    public typealias DohQueryHandler = @Sendable (_ endpointUrl: URL, _ bootstrapIp: String) async throws -> Data

    public struct DohProvider: Hashable, Sendable {
        public let endpoint: String
        public let bootstrapIp: String

        public init(endpoint: String, bootstrapIp: String) {
            self.endpoint = endpoint
            self.bootstrapIp = bootstrapIp
        }
    }

    public static let shared = DohResolver()

    public static let defaultProviders: [DohProvider] = [
        DohProvider(endpoint: "https://dns.alidns.com/resolve", bootstrapIp: "223.5.5.5"),
        DohProvider(endpoint: "https://cloudflare-dns.com/dns-query", bootstrapIp: "1.1.1.1"),
        DohProvider(endpoint: "https://dns.google/resolve", bootstrapIp: "8.8.8.8"),
    ]

    private static let maxCacheEntries = 128
    private static let maxDohResponseBytes = 65_536
    private static let maxHttpResponseBytes = 16 * 1024 * 1024
    private static let maxTtlSeconds: TimeInterval = 300

    private struct CacheEntry {
        let ips: [String]
        let expiresAt: Date
    }

    private let systemLookup: SystemLookupHandler
    private let dohQuery: DohQueryHandler?
    private let providers: [DohProvider]
    private let lookupTimeoutSeconds: TimeInterval
    private let queryTimeoutSeconds: TimeInterval
    private let now: @Sendable () -> Date

    private let cacheLock = NSLock()
    private var cache: [String: CacheEntry] = [:]
    private var cacheOrder: [String] = []
    private let networkQueue = DispatchQueue(label: "com.pilipala.marcomovie.doh", qos: .utility, attributes: .concurrent)

    public init(
        systemLookup: SystemLookupHandler? = nil,
        dohQuery: DohQueryHandler? = nil,
        providers: [DohProvider] = DohResolver.defaultProviders,
        lookupTimeoutSeconds: TimeInterval = 2.0,
        queryTimeoutSeconds: TimeInterval = 3.0,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.systemLookup = systemLookup ?? { host in
            try await Self.performSystemGetAddrInfo(host: host, timeoutSeconds: lookupTimeoutSeconds)
        }
        self.dohQuery = dohQuery
        self.providers = providers
        self.lookupTimeoutSeconds = max(0.2, lookupTimeoutSeconds)
        self.queryTimeoutSeconds = max(0.5, queryTimeoutSeconds)
        self.now = now
    }

    public func clearCache() {
        cacheLock.lock()
        cache.removeAll()
        cacheOrder.removeAll()
        cacheLock.unlock()
    }

    // MARK: - Resolution Entrypoint

    /// Resolves `host` to valid IP literals:
    /// 1. IP literal fast-path.
    /// 2. System DNS via `getaddrinfo` (2s timeout), rejecting bogon/poisoned IPs for public hosts.
    /// 3. Private/LAN leak guard (skips public DoH for single-label / `.local` / `.localhost` / `.lan` / `.invalid` / `.test` / `.example`).
    /// 4. FIFO cache (128 entries, TTL clamped 0...300s).
    /// 5. Sequential DoH providers over TLS+SNI to bootstrap IP with parallel A + AAAA queries and 8-hop CNAME chaining.
    public func resolve(host: String) async -> [String] {
        let cleanHost = Self.stripHostBrackets(host.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !cleanHost.isEmpty else { return [] }

        if Self.isIpLiteral(cleanHost) {
            return [cleanHost]
        }

        let normalized = Self.normalizeDnsName(cleanHost)
        let isPrivate = Self.isPrivateOrLocalHost(normalized)

        // 1. System DNS first (bounded timeout)
        if let systemIps = try? await runWithTimeout(seconds: lookupTimeoutSeconds, operation: { [systemLookup] in
            try await systemLookup(cleanHost)
        }) {
            if isPrivate {
                let valid = Self.dedupePreservingOrder(systemIps.filter { Self.isIpLiteral($0) })
                if !valid.isEmpty { return valid }
            } else {
                let valid = Self.dedupePreservingOrder(systemIps.filter {
                    Self.isIpLiteral($0) && !Self.isBogonOrPoisonedIp($0)
                })
                if !valid.isEmpty { return valid }
            }
        }

        // 2. Private/LAN names must never leak to public DoH resolvers.
        if isPrivate {
            return []
        }

        // 3. Public DoH resolution (with FIFO cache)
        return await resolveViaDohOnly(host: normalized)
    }

    /// Queries public DoH providers directly (bypassing system DNS), respecting the
    /// private/LAN leak guard and FIFO cache.
    public func resolveViaDohOnly(host: String) async -> [String] {
        let cleanHost = Self.stripHostBrackets(host.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !cleanHost.isEmpty else { return [] }
        if Self.isIpLiteral(cleanHost) {
            return [cleanHost]
        }
        let normalized = Self.normalizeDnsName(cleanHost)
        if Self.isPrivateOrLocalHost(normalized) {
            return []
        }

        if let cached = readCache(for: normalized) {
            return cached
        }

        for provider in providers {
            if Task.isCancelled { return [] }
            guard let baseEndpoint = URL(string: provider.endpoint) else { continue }

            let queryA = Self.buildDohQueryUrl(base: baseEndpoint, name: normalized, recordType: "A")
            let queryAAAA = Self.buildDohQueryUrl(base: baseEndpoint, name: normalized, recordType: "AAAA")

            async let rawA: Data? = {
                guard let url = queryA else { return nil }
                return try? await self.executeDohQuery(url: url, bootstrapIp: provider.bootstrapIp)
            }()
            async let rawAAAA: Data? = {
                guard let url = queryAAAA else { return nil }
                return try? await self.executeDohQuery(url: url, bootstrapIp: provider.bootstrapIp)
            }()

            let payloads = [await rawA, await rawAAAA].compactMap { $0 }
            if Task.isCancelled { return [] }

            var resolvedIps: [String] = []
            var seen = Set<String>()
            var minTtl = Self.maxTtlSeconds
            var sawRecord = false

            for payload in payloads {
                let parsed = Self.parseDohJsonResponse(payload, queriedName: normalized)
                for item in parsed {
                    sawRecord = true
                    if seen.insert(item.ip).inserted {
                        resolvedIps.append(item.ip)
                    }
                    let clamped = min(max(0, item.ttl), Self.maxTtlSeconds)
                    if clamped < minTtl {
                        minTtl = clamped
                    }
                }
            }

            if !resolvedIps.isEmpty {
                if sawRecord && minTtl > 0 {
                    writeCache(for: normalized, ips: resolvedIps, ttlSeconds: minTtl)
                }
                return resolvedIps
            }
        }

        return []
    }

    // MARK: - Direct IP HTTP/1.1 Fetch Over NWConnection (TLS SNI + Host Header)

    /// Executes an HTTP/1.1 request by connecting directly to one of `ips` using `Network.framework`
    /// while preserving original TLS SNI (`sec_protocol_options_set_tls_server_name`) and HTTP `Host:` header.
    /// Supports chunked transfer decoding, content-length framing, and gzip/deflate decompression.
    public func fetchOverResolvedIp(
        request: URLRequest,
        ips: [String],
        timeoutSeconds: TimeInterval = 12
    ) async throws -> (Data, HTTPURLResponse) {
        try Task.checkCancellation()
        guard let url = request.url,
              let scheme = url.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let rawHost = url.host,
              !rawHost.isEmpty
        else {
            throw MarcoError.invalidFormat("无效的 DoH 回退请求地址")
        }

        let host = Self.stripHostBrackets(rawHost)
        let isHttps = scheme == "https"
        let portNumber = UInt16(clamping: url.port ?? (isHttps ? 443 : 80))
        guard let nwPort = NWEndpoint.Port(rawValue: portNumber) else {
            throw MarcoError.invalidFormat("无效的目标端口")
        }

        let candidates = ips.filter { Self.isIpLiteral($0) }
        guard !candidates.isEmpty else {
            throw MarcoError.networkFailure("DoH 未解析出可用的目标 IP 地址")
        }

        let wireRequest = Self.buildHttp11RequestData(request: request, url: url, host: host, isHttps: isHttps, port: Int(portNumber))
        let isHead = (request.httpMethod ?? "GET").uppercased() == "HEAD"
        let perAttemptTimeout = max(2.0, timeoutSeconds)

        var lastError: Error = MarcoError.networkFailure("DoH 直连目标服务器失败")
        for ip in candidates {
            try Task.checkCancellation()
            do {
                let rawResponse = try await sendOverSingleIp(
                    ip: ip,
                    port: nwPort,
                    sniHost: isHttps ? host : nil,
                    wireRequest: wireRequest,
                    maxBytes: Self.maxHttpResponseBytes,
                    timeoutSeconds: perAttemptTimeout
                )
                return try Self.parseHttp11Response(rawResponse, requestUrl: url, isHead: isHead)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    // MARK: - Classification & Validation Helpers

    public static func stripHostBrackets(_ host: String) -> String {
        if host.hasPrefix("[") && host.hasSuffix("]") && host.count >= 2 {
            return String(host.dropFirst().dropLast())
        }
        return host
    }

    public static func normalizeDnsName(_ host: String) -> String {
        var name = stripHostBrackets(host).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while name.hasSuffix(".") {
            name.removeLast()
        }
        return name
    }

    public static func isPrivateOrLocalHost(_ host: String) -> Bool {
        let name = normalizeDnsName(host)
        if name.isEmpty || !name.contains(".") {
            return true
        }
        let blockedSuffixes = [".local", ".localhost", ".lan", ".invalid", ".test", ".example"]
        return blockedSuffixes.contains { name.hasSuffix($0) }
    }

    public static func isIpLiteral(_ text: String) -> Bool {
        isIPv4Literal(text) || isIPv6Literal(text)
    }

    public static func isIPv4Literal(_ text: String) -> Bool {
        var addr = in_addr()
        return text.withCString { inet_pton(AF_INET, $0, &addr) == 1 }
    }

    public static func isIPv6Literal(_ text: String) -> Bool {
        let stripped = stripHostBrackets(text)
        var addr = in6_addr()
        return stripped.withCString { inet_pton(AF_INET6, $0, &addr) == 1 }
    }

    /// Rejects bogon/poisoned DNS answers: `0.0.0.0/8`, `127.0.0.0/8`, `198.18.0.0/15`,
    /// `240.0.0.0/4`, `::`, `::1`, and IPv4-mapped IPv6 equivalents.
    public static func isBogonOrPoisonedIp(_ ip: String) -> Bool {
        let clean = stripHostBrackets(ip.trimmingCharacters(in: .whitespacesAndNewlines))
        var v4 = in_addr()
        if clean.withCString({ inet_pton(AF_INET, $0, &v4) == 1 }) {
            let hostOrder = UInt32(bigEndian: v4.s_addr)
            let b0 = UInt8((hostOrder >> 24) & 0xFF)
            let b1 = UInt8((hostOrder >> 16) & 0xFF)
            return isBogonIPv4(b0: b0, b1: b1)
        }

        var v6 = in6_addr()
        if clean.withCString({ inet_pton(AF_INET6, $0, &v6) == 1 }) {
            let bytes = withUnsafeBytes(of: &v6) { Array($0) }
            guard bytes.count == 16 else { return true }
            let allZero = bytes.allSatisfy { $0 == 0 }
            if allZero { return true } // ::
            let isLoopback = bytes[0..<15].allSatisfy { $0 == 0 } && bytes[15] == 1
            if isLoopback { return true } // ::1
            // IPv4-mapped IPv6 (::ffff:a.b.c.d)
            let isV4Mapped = bytes[0..<10].allSatisfy { $0 == 0 } && bytes[10] == 0xFF && bytes[11] == 0xFF
            if isV4Mapped {
                return isBogonIPv4(b0: bytes[12], b1: bytes[13])
            }
            return false
        }
        return true
    }

    private static func isBogonIPv4(b0: UInt8, b1: UInt8) -> Bool {
        if b0 == 0 { return true } // 0.0.0.0/8
        if b0 == 127 { return true } // 127.0.0.0/8
        if b0 == 198 && (b1 == 18 || b1 == 19) { return true } // 198.18.0.0/15
        if b0 >= 240 { return true } // 240.0.0.0/4
        return false
    }

    // MARK: - DoH JSON Parsing

    internal static func parseDohJsonResponse(_ data: Data, queriedName: String) -> [(ip: String, ttl: TimeInterval)] {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return []
        }
        let status = (root["Status"] as? NSNumber)?.intValue ?? -1
        let truncated = (root["TC"] as? Bool) ?? false
        guard status == 0, !truncated, let answers = root["Answer"] as? [[String: Any]] else {
            return []
        }

        var owners: Set<String> = [normalizeDnsName(queriedName)]
        // Follow CNAME chains up to 8 hops
        for _ in 0..<8 {
            var addedAny = false
            for record in answers {
                let recordType = (record["type"] as? NSNumber)?.intValue ?? 0
                guard recordType == 5 else { continue }
                let recName = normalizeDnsName(stringValue(record["name"]))
                guard owners.contains(recName) else { continue }
                let target = normalizeDnsName(stringValue(record["data"]))
                if !target.isEmpty && owners.insert(target).inserted {
                    addedAny = true
                }
            }
            if !addedAny { break }
        }

        var results: [(ip: String, ttl: TimeInterval)] = []
        var seen = Set<String>()
        for record in answers {
            let recordType = (record["type"] as? NSNumber)?.intValue ?? 0
            guard recordType == 1 || recordType == 28 else { continue }
            let recName = normalizeDnsName(stringValue(record["name"]))
            guard owners.contains(recName) else { continue }

            let rawIp = stripHostBrackets(stringValue(record["data"]))
            guard !rawIp.isEmpty else { continue }
            if recordType == 1 && !isIPv4Literal(rawIp) { continue }
            if recordType == 28 && !isIPv6Literal(rawIp) { continue }
            if isBogonOrPoisonedIp(rawIp) { continue }

            let ttlValue: TimeInterval
            if let num = record["TTL"] as? NSNumber {
                ttlValue = num.doubleValue
            } else if let s = record["TTL"] as? String, let parsed = Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) {
                ttlValue = parsed
            } else {
                ttlValue = 0
            }
            if seen.insert(rawIp).inserted {
                results.append((ip: rawIp, ttl: ttlValue))
            }
        }
        return results
    }

    // MARK: - Internal Transport & Cache Helpers

    private func executeDohQuery(url: URL, bootstrapIp: String) async throws -> Data {
        if let dohQuery = dohQuery {
            return try await runWithTimeout(seconds: queryTimeoutSeconds) {
                try await dohQuery(url, bootstrapIp)
            }
        }

        guard let host = url.host, !host.isEmpty else {
            throw MarcoError.invalidFormat("DoH 服务端点地址无效")
        }
        let isHttps = url.scheme?.lowercased() == "https"
        let portVal = UInt16(clamping: url.port ?? (isHttps ? 443 : 80))
        guard let nwPort = NWEndpoint.Port(rawValue: portVal) else {
            throw MarcoError.invalidFormat("DoH 端口无效")
        }

        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: queryTimeoutSeconds)
        req.httpMethod = "GET"
        req.setValue("application/dns-json", forHTTPHeaderField: "Accept")
        req.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        let wire = Self.buildHttp11RequestData(request: req, url: url, host: host, isHttps: isHttps, port: Int(portVal))

        let raw = try await sendOverSingleIp(
            ip: bootstrapIp,
            port: nwPort,
            sniHost: isHttps ? host : nil,
            wireRequest: wire,
            maxBytes: Self.maxDohResponseBytes + 8192,
            timeoutSeconds: queryTimeoutSeconds
        )
        let (body, http) = try Self.parseHttp11Response(raw, requestUrl: url, isHead: false)
        guard http.statusCode == 200, body.count <= Self.maxDohResponseBytes else {
            throw MarcoError.networkFailure("DoH 响应无效（HTTP \(http.statusCode)）")
        }
        return body
    }

    private final class DirectSocketTransfer: @unchecked Sendable {
        private let connection: NWConnection
        private let queue: DispatchQueue
        private let wireRequest: Data
        private let maxBytes: Int
        private let timeoutSeconds: TimeInterval
        private let continuation: CheckedContinuation<Data, Error>
        private let once = MarcoOnceFlag()
        private let timer: DispatchSourceTimer
        private var buffer = Data()

        init(
            connection: NWConnection,
            queue: DispatchQueue,
            wireRequest: Data,
            maxBytes: Int,
            timeoutSeconds: TimeInterval,
            continuation: CheckedContinuation<Data, Error>
        ) {
            self.connection = connection
            self.queue = queue
            self.wireRequest = wireRequest
            self.maxBytes = maxBytes
            self.timeoutSeconds = timeoutSeconds
            self.continuation = continuation
            self.timer = DispatchSource.makeTimerSource(queue: queue)
        }

        func start() {
            timer.schedule(deadline: .now() + timeoutSeconds)
            timer.setEventHandler {
                self.finish(.failure(MarcoError.networkFailure("直连请求超时")))
            }
            timer.resume()

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    self.connection.send(content: self.wireRequest, completion: .contentProcessed { sendErr in
                        if let sendErr = sendErr {
                            self.finish(.failure(sendErr))
                        } else {
                            self.receiveNextChunk()
                        }
                    })
                case .failed(let err):
                    self.finish(.failure(err))
                case .waiting(let err):
                    self.finish(.failure(err))
                case .cancelled:
                    self.finish(.failure(CancellationError()))
                default:
                    break
                }
            }
            connection.start(queue: queue)
        }

        private func receiveNextChunk() {
            connection.receive(minimumIncompleteLength: 1, maximumLength: 32_768) { content, _, isComplete, error in
                if let content = content, !content.isEmpty {
                    if self.buffer.count + content.count > self.maxBytes {
                        self.finish(.failure(MarcoError.networkFailure("直连响应超过大小上限")))
                        return
                    }
                    self.buffer.append(content)
                }
                if isComplete {
                    self.finish(.success(self.buffer))
                    return
                }
                if let error = error {
                    if !self.buffer.isEmpty {
                        self.finish(.success(self.buffer))
                    } else {
                        self.finish(.failure(error))
                    }
                    return
                }
                self.receiveNextChunk()
            }
        }

        private func finish(_ result: Result<Data, Error>) {
            guard once.tryClaim() else { return }
            timer.setEventHandler(handler: nil)
            timer.cancel()
            connection.stateUpdateHandler = nil
            connection.cancel()
            continuation.resume(with: result)
        }
    }

    private func sendOverSingleIp(
        ip: String,
        port: NWEndpoint.Port,
        sniHost: String?,
        wireRequest: Data,
        maxBytes: Int,
        timeoutSeconds: TimeInterval
    ) async throws -> Data {
        try Task.checkCancellation()
        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.connectionTimeout = max(1, Int(ceil(timeoutSeconds)))

        let parameters: NWParameters
        if let sniHost = sniHost, !sniHost.isEmpty {
            let tlsOptions = NWProtocolTLS.Options()
            sniHost.withCString { cHost in
                sec_protocol_options_set_tls_server_name(tlsOptions.securityProtocolOptions, cHost)
            }
            parameters = NWParameters(tls: tlsOptions, tcp: tcpOptions)
        } else {
            parameters = NWParameters(tls: nil, tcp: tcpOptions)
        }

        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(ip), port: port)
        let connection = NWConnection(to: endpoint, using: parameters)
        let queue = self.networkQueue

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let transfer = DirectSocketTransfer(
                    connection: connection,
                    queue: queue,
                    wireRequest: wireRequest,
                    maxBytes: maxBytes,
                    timeoutSeconds: timeoutSeconds,
                    continuation: continuation
                )
                transfer.start()
            }
        } onCancel: {
            connection.cancel()
        }
    }

    private static func buildDohQueryUrl(base: URL, name: String, recordType: String) -> URL? {
        guard var comps = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return nil }
        var items = comps.queryItems ?? []
        items.append(URLQueryItem(name: "name", value: name))
        items.append(URLQueryItem(name: "type", value: recordType))
        comps.queryItems = items
        return comps.url
    }

    private static func buildHttp11RequestData(
        request: URLRequest,
        url: URL,
        host: String,
        isHttps: Bool,
        port: Int
    ) -> Data {
        let method = (request.httpMethod ?? "GET").uppercased()
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        var target = comps?.percentEncodedPath ?? url.path
        if target.isEmpty { target = "/" }
        if let query = comps?.percentEncodedQuery, !query.isEmpty {
            target += "?\(query)"
        }

        let isDefaultPort = (isHttps && port == 443) || (!isHttps && port == 80)
        let formattedHost = host.contains(":") ? "[\(host)]" : host
        let hostHeader = isDefaultPort ? formattedHost : "\(formattedHost):\(port)"

        var lines: [String] = ["\(method) \(target) HTTP/1.1", "Host: \(hostHeader)"]
        var hasAcceptEncoding = false
        var hasUserAgent = false

        if let fields = request.allHTTPHeaderFields {
            for (k, v) in fields {
                let cleanK = k.replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: "").trimmingCharacters(in: .whitespaces)
                let cleanV = v.replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: "").trimmingCharacters(in: .whitespaces)
                guard !cleanK.isEmpty else { continue }
                let lower = cleanK.lowercased()
                if lower == "host" || lower == "connection" || lower == "content-length" { continue }
                if lower == "accept-encoding" { hasAcceptEncoding = true }
                if lower == "user-agent" { hasUserAgent = true }
                lines.append("\(cleanK): \(cleanV)")
            }
        }
        if !hasUserAgent {
            lines.append("User-Agent: Mozilla/5.0")
        }
        if !hasAcceptEncoding {
            lines.append("Accept-Encoding: gzip, identity")
        }
        let body = request.httpBody ?? Data()
        if !body.isEmpty || method == "POST" || method == "PUT" || method == "PATCH" {
            lines.append("Content-Length: \(body.count)")
        }
        lines.append("Connection: close")
        lines.append("")
        lines.append("")

        var wire = Data(lines.joined(separator: "\r\n").utf8)
        if !body.isEmpty {
            wire.append(body)
        }
        return wire
    }

    internal static func parseHttp11Response(
        _ raw: Data,
        requestUrl: URL,
        isHead: Bool
    ) throws -> (Data, HTTPURLResponse) {
        let crlfDelimiter = Data("\r\n\r\n".utf8)
        let lfDelimiter = Data("\n\n".utf8)
        let headerRange: Range<Data.Index>
        let lineSep: String
        if let r = raw.range(of: crlfDelimiter) {
            headerRange = r
            lineSep = "\r\n"
        } else if let r = raw.range(of: lfDelimiter) {
            headerRange = r
            lineSep = "\n"
        } else {
            throw MarcoError.networkFailure("HTTP/1.1 响应头不完整")
        }

        let headerText = String(decoding: raw.subdata(in: raw.startIndex..<headerRange.lowerBound), as: UTF8.self)
        let headerLines = headerText.components(separatedBy: lineSep)
        guard let statusLine = headerLines.first else {
            throw MarcoError.networkFailure("HTTP/1.1 缺少状态行")
        }
        let statusParts = statusLine.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
        guard statusParts.count >= 2, let statusCode = Int(statusParts[1]) else {
            throw MarcoError.networkFailure("HTTP/1.1 状态码无效")
        }

        var headers: [String: String] = [:]
        var lowerHeaders: [String: String] = [:]
        for line in headerLines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty else { continue }
            let lower = key.lowercased()
            if let existing = lowerHeaders[lower] {
                let joined = "\(existing), \(value)"
                lowerHeaders[lower] = joined
                if let existingKey = headers.keys.first(where: { $0.lowercased() == lower }) {
                    headers[existingKey] = joined
                } else {
                    headers[key] = joined
                }
            } else {
                headers[key] = value
                lowerHeaders[lower] = value
            }
        }

        var bodyData = isHead ? Data() : raw.subdata(in: headerRange.upperBound..<raw.endIndex)
        if !isHead {
            let transferEncoding = (lowerHeaders["transfer-encoding"] ?? "").lowercased()
            if transferEncoding.contains("chunked") {
                bodyData = decodeChunkedBody(bodyData)
            } else if let clStr = lowerHeaders["content-length"],
                      let contentLength = Int(clStr.trimmingCharacters(in: .whitespaces)),
                      contentLength >= 0,
                      bodyData.count > contentLength
            {
                bodyData = bodyData.prefix(contentLength)
            }

            let contentEncoding = (lowerHeaders["content-encoding"] ?? "").lowercased()
            if contentEncoding.contains("gzip") || contentEncoding.contains("deflate") {
                let inflated = ConfigDecoder.gunzipIfNeeded(bodyData)
                if inflated.count != bodyData.count || !contentEncoding.contains("deflate") {
                    bodyData = inflated
                } else if let rawDeflate = ConfigDecoder.decompressDeflate(bodyData) {
                    bodyData = rawDeflate
                }
            }
        }

        guard let response = HTTPURLResponse(
            url: requestUrl,
            statusCode: statusCode,
            httpVersion: "HTTP/1.1",
            headerFields: headers
        ) else {
            throw MarcoError.networkFailure("无法构造 HTTPURLResponse")
        }
        return (bodyData, response)
    }

    internal static func decodeChunkedBody(_ data: Data) -> Data {
        var out = Data()
        var cursor = data.startIndex
        let crlf = Data("\r\n".utf8)

        while cursor < data.endIndex {
            guard let lineEnd = data.range(of: crlf, in: cursor..<data.endIndex) else {
                break
            }
            let sizeLine = String(decoding: data.subdata(in: cursor..<lineEnd.lowerBound), as: UTF8.self)
            let hexPart = sizeLine.split(separator: ";", maxSplits: 1).first.map(String.init) ?? ""
            guard let chunkSize = Int(hexPart.trimmingCharacters(in: .whitespacesAndNewlines), radix: 16) else {
                break
            }
            cursor = lineEnd.upperBound
            if chunkSize == 0 {
                break
            }
            guard cursor + chunkSize <= data.endIndex else {
                out.append(data.subdata(in: cursor..<data.endIndex))
                break
            }
            out.append(data.subdata(in: cursor..<(cursor + chunkSize)))
            cursor += chunkSize
            if cursor + 2 <= data.endIndex && data[cursor] == 0x0D && data[cursor + 1] == 0x0A {
                cursor += 2
            }
        }
        return out
    }

    private static func performSystemGetAddrInfo(host: String, timeoutSeconds: TimeInterval) async throws -> [String] {
        try await withCheckedThrowingContinuation { continuation in
            let once = MarcoOnceFlag()
            let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global(qos: .utility))
            timer.schedule(deadline: .now() + timeoutSeconds)
            timer.setEventHandler {
                guard once.tryClaim() else { return }
                timer.cancel()
                continuation.resume(throwing: MarcoError.networkFailure("系统 DNS 查询超时"))
            }
            timer.resume()

            DispatchQueue.global(qos: .utility).async {
                var hints = addrinfo()
                hints.ai_family = AF_UNSPEC
                hints.ai_socktype = SOCK_STREAM
                var resultPtr: UnsafeMutablePointer<addrinfo>?
                let rc = getaddrinfo(host, nil, &hints, &resultPtr)
                guard rc == 0, let head = resultPtr else {
                    if once.tryClaim() {
                        timer.cancel()
                        continuation.resume(throwing: MarcoError.networkFailure("系统 DNS 解析失败"))
                    }
                    return
                }
                defer { freeaddrinfo(head) }

                var ips: [String] = []
                var seen = Set<String>()
                var current: UnsafeMutablePointer<addrinfo>? = head
                while let ptr = current {
                    let info = ptr.pointee
                    if let sockaddr = info.ai_addr {
                        if info.ai_family == AF_INET {
                            var sin = sockaddr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee }
                            var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                            if inet_ntop(AF_INET, &sin.sin_addr, &buf, socklen_t(INET_ADDRSTRLEN)) != nil {
                                let ip = String(cString: buf)
                                if seen.insert(ip).inserted { ips.append(ip) }
                            }
                        } else if info.ai_family == AF_INET6 {
                            var sin6 = sockaddr.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { $0.pointee }
                            var buf = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
                            if inet_ntop(AF_INET6, &sin6.sin6_addr, &buf, socklen_t(INET6_ADDRSTRLEN)) != nil {
                                let ip = String(cString: buf)
                                if seen.insert(ip).inserted { ips.append(ip) }
                            }
                        }
                    }
                    current = info.ai_next
                }
                if once.tryClaim() {
                    timer.cancel()
                    continuation.resume(returning: ips)
                }
            }
        }
    }

    private func runWithTimeout<T: Sendable>(
        seconds: TimeInterval,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        let ns = UInt64(max(100_000_000, seconds * 1_000_000_000))
        return try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }
            group.addTask {
                try await Task.sleep(nanoseconds: ns)
                throw MarcoError.networkFailure("DNS 查询超时")
            }
            defer { group.cancelAll() }
            guard let first = try await group.next() else {
                throw MarcoError.networkFailure("DNS 查询已取消")
            }
            return first
        }
    }

    private func readCache(for host: String) -> [String]? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        guard let entry = cache[host] else { return nil }
        if now() < entry.expiresAt {
            return entry.ips
        }
        cache.removeValue(forKey: host)
        cacheOrder.removeAll { $0 == host }
        return nil
    }

    private func writeCache(for host: String, ips: [String], ttlSeconds: TimeInterval) {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if cache[host] == nil {
            while cacheOrder.count >= Self.maxCacheEntries {
                let oldest = cacheOrder.removeFirst()
                cache.removeValue(forKey: oldest)
            }
            cacheOrder.append(host)
        }
        cache[host] = CacheEntry(ips: ips, expiresAt: now().addingTimeInterval(ttlSeconds))
    }

    private static func dedupePreservingOrder(_ items: [String]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for item in items where seen.insert(item).inserted {
            out.append(item)
        }
        return out
    }

    private static func stringValue(_ any: Any?) -> String {
        guard let any = any, !(any is NSNull) else { return "" }
        if let s = any as? String { return s.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let n = any as? NSNumber { return n.stringValue }
        return ""
    }
}

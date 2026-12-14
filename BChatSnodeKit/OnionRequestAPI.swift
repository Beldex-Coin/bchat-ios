import CryptoSwift
import PromiseKit
import BChatUtilitiesKit

/// See the "Onion Requests" section of [The BChat Whitepaper](https://arxiv.org/pdf/2002.04609.pdf) for more information.
public enum OnionRequestAPI {
    private static var buildPathsPromises: [UInt:Promise<[Path]>] = [:]
    /// - Note: Should only be accessed from `Threading.workQueue` to avoid race conditions.
    private static var pathFailureCount: [Path:UInt] = [:]
    /// - Note: Should only be accessed from `Threading.workQueue` to avoid race conditions.
    private static var snodeFailureCount: [Snode:UInt] = [:]
    /// - Note: Should only be accessed from `Threading.workQueue` to avoid race conditions.
    public static var guardSnodes: Set<Snode> = []
    public static var paths: [Path] = [] // Not a set to ensure we consistently show the same path to the user
    
    // MARK: Settings
    public static let maxRequestSize = 10_000_000 // 10 MB
    /// The number of times a path can fail before it's replaced.
    private static let pathFailureThreshold: UInt = 3
    /// The number of times a snode can fail before it's replaced.
    private static let snodeFailureThreshold: UInt = 3
    /// The number of paths to maintain.
    public static let targetPathCount: UInt = 2
    
    /// The number of guard snodes required to maintain `targetPathCount` paths.
    private static var targetGuardSnodeCount: UInt { return targetPathCount } // One per path
    
    // MARK: Destination
    public enum Destination : CustomStringConvertible {
        case snode(Snode)
        case server(host: String, target: String, x25519PublicKey: String, scheme: String?, port: UInt16?)
        
        public var description: String {
            switch self {
            case .snode(let snode): return "Master node \(snode.ip):\(snode.port)"
            case .server(let host, _, _, _, _): return host
            }
        }
    }
    
    // MARK: Error
    public enum Error : LocalizedError {
        case httpRequestFailedAtDestination(statusCode: UInt, json: JSON, destination: Destination)
        case insufficientSnodes
        case invalidURL
        case missingSnodeVersion
        case snodePublicKeySetMissing
        case unsupportedSnodeVersion(String)
        
        public var errorDescription: String? {
            switch self {
            case .httpRequestFailedAtDestination(let statusCode, _, let destination):
                if statusCode == 429 {
                    return NSLocalizedString("ERROR_RATE_LIMITED", comment: "")
                } else {
                    return "HTTP request failed at destination (\(destination)) with status code: \(statusCode)."
                }
            case .insufficientSnodes: return "Couldn't find enough Master Nodes to build a path."
            case .invalidURL: return NSLocalizedString("ERROR_INVALID_URL", comment: "")
            case .missingSnodeVersion: return "Missing Master Node version."
            case .snodePublicKeySetMissing: return "Missing Master Node public key set."
            case .unsupportedSnodeVersion(let version): return "Unsupported Master Node version: \(version)."
            }
        }
    }
    
    // MARK: Path
    public typealias Path = [Snode]
    
    // MARK: Onion Building Result
    private typealias OnionBuildingResult = (guardSnode: Snode, finalEncryptionResult: AESGCM.EncryptionResult, destinationSymmetricKey: Data)
    
    // MARK: Private API
    /// Tests the given snode. The returned promise errors out if the snode is faulty; the promise is fulfilled otherwise.
    private static func testSnode(_ snode: Snode) -> Promise<Void> {
        let (promise, seal) = Promise<Void>.pending()
        DispatchQueue.global(qos: .userInitiated).async {
            let url = "\(snode.address):\(snode.port)/get_stats/v1"
            let timeout: TimeInterval = 3 // Use a shorter timeout for testing
            HTTP.execute(.get, url, timeout: timeout).done2 { json in
                guard let version = json["version"] as? String else { return seal.reject(Error.missingSnodeVersion) }
                if version >= "2.0.7" {
                    seal.fulfill(())
                } else {
                    SNLog("Unsupported mnode version: \(version).")
                    seal.reject(Error.unsupportedSnodeVersion(version))
                }
            }.catch2 { error in
                seal.reject(error)
            }
        }
        return promise
    }
    
    /// Finds `targetGuardSnodeCount` guard snodes to use for path building. The returned promise errors out with `Error.insufficientSnodes`
    /// if not enough (reliable) snodes are available.
    private static func getGuardSnodes(reusing reusableGuardSnodes: [Snode]) -> Promise<Set<Snode>> {
        if guardSnodes.count >= targetGuardSnodeCount {
            return Promise<Set<Snode>> { $0.fulfill(guardSnodes) }
        } else {
            SNLog("Populating guard mnode cache.")
            var unusedSnodes = SnodeAPI.snodePool.subtracting(reusableGuardSnodes) // Sync on BeldexAPI.workQueue
            let reusableGuardSnodeCount = UInt(reusableGuardSnodes.count)
            guard unusedSnodes.count >= (targetGuardSnodeCount - reusableGuardSnodeCount) else { return Promise(error: Error.insufficientSnodes) }
            func getGuardSnode() -> Promise<Snode> {
                // randomElement() uses the system's default random generator, which is cryptographically secure
                guard let candidate = unusedSnodes.randomElement() else { return Promise<Snode> { $0.reject(Error.insufficientSnodes) } }
                unusedSnodes.remove(candidate) // All used snodes should be unique
                SNLog("Testing guard mnode: \(candidate).")
                // Loop until a reliable guard snode is found
                return testSnode(candidate).map2 { candidate }.recover(on: DispatchQueue.main) { _ in
                    withDelay(0.1, completionQueue: Threading.workQueue) { getGuardSnode() }
                }
            }
            let promises = (0..<(targetGuardSnodeCount - reusableGuardSnodeCount)).map { _ in getGuardSnode() }
            return when(fulfilled: promises).map2 { guardSnodes in
                let guardSnodesAsSet = Set(guardSnodes + reusableGuardSnodes)
                OnionRequestAPI.guardSnodes = guardSnodesAsSet
                return guardSnodesAsSet
            }
        }
    }
    
    /// Builds and returns `targetPathCount` paths of the given size. The returned promise errors out
    /// with `Error.insufficientSnodes` if not enough (reliable) snodes are available.
    ///
    /// - Note: The cache holds paths of mixed sizes at once (e.g. 1-hop chat paths beside always-3-hop
    ///   social group paths), so only paths of the requested size are replaced.
    @discardableResult
    private static func buildPaths(reusing reusablePaths: [Path], pathSize: UInt) -> Promise<[Path]> {
        if let existingBuildPathsPromise = buildPathsPromises[pathSize] { return existingBuildPathsPromise }
        SNLog("Building onion request paths of size \(pathSize).")
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .buildingPaths, object: nil)
        }
        let reusableGuardSnodes = reusablePaths.map { $0[0] }
        let promise: Promise<[Path]> = getGuardSnodes(reusing: reusableGuardSnodes).map2 { guardSnodes -> [Path] in
            var unusedSnodes = SnodeAPI.snodePool.subtracting(guardSnodes).subtracting(reusablePaths.flatMap { $0 })
            let reusableGuardSnodeCount = UInt(reusableGuardSnodes.count)
            let pathSnodeCount = (targetGuardSnodeCount - reusableGuardSnodeCount) * pathSize - (targetGuardSnodeCount - reusableGuardSnodeCount)
            guard unusedSnodes.count >= pathSnodeCount else { throw Error.insufficientSnodes }
            // Don't test path snodes as this would reveal the user's IP to them
            return guardSnodes.subtracting(reusableGuardSnodes).map { guardSnode in
                let result = [ guardSnode ] + (0..<(pathSize - 1)).map { _ in
                    // randomElement() uses the system's default random generator, which is cryptographically secure
                    let pathSnode = unusedSnodes.randomElement()! // Safe because of the pathSnodeCount check above
                    unusedSnodes.remove(pathSnode) // All used snodes should be unique
                    return pathSnode
                }
                SNLog("Built new onion request path: \(result.prettifiedDescription).")
                return result
            }
        }.map2 { newPaths in
            // Replace only the paths of this size, keeping paths of other sizes intact.
            let otherPaths = OnionRequestAPI.paths.filter { $0.count != Int(pathSize) }
            let mergedPaths = newPaths + reusablePaths + otherPaths
            OnionRequestAPI.paths = mergedPaths
            SNSnodeKitConfiguration.shared.storage.writeSync { transaction in
                SNLog("Persisting onion request paths to database.")
                SNSnodeKitConfiguration.shared.storage.setOnionRequestPaths(to: mergedPaths, using: transaction)
            }
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .pathsBuilt, object: nil)
            }
            return newPaths
        }
        promise.done2 { _ in buildPathsPromises[pathSize] = nil }
        promise.catch2 { _ in buildPathsPromises[pathSize] = nil }
        buildPathsPromises[pathSize] = promise
        return promise
    }
    
    /// Returns a `Path` (of the requested size) to be used for building an onion request. Builds new
    /// paths as needed.
    private static func getPath(excluding snode: Snode?, pathSize: UInt) -> Promise<Path> {
        guard pathSize >= 1 else { preconditionFailure("Can't build path of size zero.") }
        var paths = OnionRequestAPI.paths.filter { $0.count == Int(pathSize) }
        if paths.isEmpty {
            let persistedPaths = SNSnodeKitConfiguration.shared.storage.getOnionRequestPaths().filter { $0.count == Int(pathSize) }
            if !persistedPaths.isEmpty {
                paths = persistedPaths
                let otherPaths = OnionRequestAPI.paths.filter { $0.count != Int(pathSize) }
                OnionRequestAPI.paths = persistedPaths + otherPaths
                guardSnodes.formUnion(persistedPaths.map { $0[0] })
            }
        }
        // randomElement() uses the system's default random generator, which is cryptographically secure
        if paths.count >= targetPathCount {
            if let snode = snode {
                let filteredPaths = paths.filter { !$0.contains(snode) }
                if let randomElement = filteredPaths.randomElement() {
                    return Promise { $0.fulfill(randomElement) }
                } else {
                    return Promise { $0.fulfill(paths.randomElement()!) }
                }
            } else {
                return Promise { $0.fulfill(paths.randomElement()!) }
            }
        } else if !paths.isEmpty {
            if let snode = snode {
                if let path = paths.first(where: { !$0.contains(snode) }) {
                    buildPaths(reusing: paths, pathSize: pathSize) // Re-build paths in the background
                    return Promise { $0.fulfill(path) }
                } else {
                    return buildPaths(reusing: paths, pathSize: pathSize).map2 { paths in
                        if let randomPath = paths.filter({ !$0.contains(snode) }).randomElement() {
                            return randomPath
                        } else {
                            throw Error.insufficientSnodes
                        }
                    }
                }
            } else {
                buildPaths(reusing: paths, pathSize: pathSize) // Re-build paths in the background
                return Promise { $0.fulfill(paths.randomElement()!) }
            }
        } else {
            return buildPaths(reusing: [], pathSize: pathSize).map2 { paths in
                if let snode = snode {
                    if let path = paths.filter({ !$0.contains(snode) }).randomElement() {
                        return path
                    } else {
                        throw Error.insufficientSnodes
                    }
                } else {
                    return paths.randomElement()!
                }
            }
        }
    }
    
    private static func dropGuardSnode(_ snode: Snode) {
#if DEBUG
        dispatchPrecondition(condition: .onQueue(Threading.workQueue))
#endif
        guardSnodes = guardSnodes.filter { $0 != snode }
    }
    
    private static func drop(_ snode: Snode) throws {
#if DEBUG
        dispatchPrecondition(condition: .onQueue(Threading.workQueue))
#endif
        // We repair the path here because we can do it sync. In the case where we drop a whole
        // path we leave the re-building up to getPath(excluding:) because re-building the path
        // in that case is async.
        OnionRequestAPI.snodeFailureCount[snode] = 0
        var oldPaths = paths
        guard let pathIndex = oldPaths.firstIndex(where: { $0.contains(snode) }) else { return }
        var path = oldPaths[pathIndex]
        guard let snodeIndex = path.firstIndex(of: snode) else { return }
        path.remove(at: snodeIndex)
        let unusedSnodes = SnodeAPI.snodePool.subtracting(oldPaths.flatMap { $0 })
        guard !unusedSnodes.isEmpty else { throw Error.insufficientSnodes }
        // randomElement() uses the system's default random generator, which is cryptographically secure
        path.append(unusedSnodes.randomElement()!)
        // Don't test the new snode as this would reveal the user's IP
        oldPaths.remove(at: pathIndex)
        let newPaths = oldPaths + [ path ]
        paths = newPaths
        SNSnodeKitConfiguration.shared.storage.writeSync { transaction in
            SNLog("Persisting onion request paths to database.")
            SNSnodeKitConfiguration.shared.storage.setOnionRequestPaths(to: newPaths, using: transaction)
        }
    }
    
    private static func drop(_ path: Path) {
#if DEBUG
        dispatchPrecondition(condition: .onQueue(Threading.workQueue))
#endif
        OnionRequestAPI.pathFailureCount[path] = 0
        var paths = OnionRequestAPI.paths
        guard let pathIndex = paths.firstIndex(of: path) else { return }
        paths.remove(at: pathIndex)
        OnionRequestAPI.paths = paths
        SNSnodeKitConfiguration.shared.storage.writeSync { transaction in
            if !paths.isEmpty {
                SNLog("Persisting onion request paths to database.")
                SNSnodeKitConfiguration.shared.storage.setOnionRequestPaths(to: paths, using: transaction)
            } else {
                SNLog("Clearing onion request paths.")
                SNSnodeKitConfiguration.shared.storage.setOnionRequestPaths(to: [], using: transaction)
            }
        }
    }
    
    /// Builds an onion around `payload` and returns the result.
    private static func buildOnion(around payload: JSON, targetedAt destination: Destination, pathSize: UInt) -> Promise<OnionBuildingResult> {
        var guardSnode: Snode!
        var targetSnodeSymmetricKey: Data! // Needed by invoke(_:on:with:) to decrypt the response sent back by the destination
        var encryptionResult: AESGCM.EncryptionResult!
        var snodeToExclude: Snode?
        if case .snode(let snode) = destination { snodeToExclude = snode }
        return getPath(excluding: snodeToExclude, pathSize: pathSize).then2 { path -> Promise<AESGCM.EncryptionResult> in
            guardSnode = path.first!
            // Encrypt in reverse order, i.e. the destination first
            return encrypt(payload, for: destination).then2 { r -> Promise<AESGCM.EncryptionResult> in
                targetSnodeSymmetricKey = r.symmetricKey
                // Recursively encrypt the layers of the onion (again in reverse order)
                encryptionResult = r
                var path = path
                var rhs = destination
                func addLayer() -> Promise<AESGCM.EncryptionResult> {
                    if path.isEmpty {
                        return Promise<AESGCM.EncryptionResult> { $0.fulfill(encryptionResult) }
                    } else {
                        let lhs = Destination.snode(path.removeLast())
                        return OnionRequestAPI.encryptHop(from: lhs, to: rhs, using: encryptionResult).then2 { r -> Promise<AESGCM.EncryptionResult> in
                            encryptionResult = r
                            rhs = lhs
                            return addLayer()
                        }
                    }
                }
                return addLayer()
            }
        }.map2 { _ in (guardSnode, encryptionResult, targetSnodeSymmetricKey) }
    }
    
    // MARK: - Routing Preferences
    //
    // These preferences are intentionally stored in `UserDefaults` (rather than `SSKPreferences` in
    // BChatMessagingKit) because BChatSnodeKit sits *below* BChatMessagingKit in the module graph and
    // therefore cannot import it. The preference keys are stable and shared with the higher layers.
    public static let onionRoutingPathCountKey = "pref_onion_routing_path_count"
    public static let onionRoutingEnabledKey = "pref_onion_routing"
    public static let onionRoutingAppliedPathSizeKey = "pref_onion_routing_applied_path_size"
    public static let onionRoutingForcedThreeHopMigrationKey = "pref_onion_routing_forced_three_hop_migration"
    // MARK: Shared (app-group) preference store
    public static let defaultHopCount = 1
    
    private static let appGroupIdentifier = "group.com.beldex.bchat"
    private static let groupMigrationKey = "pref_onion_routing_group_migrated"
    private static let migrationLock = NSLock()
    
    /// Tests can inject an isolated suite here. Always nil in production.
    internal static var preferencesOverride: UserDefaults?
    
    private static let sharedDefaults: UserDefaults =
    UserDefaults(suiteName: appGroupIdentifier) ?? UserDefaults.standard
    
    /// Extensions are `.appex` bundles; only the main app may migrate/write legacy values.
    private static var isMainApp: Bool {
        return Bundle.main.bundleURL.pathExtension != "appex"
    }
    
    /// The store all routing preferences are read from / written to.
    private static var store: UserDefaults {
        let defaults = preferencesOverride ?? sharedDefaults
        migrateLegacyPreferencesIfNeeded(into: defaults)
        return defaults
    }
    
    private static func migrateLegacyPreferencesIfNeeded(into shared: UserDefaults) {
        guard isMainApp, shared !== UserDefaults.standard else { return }
        if shared.bool(forKey: groupMigrationKey) { return }
        migrationLock.lock()
        defer { migrationLock.unlock() }
        if shared.bool(forKey: groupMigrationKey) { return }
        let legacy = UserDefaults.standard
        let keys = [
            onionRoutingPathCountKey,
            onionRoutingEnabledKey,
            onionRoutingAppliedPathSizeKey,
            onionRoutingForcedThreeHopMigrationKey
        ]
        for key in keys {
            if shared.object(forKey: key) == nil, let value = legacy.object(forKey: key) {
                shared.set(value, forKey: key)
            }
        }
        shared.set(true, forKey: groupMigrationKey)
        shared.synchronize()
    }
    
    // New Properties ended here.
    
    /// Only 0, 1 and 3 are valid hop counts.
    public static func isValidHopCount(_ count: Int) -> Bool {
        return count == 0 || count == 1 || count == 3
    }
    
    /// The user's selected hop count (0, 1 or 3). Defaults to 3.
    ///
    /// - Note: Reads type-safely. A legacy `String` value is parsed and re-written as an `Int`.
    /// commented old code for hope selection process.
    public static var onionRoutingPathCount: Int {
        get {
            let defaults = store
            let stored = defaults.object(forKey: onionRoutingPathCountKey)
            if let number = stored as? NSNumber, isValidHopCount(number.intValue) {
                return number.intValue
            }
            if let string = stored as? String, let parsed = Int(string), isValidHopCount(parsed) {
                if isMainApp { defaults.set(parsed, forKey: onionRoutingPathCountKey) }
                return parsed
            }
            return defaultHopCount          // was 3
        }
        set {
            let defaults = store
            defaults.set(isValidHopCount(newValue) ? newValue : defaultHopCount, forKey: onionRoutingPathCountKey) // was 3
            defaults.synchronize()
        }
    }
    
    /// True once the user (or a migration) has stored a hop count. False on a fresh install.
    public static var hasStoredPathCount: Bool {
        return store.object(forKey: onionRoutingPathCountKey) != nil
    }
    
    /// Calls need fast failover from a dead node, so use a short timeout while a call is active.
    private static var onionRequestTimeout: TimeInterval {
        let isCallOngoing = UserDefaults(suiteName: "group.com.beldex.bchat")?.bool(forKey: "isCallOngoing") ?? false
        return isCallOngoing ? 8 : HTTP.timeout
    }
    
    /// Whether onion routing is enabled. Defaults to `true`.
    public static var onionRoutingEnabled: Bool {
        get { return UserDefaults.standard.object(forKey: onionRoutingEnabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: onionRoutingEnabledKey) }
    }
    
    /// The path size that was last applied. Defaults to `-1`.
    public static var onionRoutingAppliedPathSize: Int {
        get { return UserDefaults.standard.object(forKey: onionRoutingAppliedPathSizeKey) as? Int ?? -1 }
        set { UserDefaults.standard.set(newValue, forKey: onionRoutingAppliedPathSizeKey) }
    }
    
    /// Whether the one-time forced 3-hop migration has run. Defaults to `false`.
    public static var hasCompletedOnionRoutingForcedMigration: Bool {
        get { return UserDefaults.standard.bool(forKey: onionRoutingForcedThreeHopMigrationKey) }
        set { UserDefaults.standard.set(newValue, forKey: onionRoutingForcedThreeHopMigrationKey) }
    }
    
    // MARK: - Routing Behaviour Helpers
    /// The number of snodes in the paths currently used for routing (at least 1).
    public static func currentPathSize() -> Int {
        return max(onionRoutingPathCount, 1)
    }
    
    public static func isOnionRoutingEnabled() -> Bool {
        return onionRoutingEnabled
    }
    
    /// Whether the file server is onion routed.
    ///
    /// The file server can only be sent to directly or through a full 3-hop onion path (a server
    /// destination cannot use a single hop), so it is onion routed only when onion routing is enabled
    /// *and* the user selected three hops. At "No Hops" and "1 Hop" the file server request is sent
    /// directly with no onion layers.
    public static func isServerOnionRoutingEnabled() -> Bool {
        return isOnionRoutingEnabled() && onionRoutingPathCount >= 3
    }
    
    /// Chat (master node) requests are onion routed through `max(hopCount, 1)` snares.
    public static func requestedChatPathSize() -> Int {
        return max(onionRoutingPathCount, 1)
    }
    
    /// Persists the applied path size and wipes the cached onion paths and guard mnode cache so that
    /// fresh paths of the new size are built. Only 1 and 3 are accepted (0 means "direct" and does not
    /// build paths; use `disableOnionRouting()` for that).
    public static func setOnionRequestPathCount(_ count: Int) {
        guard count == 1 || count == 3 else { return }
        if count == onionRoutingAppliedPathSize { return }
        onionRoutingAppliedPathSize = count
        Threading.workQueue.async { // Avoid race conditions on `paths` and `guardSnodes`
            OnionRequestAPI.wipeCachedPaths()
            // Proactively build fresh paths of the requested size.
            _ = OnionRequestAPI.buildPaths(reusing: [], pathSize: UInt(count))
        }
    }
    
    /// Disables onion routing: wipes the cached paths and guard mnode cache without building new ones.
    public static func disableOnionRouting() {
        onionRoutingAppliedPathSize = -1
        Threading.workQueue.async {
            OnionRequestAPI.wipeCachedPaths()
        }
    }
    
    /// Wipes the in-memory path cache, guard mnode cache and any persisted paths.
    public static func wipeCachedPaths() {
        paths = []
        guardSnodes = []
        pathFailureCount = [:]
        snodeFailureCount = [:]
        buildPathsPromises = [:]
        SNSnodeKitConfiguration.shared.storage.writeSync { transaction in
            SNSnodeKitConfiguration.shared.storage.setOnionRequestPaths(to: [], using: transaction)
        }
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .pathsBuilt, object: nil)
        }
    }
    
    /// The cached paths that match the user's current hop selection. Used for display.
    public static var selectedHopPaths: [Path] {
        let current = currentPathSize()
        return paths.filter { $0.count == current }
    }
    
    // MARK: Public API
    /// Sends an onion request to `snode`. Builds new paths as needed.
    public static func sendOnionRequest(to snode: Snode, invoking method: Snode.Method, with parameters: JSON, associatedWith publicKey: String? = nil) -> Promise<JSON> {
        let payload: JSON = [ "method" : method.rawValue, "params" : parameters ]
        return sendOnionRequest(with: payload, to: Destination.snode(snode), pathSize: UInt(requestedChatPathSize())).recover2 { error -> Promise<JSON> in
            guard case OnionRequestAPI.Error.httpRequestFailedAtDestination(let statusCode, let json, _) = error else { throw error }
            throw SnodeAPI.handleError(withStatusCode: statusCode, json: json, forSnode: snode, associatedWith: publicKey) ?? error
        }
    }
    
    /// Sends an onion request to `server`. Builds new paths as needed.
    public static func sendOnionRequest(_ request: NSURLRequest, to server: String, target: String = "/beldex/v3/lsrpc", using x25519PublicKey: String) -> Promise<JSON> {
        var rawHeaders = request.allHTTPHeaderFields ?? [:]
        rawHeaders.removeValue(forKey: "User-Agent")
        var headers: JSON = rawHeaders.mapValues { value in
            switch value.lowercased() {
            case "true": return true
            case "false": return false
            default: return value
            }
        }
        guard let url = request.url, let host = request.url?.host else { return Promise(error: Error.invalidURL) }
        var endpoint = url.path.removingPrefix("/")
        if let query = url.query { endpoint += "?\(query)" }
        let scheme = url.scheme
        let port = given(url.port) { UInt16($0) }
        let parametersAsString: String
        if let tsRequest = request as? TSRequest {
            headers["Content-Type"] = "application/json"
            let tsRequestParameters = tsRequest.parameters
            if !tsRequestParameters.isEmpty {
                guard let parameters = try? JSONSerialization.data(withJSONObject: tsRequestParameters, options: [ .fragmentsAllowed ]) else {
                    return Promise(error: HTTP.Error.invalidJSON)
                }
                parametersAsString = String(bytes: parameters, encoding: .utf8) ?? "null"
            } else {
                parametersAsString = "null"
            }
        } else {
            headers["Content-Type"] = request.allHTTPHeaderFields!["Content-Type"]
            if let parametersAsInputStream = request.httpBodyStream, let parameters = try? Data(from: parametersAsInputStream) {
                parametersAsString = "{ \"fileUpload\" : \"\(String(data: parameters.base64EncodedData(), encoding: .utf8) ?? "null")\" }"
            } else {
                parametersAsString = "null"
            }
        }
        let payload: JSON = [
            "body" : parametersAsString,
            "endpoint" : endpoint,
            "method" : request.httpMethod!,
            "headers" : headers
        ]
        let destination = Destination.server(host: host, target: target, x25519PublicKey: x25519PublicKey, scheme: scheme, port: port)
        // Server destinations always use a full 3-hop onion path when they are onion routed at all.
        // Open groups / push / notify are always onion routed; the file server is only onion routed
        // when `isServerOnionRoutingEnabled()` is true (3 hops) and is sent directly otherwise.
        let promise = sendOnionRequest(with: payload, to: destination, pathSize: 3)
        promise.catch2 { error in
            SNLog("Couldn't reach server: \(url) due to error: \(error).")
        }
        return promise
    }
    
    public static func sendOnionRequest(with payload: JSON, to destination: Destination, pathSize: UInt? = nil) -> Promise<JSON> {
        let resolvedPathSize: UInt
        if let pathSize = pathSize {
            resolvedPathSize = pathSize
        } else {
            switch destination {
            case .snode: resolvedPathSize = UInt(requestedChatPathSize())
            case .server: resolvedPathSize = 3
            }
        }
        let (promise, seal) = Promise<JSON>.pending()
        var guardSnode: Snode?
        Threading.workQueue.async { // Avoid race conditions on `guardSnodes` and `paths`
            buildOnion(around: payload, targetedAt: destination, pathSize: resolvedPathSize).done2 { intermediate in
                guardSnode = intermediate.guardSnode
                let url = "\(guardSnode!.address):\(guardSnode!.port)/onion_req/v2"
                let finalEncryptionResult = intermediate.finalEncryptionResult
                let onion = finalEncryptionResult.ciphertext
                if case Destination.server = destination, Double(onion.count) > 0.75 * Double(maxRequestSize) {
                    SNLog("Approaching request size limit: ~\(onion.count) bytes.")
                }
                let parameters: JSON = [
                    "ephemeral_key" : finalEncryptionResult.ephemeralPublicKey.toHexString()
                ]
                let body: Data
                do {
                    body = try encode(ciphertext: onion, json: parameters)
                } catch {
                    return seal.reject(error)
                }
                let destinationSymmetricKey = intermediate.destinationSymmetricKey
                HTTP.execute(.post, url, body: body).done2 { json in
                    guard let base64EncodedIVAndCiphertext = json["result"] as? String,
                          let ivAndCiphertext = Data(base64Encoded: base64EncodedIVAndCiphertext), ivAndCiphertext.count >= AESGCM.ivSize else { return seal.reject(HTTP.Error.invalidJSON) }
                    do {
                        let data = try AESGCM.decrypt(ivAndCiphertext, with: destinationSymmetricKey)
                        guard let json = try JSONSerialization.jsonObject(with: data, options: [ .fragmentsAllowed ]) as? JSON,
                              let statusCode = json["status_code"] as? Int ?? json["status"] as? Int else { return seal.reject(HTTP.Error.invalidJSON) }
                        if statusCode == 406 { // Clock out of sync
                            SNLog("The user's clock is out of sync with the master node network.")
                            seal.reject(SnodeAPI.Error.clockOutOfSync)
                        } else if statusCode == 401 { // Signature verification failed
                            SNLog("Failed to verify the signature.")
                            seal.reject(SnodeAPI.Error.signatureVerificationFailed)
                        } else if let bodyAsString = json["body"] as? String {
                            guard let bodyAsData = bodyAsString.data(using: .utf8),
                                  let body = try JSONSerialization.jsonObject(with: bodyAsData, options: [ .fragmentsAllowed ]) as? JSON else { return seal.reject(HTTP.Error.invalidJSON) }
                            if let timestamp = body["t"] as? Int64 {
                                let offset = timestamp - Int64(NSDate.millisecondTimestamp())
                                SnodeAPI.clockOffset = offset
                            }
                            guard 200...299 ~= statusCode else {
                                return seal.reject(Error.httpRequestFailedAtDestination(statusCode: UInt(statusCode), json: body, destination: destination))
                            }
                            seal.fulfill(body)
                        } else {
                            guard 200...299 ~= statusCode else {
                                return seal.reject(Error.httpRequestFailedAtDestination(statusCode: UInt(statusCode), json: json, destination: destination))
                            }
                            seal.fulfill(json)
                        }
                    } catch {
                        seal.reject(error)
                    }
                }.catch2 { error in
                    seal.reject(error)
                }
            }.catch2 { error in
                seal.reject(error)
            }
        }
        promise.catch2 { error in // Must be invoked on Threading.workQueue
            guard case HTTP.Error.httpRequestFailed(let statusCode, let json) = error, let guardSnode = guardSnode else { return }
            let path = paths.first { $0.contains(guardSnode) }
            func handleUnspecificError() {
                guard let path = path else { return }
                var pathFailureCount = OnionRequestAPI.pathFailureCount[path] ?? 0
                pathFailureCount += 1
                if pathFailureCount >= pathFailureThreshold {
                    dropGuardSnode(guardSnode)
                    path.forEach { snode in
                        SnodeAPI.handleError(withStatusCode: statusCode, json: json, forSnode: snode) // Intentionally don't throw
                    }
                    drop(path)
                } else {
                    OnionRequestAPI.pathFailureCount[path] = pathFailureCount
                }
            }
            let prefix = "Next node not found: "
            if let message = json?["result"] as? String, message.hasPrefix(prefix) {
                let ed25519PublicKey = message[message.index(message.startIndex, offsetBy: prefix.count)..<message.endIndex]
                if let path = path, let snode = path.first(where: { $0.publicKeySet.ed25519Key == ed25519PublicKey }) {
                    var snodeFailureCount = OnionRequestAPI.snodeFailureCount[snode] ?? 0
                    snodeFailureCount += 1
                    if snodeFailureCount >= snodeFailureThreshold {
                        SnodeAPI.handleError(withStatusCode: statusCode, json: json, forSnode: snode) // Intentionally don't throw
                        do {
                            try drop(snode)
                        } catch {
                            handleUnspecificError()
                        }
                    } else {
                        OnionRequestAPI.snodeFailureCount[snode] = snodeFailureCount
                    }
                } else {
                    // Do nothing
                }
            } else if let message = json?["result"] as? String, message == "Beldex Server error" {
                // Do nothing
            } else if case .server(let host, _, _, _, _) = destination, host == "116.203.70.33" && statusCode == 0 {
                // FIXME: Temporary thing to kick out nodes that can't talk to the V2 OGS yet
                handleUnspecificError()
            } else if statusCode == 0 { // Timeout / no response
                // Count timeouts against the path. Otherwise a path whose guard node stopped responding
                // (e.g. one saved from a previous launch) is reused forever and many requests through it fail.
                guard let path = path else { return }
                let pathFailureCount = (OnionRequestAPI.pathFailureCount[path] ?? 0) + 1
                if pathFailureCount >= pathFailureThreshold {
                    SNLog("Dropping onion request path after \(pathFailureCount) timeouts.")
                    dropGuardSnode(guardSnode)
                    drop(path)
                } else {
                    OnionRequestAPI.pathFailureCount[path] = pathFailureCount
                }
            } else {
                handleUnspecificError()
            }
        }
        return promise
    }
}

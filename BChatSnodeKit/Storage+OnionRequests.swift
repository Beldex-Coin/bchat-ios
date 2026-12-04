import BChatUtilitiesKit

extension Storage {
    
    public static let onionRequestPathCollection = "BeldexOnionRequestPathCollection"
    
    public func getOnionRequestPaths() -> [OnionRequestAPI.Path] {
        let collection = Storage.onionRequestPathCollection
        var result: [OnionRequestAPI.Path] = []
        Storage.read { transaction in
            if
                let path0Snode0 = transaction.object(forKey: "0-0", inCollection: collection) as? Snode,
                let path0Snode1 = transaction.object(forKey: "0-1", inCollection: collection) as? Snode,
                let path0Snode2 = transaction.object(forKey: "0-2", inCollection: collection) as? Snode {
                result.append([ path0Snode0, path0Snode1, path0Snode2 ])
                if
                    let path1Snode0 = transaction.object(forKey: "1-0", inCollection: collection) as? Snode,
                    let path1Snode1 = transaction.object(forKey: "1-1", inCollection: collection) as? Snode,
                    let path1Snode2 = transaction.object(forKey: "1-2", inCollection: collection) as? Snode {
                    result.append([ path1Snode0, path1Snode1, path1Snode2 ])
                }
            }
            for index in 0..<2 {
                if let guardSnode = transaction.object(forKey: "1hop-\(index)", inCollection: collection) as? Snode {
                    result.append([ guardSnode ])
                }
            }
        }
        return result
    }
    
    public func setOnionRequestPaths(to paths: [OnionRequestAPI.Path], using transaction: Any) {
        let collection = Storage.onionRequestPathCollection
        // FIXME: This approach assumes either 1 or 2 paths of length 3 each. We should do better than this.
        clearOnionRequestPaths(using: transaction)
        guard let transaction = transaction as? YapDatabaseReadWriteTransaction else { return }
        // this one for 1-hop path.
        let pathsOfsize1 = paths.filter { $0.count == 1 }
        for (index, path) in pathsOfsize1.prefix(2).enumerated() {
            transaction.setObject(path[0], forKey: "1hop-\(index)", inCollection: collection)
        }
        // Only persisted paths of length 3 are supported; skip paths of other sizes (e.g. 1-hop chat paths).
        let pathsOfSize3 = paths.filter { $0.count == 3 }
        guard pathsOfSize3.count >= 1 else { return }
        let path0 = pathsOfSize3[0]
        transaction.setObject(path0[0], forKey: "0-0", inCollection: collection)
        transaction.setObject(path0[1], forKey: "0-1", inCollection: collection)
        transaction.setObject(path0[2], forKey: "0-2", inCollection: collection)
        guard pathsOfSize3.count >= 2 else { return }
        let path1 = pathsOfSize3[1]
        transaction.setObject(path1[0], forKey: "1-0", inCollection: collection)
        transaction.setObject(path1[1], forKey: "1-1", inCollection: collection)
        transaction.setObject(path1[2], forKey: "1-2", inCollection: collection)
    }
    
    func clearOnionRequestPaths(using transaction: Any) {
        (transaction as! YapDatabaseReadWriteTransaction).removeAllObjects(inCollection: Storage.onionRequestPathCollection)
    }
}

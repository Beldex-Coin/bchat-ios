import UIKit
import BChatSnodeKit

final class PathStatusView : UIView {
    
    static let size = CGFloat(10)
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setUpViewHierarchy()
        registerObservers()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUpViewHierarchy()
        registerObservers()
    }
    
    private func setUpViewHierarchy() {
        layer.cornerRadius = PathStatusView.size / 2
        layer.masksToBounds = false
        refreshStatus()
    }

    private func registerObservers() {
        let notificationCenter = NotificationCenter.default
        notificationCenter.addObserver(self, selector: #selector(handleBuildingPathsNotification), name: .buildingPaths, object: nil)
        notificationCenter.addObserver(self, selector: #selector(handlePathsBuiltNotification), name: .pathsBuilt, object: nil)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func setColor(to color: UIColor, isAnimated: Bool) {
        backgroundColor = color
        let size = PathStatusView.size
        let glowConfiguration = UIView.CircularGlowConfiguration(size: size, color: color, isAnimated: isAnimated, radius: isLightMode ? 6 : 8)
        setCircularGlow(with: glowConfiguration)
    }

    /// With onion routing on, the connection is established once there is at least one usable path
    /// for the selected hop count. With onion routing off (No Hops) no paths are built, so being
    /// online is enough.
    private func refreshStatus() {
        let isConnected = NetworkReachabilityStatus.isConnectedToNetworkSignal()
        if !isConnected {
            setColor(to: UIColor(hex: 0xFF3E3E), isAnimated: true) // Offline
        } else if OnionRequestAPI.isOnionRoutingEnabled() && OnionRequestAPI.selectedHopPaths.isEmpty {
            setColor(to: UIColor(hex: 0xFFA500), isAnimated: true) // Building paths
        } else {
            setColor(to: UIColor(hex: 0x00BD40), isAnimated: true) // Connected
        }
    }

    @objc private func handleBuildingPathsNotification() {
        refreshStatus()
    }

    @objc private func handlePathsBuiltNotification() {
        refreshStatus()
    }
}
public class NetworkReachabilityStatus {
    class func isConnectedToNetworkSignal() -> Bool {
        var zeroAddress = sockaddr_in(sin_len: 0, sin_family: 0, sin_port: 0, sin_addr: in_addr(s_addr: 0), sin_zero: (0, 0, 0, 0, 0, 0, 0, 0))
        zeroAddress.sin_len = UInt8(MemoryLayout.size(ofValue: zeroAddress))
        zeroAddress.sin_family = sa_family_t(AF_INET)
        let defaultRouteReachability = withUnsafePointer(to: &zeroAddress) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {zeroSockAddress in
                SCNetworkReachabilityCreateWithAddress(nil, zeroSockAddress)
            }
        }
        var flags: SCNetworkReachabilityFlags = SCNetworkReachabilityFlags(rawValue: 0)
        if SCNetworkReachabilityGetFlags(defaultRouteReachability!, &flags) == false {
            return false
        }
        /* Only Working for WIFI
         let isReachable = flags == .reachable
         let needsConnection = flags == .connectionRequired
         return isReachable && !needsConnection
         */
        // Working for Cellular and WIFI
        let isReachable = (flags.rawValue & UInt32(kSCNetworkFlagsReachable)) != 0
        let needsConnection = (flags.rawValue & UInt32(kSCNetworkFlagsConnectionRequired)) != 0
        let ret = (isReachable && !needsConnection)
        return ret
    }
}

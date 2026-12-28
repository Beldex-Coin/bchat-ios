import WebRTC

extension WebRTCBChat {
    
    public func handleICECandidates(_ candidate: [RTCIceCandidate]) {
        SNLog("[Calls] Received ICE candidate message.")
        DispatchQueue.main.async {
            guard self.hasSetRemoteDescription else {
                SNLog("[Calls] Remote description not set yet; queueing \(candidate.count) ICE candidate(s).")
                self.pendingRemoteICECandidates.append(contentsOf: candidate)
                return
            }
            candidate.forEach { self.peerConnection?.add($0) }
        }
    }

    public func handleRemoteSDP(_ sdp: RTCSessionDescription, from bchatID: String) {
        SNLog("[Calls] Received remote SDP: \(sdp.sdp).")
        peerConnection?.setRemoteDescription(sdp, completionHandler: { [weak self] error in
            if let error = error {
                SNLog("[Calls] Couldn't set SDP due to error: \(error).")
            } else {
                guard let self = self else { return }
                // The remote description is now set, so queued candidates can be added.
                DispatchQueue.main.async {
                    self.hasSetRemoteDescription = true
                    let pending = self.pendingRemoteICECandidates
                    self.pendingRemoteICECandidates.removeAll()
                    if !pending.isEmpty { SNLog("[Calls] Adding \(pending.count) queued ICE candidate(s).") }
                    pending.forEach { self.peerConnection?.add($0) }
                }
                guard sdp.type == .offer else { return }
                Storage.write { transaction in
                    self.sendAnswer(to: bchatID, using: transaction).retainUntilComplete()
                }
            }
        })
    }
}


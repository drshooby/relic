//
//  WatchLink.swift
//  RelicHR
//
//  Receives readings from the watch app over WatchConnectivity.
//

import Foundation
import Observation
import WatchConnectivity

@Observable
final class WatchLink: NSObject {
    private(set) var activation = "not started"
    private(set) var paired = false
    private(set) var watchAppInstalled = false
    private(set) var reachable = false
    private(set) var received = 0
    private(set) var bpm: Int?
    /// Seconds between consecutive readings arriving on the phone.
    private(set) var lastGap: TimeInterval?
    /// Phone receipt time minus the end of HealthKit's measurement window: how
    /// stale a reading already is by the time the phone can broadcast it.
    /// (Two clocks, both network-synced -- fine to the tenth of a second.)
    private(set) var lastLag: TimeInterval?

    @ObservationIgnored var onHeartRate: ((Int) -> Void)?
    @ObservationIgnored private var lastArrival: Date?

    func activate() {
        guard WCSession.isSupported() else {
            activation = "unsupported"
            return
        }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    private func refresh(from session: WCSession) {
        paired = session.isPaired
        watchAppInstalled = session.isWatchAppInstalled
        reachable = session.isReachable
    }

    private func record(bpm newValue: Int, measuredAt: Date?) {
        let now = Date()
        if let lastArrival { lastGap = now.timeIntervalSince(lastArrival) }
        lastArrival = now
        lastLag = measuredAt.map { now.timeIntervalSince($0) }
        received += 1
        bpm = newValue
        onHeartRate?(newValue)
    }
}

extension WatchLink: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?) {
        let label = error.map { "FAILED: \($0.localizedDescription)" }
            ?? (activationState == .activated ? "activated" : "state \(activationState.rawValue)")
        Task { @MainActor in
            self.activation = label
            self.refresh(from: session)
        }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.refresh(from: session) }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in self.refresh(from: session) }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let bpm = message["bpm"] as? Int else { return }
        let measuredAt = (message["measured_at"] as? Double).map(Date.init(timeIntervalSince1970:))
        Task { @MainActor in self.record(bpm: bpm, measuredAt: measuredAt) }
    }

    // iOS-only requirements: the paired watch can change. Re-activating lets
    // the session attach to whichever watch is now active.
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }
}

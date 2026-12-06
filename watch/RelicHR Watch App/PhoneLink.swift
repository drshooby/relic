//
//  PhoneLink.swift
//  RelicHR Watch App
//
//  Sends each reading to the iPhone app over WatchConnectivity. This hop exists
//  only because watchOS will not let an app act as a Bluetooth peripheral
//  (CBPeripheralManager is API_UNAVAILABLE(watchos)), so the phone does the
//  broadcasting.
//

import Foundation
import Observation
import WatchConnectivity

@Observable
final class PhoneLink: NSObject {
    private(set) var activation = "not started"
    private(set) var reachable = false
    private(set) var companionInstalled = false
    private(set) var sent = 0
    private(set) var failed = 0
    private(set) var lastError: String?

    func activate() {
        guard WCSession.isSupported() else {
            activation = "unsupported"
            return
        }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Live delivery only: a reading that can't be sent right now is dropped,
    /// not queued. A heart rate from a minute ago is useless to a live relay,
    /// and HealthKit keeps the full series anyway.
    func send(bpm: Int, measuredAt: Date) {
        let session = WCSession.default
        guard session.activationState == .activated else {
            fail("session not activated")
            return
        }
        guard session.isReachable else {
            fail("phone not reachable")
            return
        }
        let message: [String: Any] = [
            "bpm": bpm,
            "measured_at": measuredAt.timeIntervalSince1970,
        ]
        session.sendMessage(message, replyHandler: nil) { error in
            let text = error.localizedDescription
            Task { @MainActor in self.fail(text) }
        }
        sent += 1
    }

    private func fail(_ reason: String) {
        failed += 1
        lastError = reason
    }

    private func refresh(from session: WCSession) {
        reachable = session.isReachable
        companionInstalled = session.isCompanionAppInstalled
    }
}

extension PhoneLink: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?) {
        let label = error.map { "FAILED: \($0.localizedDescription)" }
            ?? (activationState == .activated ? "activated" : "state \(activationState.rawValue)")
        Task { @MainActor in
            self.activation = label
            self.refresh(from: session)
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in self.refresh(from: session) }
    }

    nonisolated func sessionCompanionAppInstalledDidChange(_ session: WCSession) {
        Task { @MainActor in self.refresh(from: session) }
    }
}

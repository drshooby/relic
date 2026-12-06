//
//  HeartRateBroadcaster.swift
//  RelicHR
//
//  Advertises the standard BLE Heart Rate Service (0x180D) and pushes Heart
//  Rate Measurement (0x2A37) notifications. Because it is the standard
//  profile, the Mac side cannot tell this apart from a chest strap -- which is
//  the point: swapping in a strap later needs no Mac-side change.
//

import CoreBluetooth
import Observation
import os

@Observable
final class HeartRateBroadcaster: NSObject {
    static let heartRateService = CBUUID(string: "180D")
    static let heartRateMeasurement = CBUUID(string: "2A37")

    private(set) var bluetoothState = "not started"
    private(set) var advertising = "not started"
    private(set) var subscribers = 0
    private(set) var sent = 0
    private(set) var dropped = 0

    @ObservationIgnored private var manager: CBPeripheralManager?
    @ObservationIgnored private var characteristic: CBMutableCharacteristic?
    @ObservationIgnored private let log = Logger(subsystem: "RelicHR", category: "ble")

    func start() {
        guard manager == nil else { return }
        // queue: nil delivers every delegate callback on the main queue, which
        // is what makes MainActor.assumeIsolated below safe.
        manager = CBPeripheralManager(delegate: self, queue: nil)
    }

    /// Push one Heart Rate Measurement notification to every subscribed central.
    func send(bpm: Int) {
        guard let manager, let characteristic, subscribers > 0 else { return }
        // Flags byte 0x00: BPM is a uint8, no sensor-contact bits, no energy
        // expended, and NO RR intervals -- HealthKit does not expose live
        // beat-to-beat timing, so there is nothing to put there.
        let payload = Data([0x00, UInt8(clamping: bpm)])
        if manager.updateValue(payload, for: characteristic, onSubscribedCentrals: nil) {
            sent += 1
        } else {
            // Transmit queue full. At one reading per ~5 s this should never
            // happen; it is counted rather than retried so it would be visible.
            dropped += 1
        }
    }

    private func publishService() {
        guard let manager else { return }
        let measurement = CBMutableCharacteristic(
            type: Self.heartRateMeasurement,
            properties: [.notify],
            value: nil,        // nil = dynamic value, sent via updateValue
            permissions: []
        )
        let service = CBMutableService(type: Self.heartRateService, primary: true)
        service.characteristics = [measurement]
        characteristic = measurement
        manager.removeAllServices()
        manager.add(service)
        advertising = "adding service"
    }

    private static func describe(_ state: CBManagerState) -> String {
        switch state {
        case .poweredOn: "on"
        case .poweredOff: "off"
        case .unauthorized: "unauthorized"
        case .unsupported: "unsupported"
        case .resetting: "resetting"
        case .unknown: "unknown"
        @unknown default: "state \(state.rawValue)"
        }
    }
}

extension HeartRateBroadcaster: CBPeripheralManagerDelegate {
    nonisolated func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        let state = peripheral.state
        MainActor.assumeIsolated {
            bluetoothState = Self.describe(state)
            log.info("bluetooth state: \(self.bluetoothState, privacy: .public)")
            if state == .poweredOn { publishService() }
        }
    }

    nonisolated func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: (any Error)?) {
        let message = error?.localizedDescription
        MainActor.assumeIsolated {
            if let message {
                advertising = "add service FAILED: \(message)"
                return
            }
            manager?.startAdvertising([
                CBAdvertisementDataServiceUUIDsKey: [Self.heartRateService],
                CBAdvertisementDataLocalNameKey: "Relic HR",
            ])
            advertising = "starting"
        }
    }

    nonisolated func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: (any Error)?) {
        let message = error?.localizedDescription
        MainActor.assumeIsolated {
            advertising = message.map { "FAILED: \($0)" } ?? "advertising"
            log.info("advertising: \(self.advertising, privacy: .public)")
        }
    }

    nonisolated func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic) {
        MainActor.assumeIsolated { subscribers += 1 }
    }

    nonisolated func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom characteristic: CBCharacteristic) {
        MainActor.assumeIsolated { subscribers = max(0, subscribers - 1) }
    }
}

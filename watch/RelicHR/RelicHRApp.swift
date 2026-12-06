//
//  RelicHRApp.swift
//  RelicHR
//
//  The iPhone half of the relay: watch -> WatchConnectivity -> this app ->
//  standard BLE heart rate sensor -> Mac.
//

import SwiftUI

/// Wires the two halves together once, at launch rather than when a view
/// appears: WatchConnectivity can wake the app in the background to deliver a
/// message, and no view appears in that case.
@Observable
final class Relay {
    let watch = WatchLink()
    let ble = HeartRateBroadcaster()

    init() {
        watch.onHeartRate = { [ble] bpm in ble.send(bpm: bpm) }
        watch.activate()
        ble.start()
    }
}

@main
struct RelicHRApp: App {
    @State private var relay = Relay()

    var body: some Scene {
        WindowGroup {
            ContentView(relay: relay)
        }
    }
}

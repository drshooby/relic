//
//  ContentView.swift
//  RelicHR
//

import SwiftUI

struct ContentView: View {
    let relay: Relay

    var body: some View {
        let watch = relay.watch
        let ble = relay.ble
        List {
            Section {
                Text(watch.bpm.map { "\($0) bpm" } ?? "-- bpm")
                    .font(.largeTitle)
                    .monospacedDigit()
            }
            Section("From watch") {
                row("session", watch.activation)
                row("paired", watch.paired ? "yes" : "no")
                row("watch app", watch.watchAppInstalled ? "installed" : "not installed")
                row("reachable", watch.reachable ? "yes" : "no")
                row("readings", "\(watch.received)")
                row("gap", seconds(watch.lastGap))
                row("lag", seconds(watch.lastLag))
            }
            Section("To Mac (Bluetooth)") {
                row("bluetooth", ble.bluetoothState)
                row("advertising", ble.advertising)
                row("subscribers", "\(ble.subscribers)")
                row("sent / dropped", "\(ble.sent) / \(ble.dropped)")
            }
            Section {
                Text("Keep this app open while you play. Start the workout on the watch, then run tools/listen_hr.py on the Mac.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .monospacedDigit()
        // The relay only needs to stay in the foreground; don't let the
        // screen lock mid-session.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func row(_ label: String, _ value: String) -> some View {
        LabeledContent(label, value: value)
    }

    private func seconds(_ value: TimeInterval?) -> String {
        value.map { String(format: "%.1fs", $0) } ?? "--"
    }
}

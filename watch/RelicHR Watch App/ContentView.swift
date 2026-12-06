//
//  ContentView.swift
//  RelicHR Watch App
//

import SwiftUI

struct ContentView: View {
    @State private var workout = WorkoutManager()
    @State private var phone = PhoneLink()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                Text(workout.bpm.map { "\($0) bpm" } ?? "-- bpm")
                    .font(.title2)
                    .monospacedDigit()

                Button(workout.isRunning ? "Stop" : "Start") {
                    if workout.isRunning {
                        workout.stop()
                    } else {
                        Task { await workout.start() }
                    }
                }
                .tint(workout.isRunning ? .red : .green)

                Group {
                    Text("workout: \(workout.state)")
                    Text("updates: \(workout.updates)  gap: \(gapText)")
                    Text("link: \(phone.activation)")
                    Text("phone: \(phone.reachable ? "reachable" : "not reachable")")
                    Text("phone app: \(phone.companionInstalled ? "installed" : "not installed")")
                    Text("sent: \(phone.sent)  failed: \(phone.failed)")
                    if let error = phone.lastError {
                        Text("last error: \(error)")
                    }
                }
                .font(.footnote)
                .monospacedDigit()
            }
        }
        .onAppear {
            phone.activate()
            workout.onHeartRate = { [phone] bpm, measuredAt in
                phone.send(bpm: bpm, measuredAt: measuredAt)
            }
        }
    }

    private var gapText: String {
        workout.lastGap.map { String(format: "%.1fs", $0) } ?? "--"
    }
}

#Preview {
    ContentView()
}

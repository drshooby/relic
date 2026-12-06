//
//  WorkoutManager.swift
//  RelicHR Watch App
//
//  The watch only measures heart rate continuously while a workout session is
//  running, so this starts one and reports each new reading. Measured cadence
//  on a Series 7: one reading every ~4-6 s. Stopping DISCARDS the workout so
//  play sessions don't show up in Health or Fitness.
//

import Foundation
import HealthKit
import Observation

@Observable
final class WorkoutManager: NSObject {
    private(set) var state = "idle"
    private(set) var bpm: Int?
    private(set) var updates = 0
    /// Seconds between consecutive readings arriving -- the real update rate.
    private(set) var lastGap: TimeInterval?

    /// Called with each reading and the end of the window HealthKit measured
    /// it over (the watch's clock, not arrival time).
    @ObservationIgnored var onHeartRate: ((Int, Date) -> Void)?
    @ObservationIgnored private let store = HKHealthStore()
    @ObservationIgnored private var session: HKWorkoutSession?
    @ObservationIgnored private var builder: HKLiveWorkoutBuilder?
    @ObservationIgnored private var lastArrival: Date?

    var isRunning: Bool { session != nil }

    func start() async {
        guard session == nil else { return }
        state = "authorizing"
        do {
            // Writing workouts is required to run a session at all; reading
            // heart rate is the actual point.
            try await store.requestAuthorization(
                toShare: [HKObjectType.workoutType()],
                read: [HKQuantityType(.heartRate)]
            )

            let config = HKWorkoutConfiguration()
            config.activityType = .other
            config.locationType = .indoor

            let session = try HKWorkoutSession(healthStore: store, configuration: config)
            let builder = session.associatedWorkoutBuilder()
            builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: config)
            session.delegate = self
            builder.delegate = self
            self.session = session
            self.builder = builder

            let startDate = Date()
            session.startActivity(with: startDate)
            try await builder.beginCollection(at: startDate)
            state = "running"
        } catch {
            state = "FAILED: \(error.localizedDescription)"
            session = nil
            builder = nil
        }
    }

    func stop() {
        session?.end()
        builder?.discardWorkout()
        session = nil
        builder = nil
        lastArrival = nil
        state = "stopped"
    }

    private func record(bpm newValue: Int, measuredAt: Date) {
        let now = Date()
        if let lastArrival { lastGap = now.timeIntervalSince(lastArrival) }
        lastArrival = now
        updates += 1
        bpm = newValue
        onHeartRate?(newValue, measuredAt)
    }
}

// HealthKit calls these on its own background queues, so they are nonisolated
// and hop to the main actor before touching any state.
extension WorkoutManager: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {
        let label: String = switch toState {
        case .running: "running"
        case .paused: "paused"
        case .ended: "ended"
        case .stopped: "stopped"
        case .prepared: "prepared"
        case .notStarted: "not started"
        @unknown default: "state \(toState.rawValue)"
        }
        Task { @MainActor in self.state = label }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: any Error) {
        let message = error.localizedDescription
        Task { @MainActor in self.state = "session FAILED: \(message)" }
    }
}

extension WorkoutManager: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let heartRate = HKQuantityType(.heartRate)
        guard collectedTypes.contains(heartRate),
              let statistics = workoutBuilder.statistics(for: heartRate),
              let quantity = statistics.mostRecentQuantity()
        else { return }
        let value = Int(quantity.doubleValue(for: .count().unitDivided(by: .minute())).rounded())
        let measuredAt = statistics.mostRecentQuantityDateInterval()?.end ?? Date()
        Task { @MainActor in self.record(bpm: value, measuredAt: measuredAt) }
    }
}

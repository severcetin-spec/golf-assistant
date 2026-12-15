import Foundation
import HealthKit

/// Runs a golf workout during a round. While a workout session is active the
/// watch keeps the app running with the wrist down, so GPS distances stay live,
/// and the round is saved to Apple Health with calories and heart rate.
@MainActor
final class WorkoutManager: NSObject, ObservableObject {
    @Published var running = false
    @Published var heartRate: Double = 0
    @Published var calories: Double = 0
    @Published var unavailable = false

    private let health = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?

    func start() {
        guard !running, session == nil else { return }
        guard HKHealthStore.isHealthDataAvailable() else { unavailable = true; return }
        let share: Set<HKSampleType> = [HKObjectType.workoutType()]
        let read: Set<HKObjectType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned), HKObjectType.workoutType()]
        health.requestAuthorization(toShare: share, read: read) { [weak self] ok, _ in
            Task { @MainActor in
                guard let self else { return }
                if ok { self.begin() } else { self.unavailable = true }
            }
        }
    }

    private func begin() {
        let cfg = HKWorkoutConfiguration()
        cfg.activityType = .golf
        cfg.locationType = .outdoor
        do {
            let s = try HKWorkoutSession(healthStore: health, configuration: cfg)
            let b = s.associatedWorkoutBuilder()
            b.dataSource = HKLiveWorkoutDataSource(healthStore: health, workoutConfiguration: cfg)
            s.delegate = self
            b.delegate = self
            session = s; builder = b
            let now = Date()
            s.startActivity(with: now)
            b.beginCollection(withStart: now) { _, _ in }
            running = true
        } catch {
            unavailable = true
        }
    }

    /// Ends the workout and saves it to Apple Health.
    func finish() {
        guard let s = session, let b = builder else { return }
        s.end()
        b.endCollection(withEnd: Date()) { _, _ in
            b.finishWorkout { _, _ in }
        }
        session = nil; builder = nil
        running = false
    }
}

extension WorkoutManager: HKWorkoutSessionDelegate {
    nonisolated func workoutSession(_ s: HKWorkoutSession, didChangeTo to: HKWorkoutSessionState, from: HKWorkoutSessionState, date: Date) {}
    nonisolated func workoutSession(_ s: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in self.running = false; self.session = nil; self.builder = nil }
    }
}

extension WorkoutManager: HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutBuilderDidCollectEvent(_ b: HKLiveWorkoutBuilder) {}
    nonisolated func workoutBuilder(_ b: HKLiveWorkoutBuilder, didCollectDataOf types: Set<HKSampleType>) {
        let hr = b.statistics(for: HKQuantityType(.heartRate))?.mostRecentQuantity()?.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
        let kcal = b.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie())
        Task { @MainActor in
            if let hr { self.heartRate = hr }
            if let kcal { self.calories = kcal }
        }
    }
}

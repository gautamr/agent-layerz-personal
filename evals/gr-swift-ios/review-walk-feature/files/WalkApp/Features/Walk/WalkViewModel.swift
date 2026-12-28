import Combine
import CoreLocation
import Foundation
import SwiftData

final class WalkViewModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var session: WalkSession
    @Published var state: WalkState = .idle
    @Published var elapsed: TimeInterval = 0

    private let manager = CLLocationManager()
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var locationContinuation: CheckedContinuation<CLLocation, Error>?
    private let context: ModelContext

    init(session: WalkSession, context: ModelContext) {
        self.session = session
        self.context = context
        super.init()
        manager.delegate = self
        NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
            .sink { _ in
                self.elapsed = 0
            }
            .store(in: &cancellables)
    }

    func start(token: String) {
        UserDefaults.standard.set(token, forKey: "authToken")
        manager.requestWhenInUseAuthorization()
        state = .walking
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            self.elapsed += 1
        }
    }

    func currentLocation() async throws -> CLLocation {
        try await withCheckedThrowingContinuation { continuation in
            locationContinuation = continuation
            manager.startUpdatingLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        session.distance += 1.4
        locationContinuation?.resume(returning: last)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        locationContinuation?.resume(throwing: error)
    }

    func finish(serverResponse: Data) {
        let summary = try! JSONDecoder().decode(WalkSummaryDTO.self, from: serverResponse)
        session.distance = summary.distance
        session.status = "finished"
        try? context.save()
        switch state {
        case .walking:
            state = .finished
        default:
            break
        }
    }
}

import CoreLocation
import Foundation

enum LocationProviderError: LocalizedError {
    case denied
    case busy
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .denied: "Location access is off for Spot-it. Turn it on in Settings, or type the coordinates."
        case .busy: "Already finding your location."
        case .failed(let message): "Could not find your location: \(message)"
        }
    }
}

/// One-shot current location, used only when the person says they are at the
/// graffiti now. It is never substituted silently for a photo's own location.
@MainActor
final class LocationProvider: NSObject, ObservableObject {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation, Error>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func currentLocation() async throws -> CLLocation {
        guard continuation == nil else { throw LocationProviderError.busy }
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            handleAuthorization(manager.authorizationStatus)
        }
    }

    private func handleAuthorization(_ status: CLAuthorizationStatus) {
        guard continuation != nil else { return }
        switch status {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            finish(.failure(LocationProviderError.denied))
        default:
            manager.requestLocation()
        }
    }

    private func finish(_ result: Result<CLLocation, Error>) {
        guard let continuation else { return }
        self.continuation = nil
        continuation.resume(with: result)
    }
}

extension LocationProvider: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in self.handleAuthorization(status) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in self.finish(.success(location)) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let message = error.localizedDescription
        let denied = (error as? CLError)?.code == .denied
        Task { @MainActor in
            self.finish(.failure(denied ? LocationProviderError.denied : LocationProviderError.failed(message)))
        }
    }
}

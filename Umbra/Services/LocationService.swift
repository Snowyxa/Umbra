import CoreLocation
import Foundation
import Observation

/// Asks for your location once, only to work out today's sundown time.
/// The last known place is remembered (rounded to about a kilometre), so this rarely runs.
@MainActor
@Observable
final class LocationService: NSObject {
    private(set) var coordinate: CLLocationCoordinate2D?

    private let manager = CLLocationManager()
    private static let latitudeKey = "umbra.lastLatitude"
    private static let longitudeKey = "umbra.lastLongitude"
    @ObservationIgnored private var lastFix = Date.distantPast

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Self.latitudeKey) != nil {
            coordinate = CLLocationCoordinate2D(
                latitude: defaults.double(forKey: Self.latitudeKey),
                longitude: defaults.double(forKey: Self.longitudeKey)
            )
        }
    }

    func refresh() {
        // No question about your location over the screen during the tests.
        guard !AppModel.isUITesting else { return }
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            locate()
        default:
            break
        }
    }

    /// Sundown barely moves in an hour, so opening Umbra often doesn't start the location hardware every time.
    private func locate() {
        guard Date().timeIntervalSince(lastFix) > 3600 else { return }
        manager.requestLocation()
    }
}

extension LocationService: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            let status = manager.authorizationStatus
            if status == .authorizedWhenInUse || status == .authorizedAlways { locate() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated {
            guard let location = locations.last else { return }
            lastFix = Date()
            // Two decimals is plenty for sundown, and doesn't say which house you're in.
            let place = CLLocationCoordinate2D(latitude: (location.coordinate.latitude * 100).rounded() / 100,
                                               longitude: (location.coordinate.longitude * 100).rounded() / 100)
            coordinate = place
            UserDefaults.standard.set(place.latitude, forKey: Self.latitudeKey)
            UserDefaults.standard.set(place.longitude, forKey: Self.longitudeKey)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

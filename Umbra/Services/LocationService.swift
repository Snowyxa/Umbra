import CoreLocation
import Foundation
import Observation

/// Asks for your location once, only to work out today's sundown time.
/// The last known place is remembered, so this rarely runs.
@MainActor
@Observable
final class LocationService: NSObject {
    private(set) var coordinate: CLLocationCoordinate2D?

    private let manager = CLLocationManager()
    private static let latitudeKey = "umbra.lastLatitude"
    private static let longitudeKey = "umbra.lastLongitude"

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
            manager.requestLocation()
        default:
            break
        }
    }
}

extension LocationService: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            let status = manager.authorizationStatus
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                manager.requestLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated {
            guard let location = locations.last else { return }
            coordinate = location.coordinate
            UserDefaults.standard.set(location.coordinate.latitude, forKey: Self.latitudeKey)
            UserDefaults.standard.set(location.coordinate.longitude, forKey: Self.longitudeKey)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

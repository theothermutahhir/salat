import CoreLocation

/// Notices when the device is far from the city the prayer times are for.
/// The position is used on the device and not stored or sent anywhere.
@MainActor
final class LocationWatcher: NSObject, ObservableObject, CLLocationManagerDelegate {
    /// Where the device is, when that is well away from the saved city.
    @Published private(set) var elsewhere: City?
    /// Where the device is, for offering it in the city picker.
    @Published private(set) var here: City?

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var city: City?
    /// Further than this from the saved city counts as somewhere else.
    private let limit: CLLocationDistance = 60_000

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func check(against city: City?) {
        self.city = city
        guard city != nil else { return }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
        default: elsewhere = nil
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        if status == .authorizedWhenInUse || status == .authorizedAlways { manager.requestLocation() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in await self.resolve(location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    private func resolve(_ location: CLLocation) async {
        guard let city else { return }
        let far = location.distance(from: CLLocation(latitude: city.latitude, longitude: city.longitude)) > limit
        guard let place = try? await geocoder.reverseGeocodeLocation(location).first,
              let name = place.locality ?? place.name, let zone = place.timeZone else {
            if !far { elsewhere = nil }
            return
        }
        let region = [place.administrativeArea, place.country].compactMap { $0 }.joined(separator: ", ")
        let found = City(name: name, region: region, latitude: location.coordinate.latitude,
                         longitude: location.coordinate.longitude, zone: zone.identifier)
        here = found
        elsewhere = far ? found : nil
    }
}

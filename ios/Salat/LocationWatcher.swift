import CoreLocation
import CoreMotion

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

    /// Which way the top of the device points, in degrees clockwise from north. Nil without a compass.
    @Published private(set) var heading: Double?

    /// True while the device is held closer to flat than to upright. A compass
    /// heading only means "the way the top points" when it is.
    @Published private(set) var flat = true

    private let motion = CMMotionManager()

    /// The compass needs no permission. With location allowed it reports true north, otherwise magnetic.
    func watchHeading(_ on: Bool) {
        guard CLLocationManager.headingAvailable() else { return }
        if on {
            manager.headingFilter = 1
            manager.startUpdatingHeading()
            if motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive {
                motion.deviceMotionUpdateInterval = 0.2
                motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
                    guard let gravity = data?.gravity else { return }
                    // Gravity along the screen's normal: 1 lying flat, 0 upright. 45 degrees is about 0.7.
                    let flat = abs(gravity.z) > 0.707
                    MainActor.assumeIsolated {
                        if self?.flat != flat { self?.flat = flat }
                    }
                }
            }
        } else {
            manager.stopUpdatingHeading()
            motion.stopDeviceMotionUpdates()
            heading = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        guard newHeading.headingAccuracy >= 0 else { return }
        let value = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        Task { @MainActor in self.heading = value }
    }

    enum Access { case undecided, allowed, refused }

    /// Whether the person has answered the system's location question.
    @Published private(set) var access = Access.undecided
    /// True while a position has been asked for and not yet turned into a city.
    @Published private(set) var locating = false

    /// Compares the device's position with the saved city. Never shows the
    /// system's permission question: that is only asked from `ask()`.
    func check(against city: City?) {
        self.city = city
        updateAccess()
        if access == .allowed { locate() } else { elsewhere = nil }
    }

    /// Asks for permission if needed, then for the position.
    func ask() {
        updateAccess()
        switch access {
        case .undecided: manager.requestWhenInUseAuthorization()
        case .allowed: locate()
        case .refused: break
        }
    }

    private func locate() {
        locating = true
        manager.requestLocation()
    }

    private func updateAccess() {
        access = switch manager.authorizationStatus {
        case .notDetermined: .undecided
        case .authorizedWhenInUse, .authorizedAlways: .allowed
        default: .refused
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            self.updateAccess()
            if self.access == .allowed { self.locate() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in await self.resolve(location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.locating = false }
    }

    private func resolve(_ location: CLLocation) async {
        defer { locating = false }
        let far = city.map { location.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude)) > limit } ?? false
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

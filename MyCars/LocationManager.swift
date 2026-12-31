import Foundation
import CoreLocation

/// Owns the CLLocationManager.
///
/// Two jobs:
/// 1. One-shot location for the manual "חניתי כאן" button (When In Use).
/// 2. Best-effort automatic parking saving via visit monitoring +
///    significant-change monitoring (needs Always authorization, requested
///    only when the user turns the toggle on).
///
/// Honest limit: iOS gives no reliable background signal when a car's
/// classic Bluetooth disconnects, and visit detection can be delayed or
/// approximate. Automatic saving is therefore best-effort; the manual
/// button is the reliable path. The UI says this in Hebrew.
@MainActor
final class LocationManager: NSObject, ObservableObject {
    @Published private(set) var authorizationStatus: CLAuthorizationStatus
    @Published private(set) var isLocating: Bool = false
    @Published var lastErrorMessage: String? = nil

    /// Called on the main actor when an automatic arrival is detected.
    var onAutomaticArrival: ((CLLocation) -> Void)? = nil
    /// Called on the main actor with the one-shot manual location.
    var onManualLocation: ((CLLocation) -> Void)? = nil

    private let manager = CLLocationManager()
    private var wantsManualLocation = false
    private var autoMonitoringRequested = false

    override init() {
        authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    var isAuthorizedWhenInUseOrAlways: Bool {
        authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways
    }

    var isAuthorizedAlways: Bool {
        authorizationStatus == .authorizedAlways
    }

    var isDeniedOrRestricted: Bool {
        authorizationStatus == .denied || authorizationStatus == .restricted
    }

    // MARK: Manual one-shot

    /// Ask for When In Use if needed, then fetch one location.
    func requestManualLocation() {
        lastErrorMessage = nil
        switch authorizationStatus {
        case .notDetermined:
            wantsManualLocation = true
            isLocating = true
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            wantsManualLocation = true
            isLocating = true
            manager.requestLocation()
        case .denied, .restricted:
            lastErrorMessage = "אין הרשאת מיקום. אפשר לאשר בהגדרות ← פרטיות ואבטחה ← שירותי מיקום ← הרכבים שלי."
        @unknown default:
            lastErrorMessage = "מצב הרשאת המיקום אינו ידוע."
        }
    }

    // MARK: Automatic monitoring

    /// Turn automatic monitoring on. Requests Always authorization if the
    /// user has only granted When In Use so far. Monitoring actually starts
    /// once Always is granted (see the delegate callback).
    func startAutomaticMonitoring() {
        autoMonitoringRequested = true
        switch authorizationStatus {
        case .notDetermined:
            // iOS requires asking for When In Use first; the Always upgrade
            // is requested from the delegate callback after that grant.
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            manager.requestAlwaysAuthorization()
        case .authorizedAlways:
            beginMonitoring()
        case .denied, .restricted:
            lastErrorMessage = "אין הרשאת מיקום, לכן שמירה אוטומטית לא יכולה לעבוד. אפשר לאשר בהגדרות ← פרטיות ואבטחה ← שירותי מיקום ← הרכבים שלי ← תמיד."
        @unknown default:
            break
        }
    }

    func stopAutomaticMonitoring() {
        autoMonitoringRequested = false
        manager.stopMonitoringVisits()
        manager.stopMonitoringSignificantLocationChanges()
    }

    /// Re-apply monitoring after launch if the toggle was left on.
    func resumeAutomaticMonitoringIfNeeded(enabled: Bool) {
        guard enabled else { return }
        autoMonitoringRequested = true
        if isAuthorizedAlways {
            beginMonitoring()
        }
        // If Always was revoked in Settings, stay silent here; the parking
        // screen explains the state and the manual button still works.
    }

    private func beginMonitoring() {
        manager.startMonitoringVisits()
        manager.startMonitoringSignificantLocationChanges()
    }
}

extension LocationManager: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.authorizationStatus = status
            switch status {
            case .authorizedWhenInUse:
                if self.wantsManualLocation {
                    self.manager.requestLocation()
                }
                if self.autoMonitoringRequested {
                    // Upgrade to Always now that When In Use exists.
                    self.manager.requestAlwaysAuthorization()
                }
            case .authorizedAlways:
                if self.wantsManualLocation {
                    self.manager.requestLocation()
                }
                if self.autoMonitoringRequested {
                    self.beginMonitoring()
                }
            case .denied, .restricted:
                self.isLocating = false
                self.wantsManualLocation = false
                if self.autoMonitoringRequested {
                    self.lastErrorMessage = "הרשאת המיקום נדחתה, לכן שמירה אוטומטית לא תעבוד. הכפתור הידני יעבוד אחרי אישור בהגדרות."
                }
            case .notDetermined:
                break
            @unknown default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            if self.wantsManualLocation {
                self.wantsManualLocation = false
                self.isLocating = false
                self.onManualLocation?(location)
            }
            // Significant-change updates also arrive here. They only wake
            // the app; they do not by themselves prove the car parked
            // (slow traffic looks the same), so they never overwrite a
            // saved spot on their own. Visit arrivals do that.
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            if self.wantsManualLocation {
                self.wantsManualLocation = false
                self.isLocating = false
                self.lastErrorMessage = "לא הצלחתי לקבל מיקום. נסה שוב במקום פתוח, או בדוק שהמיקום מופעל בהגדרות."
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit) {
        // Arrival visits have a distant-future departure date. The
        // coordinate is the center of the visited place, so it can be
        // tens of meters off — best effort, as the UI states.
        guard visit.departureDate == Date.distantFuture else { return }
        let location = CLLocation(latitude: visit.coordinate.latitude,
                                  longitude: visit.coordinate.longitude)
        Task { @MainActor [weak self] in
            guard let self, self.autoMonitoringRequested else { return }
            self.onAutomaticArrival?(location)
        }
    }
}

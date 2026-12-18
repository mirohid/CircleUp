import CoreLocation
import UserNotifications

enum PermissionStatus: Sendable { case notDetermined, granted, denied, restricted }

@MainActor protocol LocationPermissionService {
    func status() async -> PermissionStatus
    func requestWhenInUse() async -> PermissionStatus
}

protocol NotificationPermissionService: Sendable {
    func status() async -> PermissionStatus
    func request() async -> PermissionStatus
}

@MainActor
final class SystemLocationPermissionService: NSObject, LocationPermissionService, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<PermissionStatus, Never>?

    override init() { super.init(); manager.delegate = self }

    private static func map(_ s: CLAuthorizationStatus) -> PermissionStatus {
        switch s {
        case .notDetermined: .notDetermined
        case .restricted: .restricted
        case .denied: .denied
        default: .granted
        }
    }
    func status() async -> PermissionStatus { Self.map(manager.authorizationStatus) }

    func requestWhenInUse() async -> PermissionStatus {
        guard manager.authorizationStatus == .notDetermined else { return Self.map(manager.authorizationStatus) }
        return await withCheckedContinuation { cont in
            continuation = cont
            manager.requestWhenInUseAuthorization()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let s = manager.authorizationStatus
        Task { @MainActor in
            guard s != .notDetermined, let c = self.continuation else { return }
            self.continuation = nil
            c.resume(returning: Self.map(s))
        }
    }
}

struct SystemNotificationPermissionService: NotificationPermissionService {
    func status() async -> PermissionStatus {
        let s = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        switch s {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        default: return .granted
        }
    }
    func request() async -> PermissionStatus {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])) ?? false
        return granted ? .granted : .denied
    }
}

import LocalAuthentication
import Observation
import SwiftUI

/// How this iPhone can check who holds it.
enum LockMethod: Equatable, Sendable {
    case faceID, touchID, opticID, passcode
    /// No passcode is set, so iOS can't check anything.
    case none

    var title: String {
        switch self {
        case .faceID: "Face ID lub kod iPhone'a"
        case .touchID: "Touch ID lub kod iPhone'a"
        case .opticID: "Optic ID lub kod"
        case .passcode: "Kod iPhone'a"
        case .none: "Brak kodu na tym iPhonie"
        }
    }
}

enum OwnerAnswer: Equatable, Sendable {
    case confirmed
    case cancelled
    case failed(String)
    /// The passcode was switched off, so there is nothing left to check with.
    case unavailable
}

/// The part of iOS that recognises the owner. Tests replace it.
protocol OwnerChecking: Sendable {
    func method() -> LockMethod
    func check(reason: String) async -> OwnerAnswer
}

/// Face ID, Touch ID and the passcode belong to iOS. FORGE only gets to know whether it worked, and stores nothing about it.
struct SystemOwnerCheck: OwnerChecking {
    func method() -> LockMethod {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return .none }
        // Also false when Face ID is refused for FORGE or blocked after too many tries. The passcode still works then.
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return .passcode }
        switch context.biometryType {
        case .faceID: return .faceID
        case .touchID: return .touchID
        case .opticID: return .opticID
        default: return .passcode
        }
    }

    func check(reason: String) async -> OwnerAnswer {
        let context = LAContext()
        do {
            // This policy offers the passcode by itself when Face ID doesn't work.
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) ? .confirmed : .failed("Nie udało się potwierdzić.")
        } catch { return Self.answer(to: error) }
    }

    static func answer(to error: any Error) -> OwnerAnswer {
        switch (error as? LAError)?.code {
        case .userCancel, .appCancel, .systemCancel: .cancelled
        case .passcodeNotSet: .unavailable
        case .authenticationFailed: .failed("Nie rozpoznano właściciela iPhone'a.")
        case .biometryLockout: .failed("Face ID jest zablokowane po wielu próbach. Odblokuj iPhone'a kodem i spróbuj ponownie.")
        default: .failed("Nie udało się potwierdzić. \(error.localizedDescription)")
        }
    }
}

/// Decides when the screen is hidden and when it needs the owner. It only covers the screen: the workout, the rest timer,
/// notifications, the watch and Apple Health go on behind it.
@MainActor @Observable
final class AppLock {
    private(set) var isLocked: Bool
    /// FORGE is on its way out or in the app switcher.
    private(set) var isAway = false
    private(set) var isChecking = false
    private(set) var problem: String?
    /// The system's own question also makes FORGE inactive. Behind it nothing has to be hidden from the person who is answering.
    var isCovering: Bool { isLocked || (isAway && (isInBackground || !isChecking) && (settings.values.coversApp || settings.values.locksApp)) }
    private var isInBackground = false

    static let delays = [0, 60, 300, 900, 3600]

    private let settings: AppSettings
    private let owner: any OwnerChecking
    /// Goes on while the phone sleeps and can't be changed in the settings, unlike the time of day.
    private let now: @MainActor () -> ContinuousClock.Instant
    @ObservationIgnored private var leftAt: ContinuousClock.Instant?
    /// The system's question makes FORGE inactive for a moment. Without this, a refusal would ask again and again.
    @ObservationIgnored private var hasAsked = false

    init(settings: AppSettings, owner: any OwnerChecking, now: @escaping @MainActor () -> ContinuousClock.Instant = { .now }) {
        self.settings = settings
        self.owner = owner
        self.now = now
        isLocked = settings.values.locksApp
    }

    func method() -> LockMethod { owner.method() }

    func phaseChanged(to phase: ScenePhase) {
        switch phase {
        case .background:
            (isAway, isInBackground) = (true, true)
            // The first time counts: the phase may be reported twice.
            if leftAt == nil { leftAt = now() }
            hasAsked = false
        case .inactive: isAway = true
        case .active:
            if settings.values.locksApp, let leftAt, now() - leftAt >= .seconds(settings.values.lockDelay) { isLocked = true }
            leftAt = nil
            (isAway, isInBackground) = (false, false)
            if isLocked, !hasAsked { Task { await unlock() } }
        @unknown default: break
        }
    }

    func unlock() async {
        guard isLocked, !isChecking else { return }
        hasAsked = true
        switch await ask("Odblokuj FORGE") {
        case .confirmed: isLocked = false
        case .cancelled: break
        case .failed(let text): problem = text
        case .unavailable:
            // Switching the passcode off takes the passcode. Staying locked now would shut the owner out of their own data for good.
            isLocked = false
            settings.update { $0.locksApp = false }
        }
    }

    /// Both directions need the owner: switching on proves that it works here, and switching off isn't for someone who borrowed the phone.
    func setEnabled(_ isOn: Bool) async {
        guard isOn != settings.values.locksApp, !isChecking else { return }
        switch await ask(isOn ? "Włącz blokadę FORGE" : "Wyłącz blokadę FORGE") {
        case .confirmed: settings.update { $0.locksApp = isOn }
        case .cancelled: break
        case .failed(let text): problem = text
        case .unavailable:
            if isOn { problem = "Najpierw ustaw kod w Ustawieniach iPhone'a. Bez niego nie ma czym chronić FORGE." } else { settings.update { $0.locksApp = false } }
        }
    }

    private func ask(_ reason: String) async -> OwnerAnswer {
        problem = nil
        isChecking = true
        defer { isChecking = false }
        return owner.method() == .none ? .unavailable : await owner.check(reason: reason)
    }
}

/// A window above everything else, because sheets and the running workout lie above the root view.
@MainActor
final class LockWindow {
    static let shared = LockWindow()
    private var window: UIWindow?

    func update(_ lock: AppLock, theme: AppTheme) {
        guard lock.isCovering else {
            window?.isHidden = true
            window = nil
            return
        }
        guard window == nil, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let new = UIWindow(windowScene: scene)
        new.windowLevel = .alert + 1
        new.rootViewController = UIHostingController(rootView: LockScreen().environment(lock).preferredColorScheme(theme.colorScheme))
        new.accessibilityViewIsModal = true
        new.isHidden = false
        window = new
    }
}

#if DEBUG
/// Stands in for Face ID in UI tests, because a simulator has no passcode.
@MainActor
final class TestOwner: OwnerChecking {
    private var tries = 0
    nonisolated func method() -> LockMethod { .faceID }
    func check(reason: String) async -> OwnerAnswer {
        tries += 1
        return reason == "Odblokuj FORGE" && tries.isMultiple(of: 2) ? .failed("Nie rozpoznano właściciela iPhone'a.") : .confirmed
    }
}
#endif

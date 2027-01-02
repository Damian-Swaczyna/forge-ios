import SwiftUI

/// Hides training data and photos in the app switcher.
struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Color.forgeBackground.ignoresSafeArea()
            Text("FORGE").font(.largeTitle.bold()).foregroundStyle(Color.forgeAccentText)
        }
    }
}

/// Fills the window above the app.
struct LockScreen: View {
    @Environment(AppLock.self) private var lock
    var body: some View {
        ZStack {
            PrivacyCover().accessibilityHidden(lock.isLocked)
            if lock.isLocked {
                VStack(spacing: Space.m) {
                    Spacer()
                    if let problem = lock.problem { Text(problem).font(.subheadline).foregroundStyle(Color.forgeSecondary).multilineTextAlignment(.center) }
                    Button("Odblokuj") { Task { await lock.unlock() } }.buttonStyle(.forgePrimary).disabled(lock.isChecking).accessibilityIdentifier("unlock")
                }
                .padding(Space.xl)
            }
        }
    }
}

struct LockSettingsView: View {
    @Environment(AppLock.self) private var lock
    @Environment(AppSettings.self) private var settings
    @State private var method = LockMethod.none
    var body: some View {
        ForgeForm {
            Section {
                Toggle("Blokuj FORGE", isOn: Binding(get: { settings.values.locksApp }, set: { new in Task { await lock.setEnabled(new) } }))
                    .disabled(lock.isChecking || (method == .none && !settings.values.locksApp)).accessibilityIdentifier("locksApp")
                if settings.values.locksApp {
                    Picker("Pytaj ponownie", selection: settings.binding(\.lockDelay)) { ForEach(AppLock.delays, id: \.self) { Text(Self.title($0)).tag($0) } }
                }
                if let problem = lock.problem { Text(problem).font(.subheadline).foregroundStyle(Color.forgeDanger) }
            } header: { Text(method.title) } footer: {
                Text(method == .none ? "Najpierw ustaw kod w Ustawieniach iPhone'a. Bez niego nie ma czym chronić FORGE."
                    : "Po zamknięciu FORGE pyta zawsze. Dane twarzy i palca zna tylko iOS. Przypomnienia, licznik przerwy i synchronizacja działają mimo blokady.")
            }
            Section {
                Toggle("Zasłaniaj podgląd", isOn: settings.binding(\.coversApp)).disabled(settings.values.locksApp).accessibilityIdentifier("coversApp")
            } footer: { Text("W przełączniku aplikacji widać wtedy tylko napis FORGE, a nie zdjęcia i treningi. Z włączoną blokadą podgląd jest zawsze zasłonięty.") }
        }
        .forgeScreen()
        .navigationTitle("Blokada i podgląd")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { method = lock.method() }
    }

    private static func title(_ seconds: Int) -> String {
        switch seconds {
        case 0: "Od razu"
        case 3600: "Po godzinie"
        case 60: "Po minucie"
        default: "Po \(seconds / 60) minutach"
        }
    }
}

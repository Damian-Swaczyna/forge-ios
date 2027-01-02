import SwiftUI
import ForgeCore

/// How much light and motion FORGE shows, with an example that plays on every change.
struct EffectSettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var plays = 0

    var body: some View {
        ForgeForm {
            Section {
                EffectPreview(plays: plays).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            } header: { Text("Podgląd") }
            Section {
                Picker("Siła efektów", selection: settings.binding(\.effectsLevel)) { ForEach(EffectsLevel.allCases) { Text($0.title).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden().accessibilityIdentifier("effectsLevel")
                    .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            } header: { Text("Siła efektów") } footer: { Text(settings.values.effectsLevel.detail) }
            Section {
                row("Animacje przejść", "kafelki rosną w ekrany", "arrow.up.left.and.arrow.down.right", \.growsCards)
                row("Ruch modelu ćwiczeń", "odtwarzaj od razu po wejściu", "figure.strengthtraining.traditional", \.playsExercises)
                row("Wibracje", "seria, koniec przerwy, rekord", "iphone.radiowaves.left.and.right", \.touches)
                row("Skan mięśni po treningu", "światło przechodzi przez sylwetkę", "viewfinder", \.scansMuscles).disabled(settings.values.effectsLevel == .off)
                row("Efekty osiągnięć", "rekord i cel świecą mocniej", "trophy", \.celebrates).disabled(settings.values.effectsLevel == .off)
            } footer: {
                Text(reduceMotion ? "W iPhonie jest włączone „Ogranicz ruch”, więc FORGE pokazuje tylko zmianę koloru i stanu. Ruch modelu włączysz ręcznie przy ćwiczeniu."
                    : "Gdy w iPhonie włączysz „Ogranicz ruch”, FORGE pokaże tylko zmianę koloru i stanu.")
            }
        }
        .forgeScreen()
        .navigationTitle("Efekty świetlne")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings.values.effectsLevel) { plays += 1 }
    }

    private func row(_ title: String, _ detail: String, _ icon: String, _ path: WritableKeyPath<AppSettings.Values, Bool>) -> some View {
        Toggle(isOn: settings.binding(path)) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(detail).font(.footnote).foregroundStyle(Color.forgeSecondary)
                }
            } icon: { Image(systemName: icon) }
        }
    }
}

/// A small exercise card that gets done by itself. A tap does it once more.
private struct EffectPreview: View {
    let plays: Int
    @State private var done = 1
    @State private var lights = [0, 0]
    @State private var frame = FramePulse()
    @State private var finished = 0
    @State private var again = 0
    private let effects = LightEffects()

    var body: some View {
        Button { again += 1 } label: {
            VStack(alignment: .leading, spacing: Space.s) {
                Text("Wyciskanie na maszynie").font(.headline)
                Text("Klatka piersiowa, triceps").font(.forgeLabel).foregroundStyle(Color.forgeSecondary).padding(.bottom, Space.xs)
                ForEach(0..<2, id: \.self) { n in
                    HStack {
                        Text("\(n + 1)").font(.subheadline.weight(.semibold)).foregroundStyle(Color.forgeSecondary).frame(width: 24)
                        Text(n == 0 ? "60 kg × 10" : "62,5 kg × 10").font(.forgeValue).monospacedDigit().foregroundStyle(n < done ? Color.forgeText : Color.forgeSecondary)
                        Spacer()
                        TickBox(isOn: n < done).lightPop(lights[n], scale: 1.2).overlay { Sparks(trigger: lights[n], count: 12, radius: 40, hasRing: true) }
                    }
                    .padding(.horizontal, Space.m).frame(minHeight: 48)
                    .background(Color.forgeRaised.opacity(n < done ? 0.55 : 0.3), in: .rect(cornerRadius: Space.smallRadius))
                    .overlay { LightSweep(trigger: lights[n], isReversed: true, strength: 0.5) }
                }
            }
            .forgeCard(.active(Double(done) / 2))
            .overlay { LightFrame(pulse: frame, delay: 0.3) }
            .lightPop(finished, scale: 1.015, delay: 0.6)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Podgląd efektów")
        .accessibilityAddTraits(.isButton)
        .task(id: plays + again) {
            try? await Task.sleep(for: .seconds(0.7))
            guard !Task.isCancelled else { return }
            withAnimation(effects.isOn ? Motion.complete : Motion.fade) { done = 2 }
            if effects.isOn {
                lights[1] += 1
                frame.draw(from: 0.5, to: 1)
                finished += 1
            }
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.fadeSlowly) { done = 1 }
        }
    }
}

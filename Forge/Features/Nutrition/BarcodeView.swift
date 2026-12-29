import AVFoundation
import SwiftUI
import VisionKit
import ForgeCore

/// Reads a barcode with the camera or from the keyboard and finds the product: first on the phone, then online.
struct BarcodeView: View {
    let onRoute: (FoodRoute) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.foodCatalog) private var catalog
    @Environment(\.openURL) private var openURL
    @State private var status = Status.ready
    @State private var camera = Camera.checking
    @State private var typed = ""

    private enum Status: Equatable {
        case ready, looking(String), notFound(String), failed(String, message: String)
    }
    private enum Camera { case checking, on, denied, missing }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                switch camera {
                case .checking: ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                case .on:
                    BarcodeCamera(isActive: status == .ready) { look($0) }
                        .frame(height: 320)
                        .clipShape(.rect(cornerRadius: Space.radius))
                        .overlay(RoundedRectangle(cornerRadius: Space.radius).strokeBorder(Color.forgeStroke))
                        .accessibilityLabel("Podgląd aparatu")
                    if status == .ready { Text("Skieruj aparat na kod kreskowy.").foregroundStyle(Color.forgeSecondary) }
                case .denied:
                    EmptyCard(icon: "camera", title: "Aparat jest wyłączony", message: "Włącz go dla FORGE w Ustawieniach iPhone'a albo wpisz kod poniżej.")
                    Button("Otwórz Ustawienia") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }.buttonStyle(.forgeSecondary)
                case .missing:
                    EmptyCard(icon: "barcode", title: "Skaner nie działa na tym urządzeniu", message: "Wpisz cyfry spod kodu kreskowego.")
                }
                result
                VStack(alignment: .leading, spacing: Space.m) {
                    Text("Wpisz kod").font(.forgeTitle)
                    HStack {
                        TextField("Cyfry spod kodu", text: $typed).keyboardType(.numberPad).font(.title3).monospacedDigit().accessibilityIdentifier("typedCode")
                        Button("Szukaj") {
                            hideKeyboard()
                            if let code = Barcode.normalized(typed) { look(code) }
                        }
                        .fontWeight(.semibold)
                        .disabled(Barcode.normalized(typed) == nil)
                    }
                    if typed.count >= 13, Barcode.normalized(typed) == nil {
                        Text("Ten kod ma literówkę. Sprawdź cyfry.").font(.footnote).foregroundStyle(Color.forgeDanger)
                    }
                }
                .forgeCard()
            }
            .padding(Space.l)
        }
        .scrollDismissesKeyboard(.interactively)
        .forgeScreen()
        .navigationTitle("Kod kreskowy")
        .navigationBarTitleDisplayMode(.inline)
        .task { await prepareCamera() }
        .task(id: status) {
            guard case .looking(let code) = status else { return }
            await find(code)
        }
    }

    @ViewBuilder private var result: some View {
        switch status {
        case .ready: EmptyView()
        case .looking(let code):
            HStack(spacing: Space.m) {
                ProgressView()
                Text("Szukam kodu \(code)…")
            }
            .forgeCard()
        case .notFound(let code):
            VStack(alignment: .leading, spacing: Space.m) {
                Text("Nie ma tego produktu w Open Food Facts").font(.headline)
                Text("Przepisz wartości z etykiety. Następnym razem FORGE rozpozna kod \(code) od razu.").font(.subheadline).foregroundStyle(Color.forgeSecondary)
                Button("Dodaj ten produkt") { onRoute(.new(barcode: code)) }.buttonStyle(.forgePrimary)
                Button("Skanuj inny kod") { status = .ready }.buttonStyle(.forgeSecondary)
            }
            .forgeCard()
        case .failed(let code, let message):
            VStack(alignment: .leading, spacing: Space.m) {
                Text(message)
                Button("Spróbuj ponownie") { status = .looking(code) }.buttonStyle(.forgePrimary)
                Button("Wpisz produkt ręcznie") { onRoute(.new(barcode: code)) }.buttonStyle(.forgeSecondary)
            }
            .forgeCard()
        }
    }

    private func prepareCamera() async {
        guard DataScannerViewController.isSupported else {
            camera = .missing
            return
        }
        camera = await AVCaptureDevice.requestAccess(for: .video) ? .on : .denied
    }

    private func look(_ code: String) {
        if case .looking = status { return }
        status = .looking(code)
    }

    private func find(_ code: String) async {
        let store = NutritionStore(context: context)
        if let saved = store.product(barcode: code) {
            onRoute(.amount(saved))
            return
        }
        do {
            guard let catalog else { throw FoodCatalogError.unavailable }
            let found = try await catalog.product(barcode: code)
            guard !Task.isCancelled else { return }
            if let found { onRoute(.picked(found, store: store)) } else { status = .notFound(code) }
        } catch is CancellationError {
        } catch { status = .failed(code, message: FoodSearch.message(for: error)) }
    }
}

private struct BarcodeCamera: UIViewControllerRepresentable {
    let isActive: Bool
    let onCode: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce])], isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.onCode = onCode
        if isActive, !scanner.isScanning { try? scanner.startScanning() } else if !isActive, scanner.isScanning { scanner.stopScanning() }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) { scanner.stopScanning() }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onCode: (String) -> Void
        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let item) in addedItems {
                guard let code = item.payloadStringValue.flatMap(Barcode.normalized) else { continue }
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                onCode(code)
                return
            }
        }
    }
}

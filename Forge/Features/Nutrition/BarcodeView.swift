import AVFoundation
import SwiftUI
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
    /// Where the camera saw the code.
    @State private var place: CGRect?
    @State private var reads = 0
    @State private var isLit = false
    @State private var didRead = false
    private let effects = LightEffects()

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
                    picture
                        .overlay { ScannerFrame(found: place, isFound: didRead, reads: reads) }
                        .overlay(alignment: .topTrailing) { torch }
                        .frame(height: 400)
                        .clipShape(.rect(cornerRadius: Space.radius))
                        .overlay(RoundedRectangle(cornerRadius: Space.radius).strokeBorder(Color.forgeHairline))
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
                        TextField("Cyfry spod kodu", text: $typed).keyboardType(.numberPad).font(.forgeValue).monospacedDigit().padding(.horizontal, Space.m).frame(minHeight: 48).background(Color.forgeSunken, in: .rect(cornerRadius: Space.smallRadius)).accessibilityIdentifier("typedCode")
                        Button("Szukaj") {
                            hideKeyboard()
                            if let code = Barcode.normalized(typed) { look(code) }
                        }
                        .fontWeight(.semibold).frame(minWidth: 64, minHeight: 48)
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
        .touch(.warning, trigger: hasProblem) { hasProblem }
        .onChange(of: status) { if status == .ready { didRead = false } }
        .task(id: status) {
            guard case .looking(let code) = status else { return }
            await find(code)
        }
    }

    private var hasProblem: Bool {
        switch status {
        case .notFound, .failed: true
        default: false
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

    @ViewBuilder private var picture: some View {
        #if DEBUG
        if UITestSupport.showsTestCamera {
            LinearGradient(colors: [.gray, .black], startPoint: .top, endPoint: .bottom)
                .onTapGesture { read("5900000000015", at: CGRect(x: 100, y: 190, width: 160, height: 4)) }.accessibilityElement().accessibilityIdentifier("testCamera")
        } else { camera(isActive: status == .ready) }
        #else
        camera(isActive: status == .ready)
        #endif
    }
    private func camera(isActive: Bool) -> some View {
        BarcodeCamera(isActive: isActive, isLit: isLit && isActive) { read($0, at: $1) }.accessibilityElement().accessibilityLabel("Podgląd aparatu. Umieść kod kreskowy w ramce.")
    }
    private var hasTorch: Bool {
        #if DEBUG
        if UITestSupport.showsTestCamera { return true }
        #endif
        return BarcodeReader.device?.hasTorch == true
    }
    @ViewBuilder private var torch: some View {
        if hasTorch {
            Button { isLit.toggle() } label: {
                Image(systemName: isLit ? "flashlight.on.fill" : "flashlight.off.fill").font(.headline).foregroundStyle(isLit ? Color.stageAccent : .white)
                    .frame(width: 46, height: 46).background(.black.opacity(0.6), in: .circle).overlay(Circle().strokeBorder(.white.opacity(0.14)))
            }
            .buttonStyle(.forgeTile)
            .padding(Space.l)
            .accessibilityLabel(isLit ? "Wyłącz latarkę" : "Włącz latarkę")
        }
    }
    private func read(_ code: String, at rect: CGRect?) {
        guard status == .ready else { return }
        place = rect
        didRead = true
        if effects.isOn { reads += 1 }
        look(code)
    }

    private func prepareCamera() async {
        #if DEBUG
        if UITestSupport.showsTestCamera { return camera = .on }
        #endif
        guard BarcodeReader.device != nil else {
            camera = .missing
            return
        }
        camera = await AVCaptureDevice.requestAccess(for: .video) ? .on : .denied
    }

    private func look(_ code: String) {
        if case .looking = status { return }
        status = .looking(code)
    }
    /// Lets the tick be seen before the product opens. The search is already running meanwhile.
    private func finishLight(since start: Date) async {
        guard didRead, effects.isOn else { return }
        try? await Task.sleep(for: .seconds(max(0, 0.7 - Date.now.timeIntervalSince(start))))
    }

    private func find(_ code: String) async {
        let store = NutritionStore(context: context), start = Date.now
        if let saved = store.product(barcode: code) {
            await finishLight(since: start)
            guard !Task.isCancelled else { return }
            onRoute(.amount(saved))
            return
        }
        do {
            guard let catalog else { throw FoodCatalogError.unavailable }
            let found = try await catalog.product(barcode: code)
            await finishLight(since: start)
            guard !Task.isCancelled else { return }
            if let found { onRoute(.picked(found, store: store)) } else { status = .notFound(code) }
        } catch is CancellationError {
        } catch { status = .failed(code, message: FoodSearch.message(for: error)) }
    }
}

private struct BarcodeCamera: UIViewRepresentable {
    let isActive: Bool
    let isLit: Bool
    let onCode: (String, CGRect?) -> Void

    func makeCoordinator() -> BarcodeReader { BarcodeReader() }
    func makeUIView(context: Context) -> CameraPreview {
        let view = CameraPreview()
        view.preview.videoGravity = .resizeAspectFill
        view.preview.session = context.coordinator.session
        context.coordinator.preview = view.preview
        view.onTap = { [reader = context.coordinator] in reader.focus(at: $0) }
        return view
    }
    func updateUIView(_ view: CameraPreview, context: Context) {
        context.coordinator.onCode = isActive ? onCode : nil
        context.coordinator.run(isActive)
        context.coordinator.light(isLit)
    }
    static func dismantleUIView(_ view: CameraPreview, coordinator: BarcodeReader) {
        coordinator.onCode = nil
        coordinator.run(false)
    }
}

/// The picture of the camera. A tap focuses there.
private final class CameraPreview: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    var onTap: ((CGPoint) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }
    required init?(coder: NSCoder) { nil }
    @objc private func tapped(_ gesture: UITapGestureRecognizer) { onTap?(preview.captureDevicePointConverted(fromLayerPoint: gesture.location(in: self))) }
}

/// Reads product codes with a camera that is set up for things held close. Starting and focusing happen away from the main thread, so the screen never waits for the camera.
/// The session and the device are touched on `queue` only, which is what makes the class safe to share.
private final class BarcodeReader: NSObject, AVCaptureMetadataOutputObjectsDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    @MainActor var onCode: ((String, CGRect?) -> Void)?
    @MainActor weak var preview: AVCaptureVideoPreviewLayer?
    private let queue = DispatchQueue(label: "app.forge.barcode")
    private var camera: AVCaptureDevice?

    /// A camera made of several lenses comes first: iOS then changes to the lens that can focus at a short distance. The main lens alone is blurred there on many iPhones.
    static var device: AVCaptureDevice? {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInWideAngleCamera], mediaType: .video, position: .back).devices.first
    }

    func run(_ isOn: Bool) {
        queue.async { [self] in
            if isOn {
                if camera == nil { setUp() }
                if camera != nil, !session.isRunning { session.startRunning() }
            } else if session.isRunning { session.stopRunning() }
        }
    }

    private func setUp() {
        guard let device = Self.device, let input = try? AVCaptureDeviceInput(device: device) else { return }
        let output = AVCaptureMetadataOutput()
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        if session.canSetSessionPreset(.hd1920x1080) { session.sessionPreset = .hd1920x1080 }
        guard session.canAddInput(input), session.canAddOutput(output) else { return }
        session.addInput(input)
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.ean13, .ean8, .upce].filter(output.availableMetadataObjectTypes.contains)
        camera = device
        configure(device) {
            // With several lenses 1 is the widest one, and the first change of lens is where the main one begins.
            let main = device.virtualDeviceSwitchOverVideoZoomFactors.first.map { CGFloat(truncating: $0) } ?? 1
            // Half as close again, so that a small code is big enough from a distance where the picture is sharp.
            device.videoZoomFactor = min(main * 1.5, device.maxAvailableVideoZoomFactor)
            if device.isAutoFocusRangeRestrictionSupported { device.autoFocusRangeRestriction = .near }
            if device.isSmoothAutoFocusSupported { device.isSmoothAutoFocusEnabled = false }
        }
        aim(device, at: CGPoint(x: 0.5, y: 0.5))
    }

    /// In the coordinates of the camera, 0 to 1.
    func focus(at point: CGPoint) { queue.async { [self] in if let camera { aim(camera, at: point) } } }

    func light(_ isOn: Bool) {
        queue.async { [self] in
            guard let camera, camera.hasTorch, camera.isTorchAvailable, camera.isTorchActive != isOn else { return }
            configure(camera) { camera.torchMode = isOn ? .on : .off }
        }
    }

    private func aim(_ device: AVCaptureDevice, at point: CGPoint) {
        configure(device) {
            if device.isFocusPointOfInterestSupported { device.focusPointOfInterest = point }
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
            if device.isExposurePointOfInterestSupported { device.exposurePointOfInterest = point }
            if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
        }
    }
    private func configure(_ device: AVCaptureDevice, _ change: () -> Void) {
        guard (try? device.lockForConfiguration()) != nil else { return }
        change()
        device.unlockForConfiguration()
    }

    nonisolated func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard let object = objects.first(where: { ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue.flatMap(Barcode.normalized) != nil }) as? AVMetadataMachineReadableCodeObject,
              let code = object.stringValue.flatMap(Barcode.normalized) else { return }
        nonisolated(unsafe) let seen = object
        // The output was told to call on the main queue.
        MainActor.assumeIsolated {
            guard let found = onCode else { return }
            onCode = nil
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            found(code, preview?.transformedMetadataObject(for: seen)?.bounds)
        }
    }
}

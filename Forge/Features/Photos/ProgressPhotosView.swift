import AVFoundation
import PhotosUI
import SwiftUI
import SwiftData
import ForgeCore

enum PhotoPose: String, CaseIterable, Identifiable {
    case front, side, back
    var id: String { rawValue }
    var title: String {
        switch self {
        case .front: "Przód"
        case .side: "Bok"
        case .back: "Tył"
        }
    }
}

extension ProgressPhoto {
    var pose: PhotoPose { PhotoPose(rawValue: poseRaw) ?? .front }
}

enum PhotoFile {
    /// Smaller and without metadata: drawing the picture again drops the location and the camera data.
    static func prepared(_ data: Data) async -> Data? {
        await Task.detached(priority: .userInitiated) {
            guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
            let scale = min(1, 1800 / max(image.size.width, image.size.height))
            let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.82) { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        }.value
    }
}

/// Private progress photos: they stay in the app's own storage and never enter the photo library.
struct ProgressPhotosView: View {
    @Environment(AppSettings.self) private var settings
    @Query(sort: \ProgressPhoto.date, order: .reverse) private var photos: [ProgressPhoto]
    @Query private var weights: [BodyMeasurement]
    @State private var pose = PhotoPose.front
    @State private var isAdding = false
    @State private var isComparing = false
    @State private var opened: ProgressPhoto?

    init() {
        let raw = MeasurementKind.weight.rawValue
        _weights = Query(filter: #Predicate { $0.kindRaw == raw }, sort: \.date)
    }

    private var shown: [ProgressPhoto] { photos.filter { $0.pose == pose } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                Picker("Ujęcie", selection: $pose) { ForEach(PhotoPose.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                if shown.isEmpty {
                    EmptyCard(icon: "camera", title: "Brak zdjęć: \(pose.title.lowercased())", message: "Rób zdjęcia co 2 lub 4 tygodnie, w tym samym miejscu i świetle. Wtedy widać prawdziwą zmianę.")
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: Space.m)], spacing: Space.m) {
                    ForEach(shown) { photo in
                        Button { opened = photo } label: { PhotoTile(photo: photo, caption: caption(photo)) }.buttonStyle(.plain)
                    }
                }
                Button { isAdding = true } label: { Label("Dodaj zdjęcie", systemImage: "plus") }.buttonStyle(.forgePrimary).accessibilityIdentifier("addPhoto")
                if shown.count > 1 { Button { isComparing = true } label: { Label("Porównaj", systemImage: "rectangle.split.2x1") }.buttonStyle(.forgeSecondary) }
                Label("Zdjęcia są tylko w FORGE na tym iPhonie. Nie trafiają do aplikacji Zdjęcia. Są w zaszyfrowanej kopii danych, którą zrobisz w profilu.", systemImage: "lock")
                    .font(.footnote).foregroundStyle(Color.forgeSecondary)
            }
            .padding(Space.l)
        }
        .forgeScreen()
        .navigationTitle("Zdjęcia sylwetki")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isAdding) { AddPhotoView(pose: pose) }
        .sheet(isPresented: $isComparing) { ComparePhotosView(photos: shown.reversed(), caption: caption) }
        .sheet(item: $opened) { PhotoDetailView(photo: $0, caption: caption($0)) }
    }

    private func caption(_ photo: ProgressPhoto) -> String {
        let date = photo.date.formatted(.dateTime.day().month().year())
        // Only a weight from about the same time says something about the photo.
        let near = weights.min { abs($0.date.timeIntervalSince(photo.date)) < abs($1.date.timeIntervalSince(photo.date)) }
        guard let near, abs(near.date.timeIntervalSince(photo.date)) < 4 * 86_400 else { return date }
        return "\(date), \(settings.weight(near.value))"
    }
}

/// Decodes the picture away from the main thread.
private struct StoredImage: View {
    let photo: ProgressPhoto
    var maxSide: CGFloat = 1800
    @State private var image: UIImage?
    var body: some View {
        ZStack {
            Color.forgeRaised
            if let image { Image(uiImage: image).resizable().scaledToFill() } else { ProgressView() }
        }
        .task(id: photo.id) {
            guard let data = photo.imageData, let full = UIImage(data: data) else { return }
            let scale = min(1, maxSide / max(full.size.width, full.size.height, 1))
            image = await full.byPreparingThumbnail(ofSize: CGSize(width: full.size.width * scale, height: full.size.height * scale)) ?? full
        }
    }
}

private struct PhotoTile: View {
    let photo: ProgressPhoto
    let caption: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.clear.aspectRatio(3 / 4, contentMode: .fit).overlay { StoredImage(photo: photo, maxSide: 700) }.clipShape(.rect(cornerRadius: Space.smallRadius))
            Text(caption).font(.footnote).monospacedDigit().foregroundStyle(Color.forgeSecondary)
        }
        .contentShape(Rectangle())
        .accessibilityElement()
        .accessibilityLabel("Zdjęcie: \(photo.pose.title), \(caption)")
        .accessibilityAddTraits(.isButton)
    }
}

private struct PhotoDetailView: View {
    let photo: ProgressPhoto
    let caption: String
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmsDelete = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.m) {
                    Color.clear.aspectRatio(3 / 4, contentMode: .fit).overlay { StoredImage(photo: photo) }.clipShape(.rect(cornerRadius: Space.radius))
                    if !photo.note.isEmpty { Text(photo.note) }
                }
                .padding(Space.l)
            }
            .forgeScreen()
            .navigationTitle(caption)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Zamknij") { dismiss() } }
                ToolbarItem(placement: .destructiveAction) { Button("Usuń", systemImage: "trash") { confirmsDelete = true } }
            }
            .confirmationDialog("Usunąć to zdjęcie?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("Usuń", role: .destructive) {
                    dismiss()
                    context.delete(photo)
                    context.commit()
                }
            } message: { Text("Odzyskasz je tylko z kopii danych, jeśli była zrobiona z tym zdjęciem.") }
        }
        .tint(Color.forgeAccentText)
    }
}

/// Two photos of one pose with a divider that can be dragged.
private struct ComparePhotosView: View {
    /// Oldest first.
    let photos: [ProgressPhoto]
    let caption: (ProgressPhoto) -> String
    @Environment(\.dismiss) private var dismiss
    @State private var before: UUID?
    @State private var after: UUID?
    @State private var split = 0.5

    private func photo(_ id: UUID?, _ fallback: ProgressPhoto?) -> ProgressPhoto? { photos.first { $0.id == id } ?? fallback }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let old = photo(before, photos.first), let new = photo(after, photos.last) {
                    VStack(alignment: .leading, spacing: Space.l) {
                        Color.clear.aspectRatio(3 / 4, contentMode: .fit)
                            .overlay { StoredImage(photo: new).id(new.id) }
                            .overlay { StoredImage(photo: old).id(old.id).mask(alignment: .leading) { GeometryReader { geo in Rectangle().frame(width: geo.size.width * split) } } }
                            .overlay { divider }
                            .clipShape(.rect(cornerRadius: Space.radius))
                        Slider(value: $split, in: 0...1) { Text("Podział zdjęć") }.tint(Color.forgeAccent)
                        picker("Przed", selection: Binding(get: { old.id }, set: { before = $0 }))
                        picker("Po", selection: Binding(get: { new.id }, set: { after = $0 }))
                    }
                    .padding(Space.l)
                }
            }
            .forgeScreen()
            .navigationTitle("Porównanie")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Zamknij") { dismiss() } } }
        }
        .tint(Color.forgeAccentText)
    }

    private var divider: some View {
        GeometryReader { geo in
            Rectangle().fill(Color.forgeAccent).frame(width: 3).position(x: geo.size.width * split, y: geo.size.height / 2)
            Color.clear.contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 5).onChanged { split = min(max($0.location.x / max(geo.size.width, 1), 0), 1) })
        }
        .accessibilityHidden(true)
    }

    private func picker(_ title: String, selection: Binding<UUID>) -> some View {
        HStack {
            Text(title).font(.headline)
            Spacer()
            Picker(title, selection: selection) { ForEach(photos) { Text(caption($0)).tag($0.id) } }.labelsHidden()
        }
    }
}

private struct AddPhotoView: View {
    @State var pose: PhotoPose
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var date = Date.now
    @State private var note = ""
    @State private var data: Data?
    @State private var picked: PhotosPickerItem?
    @State private var isLoading = false
    @State private var isTaking = false
    @State private var cameraDenied = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let data, let image = UIImage(data: data) {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 340).frame(maxWidth: .infinity).accessibilityLabel("Wybrane zdjęcie")
                    }
                    if isLoading { ProgressView().frame(maxWidth: .infinity) }
                    if UIImagePickerController.isSourceTypeAvailable(.camera) { Button { Task { await takePhoto() } } label: { Label("Zrób zdjęcie", systemImage: "camera") } }
                    PhotosPicker(selection: $picked, matching: .images) { Label("Wybierz z galerii", systemImage: "photo") }
                    if cameraDenied { Button("Włącz aparat w Ustawieniach") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } } }
                    if let error { Text(error).foregroundStyle(Color.forgeDanger) }
                } footer: { Text("FORGE zapisuje własną kopię bez danych o miejscu zrobienia zdjęcia.") }
                Section {
                    Picker("Ujęcie", selection: $pose) { ForEach(PhotoPose.allCases) { Text($0.title).tag($0) } }
                    DatePicker("Data", selection: $date, in: ...Date.now, displayedComponents: .date)
                    TextField("Notatka (opcjonalnie)", text: $note, axis: .vertical)
                }
            }
            .forgeScreen()
            .navigationTitle("Nowe zdjęcie")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Anuluj") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Zapisz", action: save).disabled(data == nil || isLoading) }
            }
            .onChange(of: picked) { _, item in
                guard let item else { return }
                Task { await use(try? await item.loadTransferable(type: Data.self)) }
            }
            .fullScreenCover(isPresented: $isTaking) { CameraView { taken in Task { await use(taken) } }.ignoresSafeArea() }
        }
        .tint(Color.forgeAccentText)
    }

    private func takePhoto() async {
        if await AVCaptureDevice.requestAccess(for: .video) { isTaking = true } else { cameraDenied = true }
    }

    private func use(_ raw: Data?) async {
        isLoading = true
        defer { isLoading = false }
        error = nil
        if let raw, let ready = await PhotoFile.prepared(raw) { data = ready } else { error = "Nie udało się wczytać tego zdjęcia." }
    }

    private func save() {
        let photo = ProgressPhoto(date: date, imageData: data)
        photo.poseRaw = pose.rawValue
        photo.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        context.insert(photo)
        do {
            try context.save()
            dismiss()
        } catch {
            context.delete(photo)
            self.error = "Nie udało się zapisać zdjęcia. \(error.localizedDescription)"
        }
    }
}

private struct CameraView: UIViewControllerRepresentable {
    let onPhoto: (Data?) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let view: CameraView
        init(_ view: CameraView) { self.view = view }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            view.onPhoto((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.95))
            view.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { view.dismiss() }
    }
}

/// Opens the photos from the body page of the progress tab.
struct PhotosCard: View {
    @Query private var photos: [ProgressPhoto]
    var body: some View {
        NavigationLink { ProgressPhotosView() } label: {
            HStack(spacing: Space.l) {
                Image(systemName: "camera.fill").font(.title2).foregroundStyle(Color.forgeAccentText).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Zdjęcia sylwetki").font(.headline)
                    Text(photos.isEmpty ? "Zobacz zmianę, której waga nie pokaże." : Plural.text(photos.count, "zdjęcie", "zdjęcia", "zdjęć")).font(.subheadline).foregroundStyle(Color.forgeSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Color.forgeSecondary).accessibilityHidden(true)
            }
            .forgeCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

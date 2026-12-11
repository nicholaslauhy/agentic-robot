import ImageIO
import PhotosUI
import SwiftUI

enum TestDamageLabel: String, CaseIterable, Identifiable {
    case scratch
    case dent

    var id: Self { self }
    var title: String { rawValue.capitalized }
    var color: Color { self == .scratch ? .orange : HTXTheme.primaryPurple }
}

enum TestDamageSize: String, CaseIterable, Identifiable {
    case large, small

    var id: Self { self }
    var title: String { self == .large ? "Big" : "Small" }
}

struct TestDamageBox: Identifiable {
    var id = UUID()
    var label: TestDamageLabel
    var bounds: CGRect
    var confidence: Double?
    var size: TestDamageSize = .large

    init(label: TestDamageLabel, bounds: CGRect, confidence: Double? = nil) {
        self.label = label
        self.bounds = bounds
        self.confidence = confidence
    }

    init(detection: DamageDetection) throws {
        guard let label = TestDamageLabel(rawValue: detection.damageType.lowercased()),
              let width = detection.imageWidth, let height = detection.imageHeight,
              let x1 = detection.x1, let y1 = detection.y1,
              let x2 = detection.x2, let y2 = detection.y2,
              x1 >= 0, x2 <= width, x1 < x2,
              y1 >= 0, y2 <= height, y1 < y2 else {
            throw URLError(.cannotParseResponse)
        }
        self.init(label: label, bounds: CGRect(
            x: CGFloat(x1) / CGFloat(width), y: CGFloat(y1) / CGFloat(height),
            width: CGFloat(x2 - x1) / CGFloat(width), height: CGFloat(y2 - y1) / CGFloat(height)
        ), confidence: detection.confidence)
    }

    init?(reviewBox: DamageTestReview.Box, size: TestDamageSize) {
        let edges = reviewBox.xyxy
        guard edges.count == 4, let label = TestDamageLabel(rawValue: reviewBox.label) else { return nil }
        self.init(label: label, bounds: CGRect(x: edges[0], y: edges[1],
                                              width: edges[2] - edges[0], height: edges[3] - edges[1]),
                  confidence: reviewBox.score)
        self.size = size
    }

    var reviewBox: DamageTestReview.Box {
        let edges = [bounds.minX, bounds.minY, bounds.maxX, bounds.maxY]
        return .init(label: label.rawValue, xyxy: edges.map { min(1, max(0, Double($0))) }, score: confidence)
    }
}

private struct DamageTestPhoto: Identifiable {
    let id = UUID()
    let originalImage: UIImage
    let pickerItem: PhotosPickerItem
    var croppedImage: UIImage?
    var analyzed = false
    var boxes: [TestDamageBox] = []
    var proposals: [TestDamageBox] = []
    var modelVersion: String?
    var queuedReview: DamageTestReview?

    var image: UIImage { croppedImage ?? originalImage }
    var largeBoxes: [TestDamageBox] { boxes.filter { $0.size == .large } }
    var smallBoxes: [TestDamageBox] { boxes.filter { $0.size == .small } }

    func matches(_ item: PhotosPickerItem) -> Bool {
        if let identifier = pickerItem.itemIdentifier { return identifier == item.itemIdentifier }
        return pickerItem == item
    }
}

private struct DamageTestEdit: Identifiable {
    let id = UUID()
    let photo: DamageTestPhoto
    let box: TestDamageBox?
}

struct CarDamageTestView: View {
    private let photoLimit = 12
    private let batchSize = 3
    @State private var photos: [DamageTestPhoto] = []
    @State private var selectedPhotoID: UUID?
    @State private var edit: DamageTestEdit?
    @State private var photoToCrop: DamageTestPhoto?
    @State private var loading = false
    @State private var analyzing = false
    @State private var submitting = false
    @State private var reviewToConfirm: DamageTestPhoto?
    @State private var message: String?
    @State private var justSubmitted = false
    @State private var importTask: Task<Void, Never>?
    @State private var analysisTask: Task<Void, Never>?

    private var selectedPhoto: DamageTestPhoto? { photos.first { $0.id == selectedPhotoID } }
    private var remainingCount: Int { photos.filter { !$0.analyzed }.count }
    private var busy: Bool { loading || analyzing || submitting }

    private func photoName(_ photo: DamageTestPhoto) -> String {
        guard let index = photos.firstIndex(where: { $0.id == photo.id }) else { return "Photo" }
        return "Photo \(index + 1)"
    }

    var body: some View {
        ZStack {
            SubtleHTXBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    uploadCard
                    if let message { HTXAlert(message: message, isError: true) }
                    if justSubmitted {
                        NavigationLink {
                            AnnotationHistoryView()
                        } label: {
                            HStack {
                                Label("Photo saved to Annotation History", systemImage: "checkmark.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                            }
                            .padding(14)
                            .subtleHTXCard()
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("damage-test-submission-success")
                    }
                    if !photos.isEmpty { photoStrip }
                    if let photo = selectedPhoto { reviewCard(photo) }
                }
                .frame(maxWidth: 760)
                .padding()
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Damage Detection Review")
        .navigationBarTitleDisplayMode(.inline)
        .tint(HTXTheme.primaryPurple)
        .onDisappear {
            importTask?.cancel()
            analysisTask?.cancel()
        }
        .sheet(item: $edit) { item in
            DamageTestBoxEditor(image: item.photo.image, boxes: item.photo.boxes, original: item.box) { box in
                save(box, for: item)
            }
        }
        .sheet(item: $reviewToConfirm) { photo in
            reviewConfirmation(for: photo)
        }
        .fullScreenCover(item: $photoToCrop) { photo in
            cropEditor(for: photo)
        }
    }

    private func cropEditor(for photo: DamageTestPhoto) -> some View {
        let instruction = photo.analyzed
            ? "Drag to select the area you want to keep. Changing the crop clears this photo’s boxes so you can analyze it again."
            : "Drag to select the area you want to keep for analysis."
        let restore: (() -> Void)? = photo.croppedImage == nil ? nil : {
            setCrop(nil, for: photo.id)
            photoToCrop = nil
        }
        return VehicleCropEditorView(
            image: photo.originalImage,
            title: "Crop \(photoName(photo))",
            accentColor: HTXTheme.primaryPurple,
            onCancel: { photoToCrop = nil },
            onSave: { image in
                setCrop(image, for: photo.id)
                photoToCrop = nil
            },
            instruction: instruction,
            onRestoreOriginal: restore
        )
        .tint(HTXTheme.primaryPurple)
    }

    private func reviewConfirmation(for photo: DamageTestPhoto) -> some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(photoName(photo))
                        .font(.headline)
                    if photo.boxes.isEmpty {
                        Text("Confirm you found no big damage in this photo.")
                    } else {
                        Text("Confirm the markings below are correct and that all visible big damage has been marked.")
                        reviewDamageSummary(for: photo)
                    }
                    Text("The photo and final boxes will move to Annotation History and be saved for training review.")
                        .foregroundStyle(.secondary)
                }
                .padding(20)
                .frame(maxWidth: 520, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .accessibilityIdentifier("damage-review-confirm-summary")
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button {
                    reviewToConfirm = nil
                    submitReview(for: photo.id)
                } label: {
                    Text("Submit Review").frame(maxWidth: .infinity)
                }
                .buttonStyle(DamageReviewActionStyle(prominent: true))
                .accessibilityIdentifier("damage-test-confirm-submit")
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
                .background(.regularMaterial)
                .overlay(alignment: .top) { Divider() }
            }
            .background { SubtleHTXBackground() }
            .navigationTitle("Submit Reviewed Photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { reviewToConfirm = nil }
                }
            }
        }
        .tint(HTXTheme.primaryPurple)
        .presentationDetents([.large])
        .presentationContentInteraction(.scrolls)
        .presentationDragIndicator(.hidden)
    }

    private func reviewDamageSummary(for photo: DamageTestPhoto) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if photo.largeBoxes.isEmpty {
                Text("No big damage marked")
            }
            ForEach(TestDamageSize.allCases) { size in
                ForEach(TestDamageLabel.allCases) { label in
                    let count = photo.boxes.count { $0.size == size && $0.label == label }
                    if count > 0 {
                        let damage = count == 1 ? label.rawValue : (label == .scratch ? "scratches" : "dents")
                        Text("\(count) \(size.title.lowercased()) \(damage)")
                    }
                }
            }
        }
        .font(.subheadline.weight(.medium))
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HTXTheme.softPurpleControl, in: RoundedRectangle(cornerRadius: 12))
    }

    private var uploadCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Check photos for damage")
                        .font(.title3.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(photos.isEmpty ? "Add up to \(photoLimit) photos to check for big scratches and dents."
                         : "\(photos.count) of \(photoLimit) photos selected")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("damage-test-selection-count")
                }
                Spacer(minLength: 0)
                DamageGuideButton()
            }

            if loading || analyzing {
                analysisStatus
            } else if remainingCount > 0 {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        photoPicker
                        analyzeButton
                    }
                    VStack(spacing: 10) {
                        analyzeButton
                        photoPicker
                    }
                }
            } else {
                photoPicker
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .subtleHTXCard()
    }

    private var photoPicker: some View {
        PhotosPicker(
            selection: Binding(get: { photos.map(\.pickerItem) }, set: importPhotos),
            maxSelectionCount: photoLimit,
            selectionBehavior: .ordered, matching: .images, photoLibrary: .shared()
        ) {
            Label(photos.isEmpty ? "Add Photos" : "Add more photos", systemImage: photos.isEmpty ? "plus" : "photo")
                .frame(maxWidth: .infinity)
        }
        // The iPad Photos staging preview can open blank. The picker can still show the selection count.
        .photosPickerDisabledCapabilities(UIDevice.current.userInterfaceIdiom == .pad ? .stagingArea : [])
        .buttonStyle(DamageReviewActionStyle(prominent: photos.isEmpty))
        .disabled(busy)
        .accessibilityIdentifier("damage-test-picker")
    }

    private var analyzeButton: some View {
        Button(action: analyze) {
            Text(remainingCount == 1 ? "Analyze 1 Photo" : "Analyze \(remainingCount) Photos")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(DamageReviewActionStyle(prominent: true))
        .disabled(busy)
        .accessibilityIdentifier("damage-test-analyze")
    }

    private var analysisStatus: some View {
        HStack(spacing: 12) {
            ProgressView()
                .tint(HTXTheme.primaryPurple)
                .accessibilityHidden(true)
            Text(analyzing ? "Analyzing photos…" : "Loading photos…")
                .font(.subheadline.weight(.medium))
                .layoutPriority(1)
                .accessibilityIdentifier("damage-test-progress")
            Spacer(minLength: 0)
            if analyzing {
                Button(role: .cancel) { analysisTask?.cancel() } label: {
                    Text("Cancel")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Cancel analysis")
                .accessibilityIdentifier("damage-test-cancel-analysis")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 5)
        .frame(minHeight: 48)
        .background(HTXTheme.softPurpleControl, in: RoundedRectangle(cornerRadius: 12))
    }

    private var photoStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(photos) { photo in
                    Button {
                        selectedPhotoID = photo.id
                    } label: {
                        VStack(spacing: 5) {
                            Image(uiImage: photo.image)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 86, height: 61)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            Text(photoName(photo)).font(.caption.weight(.semibold))
                        }
                        .padding(5)
                        .background(photo.id == selectedPhotoID ? HTXTheme.selectedPurpleControl : HTXTheme.softPurpleCard)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(photo.id == selectedPhotoID ? .isSelected : [])
                    .accessibilityIdentifier("damage-test-photo-\(photoName(photo))")
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func reviewCard(_ photo: DamageTestPhoto) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            photoHeader(photo)
            Image(uiImage: photo.image)
                .resizable()
                .scaledToFit()
                .overlay {
                    GeometryReader { geometry in
                        ForEach(photo.boxes) { box in
                            Rectangle()
                                .strokeBorder(.white, lineWidth: 4)
                                .overlay {
                                    Rectangle().strokeBorder(box.label.color, style: StrokeStyle(
                                        lineWidth: 2, dash: box.size == .small ? [5, 3] : []
                                    ))
                                }
                                .frame(width: box.bounds.width * geometry.size.width, height: box.bounds.height * geometry.size.height)
                                .position(x: box.bounds.midX * geometry.size.width, y: box.bounds.midY * geometry.size.height)
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .accessibilityLabel(photoName(photo))

            if photo.analyzed {
                if photo.boxes.isEmpty {
                    Text("No damage boxes on this photo.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                ForEach(photo.boxes) { box in
                    HStack {
                        Circle().fill(box.label.color).frame(width: 8, height: 8).accessibilityHidden(true)
                        VStack(alignment: .leading) {
                            Text("\(box.size.title) \(box.label.rawValue)").font(.subheadline.weight(.semibold))
                            if let confidence = box.confidence {
                                Text("Model score \(confidence, format: .percent.precision(.fractionLength(0)))")
                                    .font(.caption).foregroundStyle(.secondary)
                            } else {
                                Text("Manual annotation").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button { edit = DamageTestEdit(photo: photo, box: box) } label: {
                            Image(systemName: "pencil").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Edit \(box.size.title.lowercased()) \(box.label.rawValue) box")
                        Button(role: .destructive) { removeBox(box.id, from: photo.id) } label: {
                            Image(systemName: "trash").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Remove \(box.size.title.lowercased()) \(box.label.rawValue) box")
                    }
                    .buttonStyle(.borderless)
                    .disabled(busy || photo.queuedReview != nil)
                }
                if photo.queuedReview != nil {
                    if submitting {
                        ProgressView("Submitting review…")
                    } else {
                        Button {
                            submitReview(for: photo.id)
                        } label: {
                            Label("Retry Submission", systemImage: "arrow.clockwise")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(DamageReviewActionStyle(prominent: true))
                        .disabled(busy)
                        .accessibilityIdentifier("damage-test-retry-submit")
                    }
                } else {
                    VStack(spacing: 10) {
                        Button {
                            edit = DamageTestEdit(photo: photo, box: nil)
                        } label: {
                            Label("Add Damage", systemImage: "plus")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(DamageReviewActionStyle(prominent: false))
                        .accessibilityIdentifier("damage-test-add-box")

                        Button {
                            reviewToConfirm = photo
                        } label: {
                            Text("Submit Reviewed Photo")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(DamageReviewActionStyle(prominent: true))
                        .accessibilityIdentifier("damage-test-submit-review")
                    }
                    .disabled(busy)
                }
            } else {
                Text("Analyze this photo to review or add damage boxes.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Button(role: .destructive) {
                removePhoto(photo.id)
            } label: {
                Label("Remove Photo", systemImage: "trash")
            }
            .buttonStyle(AnnotationActionStyle(.destructive))
            .padding(.top, 4)
            .disabled(busy)
            .accessibilityIdentifier("damage-test-remove-photo")
        }
        .padding(16)
        .subtleHTXCard()
    }

    private func photoHeader(_ photo: DamageTestPhoto) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                Text(photoName(photo)).font(.headline)
                Spacer(minLength: 0)
                cropAction(photo)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(photoName(photo)).font(.headline)
                cropAction(photo)
            }
        }
    }

    @ViewBuilder private func cropAction(_ photo: DamageTestPhoto) -> some View {
        if photo.queuedReview == nil {
            Button {
                photoToCrop = photo
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "crop").accessibilityHidden(true)
                    Text("Crop")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(HTXTheme.primaryPurple)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(HTXTheme.primaryPurple.opacity(0.09), in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .accessibilityLabel("Crop Photo")
            .accessibilityIdentifier("damage-test-crop-photo")
        }
    }

    private func importPhotos(_ items: [PhotosPickerItem]) {
        guard !busy, items != photos.map(\.pickerItem) else { return }
        let previous = photos
        loading = true
        message = nil
        importTask = Task { @MainActor in
            defer { loading = false }
            var failed = 0
            var selected: [DamageTestPhoto] = []
            for item in items.prefix(photoLimit) {
                guard !Task.isCancelled else { return }
                if selected.contains(where: { $0.matches(item) }) { continue }
                if let existing = previous.first(where: { $0.matches(item) }) {
                    selected.append(existing)
                    continue
                }
                let data = try? await item.loadTransferable(type: Data.self)
                guard !Task.isCancelled else { return }
                guard let data, let image = Self.decodePhoto(data) else {
                    failed += 1
                    continue
                }
                selected.append(DamageTestPhoto(originalImage: image, pickerItem: item))
            }
            photos = selected
            if !photos.contains(where: { $0.id == selectedPhotoID }) {
                selectedPhotoID = photos.first?.id
            }
            if failed > 0 { message = "Could not open \(failed) selected photo(s). Try selecting them again." }
        }
    }

    private static func decodePhoto(_ data: Data) -> UIImage? {
        // Bound decoded image memory while preserving enough detail for the large-damage route.
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2560
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }

    private func analyze() {
        let pending = photos.filter { !$0.analyzed }
        guard !busy, !pending.isEmpty else { return }
        analyzing = true
        message = nil
        analysisTask = Task { @MainActor in
            defer { analyzing = false }
            do {
                for start in stride(from: 0, to: pending.count, by: batchSize) {
                    let batch = Array(pending[start..<min(start + batchSize, pending.count)])
                    let response = try await DamageAnalysisService.shared.analyzeDamageTest(
                        images: batch.map(\.image), photoNames: batch.map(photoName)
                    )
                    let detections = response.results
                    try Task.checkCancellation()
                    guard detections.allSatisfy({ batch.indices.contains($0.angleIndex) }) else {
                        throw URLError(.cannotParseResponse)
                    }
                    let boxesByPhoto = try Dictionary(grouping: detections, by: \.angleIndex)
                        .mapValues { try $0.map(TestDamageBox.init(detection:)) }
                    for (index, photo) in batch.enumerated() {
                        if let row = photos.firstIndex(where: { $0.id == photo.id }) {
                            photos[row].boxes = boxesByPhoto[index, default: []]
                            photos[row].proposals = photos[row].boxes
                            photos[row].modelVersion = response.largeDamagePolicy.version
                            photos[row].analyzed = true
                        }
                    }
                }
            } catch {
                if !Task.isCancelled {
                    message = "Could not analyze the remaining photos. Check the backend connection and try again."
                }
            }
        }
    }

    private func removePhoto(_ id: UUID) {
        guard let index = photos.firstIndex(where: { $0.id == id }) else { return }
        photos.remove(at: index)
        if selectedPhotoID == id {
            selectedPhotoID = photos.isEmpty ? nil : photos[min(index, photos.count - 1)].id
        }
    }

    private func setCrop(_ image: UIImage?, for id: UUID) {
        guard !busy, let index = photos.firstIndex(where: { $0.id == id }),
              photos[index].queuedReview == nil else { return }
        photos[index].croppedImage = image
        photos[index].analyzed = false
        photos[index].boxes.removeAll()
        photos[index].proposals.removeAll()
        photos[index].modelVersion = nil
        message = nil
    }

    private func removeBox(_ id: UUID, from photoID: UUID) {
        guard !busy, let index = photos.firstIndex(where: { $0.id == photoID }),
              photos[index].analyzed, photos[index].queuedReview == nil else { return }
        photos[index].boxes.removeAll { $0.id == id }
    }

    private func save(_ box: TestDamageBox, for item: DamageTestEdit) {
        guard !busy, let index = photos.firstIndex(where: { $0.id == item.photo.id }),
              photos[index].analyzed, photos[index].queuedReview == nil else { return }
        if let existing = photos[index].boxes.firstIndex(where: { $0.id == box.id }) {
            photos[index].boxes[existing] = box
        } else {
            photos[index].boxes.append(box)
        }
    }

    private func submitReview(for id: UUID) {
        guard !busy, let index = photos.firstIndex(where: { $0.id == id }),
              photos[index].analyzed,
              let version = photos[index].modelVersion else { return }
        let photo = photos[index]
        let smallBoxes = photo.smallBoxes.map(\.reviewBox)
        let review = photo.queuedReview ?? DamageTestReview(
            submissionId: id, modelVersion: version,
            outcome: photo.largeBoxes.isEmpty ? "no_large_damage" : "damage_marked",
            proposals: photo.proposals.map(\.reviewBox), finalBoxes: photo.largeBoxes.map(\.reviewBox),
            smallReviewStatus: smallBoxes.isEmpty ? .unreviewed : .partial, smallBoxes: smallBoxes
        )
        // Freeze the snapshot so retrying after a lost response cannot change it.
        photos[index].queuedReview = review
        submitting = true
        message = nil
        justSubmitted = false
        Task { @MainActor in
            defer { submitting = false }
            do {
                try await DamageAnalysisService.shared.submitDamageTestReview(review, image: photo.image)
                removePhoto(id)
                justSubmitted = true
            } catch {
                message = "Could not confirm the submission. Try again to send the same review."
            }
        }
    }
}

private struct DamageReviewActionStyle: ButtonStyle {
    let prominent: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 48)
            .foregroundStyle(prominent ? .white : HTXTheme.primaryPurple)
            .background(
                prominent ? HTXTheme.primaryPurple : HTXTheme.softPurpleControl,
                in: RoundedRectangle(cornerRadius: 12)
            )
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
    }
}

struct DamageTestBoxEditor: View {
    let image: UIImage
    let original: TestDamageBox?
    let annotationNumber: Int?
    let referenceBoxes: [DamageReferenceBox]
    let onSave: (TestDamageBox) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var label: TestDamageLabel
    @State private var size: TestDamageSize
    @State private var bounds: CGRect?

    init(
        image: UIImage, boxes: [TestDamageBox], original: TestDamageBox?,
        annotationNumber: Int? = nil, onSave: @escaping (TestDamageBox) -> Void
    ) {
        self.image = image
        self.original = original
        self.annotationNumber = annotationNumber
        self.referenceBoxes = boxes.filter { $0.id != original?.id }.map {
            DamageReferenceBox(id: $0.id, bounds: $0.bounds, color: $0.label.color)
        }
        self.onSave = onSave
        _label = State(initialValue: original?.label ?? .scratch)
        _size = State(initialValue: original?.size ?? .large)
        _bounds = State(initialValue: original?.bounds)
    }

    private var validBounds: CGRect? {
        guard let bounds, bounds.width * image.size.width >= 0.999, bounds.height * image.size.height >= 0.999 else { return nil }
        return bounds
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 4) {
                            Text("Damage Type").font(.subheadline.weight(.semibold))
                            DamageGuideButton(kind: .type)
                        }
                        Picker("Damage type", selection: $label) {
                            ForEach(TestDamageLabel.allCases) { type in
                                Text(type.title).tag(type)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(maxWidth: 360)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 4) {
                            Text("Damage Size").font(.subheadline.weight(.semibold))
                            DamageGuideButton()
                        }
                        Picker("Damage size", selection: $size) {
                            ForEach(TestDamageSize.allCases) { size in
                                Text(size.title).tag(size)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(maxWidth: 360)
                    }
                    Text(bounds == nil ? "Drag across the photo to outline the damage." : BoundingBoxOverlayView.adjustmentHint)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    BoundingBoxOverlayView(image: image, normalizedBBox: $bounds, accentColor: label.color,
                                           isInteractive: true, referenceBoxes: referenceBoxes)
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel("Damage box drawing area")
                        .accessibilityIdentifier("damage-test-box-canvas")
                }
                .frame(maxWidth: 760)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(spacing: 8) {
                    ClearPhotoRectangleButton(showsBackground: true) { bounds = nil }
                        .labelStyle(.titleAndIcon)
                        .font(.subheadline.weight(.semibold))
                        .opacity(bounds == nil ? 0.45 : 1)
                        .disabled(bounds == nil)

                    Button("Save Box") { saveBox() }
                        .buttonStyle(DamageReviewActionStyle(prominent: true))
                        .disabled(validBounds == nil)
                }
                .frame(maxWidth: 760, alignment: .trailing)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(.regularMaterial)
            }
            .navigationTitle(editorTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func saveBox() {
        guard let bounds = validBounds else { return }
        var box = original ?? TestDamageBox(label: label, bounds: bounds)
        box.label = label
        box.bounds = bounds
        box.confidence = nil
        box.size = size
        onSave(box)
        dismiss()
    }

    private var editorTitle: String {
        if let annotationNumber { return "Edit Annotation \(annotationNumber)" }
        return original == nil ? "Add Damage" : "Edit Damage"
    }
}

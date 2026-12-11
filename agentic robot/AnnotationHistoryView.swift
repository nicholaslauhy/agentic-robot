import SwiftUI

struct AnnotationHistoryView: View {
    private enum Layout: String {
        case list, photos
    }

    @AppStorage("annotationHistoryLayout") private var layout: Layout = .list
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @ScaledMetric(relativeTo: .body) private var minimumPhotoWidth = 152.0
    @State private var entries: [AnnotationHistoryEntry] = []
    @State private var nextCursor: Int?
    @State private var loading = false
    @State private var loaded = false
    @State private var error: String?
    @State private var filter = AnnotationHistoryFilter()
    @State private var reviewers: [AnnotationReviewerOption] = []
    @State private var canFilterReviewers = false
    @State private var reviewerListFailed = false
    @State private var pendingReload = false
    @State private var requestID = UUID()

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if loaded { filterBar }
                if let error {
                    HTXAlert(message: error, isError: true)
                    Button("Try Again") { Task { await load(append: false) } }
                        .buttonStyle(.bordered)
                }
                if loaded && entries.isEmpty && !loading && error == nil {
                    ContentUnavailableView(
                        "No Reviewed Photos", systemImage: "clock.arrow.circlepath",
                        description: Text(filter == AnnotationHistoryFilter()
                            ? "Photos linked to your account appear here after submission. An administrator can link older reviews."
                            : "No photos match these filters.")
                    )
                }
                historyEntries
                if loading || (!loaded && error == nil) {
                    ProgressView().padding()
                } else if nextCursor != nil && error == nil {
                    Button("Load More") { Task { await load(append: true) } }
                        .buttonStyle(.bordered)
                }
            }
            .frame(maxWidth: layout == .photos ? 900 : 760)
            .padding()
            .frame(maxWidth: .infinity)
        }
        .background { SubtleHTXBackground().ignoresSafeArea() }
        .navigationTitle("Annotation History")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: filter) {
            entries = []
            nextCursor = nil
            await load(append: false)
        }
        .onAppear {
            if pendingReload {
                pendingReload = false
                Task { await load(append: false) }
            }
        }
        .refreshable { await load(append: false) }
    }

    private var filterBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    if canFilterReviewers { reviewerMenu }
                    damageTypeMenu()
                    damageSizeMenu()
                    clearFilters
                    Spacer(minLength: 0)
                    layoutPicker
                }
                VStack(alignment: .leading, spacing: 8) {
                    if canFilterReviewers || filter != AnnotationHistoryFilter() {
                        HStack(spacing: 8) {
                            if canFilterReviewers { reviewerMenu }
                            Spacer(minLength: 0)
                            clearFilters
                        }
                    }
                    HStack(spacing: 6) {
                        damageTypeMenu(compact: true)
                        damageSizeMenu(compact: true)
                        Spacer(minLength: 0)
                        layoutPicker
                    }
                }
            }
            if reviewerListFailed {
                Button("Retry Reviewer List") { Task { await loadReviewers() } }
                    .font(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .subtleHTXCard()
    }

    private var layoutPicker: some View {
        Picker("History view", selection: $layout) {
            Label("List", systemImage: "list.bullet")
                .labelStyle(.iconOnly)
                .tag(Layout.list)
            Label("Photos", systemImage: "square.grid.2x2")
                .labelStyle(.iconOnly)
                .tag(Layout.photos)
        }
        .pickerStyle(.segmented)
        .frame(width: 96)
        .accessibilityIdentifier("annotation-history-layout")
    }

    @ViewBuilder
    private var historyEntries: some View {
        switch layout {
        case .list:
            ForEach(entries) { entry in
                reviewLink(entry) { row(entry) }
            }
        case .photos:
            let minimumWidth = horizontalSizeClass == .regular ? max(205, minimumPhotoWidth) : minimumPhotoWidth
            LazyVGrid(columns: [GridItem(.adaptive(minimum: minimumWidth), spacing: 12, alignment: .top)], spacing: 12) {
                ForEach(entries) { entry in
                    reviewLink(entry) {
                        AnnotationHistoryPhotoCard(entry: entry, damageSummary: damageSummary(entry))
                    }
                }
            }
        }
    }

    private func reviewLink<Content: View>(_ entry: AnnotationHistoryEntry, @ViewBuilder label: () -> Content) -> some View {
        NavigationLink {
            AnnotationHistoryDetail(entry: entry, damageFilter: filter.damage, sizeFilter: filter.size) {
                pendingReload = true
            }
        } label: {
            label()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("annotation-history-entry")
    }

    private var reviewerMenu: some View {
        let nameCounts = Dictionary(grouping: reviewers) { $0.name.lowercased() }
        let options = reviewers.map { reviewer in
            let sharedName = nameCounts[reviewer.name.lowercased(), default: []].count > 1
            let title = sharedName && !reviewer.id.isEmpty ? "\(reviewer.name) (\(reviewer.id.suffix(6)))" : reviewer.name
            return (value: reviewer.id, title: title)
        }
        return filterMenu("Reviewer", defaultTitle: "All reviewers", icon: "person.crop.circle",
                          selection: $filter.reviewer, options: options)
            .accessibilityIdentifier("annotation-filter-reviewer")
    }

    private func damageTypeMenu(compact: Bool = false) -> some View {
        filterMenu("Damage type", defaultTitle: "All damage types", icon: "viewfinder",
                   selection: $filter.damage, options: TestDamageLabel.allCases.map { ($0.rawValue, $0.title) },
                   compactTitle: compact ? "All types" : nil)
            .accessibilityIdentifier("annotation-filter-type")
    }

    private func damageSizeMenu(compact: Bool = false) -> some View {
        filterMenu("Damage size", defaultTitle: "All sizes", icon: "ruler",
                   selection: $filter.size, options: TestDamageSize.allCases.map { ($0.rawValue, $0.title) },
                   compactTitle: compact ? "All sizes" : nil)
            .accessibilityIdentifier("annotation-filter-size")
    }

    private func filterMenu(
        _ label: String, defaultTitle: String, icon: String, selection: Binding<String?>,
        options: [(value: String, title: String)], compactTitle: String? = nil
    ) -> some View {
        let selected = selection.wrappedValue
        let title = options.first(where: { $0.value == selected })?.title ?? defaultTitle
        let displayTitle = selected == nil ? (compactTitle ?? title) : title
        let accent = HTXTheme.primaryPurple
        return Menu {
            filterOption(defaultTitle, value: nil, selection: selection)
            ForEach(options, id: \.value) { option in
                filterOption(option.title, value: option.value, selection: selection)
            }
        } label: {
            HStack(spacing: 7) {
                if compactTitle == nil {
                    Image(systemName: icon)
                        .foregroundStyle(accent)
                }
                Text(displayTitle)
                    .lineLimit(1)
                    .foregroundStyle(selected == nil ? Color.primary : accent)
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(selected == nil ? Color.secondary : accent)
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, compactTitle == nil ? 12 : 8)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(selected == nil ? HTXTheme.softPurpleControl : HTXTheme.selectedPurpleControl, in: Capsule())
            .overlay { Capsule().strokeBorder(selected == nil ? HTXTheme.softPurpleBorder : accent.opacity(0.36)) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(title)
    }

    private func filterOption(_ title: String, value: String?, selection: Binding<String?>) -> some View {
        Button {
            selection.wrappedValue = value
        } label: {
            if selection.wrappedValue == value {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
        .accessibilityAddTraits(selection.wrappedValue == value ? .isSelected : [])
    }

    @ViewBuilder private var clearFilters: some View {
        if filter != AnnotationHistoryFilter() {
            Button {
                filter = AnnotationHistoryFilter()
            } label: {
                Label("Clear", systemImage: "xmark")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(minHeight: 44)
                    .foregroundStyle(Color.red)
                    .background(Color.red.opacity(0.09), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Clear filters")
            .accessibilityIdentifier("annotation-filter-clear")
        }
    }

    private func row(_ entry: AnnotationHistoryEntry) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "photo")
                .font(.headline)
                .foregroundStyle(HTXTheme.primaryPurple)
                .frame(width: 42, height: 42)
                .background(HTXTheme.primaryPurple.opacity(0.09), in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(entry.reviewerName ?? "Reviewer not recorded").font(.headline)
                Text(entry.submittedAt, format: .dateTime.day().month().year().hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(damageSummary(entry)).font(.subheadline)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(14)
        .subtleHTXCard()
    }

    private func damageSummary(_ entry: AnnotationHistoryEntry) -> String {
        let counts = ["scratch", "dent"].compactMap { label -> String? in
            guard filter.damage == nil || filter.damage == label else { return nil }
            let big = filter.size == TestDamageSize.small.rawValue ? 0 : entry.largeCounts[label, default: 0]
            let small = filter.size == TestDamageSize.large.rawValue ? 0 : entry.smallCounts[label, default: 0]
            let total = big + small
            guard total > 0 else { return nil }
            let name = total == 1 ? label : (label == "scratch" ? "scratches" : "dents")
            return "\(total) \(name)"
        }
        return counts.isEmpty ? "No damage marked" : counts.joined(separator: " · ")
    }

    private func load(append: Bool) async {
        if append && loading { return }
        let cursor = append ? nextCursor : nil
        if append && cursor == nil { return }
        let id = UUID()
        requestID = id
        let currentFilter = filter
        loading = true
        error = nil
        defer { if requestID == id { loading = false } }
        do {
            let page = try await AnnotationHistoryService.shared.page(before: cursor, filter: currentFilter)
            guard requestID == id, filter == currentFilter, !Task.isCancelled else { return }
            if append {
                let loaded = Set(entries.map(\.id))
                entries.append(contentsOf: page.entries.filter { !loaded.contains($0.id) })
            } else {
                entries = page.entries
            }
            nextCursor = page.nextCursor
            loaded = true
            canFilterReviewers = page.canFilterReviewers
            if page.canFilterReviewers && !append { await loadReviewers() }
        } catch {
            if requestID == id, filter == currentFilter, !Task.isCancelled {
                self.error = (error as? AnnotationHistoryService.ConnectionError)?.errorDescription
                    ?? "Could not load annotation history. Try again."
            }
        }
    }

    private func loadReviewers() async {
        do {
            let options = try await AnnotationHistoryService.shared.reviewers()
            guard !Task.isCancelled else { return }
            reviewers = options
                + reviewers.filter { option in option.id == filter.reviewer && !options.contains { $0.id == option.id } }
            reviewerListFailed = false
        } catch {
            if !Task.isCancelled { reviewerListFailed = true }
        }
    }
}

private struct AnnotationHistoryPhotoCard: View {
    let entry: AnnotationHistoryEntry
    let damageSummary: String
    @State private var preview: UIImage?
    @State private var previewUnavailable = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HTXTheme.primaryPurple.opacity(0.07)
                .aspectRatio(4.0 / 3.0, contentMode: .fit)
                .overlay {
                    if let preview {
                        Image(uiImage: preview)
                            .resizable()
                            .scaledToFit()
                    } else if previewUnavailable {
                        Image(systemName: "photo")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                    } else {
                        ProgressView()
                    }
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(damageSummary)
                    .font(.subheadline.weight(.semibold))
                Text(entry.reviewerName ?? "Reviewer not recorded")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(entry.submittedAt, format: .dateTime.day().month().year())
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
        }
        .subtleHTXCard()
        .task(id: entry.id) {
            guard preview == nil else { return }
            previewUnavailable = false
            do {
                preview = try await AnnotationHistoryService.shared.photoPreview(entry.id)
            } catch {
                if !Task.isCancelled { previewUnavailable = true }
            }
        }
    }
}

private struct AnnotationHistoryDetail: View {
    enum Overlay: String, CaseIterable {
        case final = "Final annotations"
        case model = "Model detections"
    }

    let entry: AnnotationHistoryEntry
    let damageFilter: String?
    let sizeFilter: String?
    let onChange: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var overlay = Overlay.final
    @State private var showAllFinalBoxes = false
    @State private var detail: AnnotationHistoryEntry?
    @State private var photo: UIImage?
    @State private var loading = true
    @State private var error: String?
    @State private var actionError: String?
    @State private var saving = false
    @State private var confirmRemoval = false
    @State private var showingLink = false
    @State private var draft: [EditableHistoryAnnotation]?
    @State private var nextAnnotationNumber = 1
    @State private var draftChanged = false
    @State private var editConflict = false
    @State private var boxEditor: HistoryBoxSelection?

    private var current: AnnotationHistoryEntry { detail ?? entry }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(current.reviewerName ?? "Reviewer not recorded").font(.headline)
                    Text(current.submittedAt, format: .dateTime.day().month().year().hour().minute())
                    if let linkedBy = current.linkedByName {
                        Text("Reviewer linked by \(linkedBy)").foregroundStyle(.secondary)
                    }
                    if let editedBy = current.editedByName, let editedAt = current.editedAt {
                        Text("Edited by \(editedBy) · \(editedAt.formatted(date: .abbreviated, time: .shortened))")
                            .foregroundStyle(.secondary)
                    }
                    Text("Model \(current.modelVersion)").textSelection(.enabled)
                }
                .font(.subheadline)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .subtleHTXCard()

                if let actionError {
                    HTXAlert(message: actionError, isError: true)
                    if editConflict {
                        Button("Discard Draft and Reload") {
                            clearDraft()
                            Task { await loadPhoto() }
                        }
                        .buttonStyle(.bordered)
                    }
                }
                if draft == nil { reviewActions }
                if let photo, let draft {
                    editableReview(photo, annotations: draft)
                } else if let photo, let detail {
                    Picker("Boxes on photo", selection: $overlay) {
                        ForEach(Overlay.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if overlay == .final && (damageFilter != nil || sizeFilter != nil) {
                        Toggle("Show all final boxes", isOn: $showAllFinalBoxes)
                            .font(.subheadline)
                    }
                    annotatedImage(photo, detail: detail)
                    HStack(spacing: 14) {
                        Label("Scratch", systemImage: "square").foregroundStyle(.orange)
                        Label("Dent", systemImage: "square").foregroundStyle(HTXTheme.primaryPurple)
                        if overlay == .final && !visibleBoxes(detail.smallBoxes ?? [], size: .small).isEmpty {
                            Text("Dashed boxes are small")
                        }
                    }
                    .font(.caption)
                } else if let error {
                    HTXAlert(message: error, isError: true)
                    Button("Retry Photo") { Task { await loadPhoto() } }
                        .buttonStyle(.bordered)
                } else if loading {
                    ProgressView("Loading photo…")
                }

                if draft == nil {
                    damageTable
                    comparisonCard
                    removePhotoAction
                }
            }
            .frame(maxWidth: draft == nil ? 760 : 1100)
            .padding()
            .frame(maxWidth: .infinity)
        }
        .background { SubtleHTXBackground().ignoresSafeArea() }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let draft { editActions(draft) }
        }
        .navigationTitle("Reviewed Photo")
        .navigationBarTitleDisplayMode(.inline)
        .task { if photo == nil { await loadPhoto() } }
        .sheet(item: $boxEditor) { selection in
            if let photo, let draft {
                DamageTestBoxEditor(
                    image: photo, boxes: draft.map(\.box), original: selection.annotation?.box,
                    annotationNumber: selection.annotation?.number
                ) { box in
                    if let index = self.draft?.firstIndex(where: { $0.id == box.id }),
                       let previous = self.draft?[index].box {
                        guard previous.bounds != box.bounds || previous.label != box.label || previous.size != box.size else { return }
                        self.draft?[index].box = box
                    } else {
                        self.draft?.append(EditableHistoryAnnotation(number: nextAnnotationNumber, box: box))
                        nextAnnotationNumber += 1
                    }
                    draftChanged = true
                }
            }
        }
        .sheet(isPresented: $showingLink) {
            LegacyAnnotationReviewerPicker { reviewer in
                try await changeReview { try await AnnotationHistoryService.shared.link(entry.id, reviewerUID: reviewer.id) }
            }
        }
        .alert("Remove reviewed photo?", isPresented: $confirmRemoval) {
            Button("Remove Photo", role: .destructive) { Task { await removeReview() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the photo and its annotations from history and future training exports.")
        }
    }

    private var damageTable: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Final damage").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 8) {
                GridRow {
                    Text("Damage")
                    Text("Big")
                    Text("Small")
                }
                .font(.subheadline.weight(.semibold))
                ForEach(["scratch", "dent"], id: \.self) { label in
                    GridRow {
                        Text(label.capitalized)
                        Text(current.largeCounts[label, default: 0], format: .number)
                        Text(current.smallCounts[label, default: 0], format: .number)
                    }
                }
            }
            .font(.subheadline)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .subtleHTXCard()
    }

    private var comparisonCard: some View {
        let comparison = current.comparison
        return VStack(alignment: .leading, spacing: 8) {
            Text("Big-damage box comparison").font(.headline)
            if let f1 = comparison.f1 {
                Text(f1, format: .percent.precision(.fractionLength(1)))
                    .font(.title2.weight(.bold))
                    .accessibilityLabel(Text("Box F1 \(f1, format: .percent.precision(.fractionLength(1)))"))
                Text("Box F1").font(.caption).foregroundStyle(.secondary)
            } else {
                Text("No big boxes to compare").font(.subheadline)
            }
            Text("\(comparison.matched) matched · \(comparison.unmatched) extra · \(comparison.missed) missed")
                .font(.subheadline)
            Text("Compared with the final big boxes. A match needs the same damage type and at least 50% box overlap (IoU). This score describes this photo only.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .subtleHTXCard()
    }

    private func annotatedImage(_ photo: UIImage, detail: AnnotationHistoryEntry) -> some View {
        let bigBoxes = overlay == .final ? visibleBoxes(detail.largeBoxes ?? [], size: .large) : detail.proposals ?? []
        let smallBoxes = overlay == .final ? visibleBoxes(detail.smallBoxes ?? [], size: .small) : []
        return Image(uiImage: photo)
            .resizable()
            .scaledToFit()
            .overlay {
                GeometryReader { proxy in
                    ZStack(alignment: .topLeading) {
                        boxOutlines(bigBoxes, in: proxy.size, dashed: false)
                        boxOutlines(smallBoxes, in: proxy.size, dashed: true)
                    }
                    .accessibilityHidden(true)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .accessibilityLabel("Reviewed car photo with \(overlay.rawValue.lowercased())")
            .accessibilityIdentifier("annotation-history-photo")
    }

    private func visibleBoxes(_ boxes: [DamageTestReview.Box], size: TestDamageSize) -> [DamageTestReview.Box] {
        if showAllFinalBoxes { return boxes }
        guard sizeFilter == nil || sizeFilter == size.rawValue else { return [] }
        return boxes.filter { damageFilter == nil || damageFilter == $0.label }
    }

    @ViewBuilder private var reviewActions: some View {
        if current.canLinkReviewer || (current.canEdit && detail != nil && photo != nil) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    editAction
                    linkReviewerAction
                }
                VStack(alignment: .leading, spacing: 8) {
                    editAction
                    linkReviewerAction
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .disabled(saving)
        }
    }

    @ViewBuilder private var editAction: some View {
        if current.canEdit, let detail, photo != nil {
            Button {
                let big = (detail.largeBoxes ?? []).compactMap { TestDamageBox(reviewBox: $0, size: .large) }
                let small = (detail.smallBoxes ?? []).compactMap { TestDamageBox(reviewBox: $0, size: .small) }
                let boxes = big + small
                draft = boxes.enumerated().map { EditableHistoryAnnotation(number: $0.offset + 1, box: $0.element) }
                nextAnnotationNumber = boxes.count + 1
                draftChanged = false
                editConflict = false
                actionError = nil
            } label: {
                Label("Edit Annotations", systemImage: "square.and.pencil")
            }
            .buttonStyle(AnnotationActionStyle(.primary))
            .accessibilityIdentifier("annotation-edit")
        }
    }

    @ViewBuilder private var linkReviewerAction: some View {
        if current.canLinkReviewer {
            Button {
                showingLink = true
            } label: {
                Label("Link Reviewer", systemImage: "person.crop.circle.badge.plus")
            }
            .buttonStyle(AnnotationActionStyle(.secondary))
            .accessibilityIdentifier("annotation-link-reviewer")
        }
    }

    private var removePhotoAction: some View {
        Button(role: .destructive) {
            confirmRemoval = true
        } label: {
            Label("Remove Photo", systemImage: "trash")
        }
        .buttonStyle(AnnotationActionStyle(.destructive))
        .disabled(saving)
        .accessibilityIdentifier("annotation-remove")
    }

    private func editableReview(_ photo: UIImage, annotations: [EditableHistoryAnnotation]) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 20) {
                editablePhoto(photo, annotations: annotations)
                    .frame(minWidth: 500, maxWidth: .infinity)
                annotationRows(photo, annotations: annotations)
                    .frame(minWidth: 340, maxWidth: 400)
            }
            VStack(alignment: .leading, spacing: 16) {
                editablePhoto(photo, annotations: annotations)
                annotationRows(photo, annotations: annotations)
            }
        }
    }

    private func editablePhoto(_ photo: UIImage, annotations: [EditableHistoryAnnotation]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !annotations.isEmpty {
                Text("Tap a numbered box or its row to edit.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Image(uiImage: photo)
                .resizable()
                .scaledToFit()
                .accessibilityLabel("Car photo")
                .overlay {
                    GeometryReader { proxy in
                        // Smaller boxes need to remain tappable when they sit inside larger boxes.
                        if proxy.size.width > 0 && proxy.size.height > 0 {
                            ForEach(annotations.sorted { $0.area > $1.area }) { annotation in
                                numberedOutline(annotation, in: proxy.size)
                            }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .frame(maxHeight: 580)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func numberedOutline(_ annotation: EditableHistoryAnnotation, in size: CGSize) -> some View {
        let bounds = annotation.box.bounds
        let rect = CGRect(x: bounds.minX * size.width, y: bounds.minY * size.height,
                          width: bounds.width * size.width, height: bounds.height * size.height)
        let insetX = min(22, size.width / 2)
        let insetY = min(22, size.height / 2)
        let badgeX = min(max(rect.minX + 12, insetX), size.width - insetX)
        let badgeY = min(max(rect.minY - 14, insetY), size.height - insetY)
        let badgeHitArea = CGRect(x: badgeX - 22, y: badgeY - 22, width: 44, height: 44)
        let hitArea = rect.union(badgeHitArea).intersection(CGRect(origin: .zero, size: size))
        let dash: [CGFloat] = annotation.box.size == .small ? [5, 3] : []
        return Button {
            boxEditor = HistoryBoxSelection(annotation: annotation)
        } label: {
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .strokeBorder(annotation.box.label.color, style: StrokeStyle(lineWidth: 2, dash: dash))
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX - hitArea.minX, y: rect.minY - hitArea.minY)
                annotationBadge(annotation)
                    .position(x: badgeX - hitArea.minX, y: badgeY - hitArea.minY)
            }
            .frame(width: hitArea.width, height: hitArea.height, alignment: .topLeading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .position(x: hitArea.midX, y: hitArea.midY)
        .accessibilityLabel("Edit annotation \(annotation.number), \(annotation.title.lowercased())")
        .accessibilityIdentifier("annotation-photo-box-\(annotation.number)")
        .disabled(saving)
    }

    private func annotationRows(_ photo: UIImage, annotations: [EditableHistoryAnnotation]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Annotations").font(.headline)
            if annotations.isEmpty {
                Text("No annotations on this photo.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(annotations) { annotation in
                HStack(spacing: 8) {
                    Button {
                        boxEditor = HistoryBoxSelection(annotation: annotation)
                    } label: {
                        HStack(spacing: 9) {
                            annotationBadge(annotation)
                            if let thumbnail = thumbnail(photo, for: annotation.box.bounds) {
                                Image(uiImage: thumbnail)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 54, height: 44)
                                    .background(.black.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                                    .clipShape(RoundedRectangle(cornerRadius: 7))
                                    .accessibilityHidden(true)
                            }
                            Text(annotation.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Spacer(minLength: 0)
                            Image(systemName: "pencil")
                                .foregroundStyle(HTXTheme.primaryPurple)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Edit annotation \(annotation.number), \(annotation.title.lowercased())")
                    .accessibilityIdentifier("annotation-row-edit-\(annotation.number)")
                    Button(role: .destructive) {
                        draft?.removeAll { $0.id == annotation.id }
                        draftChanged = true
                    } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(.red)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove annotation \(annotation.number), \(annotation.title.lowercased())")
                    .accessibilityIdentifier("annotation-row-remove-\(annotation.number)")
                }
            }
        }
        .disabled(saving)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .subtleHTXCard()
    }

    private func annotationBadge(_ annotation: EditableHistoryAnnotation) -> some View {
        Text(annotation.number, format: .number)
            .font(.caption.weight(.bold).monospacedDigit())
            .foregroundStyle(annotation.box.label == .scratch ? .black : .white)
            .padding(.horizontal, 7)
            .frame(minWidth: 26, minHeight: 26)
            .background(annotation.box.label.color, in: Capsule())
            .accessibilityHidden(true)
    }

    private func thumbnail(_ photo: UIImage, for bounds: CGRect) -> UIImage? {
        guard let source = photo.cgImage else { return nil }
        let padded = bounds.insetBy(dx: -max(0.02, bounds.width / 4), dy: -max(0.02, bounds.height / 4))
        let width = CGFloat(source.width)
        let height = CGFloat(source.height)
        let pixels = CGRect(x: padded.minX * width, y: padded.minY * height,
                            width: padded.width * width, height: padded.height * height)
            .integral.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard !pixels.isEmpty, let crop = source.cropping(to: pixels) else { return nil }
        return UIImage(cgImage: crop)
    }

    private func editActions(_ annotations: [EditableHistoryAnnotation]) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                addDamageAction
                cancelEditAction
                saveEditAction(annotations)
            }
            VStack(spacing: 8) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        addDamageAction
                        cancelEditAction
                    }
                    VStack(spacing: 8) {
                        addDamageAction
                        cancelEditAction
                    }
                }
                saveEditAction(annotations)
            }
        }
        .disabled(saving)
        .frame(maxWidth: 680)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(.regularMaterial)
        .overlay(alignment: .top) { Divider() }
    }

    private var addDamageAction: some View {
        Button {
            boxEditor = HistoryBoxSelection(annotation: nil)
        } label: {
            Label("Add Damage", systemImage: "plus")
        }
        .buttonStyle(AnnotationActionStyle(.secondary))
        .accessibilityIdentifier("annotation-edit-add")
    }

    private var cancelEditAction: some View {
        Button("Cancel") { clearDraft() }
            .buttonStyle(AnnotationActionStyle(.neutral))
            .accessibilityIdentifier("annotation-edit-cancel")
    }

    private func saveEditAction(_ annotations: [EditableHistoryAnnotation]) -> some View {
        Button(saving ? "Saving…" : "Save Annotations") {
            Task { await saveAnnotations(annotations.map(\.box)) }
        }
        .buttonStyle(AnnotationActionStyle(.primary))
        .disabled(!draftChanged || editConflict)
        .accessibilityIdentifier("annotation-edit-save")
    }

    private func clearDraft() {
        draft = nil
        actionError = nil
        editConflict = false
    }

    private func saveAnnotations(_ boxes: [TestDamageBox]) async {
        actionError = nil
        do {
            try await changeReview {
                try await AnnotationHistoryService.shared.edit(
                    entry.id, revision: current.revision,
                    large: boxes.filter { $0.size == .large }.map(\.reviewBox),
                    small: boxes.filter { $0.size == .small }.map(\.reviewBox)
                )
            }
            clearDraft()
            overlay = .final
        } catch {
            if let failure = error as? AnnotationHistoryService.ConnectionError, case .conflict = failure {
                editConflict = true
                actionError = "Another administrator updated this photo. Reload it before making another change."
            } else {
                actionError = error.localizedDescription
            }
        }
    }

    private func changeReview(_ update: () async throws -> AnnotationHistoryEntry) async throws {
        saving = true
        defer { saving = false }
        detail = try await update()
        onChange()
    }

    private func removeReview() async {
        saving = true
        actionError = nil
        defer { saving = false }
        do {
            try await AnnotationHistoryService.shared.remove(entry.id)
            onChange()
            dismiss()
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func boxOutlines(_ boxes: [DamageTestReview.Box], in size: CGSize, dashed: Bool) -> some View {
        ForEach(boxes.indices, id: \.self) { index in
            let box = boxes[index]
            if box.xyxy.count == 4 {
                let width = (box.xyxy[2] - box.xyxy[0]) * size.width
                let height = (box.xyxy[3] - box.xyxy[1]) * size.height
                Rectangle()
                    .strokeBorder(box.label == "scratch" ? .orange : HTXTheme.primaryPurple,
                                  style: StrokeStyle(lineWidth: 2, dash: dashed ? [5, 3] : []))
                    .frame(width: width, height: height)
                    .position(x: box.xyxy[0] * size.width + width / 2, y: box.xyxy[1] * size.height + height / 2)
            }
        }
    }

    private func loadPhoto() async {
        loading = true
        error = nil
        photo = nil
        defer { loading = false }
        do {
            async let record = AnnotationHistoryService.shared.detail(entry.id)
            async let image = AnnotationHistoryService.shared.photo(entry.id)
            (detail, photo) = try await (record, image)
        } catch {
            if !Task.isCancelled {
                self.error = (error as? AnnotationHistoryService.ConnectionError)?.errorDescription
                    ?? "Could not load the reviewed photo. Try again."
            }
        }
    }
}

struct AnnotationActionStyle: ButtonStyle {
    enum Treatment {
        case primary, secondary, neutral, destructive
    }

    let treatment: Treatment
    @Environment(\.isEnabled) private var isEnabled

    init(_ treatment: Treatment) {
        self.treatment = treatment
    }

    func makeBody(configuration: Configuration) -> some View {
        let prominent = treatment == .primary
        let accent: Color = switch treatment {
        case .destructive: .red
        case .neutral: .primary
        case .primary, .secondary: HTXTheme.primaryPurple
        }
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return configuration.label
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .frame(maxWidth: prominent || treatment == .destructive ? .infinity : nil)
            .foregroundStyle(prominent ? .white : accent)
            .background(prominent ? accent : accent.opacity(0.10), in: shape)
            .overlay { shape.strokeBorder(accent.opacity(prominent ? 0 : 0.24)) }
            .contentShape(shape)
            .opacity(isEnabled ? (configuration.isPressed ? 0.72 : 1) : 0.45)
    }
}

private struct HistoryBoxSelection: Identifiable {
    let id = UUID()
    let annotation: EditableHistoryAnnotation?
}

private struct EditableHistoryAnnotation: Identifiable {
    let number: Int
    var box: TestDamageBox

    var id: UUID { box.id }
    var area: CGFloat { box.bounds.width * box.bounds.height }
    var title: String { "\(box.size.title) \(box.label.rawValue)" }
}

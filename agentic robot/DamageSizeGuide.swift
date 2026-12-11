import SwiftUI

enum DamageGuideKind: String {
    case size, type

    var title: String { self == .size ? "Damage Size Guide" : "Damage Type Guide" }
}

struct DamageGuideButton: View {
    var kind: DamageGuideKind = .size
    @State private var showingGuide = false

    var body: some View {
        Button { showingGuide = true } label: {
            Image(systemName: "info.circle")
                .font(.title3.weight(.semibold))
                .foregroundStyle(HTXTheme.primaryPurple)
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open damage \(kind.rawValue) guide")
        .accessibilityIdentifier("damage-\(kind.rawValue)-guide")
        .sheet(isPresented: $showingGuide) { DamageGuide(kind: kind) }
    }
}

private struct DamageGuide: View {
    let kind: DamageGuideKind
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if kind == .size {
                        Text("Judge the mark relative to the panel. Use a wider photo for scale if you only have a close-up.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    comparison(
                        title: kind == .size ? "Scratches" : "Scratch",
                        imageName: "DamageGuideScratches",
                        imageDescription: "A short scratch on the left and a long scrape across the door on the right.",
                        highlights: [CGRect(x: 0.218, y: 0.531, width: 0.066, height: 0.060),
                                     CGRect(x: 0.516, y: 0.474, width: 0.455, height: 0.204)],
                        color: .orange,
                        typeDescription: "A line or scraped patch on the surface. Look for scuffed paint, exposed material, or paint transferred from another object.",
                        small: "A short line or scuff in one spot.",
                        big: "A long scrape or a wide area of damaged paint."
                    )
                    comparison(
                        title: kind == .size ? "Dents" : "Dent",
                        imageName: "DamageGuideDents",
                        imageDescription: "A small dimple on the left and a broad depression on the right.",
                        highlights: [CGRect(x: 0.213, y: 0.435, width: 0.067, height: 0.119),
                                     CGRect(x: 0.586, y: 0.311, width: 0.292, height: 0.399)],
                        color: HTXTheme.primaryPurple,
                        typeDescription: "A dimple, depression or crease that changes the shape of a panel. Look for reflections that bend around the affected area.",
                        small: "A dimple confined to a small spot on the panel.",
                        big: "A broad depression or crease that changes the shape of a noticeable part of the panel."
                    )

                    if kind == .size {
                        DisclosureGroup("How the benchmark measures big damage") {
                            Text("In benchmark photos, a box is big if it covers at least 2% of the image and its width or height spans at least 15% of the corresponding image dimension. The manual size label is based on what you see on the panel.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .padding(.top, 5)
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(14)
                        .subtleHTXCard()
                    }
                }
                .padding(16)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .background { SubtleHTXBackground() }
            .navigationTitle(kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(HTXTheme.primaryPurple)
    }

    private func comparison(title: String, imageName: String, imageDescription: String, highlights: [CGRect], color: Color,
                            typeDescription: String, small: String, big: String) -> some View {
        let captionLayout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Image(imageName)
                .resizable()
                .scaledToFit()
                .overlay {
                    GeometryReader { geometry in
                        ForEach(highlights.indices, id: \.self) { index in
                            let box = highlights[index]
                            RoundedRectangle(cornerRadius: 2)
                                .strokeBorder(.white, lineWidth: 3)
                                .overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(color, lineWidth: 1.5) }
                                .frame(width: box.width * geometry.size.width, height: box.height * geometry.size.height)
                                .position(x: box.midX * geometry.size.width, y: box.midY * geometry.size.height)
                        }
                    }
                    .accessibilityHidden(true)
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .accessibilityLabel(imageDescription)
            if kind == .size {
                captionLayout {
                    caption("Small", small)
                    caption("Big", big)
                }
            } else {
                Text(typeDescription).font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(13)
        .subtleHTXCard()
    }

    private func caption(_ title: String, _ description: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold))
                .foregroundStyle(HTXTheme.primaryPurple)
            Text(description).font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

import SwiftUI

struct DamagePresenceResultView: View {
    let plate: String
    let carType: CarType
    let results: [DamagePresenceImage]
    let images: [UIImage]
    let angleIndices: [Int]
    let onBackToScratchScan: () -> Void
    let onLogout: () -> Void

    @State private var regions: [DamageDetection] = []
    @State private var showRegions = false
    @State private var locating = false
    @State private var regionError: String?
    @State private var locationTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Damage check").font(.largeTitle.bold())
                Text("\(carType.rawValue) · \(plate)").foregroundStyle(.secondary)
                Text("Each photo is checked separately for scratches and dents. Both can be present.")
                ForEach(results) { result in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(result.angle).font(.headline)
                        if images.indices.contains(result.imageIndex) {
                            Image(uiImage: images[result.imageIndex])
                                .resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        decision("Scratch", result.classes["scratch"])
                        decision("Dent", result.classes["dent"])
                    }
                    .padding().background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                Text("Not detected means the model did not find enough evidence. Check faint marks in the original photo or take a closer photo.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Retake or change photos", action: onBackToScratchScan)
                    .buttonStyle(.borderedProminent)
                Divider()
                Text("Large damage regions · Preview").font(.headline)
                Text("Find rectangles around larger scratches and dents. Small marks are left out of this check. Review the edges and adjust any rectangle before saving the report.")
                    .font(.subheadline).foregroundStyle(.secondary)
                if let regionError { Text(regionError).foregroundStyle(.red) }
                if locating {
                    ProgressView("Finding large damage regions…")
                    Button("Cancel") { locationTask?.cancel() }
                } else {
                    Button("Find large damage regions") { findRegions() }.buttonStyle(.borderedProminent)
                }
            }
            .padding()
        }
        .navigationTitle("Scratch & dent")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Logout", action: onLogout) }
        .navigationDestination(isPresented: $showRegions) {
            DamageAnalysisResultView(
                plate: plate, carType: carType, detections: regions, scanImages: images,
                onBackToScratchScan: onBackToScratchScan, onLogout: onLogout
            )
        }
        .onDisappear { locationTask?.cancel() }
    }

    private func decision(_ title: String, _ result: DamagePresenceDecision?) -> some View {
        HStack {
            Text(title).fontWeight(.semibold)
            Spacer()
            Text(result.map { $0.present ? "Detected" : "Not detected" } ?? "Unavailable")
                .foregroundStyle(result?.present == true ? Color.orange : Color.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func findRegions() {
        locating = true
        regionError = nil
        locationTask = Task { @MainActor in
            defer { locating = false }
            do {
                let result = try await DamageAnalysisService.shared.analyzeForPlate(
                    plate: plate, images: images, angleIndices: angleIndices, largeDamageOnly: true
                )
                try Task.checkCancellation()
                regions = result
                showRegions = true
            } catch {
                if !Task.isCancelled { regionError = "Could not load damage regions. Please try again." }
            }
        }
    }
}

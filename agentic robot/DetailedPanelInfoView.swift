import AVKit
import SwiftUI
import UIKit

struct DetailedPanelInfoView: View {
    let panel: DetailedVehiclePanel
    let onOpenRecorder: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var closeUp = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    photoGuide

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Recording example")
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                        Text(DetailedVehicleScanSpecification.operatorInstruction)
                            .foregroundStyle(.secondary)
                        if let url = panel.guideVideoURL {
                            DetailedPanelExamplePlayer(url: url)
                        }
                        Text("Record for about five seconds and stop at the end of the sweep.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: 620)
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom) {
                if let onOpenRecorder {
                    Button(action: onOpenRecorder) {
                        Label("Open Recorder", systemImage: "video.fill")
                            .fontWeight(.semibold)
                            .frame(maxWidth: 580)
                            .frame(minHeight: 32)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.roundedRectangle(radius: 12))
                    .tint(HTXTheme.primaryPurple)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(.bar)
                }
            }
            .background { SubtleHTXBackground() }
            .navigationTitle(panel.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(onOpenRecorder == nil ? "Done" : "Cancel") { dismiss() }
                }
            }
        }
        .tint(HTXTheme.primaryPurple)
    }

    private var photoGuide: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Where to aim")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            if let overview = UIImage(named: panel.guideOverviewImage) {
                let displayed = closeUp ? cropped(overview) ?? overview : overview
                Image(uiImage: displayed)
                    .resizable()
                    .scaledToFit()
                    .overlay {
                        if !closeUp {
                            GeometryReader { geometry in
                                let area = panel.guidePhotoRegion
                                RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(.white, lineWidth: 5)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 6)
                                            .strokeBorder(HTXTheme.primaryPurple, lineWidth: 3)
                                    }
                                    .frame(
                                        width: area.width * geometry.size.width,
                                        height: area.height * geometry.size.height
                                    )
                                    .position(
                                        x: area.midX * geometry.size.width,
                                        y: area.midY * geometry.size.height
                                    )
                            }
                            .allowsHitTesting(false)
                        }
                    }
                    .clipShape(.rect(cornerRadius: 12))
                    .frame(maxWidth: .infinity)
                    .frame(height: 270)
                    .background(HTXTheme.softPurpleCard, in: .rect(cornerRadius: 12))
                    .accessibilityLabel(closeUp
                        ? "\(panel.displayName) close-up"
                        : "\(panel.overviewAngle.label) of the example car with \(panel.displayName) outlined")

                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                        closeUp.toggle()
                    }
                } label: {
                    Label(closeUp ? "Show overview" : "Zoom to panel", systemImage: closeUp ? "minus.magnifyingglass" : "plus.magnifyingglass")
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 28)
                }
                .buttonStyle(.bordered)
            }

            Text(panel.coverageHint)
                .foregroundStyle(.secondary)
        }
    }

    private func cropped(_ image: UIImage) -> UIImage? {
        guard let source = image.cgImage else { return nil }
        let area = panel.guidePhotoRegion.insetBy(dx: -0.035, dy: -0.055)
        let unit = area.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        let pixels = CGRect(
            x: unit.minX * CGFloat(source.width),
            y: unit.minY * CGFloat(source.height),
            width: unit.width * CGFloat(source.width),
            height: unit.height * CGFloat(source.height)
        ).integral
        return source.cropping(to: pixels).map { UIImage(cgImage: $0) }
    }
}

private struct DetailedPanelExamplePlayer: View {
    let url: URL
    @State private var player: AVPlayer?
    @State private var poster: UIImage?

    var body: some View {
        Group {
            if let player {
                VideoPlayer(player: player)
            } else {
                Button {
                    let player = AVPlayer(url: url)
                    self.player = player
                    player.play()
                } label: {
                    ZStack {
                        Color.black
                        if let poster {
                            Image(uiImage: poster)
                                .resizable()
                                .scaledToFit()
                                .accessibilityHidden(true)
                        }
                        Label("Play recording example", systemImage: "play.fill")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(.black.opacity(0.76), in: Capsule())
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .aspectRatio(540.0 / 448.0, contentMode: .fit)
        .frame(maxWidth: 420)
        .clipShape(.rect(cornerRadius: 12))
        .frame(maxWidth: .infinity)
        .task(id: url) {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 540, height: 448)
            if let frame = try? await generator.image(at: .zero), !Task.isCancelled {
                poster = UIImage(cgImage: frame.image)
            }
        }
        .onDisappear { player?.pause() }
    }
}

extension DetailedVehiclePanel {
    var guideVideoURL: URL? {
        Bundle.main.url(forResource: "DetailedGuide-\(rawValue)", withExtension: "mp4")
    }

    var guideOverviewImage: String {
        switch overviewAngle {
        case .front: "DetailedGuideFront"
        case .rear: "DetailedGuideRear"
        case .leftSide: "DetailedGuideLeft"
        case .rightSide: "DetailedGuideRight"
        }
    }

    var guidePhotoRegion: CGRect {
        switch self {
        case .frontUpper: CGRect(x: 0.025, y: 0.27, width: 0.91, height: 0.43)
        case .frontLower: CGRect(x: 0.025, y: 0.62, width: 0.90, height: 0.25)
        case .rearUpper: CGRect(x: 0.04, y: 0.33, width: 0.90, height: 0.33)
        case .rearLower: CGRect(x: 0.05, y: 0.58, width: 0.87, height: 0.25)
        case .leftFrontQuarter: CGRect(x: 0.025, y: 0.32, width: 0.26, height: 0.51)
        case .leftFrontDoor: CGRect(x: 0.275, y: 0.34, width: 0.24, height: 0.40)
        case .leftRearDoor: CGRect(x: 0.51, y: 0.34, width: 0.23, height: 0.40)
        case .leftRearQuarter: CGRect(x: 0.68, y: 0.32, width: 0.29, height: 0.51)
        case .rightFrontQuarter: CGRect(x: 0.73, y: 0.38, width: 0.26, height: 0.55)
        case .rightFrontDoor: CGRect(x: 0.49, y: 0.39, width: 0.28, height: 0.46)
        case .rightRearDoor: CGRect(x: 0.27, y: 0.39, width: 0.24, height: 0.46)
        case .rightRearQuarter: CGRect(x: 0.01, y: 0.37, width: 0.32, height: 0.57)
        }
    }
}

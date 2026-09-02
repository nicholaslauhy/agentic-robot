import AVFoundation
import CoreGraphics
import ImageIO
import UIKit
import UniformTypeIdentifiers

struct DetailedScanFrame: Identifiable, @unchecked Sendable {
    let id: UUID
    let timestampSeconds: Double
    /// A small display image. The full-resolution evidence is kept on disk so
    /// twelve panels do not retain sixty decoded 2560-pixel images in memory.
    let image: UIImage
    let sourceFileURL: URL?
    let brightness: Double
    let sharpness: Double
    let clippedPixelRatio: Double

    nonisolated init(
        id: UUID = UUID(),
        timestampSeconds: Double,
        image: UIImage,
        sourceFileURL: URL? = nil,
        brightness: Double,
        sharpness: Double,
        clippedPixelRatio: Double
    ) {
        self.id = id
        self.timestampSeconds = timestampSeconds
        self.image = image
        self.sourceFileURL = sourceFileURL
        self.brightness = brightness
        self.sharpness = sharpness
        self.clippedPixelRatio = clippedPixelRatio
    }

    nonisolated var isUsable: Bool {
        Self.isUsable(
            brightness: brightness,
            sharpness: sharpness,
            clippedPixelRatio: clippedPixelRatio
        )
    }

    nonisolated var isFileBacked: Bool {
        sourceFileURL != nil
    }

    nonisolated func uploadJPEGData(compressionQuality: CGFloat) -> Data? {
        if let sourceFileURL {
            return try? Data(contentsOf: sourceFileURL, options: .mappedIfSafe)
        }
        return image.jpegData(compressionQuality: compressionQuality)
    }

    nonisolated func fullResolutionImage() -> UIImage? {
        guard let sourceFileURL else { return image }
        return UIImage(contentsOfFile: sourceFileURL.path)
    }

    nonisolated func removeTemporaryFile() {
        guard let sourceFileURL else { return }
        try? FileManager.default.removeItem(at: sourceFileURL)
    }

    nonisolated static func isUsable(
        brightness: Double,
        sharpness: Double,
        clippedPixelRatio: Double
    ) -> Bool {
        (0.12...0.92).contains(brightness) &&
            sharpness >= 0.012 &&
            clippedPixelRatio <= 0.55
    }
}

struct DetailedScanQualityAssessment: Sendable {
    let passed: Bool
    let usableFrameCount: Int
    let totalFrameCount: Int
    let issues: [String]

    nonisolated init(
        passed: Bool,
        usableFrameCount: Int,
        totalFrameCount: Int,
        issues: [String]
    ) {
        self.passed = passed
        self.usableFrameCount = usableFrameCount
        self.totalFrameCount = totalFrameCount
        self.issues = issues
    }

    var summary: String {
        if passed {
            return "Quality passed · \(usableFrameCount) clear viewpoints"
        }
        return issues.joined(separator: " ")
    }
}

struct DetailedScanFrameProcessingResult: Sendable {
    let frames: [DetailedScanFrame]
    let assessment: DetailedScanQualityAssessment
    let hasDistinctTemporalCoverage: Bool
}

enum DetailedScanTemporalOverridePolicy {
    nonisolated static func canOffer(
        for result: DetailedScanFrameProcessingResult
    ) -> Bool {
        result.frames.count == DetailedScanFrameProcessor.representativeFrameCount
            && result.assessment.passed
            && !result.hasDistinctTemporalCoverage
    }
}

enum DetailedScanFrameProcessingError: LocalizedError {
    case invalidRecording
    case recordingTooShort(minimumSeconds: Double)
    case frameExtractionFailed
    case incompleteTemporalCoverage([Int])
    case insufficientTemporalSeparation
    case insufficientQuality([String])

    var errorDescription: String? {
        switch self {
        case .invalidRecording:
            return "This recording could not be read as a valid video. Choose the video again or record this panel again."
        case .recordingTooShort(let minimumSeconds):
            return String(
                format: "This recording is too short to contain five different viewpoints. Record for at least %.1f seconds while completing one steady sweep.",
                minimumSeconds
            )
        case .frameExtractionFailed:
            return "Stable viewpoints could not be extracted from this recording. Please record the panel again."
        case .incompleteTemporalCoverage(let sections):
            let sectionList = sections.map(String.init).joined(separator: ", ")
            return "The recording could not provide a readable image for sweep section(s) \(sectionList) of 5. Record the full one-way sweep again and keep the panel visible from start to finish."
        case .insufficientTemporalSeparation:
            return "Five different viewpoints could not be recovered from this recording. Record one steady sweep from start to finish and avoid pausing the camera."
        case .insufficientQuality(let issues):
            return "This sweep needs to be retaken. \(issues.joined(separator: " "))"
        }
    }
}

enum DetailedScanFrameProcessor {
    nonisolated static let representativeFrameCount = 5
    nonisolated static let maximumRetainedDimension: CGFloat = 2560
    nonisolated static let thumbnailMaximumDimension: CGFloat = 480
    nonisolated static let frameStorageCompressionQuality: CGFloat = 0.92
    nonisolated static let minimumRecordingDurationSeconds = 1.5
    nonisolated static let candidatesPerTemporalBin = 5
    nonisolated static let temporalBinRanges: [ClosedRange<Double>] = [
        0.05...0.19,
        0.23...0.39,
        0.42...0.58,
        0.61...0.77,
        0.81...0.95,
    ]
    nonisolated static let sampleFractions: [Double] = temporalBinRanges.map {
        ($0.lowerBound + $0.upperBound) / 2
    }
    nonisolated static let candidateFractionsByBin: [[Double]] = temporalBinRanges.map { range in
        guard candidatesPerTemporalBin > 1 else {
            return [(range.lowerBound + range.upperBound) / 2]
        }
        let interval = (range.upperBound - range.lowerBound) / Double(candidatesPerTemporalBin - 1)
        return (0..<candidatesPerTemporalBin).map {
            range.lowerBound + (Double($0) * interval)
        }
    }

    nonisolated static func process(
        videoURL: URL,
        durationSeconds: Double
    ) async throws -> DetailedScanFrameProcessingResult {
        let extractionTask = Task.detached(priority: .userInitiated) {
            guard durationSeconds.isFinite, durationSeconds > 0 else {
                throw DetailedScanFrameProcessingError.invalidRecording
            }

            let asset = AVURLAsset(url: videoURL)
            let assetDuration: CMTime
            let videoTracks: [AVAssetTrack]
            do {
                assetDuration = try await asset.load(.duration)
                videoTracks = try await asset.loadTracks(withMediaType: .video)
            } catch {
                throw DetailedScanFrameProcessingError.invalidRecording
            }
            let assetDurationSeconds = CMTimeGetSeconds(assetDuration)
            guard assetDurationSeconds.isFinite,
                  assetDurationSeconds > 0,
                  !videoTracks.isEmpty else {
                throw DetailedScanFrameProcessingError.invalidRecording
            }
            guard assetDurationSeconds >= minimumRecordingDurationSeconds else {
                throw DetailedScanFrameProcessingError.recordingTooShort(
                    minimumSeconds: minimumRecordingDurationSeconds
                )
            }

            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(
                width: maximumRetainedDimension,
                height: maximumRetainedDimension
            )
            generator.requestedTimeToleranceBefore = CMTime(seconds: 0.08, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 0.08, preferredTimescale: 600)
            defer { generator.cancelAllCGImageGeneration() }

            var frames: [DetailedScanFrame] = []
            var missingSections: [Int] = []
            var shouldKeepFrameFiles = false
            defer {
                if !shouldKeepFrameFiles {
                    frames.forEach { $0.removeTemporaryFile() }
                }
            }
            for (binIndex, fractions) in candidateFractionsByBin.enumerated() {
                var selectedCandidate: DetailedScanFrame?

                for fraction in fractions {
                    try Task.checkCancellation()
                    let timestamp = min(
                        max(0.01, assetDurationSeconds * fraction),
                        max(0.01, assetDurationSeconds - 0.01)
                    )
                    let time = CMTime(seconds: timestamp, preferredTimescale: 600)
                    let generated: (image: CGImage, actualTime: CMTime)
                    do {
                        generated = try await generator.image(at: time)
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        continue
                    }

                    let actualTimestamp = CMTimeGetSeconds(generated.actualTime)
                    guard actualTimestamp.isFinite, actualTimestamp >= 0 else {
                        continue
                    }
                    let image = UIImage(cgImage: generated.image)
                    let metrics = qualityMetrics(for: image)
                    let candidate = DetailedScanFrame(
                        timestampSeconds: actualTimestamp,
                        image: image,
                        brightness: metrics.brightness,
                        sharpness: metrics.sharpness,
                        clippedPixelRatio: metrics.clippedPixelRatio
                    )
                    selectedCandidate = preferredFrame(
                        in: [selectedCandidate, candidate].compactMap { $0 }
                    )
                }

                guard let selected = selectedCandidate else {
                    missingSections.append(binIndex + 1)
                    continue
                }
                frames.append(try persist(selected))
            }

            guard missingSections.isEmpty else {
                throw DetailedScanFrameProcessingError.incompleteTemporalCoverage(missingSections)
            }
            guard frames.count == representativeFrameCount else {
                throw DetailedScanFrameProcessingError.frameExtractionFailed
            }
            let assessment = assess(frames)
            guard assessment.passed else {
                throw DetailedScanFrameProcessingError.insufficientQuality(assessment.issues)
            }
            let hasDistinctTimestamps = hasDistinctTemporalCoverage(
                timestamps: frames.map(\.timestampSeconds),
                durationSeconds: assetDurationSeconds
            )
            shouldKeepFrameFiles = true
            return DetailedScanFrameProcessingResult(
                frames: frames,
                assessment: assessment,
                hasDistinctTemporalCoverage: hasDistinctTimestamps
            )
        }

        let result = try await withTaskCancellationHandler {
            try await extractionTask.value
        } onCancel: {
            extractionTask.cancel()
        }
        do {
            try Task.checkCancellation()
            return result
        } catch {
            result.frames.forEach { $0.removeTemporaryFile() }
            throw error
        }
    }

    nonisolated static func minimumActualFrameSeparation(durationSeconds: Double) -> Double {
        min(0.75, max(0.12, durationSeconds * 0.06))
    }

    nonisolated static func hasDistinctTemporalCoverage(
        timestamps: [Double],
        durationSeconds: Double
    ) -> Bool {
        guard timestamps.count == representativeFrameCount,
              timestamps.allSatisfy({ $0.isFinite && $0 >= 0 }) else {
            return false
        }
        let minimumSeparation = minimumActualFrameSeparation(
            durationSeconds: durationSeconds
        )
        return zip(timestamps, timestamps.dropFirst()).allSatisfy { earlier, later in
            later - earlier >= minimumSeparation
        }
    }

    nonisolated static func preferredFrame(
        in candidates: [DetailedScanFrame]
    ) -> DetailedScanFrame? {
        candidates.max { lhs, rhs in
            if lhs.isUsable != rhs.isUsable {
                return !lhs.isUsable
            }

            let lhsScore = qualityScore(for: lhs)
            let rhsScore = qualityScore(for: rhs)
            if abs(lhsScore - rhsScore) > 0.000_001 {
                return lhsScore < rhsScore
            }
            return lhs.timestampSeconds > rhs.timestampSeconds
        }
    }

    nonisolated private static func persist(
        _ frame: DetailedScanFrame
    ) throws -> DetailedScanFrame {
        guard let cgImage = frame.image.cgImage else {
            throw DetailedScanFrameProcessingError.frameExtractionFailed
        }

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("detailed-vehicle-scan", isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let destination = directory.appendingPathComponent(
            "detailed-frame-\(UUID().uuidString).jpg"
        )

        guard let imageDestination = CGImageDestinationCreateWithURL(
            destination as CFURL,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            throw DetailedScanFrameProcessingError.frameExtractionFailed
        }
        CGImageDestinationAddImage(
            imageDestination,
            cgImage,
            [
                kCGImageDestinationLossyCompressionQuality:
                    frameStorageCompressionQuality,
            ] as CFDictionary
        )
        guard CGImageDestinationFinalize(imageDestination) else {
            try? FileManager.default.removeItem(at: destination)
            throw DetailedScanFrameProcessingError.frameExtractionFailed
        }

        guard let thumbnail = thumbnail(from: cgImage) else {
            try? FileManager.default.removeItem(at: destination)
            throw DetailedScanFrameProcessingError.frameExtractionFailed
        }
        return DetailedScanFrame(
            id: frame.id,
            timestampSeconds: frame.timestampSeconds,
            image: thumbnail,
            sourceFileURL: destination,
            brightness: frame.brightness,
            sharpness: frame.sharpness,
            clippedPixelRatio: frame.clippedPixelRatio
        )
    }

    nonisolated private static func thumbnail(from image: CGImage) -> UIImage? {
        let longestEdge = max(image.width, image.height)
        let scale = min(1, Double(thumbnailMaximumDimension) / Double(max(1, longestEdge)))
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let thumbnail = context.makeImage() else { return nil }
        return UIImage(cgImage: thumbnail, scale: 1, orientation: .up)
    }

    nonisolated static func assess(_ frames: [DetailedScanFrame]) -> DetailedScanQualityAssessment {
        let usableCount = frames.filter(\.isUsable).count
        let darkCount = frames.filter { $0.brightness < 0.12 }.count
        let brightCount = frames.filter { $0.brightness > 0.92 || $0.clippedPixelRatio > 0.55 }.count
        let blurryCount = frames.filter { $0.sharpness < 0.012 }.count
        let requiredUsable = max(3, Int(ceil(Double(frames.count) * 0.60)))

        var issues: [String] = []
        if darkCount >= 2 {
            issues.append("The panel is too dark; move to even lighting or enable more ambient light.")
        }
        if brightCount >= 2 {
            issues.append("Strong glare or overexposure hides the paint surface; change your position slightly.")
        }
        if blurryCount >= 2 {
            issues.append("The movement is too fast or shaky; walk more slowly and keep the iPad steady.")
        }
        if issues.isEmpty, usableCount < requiredUsable {
            issues.append("Keep the highlighted panel filling most of the frame throughout the sweep.")
        }

        return DetailedScanQualityAssessment(
            passed: frames.count == representativeFrameCount && usableCount >= requiredUsable,
            usableFrameCount: usableCount,
            totalFrameCount: frames.count,
            issues: issues
        )
    }

    nonisolated private static func qualityScore(for frame: DetailedScanFrame) -> Double {
        let exposureScore = max(0, 1 - (abs(frame.brightness - 0.52) / 0.40))
        let clippingScore = max(0, 1 - (frame.clippedPixelRatio / 0.55))
        let sharpnessScore = min(2, frame.sharpness / 0.08)
        return (sharpnessScore * 0.72) + (exposureScore * 0.18) + (clippingScore * 0.10)
    }

    /// The recording guide keeps the inspected panel in the middle of the
    /// camera preview. Measuring this region prevents trees, signs, or other
    /// detailed background objects from making a blurred panel look sharp.
    nonisolated static func qualityRegion(in pixelSize: CGSize) -> CGRect {
        guard pixelSize.width > 0, pixelSize.height > 0 else { return .zero }

        let imageBounds = CGRect(origin: .zero, size: pixelSize)
        let region = CGRect(
            x: pixelSize.width * 0.14,
            y: pixelSize.height * 0.22,
            width: pixelSize.width * 0.72,
            height: pixelSize.height * 0.60
        ).integral
        return region.intersection(imageBounds)
    }

    nonisolated static func qualityMetrics(for image: UIImage) -> (
        brightness: Double,
        sharpness: Double,
        clippedPixelRatio: Double
    ) {
        guard let cgImage = image.cgImage else {
            return (0, 0, 1)
        }

        let sourceBounds = CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height)
        let qualityRect = qualityRegion(
            in: CGSize(width: cgImage.width, height: cgImage.height)
        ).integral.intersection(sourceBounds)
        guard qualityRect.width >= 2,
              qualityRect.height >= 2,
              let qualityImage = cgImage.cropping(to: qualityRect) else {
            return (0, 0, 1)
        }

        let longestEdge = max(qualityImage.width, qualityImage.height)
        let scale = min(1.0, 320.0 / Double(max(1, longestEdge)))
        let width = max(2, Int(Double(qualityImage.width) * scale))
        let height = max(2, Int(Double(qualityImage.height) * scale))
        var pixels = [UInt8](repeating: 0, count: width * height)

        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else {
            return (0, 0, 1)
        }

        context.interpolationQuality = .medium
        context.draw(qualityImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        var brightnessSum = 0.0
        var clippedCount = 0
        var gradientSum = 0.0
        var gradientSamples = 0

        for y in 0..<height {
            for x in 0..<width {
                let value = Int(pixels[y * width + x])
                brightnessSum += Double(value) / 255.0
                if value <= 10 || value >= 245 {
                    clippedCount += 1
                }

                if x > 0, y > 0 {
                    let left = Int(pixels[y * width + x - 1])
                    let above = Int(pixels[(y - 1) * width + x])
                    gradientSum += Double(abs(value - left) + abs(value - above)) / 510.0
                    gradientSamples += 1
                }
            }
        }

        let pixelCount = max(1, width * height)
        return (
            brightness: brightnessSum / Double(pixelCount),
            sharpness: gradientSum / Double(max(1, gradientSamples)),
            clippedPixelRatio: Double(clippedCount) / Double(pixelCount)
        )
    }
}

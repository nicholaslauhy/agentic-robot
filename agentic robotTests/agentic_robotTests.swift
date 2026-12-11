//
//  agentic_robotTests.swift
//  agentic robotTests
//
//  Created by q2 on 12/5/26.
//

import AVFoundation
import UIKit
import XCTest
@testable import HTX_Inspect

final class agentic_robotTests: XCTestCase {
    func testMovingPhotoRectanglePastEveryEdgePreservesSize() {
        let box = CGRect(x: 0.2, y: 0.3, width: 0.45, height: 0.3)
        let topLeft = PhotoRectangleGeometry.move(box, by: CGSize(width: -2, height: -2))
        let bottomRight = PhotoRectangleGeometry.move(box, by: CGSize(width: 2, height: 2))
        XCTAssertEqual(topLeft.origin, .zero)
        XCTAssertEqual(bottomRight.maxX, 1, accuracy: 0.000001)
        XCTAssertEqual(bottomRight.maxY, 1, accuracy: 0.000001)
        XCTAssertEqual(topLeft.size, box.size)
        XCTAssertEqual(bottomRight.size, box.size)
    }

    func testResizingPhotoRectangleStopsAtEdgesAndDoesNotCrossOppositeCorner() {
        let box = CGRect(x: 0.2, y: 0.3, width: 0.45, height: 0.3)
        let minimum = CGSize(width: 0.01, height: 0.02)
        for corner in PhotoRectangleCorner.allCases {
            let outward = CGSize(width: corner.isLeft ? -2 : 2, height: corner.isTop ? -2 : 2)
            let expanded = PhotoRectangleGeometry.resize(box, corner: corner, by: outward, minimumSize: minimum)
            let contracted = PhotoRectangleGeometry.resize(
                box, corner: corner, by: CGSize(width: -outward.width, height: -outward.height), minimumSize: minimum
            )
            XCTAssertEqual(corner.point(in: expanded).x, corner.isLeft ? 0 : 1, accuracy: 0.000001)
            XCTAssertEqual(corner.point(in: expanded).y, corner.isTop ? 0 : 1, accuracy: 0.000001)
            XCTAssertEqual(contracted.width, minimum.width, accuracy: 0.000001)
            XCTAssertEqual(contracted.height, minimum.height, accuracy: 0.000001)
            XCTAssertEqual(corner.isLeft ? contracted.maxX : contracted.minX,
                           corner.isLeft ? box.maxX : box.minX, accuracy: 0.000001)
            XCTAssertEqual(corner.isTop ? contracted.maxY : contracted.minY,
                           corner.isTop ? box.maxY : box.minY, accuracy: 0.000001)
        }
    }

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    func testDetailedScanRemainsAnAdditionToFourOverviewAngles() {
        XCTAssertTrue(DetailedVehicleScanSpecification.isOptional)
        XCTAssertTrue(DetailedVehicleScanSpecification.beginsOnlyAfterOverviewCapture)
        XCTAssertEqual(DetailedVehicleScanSpecification.requiredOverviewCaptureCount, 4)
        XCTAssertEqual(
            DetailedVehicleScanSpecification.baselinePolicy,
            .retainFourOverviewAngles
        )
    }

    func testDetailedScanHasTwelvePanelsInClockwiseWalkAroundOrder() {
        let panels = DetailedVehicleScanSpecification.panels

        XCTAssertEqual(panels.count, 12)
        XCTAssertEqual(Set(panels.map(\.id)).count, panels.count)
        XCTAssertEqual(panels.map(\.sequenceNumber), Array(1...12))
        XCTAssertEqual(panels, [
            .frontUpper, .frontLower,
            .rightFrontQuarter, .rightFrontDoor, .rightRearDoor, .rightRearQuarter,
            .rearUpper, .rearLower,
            .leftRearQuarter, .leftRearDoor, .leftFrontDoor, .leftFrontQuarter
        ])
        XCTAssertEqual(DetailedVehicleScanSpecification.walkAroundAngles, [.front, .rightSide, .rear, .leftSide])
    }

    func testEveryDetailedPanelMapsBackToOneOverviewAngle() {
        XCTAssertEqual(DetailedVehicleScanSpecification.panels(for: .front).count, 2)
        XCTAssertEqual(DetailedVehicleScanSpecification.panels(for: .rear).count, 2)
        XCTAssertEqual(DetailedVehicleScanSpecification.panels(for: .leftSide).count, 4)
        XCTAssertEqual(DetailedVehicleScanSpecification.panels(for: .rightSide).count, 4)
    }

    func testCaptureSweepProvidesFiveOrderedViewpoints() {
        XCTAssertEqual(
            DetailedVehicleScanSpecification.capturePoses.map(\.nominalDegrees),
            [20, 10, 0, -10, -20]
        )
        XCTAssertFalse(DetailedVehicleScanSpecification.automaticallyEnableTorch)
    }

    func testGuidedRecordingUsesShortControlledSweep() {
        XCTAssertEqual(
            DetailedVehicleScanSpecification.recommendedRecordingDurationSeconds,
            3.0...7.0
        )
        XCTAssertEqual(
            DetailedVehicleScanSpecification.preferredRecordingDurationSeconds,
            5.0
        )
        XCTAssertEqual(
            DetailedVehicleScanSpecification.maximumRecordingDurationSeconds,
            30.0
        )
    }

    func testCameraGuideUsesNearlyAllOfPortraitScreen() {
        let size = CGSize(width: 834, height: 1194)
        let layout = DetailedCameraGuideLayout(size: size, angle: .front)

        XCTAssertGreaterThanOrEqual(layout.guideRect.width / size.width, 0.95)
        XCTAssertGreaterThanOrEqual(layout.guideRect.height / size.height, 0.82)
        XCTAssertTrue(layout.guideRect.contains(layout.silhouetteRect))
        XCTAssertEqual(
            layout.silhouetteRect.width / layout.silhouetteRect.height,
            1.55,
            accuracy: 0.01
        )
    }

    func testCameraGuideUsesNearlyAllOfLandscapeScreen() {
        let size = CGSize(width: 1194, height: 834)
        let layout = DetailedCameraGuideLayout(size: size, angle: .leftSide)

        XCTAssertGreaterThanOrEqual(layout.guideRect.width / size.width, 0.95)
        XCTAssertGreaterThanOrEqual(layout.guideRect.height / size.height, 0.75)
        XCTAssertTrue(layout.guideRect.contains(layout.silhouetteRect))
        XCTAssertEqual(
            layout.silhouetteRect.width / layout.silhouetteRect.height,
            2.05,
            accuracy: 0.01
        )
    }

    func testDetailedZoomCentersLandscapeImageInPortraitViewport() {
        let imageSize = CGSize(width: 1600, height: 900)
        let viewport = CGSize(width: 800, height: 1100)
        let scale = DetailedScanZoomGeometry.aspectFitScale(
            imageSize: imageSize,
            viewportSize: viewport
        )
        let contentSize = CGSize(
            width: imageSize.width * scale,
            height: imageSize.height * scale
        )
        let insets = DetailedScanZoomGeometry.centeredInsets(
            contentSize: contentSize,
            viewportSize: viewport
        )

        XCTAssertEqual(scale, 0.5, accuracy: 0.0001)
        XCTAssertEqual(insets.left, 0, accuracy: 0.0001)
        XCTAssertEqual(insets.right, 0, accuracy: 0.0001)
        XCTAssertEqual(insets.top, 325, accuracy: 0.0001)
        XCTAssertEqual(insets.bottom, 325, accuracy: 0.0001)
    }

    func testDetailedZoomCentersPortraitImageInLandscapeViewport() {
        let imageSize = CGSize(width: 900, height: 1600)
        let viewport = CGSize(width: 1200, height: 700)
        let scale = DetailedScanZoomGeometry.aspectFitScale(
            imageSize: imageSize,
            viewportSize: viewport
        )
        let contentSize = CGSize(
            width: imageSize.width * scale,
            height: imageSize.height * scale
        )
        let insets = DetailedScanZoomGeometry.centeredInsets(
            contentSize: contentSize,
            viewportSize: viewport
        )

        XCTAssertEqual(scale, 0.4375, accuracy: 0.0001)
        XCTAssertEqual(insets.left, 403.125, accuracy: 0.0001)
        XCTAssertEqual(insets.right, 403.125, accuracy: 0.0001)
        XCTAssertEqual(insets.top, 0, accuracy: 0.0001)
        XCTAssertEqual(insets.bottom, 0, accuracy: 0.0001)
        XCTAssertEqual(
            DetailedScanZoomGeometry.maximumScale(minimumScale: scale),
            scale * 6,
            accuracy: 0.0001
        )
    }

    func testDetailedScanQualityRequiresThreeUsableViewpoints() {
        let clearFrames = (0..<5).map { index in
            DetailedScanFrame(
                timestampSeconds: Double(index),
                image: UIImage(),
                brightness: 0.50,
                sharpness: 0.03,
                clippedPixelRatio: 0.02
            )
        }
        XCTAssertTrue(DetailedScanFrameProcessor.assess(clearFrames).passed)

        let blurredFrames = (0..<5).map { index in
            DetailedScanFrame(
                timestampSeconds: Double(index),
                image: UIImage(),
                brightness: 0.50,
                sharpness: 0.002,
                clippedPixelRatio: 0.02
            )
        }
        let rejected = DetailedScanFrameProcessor.assess(blurredFrames)
        XCTAssertFalse(rejected.passed)
        XCTAssertTrue(rejected.issues.contains { $0.localizedCaseInsensitiveContains("shaky") })
    }

    func testDetailedFrameSamplingUsesFiveDenseTemporalBins() {
        XCTAssertEqual(
            DetailedScanFrameProcessor.temporalBinRanges.count,
            DetailedScanFrameProcessor.representativeFrameCount
        )
        XCTAssertEqual(
            DetailedScanFrameProcessor.candidateFractionsByBin.map(\.count),
            Array(
                repeating: DetailedScanFrameProcessor.candidatesPerTemporalBin,
                count: DetailedScanFrameProcessor.representativeFrameCount
            )
        )

        for (range, candidates) in zip(
            DetailedScanFrameProcessor.temporalBinRanges,
            DetailedScanFrameProcessor.candidateFractionsByBin
        ) {
            XCTAssertTrue(candidates.allSatisfy(range.contains))
            XCTAssertEqual(candidates, candidates.sorted())
        }
        XCTAssertEqual(DetailedScanFrameProcessor.maximumRetainedDimension, 2560)
        XCTAssertEqual(DetailedScanAnalysisService.frameUploadCompressionQuality, 0.92)
    }

    func testDetailedFrameSelectionPrefersUsableThenSharperCandidate() {
        let unusableButSharp = DetailedScanFrame(
            timestampSeconds: 0.10,
            image: UIImage(),
            brightness: 0.50,
            sharpness: 0.20,
            clippedPixelRatio: 0.80
        )
        let usableSoft = DetailedScanFrame(
            timestampSeconds: 0.12,
            image: UIImage(),
            brightness: 0.50,
            sharpness: 0.03,
            clippedPixelRatio: 0.02
        )
        let usableSharp = DetailedScanFrame(
            timestampSeconds: 0.14,
            image: UIImage(),
            brightness: 0.50,
            sharpness: 0.06,
            clippedPixelRatio: 0.02
        )

        let selected = DetailedScanFrameProcessor.preferredFrame(
            in: [unusableButSharp, usableSoft, usableSharp]
        )

        XCTAssertEqual(selected?.id, usableSharp.id)
    }

    func testDetailedFrameQualityRegionFocusesOnCentralPanelGuide() {
        let imageSize = CGSize(width: 4000, height: 3000)
        let region = DetailedScanFrameProcessor.qualityRegion(in: imageSize)

        XCTAssertEqual(region, CGRect(x: 560, y: 660, width: 2880, height: 1800))
        XCTAssertTrue(CGRect(origin: .zero, size: imageSize).contains(region))
        XCTAssertEqual(region.midX, imageSize.width / 2)
        XCTAssertEqual(region.midY, imageSize.height * 0.52)
    }

    func testDetailedFrameQualityIgnoresSharpBackgroundOutsidePanelGuide() {
        let panelIsSharp = makeQualityTestImage(panelIsSharp: true)
        let backgroundIsSharp = makeQualityTestImage(panelIsSharp: false)

        let panelMetrics = DetailedScanFrameProcessor.qualityMetrics(for: panelIsSharp)
        let backgroundMetrics = DetailedScanFrameProcessor.qualityMetrics(for: backgroundIsSharp)

        XCTAssertGreaterThan(panelMetrics.sharpness, 0.03)
        XCTAssertLessThan(backgroundMetrics.sharpness, 0.005)
        XCTAssertGreaterThan(panelMetrics.sharpness, backgroundMetrics.sharpness * 8)
    }

    @MainActor
    func testDetailedFrameProcessorExtractsFiveFramesFromVideo() async throws {
        let videoURL = try await makeTexturedTestVideo()
        defer { try? FileManager.default.removeItem(at: videoURL) }

        let processed = try await DetailedScanFrameProcessor.process(
            videoURL: videoURL,
            durationSeconds: 3
        )
        defer { processed.frames.forEach { $0.removeTemporaryFile() } }

        let assetDuration = try await AVURLAsset(url: videoURL).load(.duration)
        let assetDurationSeconds = CMTimeGetSeconds(assetDuration)

        XCTAssertEqual(
            processed.frames.count,
            DetailedScanFrameProcessor.representativeFrameCount
        )
        XCTAssertEqual(processed.assessment.usableFrameCount, 5)
        XCTAssertTrue(processed.assessment.passed)
        XCTAssertTrue(processed.frames.allSatisfy(\.isFileBacked))
        XCTAssertTrue(processed.frames.allSatisfy { frame in
            guard let url = frame.sourceFileURL else { return false }
            return FileManager.default.fileExists(atPath: url.path)
        })
        XCTAssertTrue(processed.frames.allSatisfy { frame in
            max(frame.image.size.width, frame.image.size.height)
                <= DetailedScanFrameProcessor.thumbnailMaximumDimension
        })
        for (frame, temporalRange) in zip(
            processed.frames,
            DetailedScanFrameProcessor.temporalBinRanges
        ) {
            let fraction = frame.timestampSeconds / assetDurationSeconds
            XCTAssertGreaterThanOrEqual(fraction, temporalRange.lowerBound - 0.02)
            XCTAssertLessThanOrEqual(fraction, temporalRange.upperBound + 0.02)
        }
        XCTAssertTrue(
            DetailedScanFrameProcessor.hasDistinctTemporalCoverage(
                timestamps: processed.frames.map(\.timestampSeconds),
                durationSeconds: assetDurationSeconds
            )
        )
    }

    func testDetailedFrameTemporalCoverageRejectsDuplicateOrCrowdedViewpoints() {
        XCTAssertFalse(
            DetailedScanFrameProcessor.hasDistinctTemporalCoverage(
                timestamps: [0.2, 0.2, 0.8, 1.1, 1.4],
                durationSeconds: 2
            )
        )
        XCTAssertFalse(
            DetailedScanFrameProcessor.hasDistinctTemporalCoverage(
                timestamps: [0.2, 0.3, 0.8, 1.1, 1.4],
                durationSeconds: 2
            )
        )
        XCTAssertTrue(
            DetailedScanFrameProcessor.hasDistinctTemporalCoverage(
                timestamps: [1, 5, 10, 15, 20],
                durationSeconds: 22
            )
        )
    }

    func testDetailedFrameTemporalOverrideOnlyAcceptsCompleteQualityCheckedFrames() {
        let image = makeQualityTestImage(panelIsSharp: true)
        let frames = (0..<DetailedScanFrameProcessor.representativeFrameCount).map { index in
            DetailedScanFrame(
                timestampSeconds: Double(index) * 0.05,
                image: image,
                brightness: 0.5,
                sharpness: 0.04,
                clippedPixelRatio: 0.01
            )
        }
        let passingAssessment = DetailedScanQualityAssessment(
            passed: true,
            usableFrameCount: frames.count,
            totalFrameCount: frames.count,
            issues: []
        )

        XCTAssertTrue(
            DetailedScanTemporalOverridePolicy.canOffer(
                for: DetailedScanFrameProcessingResult(
                    frames: frames,
                    assessment: passingAssessment,
                    hasDistinctTemporalCoverage: false
                )
            )
        )
        XCTAssertFalse(
            DetailedScanTemporalOverridePolicy.canOffer(
                for: DetailedScanFrameProcessingResult(
                    frames: frames,
                    assessment: passingAssessment,
                    hasDistinctTemporalCoverage: true
                )
            )
        )
        XCTAssertFalse(
            DetailedScanTemporalOverridePolicy.canOffer(
                for: DetailedScanFrameProcessingResult(
                    frames: Array(frames.dropLast()),
                    assessment: passingAssessment,
                    hasDistinctTemporalCoverage: false
                )
            )
        )
        XCTAssertFalse(
            DetailedScanTemporalOverridePolicy.canOffer(
                for: DetailedScanFrameProcessingResult(
                    frames: frames,
                    assessment: DetailedScanQualityAssessment(
                        passed: false,
                        usableFrameCount: 2,
                        totalFrameCount: frames.count,
                        issues: ["Insufficient image quality"]
                    ),
                    hasDistinctTemporalCoverage: false
                )
            )
        )
    }

    @MainActor
    func testDetailedFrameProcessorRejectsTooShortRecording() async throws {
        let videoURL = try await makeTexturedTestVideo(frameCount: 12, frameRate: 15)
        defer { try? FileManager.default.removeItem(at: videoURL) }

        do {
            _ = try await DetailedScanFrameProcessor.process(
                videoURL: videoURL,
                durationSeconds: 0.8
            )
            XCTFail("Expected a short recording to be rejected")
        } catch DetailedScanFrameProcessingError.recordingTooShort(let minimumSeconds) {
            XCTAssertEqual(
                minimumSeconds,
                DetailedScanFrameProcessor.minimumRecordingDurationSeconds
            )
        }
    }

    @MainActor
    func testDetailedFrameProcessorHonoursCancellation() async throws {
        let videoURL = try await makeTexturedTestVideo()
        defer { try? FileManager.default.removeItem(at: videoURL) }

        let processingTask = Task {
            try await DetailedScanFrameProcessor.process(
                videoURL: videoURL,
                durationSeconds: 3
            )
        }
        processingTask.cancel()

        do {
            let unexpected = try await processingTask.value
            unexpected.frames.forEach { $0.removeTemporaryFile() }
            XCTFail("Expected frame extraction to observe cancellation")
        } catch is CancellationError {
            // Expected.
        }
    }

    @MainActor
    func testDetailedMultipartContainsFiveNonemptyFramesInOrder() async throws {
        let image = makeQualityTestImage(panelIsSharp: true)
        guard let jpegData = image.jpegData(compressionQuality: 0.9) else {
            return XCTFail("Could not create JPEG fixture")
        }
        let frameURLs = try (0..<5).map { index in
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("multipart-frame-\(index)-\(UUID().uuidString).jpg")
            try jpegData.write(to: url, options: .atomic)
            return url
        }
        defer { frameURLs.forEach { try? FileManager.default.removeItem(at: $0) } }

        let frames = frameURLs.enumerated().map { index, url in
            DetailedScanFrame(
                timestampSeconds: Double(index),
                image: image,
                sourceFileURL: url,
                brightness: 0.5,
                sharpness: 0.05,
                clippedPixelRatio: 0.01
            )
        }
        let payload = try await DetailedScanMultipartBuilder.prepare(
            panelId: DetailedVehiclePanel.leftFrontDoor.rawValue,
            angleIndex: VehicleOverviewAngle.leftSide.rawValue,
            angleName: VehicleOverviewAngle.leftSide.label,
            frames: frames,
            compressionQuality: DetailedScanAnalysisService.frameUploadCompressionQuality
        )

        XCTAssertEqual(payload.frameCount, 5)
        XCTAssertTrue(payload.frameByteCounts.allSatisfy { $0 == jpegData.count && $0 > 0 })
        let bodyText = String(decoding: payload.body, as: UTF8.self)
        XCTAssertEqual(
            bodyText.components(separatedBy: "name=\"files\"").count - 1,
            5
        )
        var searchStart = bodyText.startIndex
        for index in 1...5 {
            let filename = "left_front_door-view-\(index).jpg"
            guard let range = bodyText.range(
                of: filename,
                range: searchStart..<bodyText.endIndex
            ) else {
                return XCTFail("Missing or out-of-order multipart file \(filename)")
            }
            searchStart = range.upperBound
        }
        XCTAssertTrue(bodyText.hasSuffix("--\(payload.boundary)--\r\n"))
    }

    @MainActor
    func testDetailedSubmissionRejectsEmptyCapturePayload() {
        XCTAssertThrowsError(try DetailedScanSubmissionValidator.validate([])) { error in
            guard case DetailedScanAnalysisError.noCaptures = error else {
                return XCTFail("Expected noCaptures, received \(error)")
            }
        }
    }

    @MainActor
    func testDetailedSubmissionRequiresEveryExpectedPanel() {
        let captures = DetailedVehicleScanSpecification.panels.dropLast().map {
            makeDetailedCapture(panel: $0)
        }

        XCTAssertThrowsError(try DetailedScanSubmissionValidator.validate(captures)) { error in
            guard case DetailedScanAnalysisError.incompleteCaptureSet(let missing, _) = error else {
                return XCTFail("Expected incompleteCaptureSet, received \(error)")
            }
            XCTAssertEqual(missing, [.rightFrontQuarter])
        }
    }

    @MainActor
    func testDetailedSubmissionRequiresFiveFramesForEveryPanel() {
        var captures = DetailedVehicleScanSpecification.panels.map {
            makeDetailedCapture(panel: $0)
        }
        captures[captures.count - 1] = makeDetailedCapture(
            panel: .rightFrontQuarter,
            frameCount: 4
        )

        XCTAssertThrowsError(try DetailedScanSubmissionValidator.validate(captures)) { error in
            guard case DetailedScanAnalysisError.incompletePanelFrames(
                let panel,
                let expected,
                let actual
            ) = error else {
                return XCTFail("Expected incompletePanelFrames, received \(error)")
            }
            XCTAssertEqual(panel, .rightFrontQuarter)
            XCTAssertEqual(expected, 5)
            XCTAssertEqual(actual, 4)
        }
    }

    @MainActor
    func testDetailedSubmissionIsReturnedInCanonicalPanelOrder() throws {
        let captures = DetailedVehicleScanSpecification.panels.reversed().map {
            makeDetailedCapture(panel: $0)
        }
        let validated = try DetailedScanSubmissionValidator.validate(captures)

        XCTAssertEqual(
            validated.map(\.panel),
            DetailedVehicleScanSpecification.panels
        )
        XCTAssertEqual(validated.reduce(0) { $0 + $1.representativeFrames.count }, 60)
    }

    @MainActor
    func testDetailedBackendReceiptMustAcknowledgeEverySubmittedFrame() {
        let capture = makeDetailedCapture(panel: .frontUpper)
        let response = DetailedPanelAnalysisResponse(
            panelId: DetailedVehiclePanel.frontUpper.rawValue,
            processedFrames: 4,
            analysisPerformed: true,
            analysisRequestId: "test-request",
            results: []
        )

        XCTAssertThrowsError(
            try DetailedScanSubmissionValidator.validate(
                response: response,
                for: capture,
                submittedFrameCount: 5
            )
        ) { error in
            guard case DetailedScanAnalysisError.mismatchedProcessedFrameCount(
                let panel,
                let expected,
                let actual
            ) = error else {
                return XCTFail("Expected mismatchedProcessedFrameCount, received \(error)")
            }
            XCTAssertEqual(panel, .frontUpper)
            XCTAssertEqual(expected, 5)
            XCTAssertEqual(actual, 4)
        }
    }

    @MainActor
    func testDetailedBackendMustConfirmAnalysisWasPerformed() {
        let capture = makeDetailedCapture(panel: .frontUpper)
        let response = DetailedPanelAnalysisResponse(
            panelId: DetailedVehiclePanel.frontUpper.rawValue,
            processedFrames: 5,
            analysisPerformed: false,
            analysisRequestId: "",
            results: []
        )

        XCTAssertThrowsError(
            try DetailedScanSubmissionValidator.validate(
                response: response,
                for: capture,
                submittedFrameCount: 5
            )
        ) { error in
            guard case DetailedScanAnalysisError.backendAnalysisNotConfirmed(let panel) = error else {
                return XCTFail("Expected backendAnalysisNotConfirmed, received \(error)")
            }
            XCTAssertEqual(panel, .frontUpper)
        }
    }

    @MainActor
    func testDetailedPanelStatusListDistinguishesEveryRunState() {
        let completedReceipt = DetailedPanelAnalysisReceipt(
            panel: .frontUpper,
            submittedFrames: 5,
            processedFrames: 5,
            findingCount: 1,
            requestId: "request-123"
        )
        let receipts = [completedReceipt]

        XCTAssertEqual(
            DetailedPanelAnalysisStatusResolver.state(
                for: .frontUpper,
                currentPanel: .frontLower,
                failedPanel: .leftFrontQuarter,
                receipts: receipts
            ),
            .completed
        )
        XCTAssertEqual(
            DetailedPanelAnalysisStatusResolver.state(
                for: .frontLower,
                currentPanel: .frontLower,
                failedPanel: .leftFrontQuarter,
                receipts: receipts
            ),
            .current
        )
        XCTAssertEqual(
            DetailedPanelAnalysisStatusResolver.state(
                for: .leftFrontQuarter,
                currentPanel: .frontLower,
                failedPanel: .leftFrontQuarter,
                receipts: receipts
            ),
            .failed
        )
        XCTAssertEqual(
            DetailedPanelAnalysisStatusResolver.state(
                for: .rightFrontQuarter,
                currentPanel: .frontLower,
                failedPanel: .leftFrontQuarter,
                receipts: receipts
            ),
            .waiting
        )
    }

    @MainActor
    private func makeDetailedCapture(
        panel: DetailedVehiclePanel,
        frameCount: Int = DetailedScanFrameProcessor.representativeFrameCount
    ) -> DetailedPanelCapture {
        let frames = (0..<frameCount).map { index in
            DetailedScanFrame(
                timestampSeconds: Double(index),
                image: UIImage(),
                brightness: 0.5,
                sharpness: 0.03,
                clippedPixelRatio: 0.02
            )
        }
        return DetailedPanelCapture(
            panel: panel,
            previewImage: UIImage(),
            videoURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("\(panel.rawValue)-test.mov"),
            durationSeconds: 5,
            representativeFrames: frames,
            qualityAssessment: DetailedScanQualityAssessment(
                passed: true,
                usableFrameCount: frameCount,
                totalFrameCount: frameCount,
                issues: []
            )
        )
    }

    private func makeTexturedTestVideo(
        frameCount: Int = 45,
        frameRate: Int32 = 15
    ) async throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("detailed-frame-test-\(UUID().uuidString).mov")
        let width = 320
        let height = 240
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height,
            ]
        )
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
            ]
        )
        guard writer.canAdd(input) else {
            throw NSError(
                domain: "DetailedScanVideoTest",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Could not add the video writer input."]
            )
        }
        writer.add(input)
        guard writer.startWriting() else {
            throw writer.error ?? NSError(domain: "DetailedScanVideoTest", code: 2)
        }
        writer.startSession(atSourceTime: .zero)

        for frameIndex in 0..<frameCount {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(2))
            }
            let pixelBuffer = try makeTexturedPixelBuffer(
                width: width,
                height: height,
                phase: frameIndex
            )
            let appended = adaptor.append(
                pixelBuffer,
                withPresentationTime: CMTime(value: Int64(frameIndex), timescale: frameRate)
            )
            guard appended else {
                throw writer.error ?? NSError(domain: "DetailedScanVideoTest", code: 3)
            }
        }

        input.markAsFinished()
        await withCheckedContinuation { continuation in
            writer.finishWriting { continuation.resume() }
        }
        guard writer.status == .completed else {
            throw writer.error ?? NSError(domain: "DetailedScanVideoTest", code: 4)
        }
        return url
    }

    private func makeTexturedPixelBuffer(
        width: Int,
        height: Int,
        phase: Int
    ) throws -> CVPixelBuffer {
        var optionalBuffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32BGRA,
            nil,
            &optionalBuffer
        )
        guard status == kCVReturnSuccess, let buffer = optionalBuffer else {
            throw NSError(domain: "DetailedScanVideoTest", code: 5)
        }

        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let baseAddress = CVPixelBufferGetBaseAddress(buffer) else {
            throw NSError(domain: "DetailedScanVideoTest", code: 6)
        }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
        for y in 0..<height {
            let row = baseAddress.advanced(by: y * bytesPerRow)
                .assumingMemoryBound(to: UInt8.self)
            for x in 0..<width {
                let isLight = ((x / 8) + (y / 8) + (phase / 3)).isMultiple(of: 2)
                let value: UInt8 = isLight ? 205 : 50
                let offset = x * 4
                row[offset] = value
                row[offset + 1] = value
                row[offset + 2] = value
                row[offset + 3] = 255
            }
        }
        return buffer
    }

    private func makeQualityTestImage(panelIsSharp: Bool) -> UIImage {
        let size = CGSize(width: 400, height: 300)
        let panelRegion = DetailedScanFrameProcessor.qualityRegion(in: size)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true

        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(white: 0.5, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))

            let texturedRegion = panelIsSharp
                ? panelRegion
                : CGRect(origin: .zero, size: size)
            let tileSize: CGFloat = 8
            let minX = Int(texturedRegion.minX / tileSize)
            let maxX = Int(ceil(texturedRegion.maxX / tileSize))
            let minY = Int(texturedRegion.minY / tileSize)
            let maxY = Int(ceil(texturedRegion.maxY / tileSize))
            for row in minY..<maxY {
                for column in minX..<maxX {
                    let colour = (row + column).isMultiple(of: 2)
                        ? UIColor(white: 0.20, alpha: 1)
                        : UIColor(white: 0.80, alpha: 1)
                    colour.setFill()
                    context.fill(
                        CGRect(
                            x: CGFloat(column) * tileSize,
                            y: CGFloat(row) * tileSize,
                            width: tileSize,
                            height: tileSize
                        ).intersection(texturedRegion)
                    )
                }
            }

            if !panelIsSharp {
                UIColor(white: 0.5, alpha: 1).setFill()
                context.fill(panelRegion)
            }
        }
    }

    @MainActor
    func testDetailedPanelResponsePreservesPersistenceMetadata() throws {
        let json = """
        {
          "panelId": "left_front_door",
          "processedFrames": 5,
          "analysisPerformed": true,
          "analysisRequestId": "unit-test-request",
          "results": [{
            "panelId": "left_front_door",
            "frameIndex": 2,
            "observedFrames": 4,
            "totalFrames": 5,
            "persistence": 0.8,
            "multiFrameStatus": "corroborated",
            "normalisedTrackBox": [0.2, 0.3, 0.4, 0.5],
            "angleIndex": 2,
            "angleName": "Left Side",
            "damageType": "scratch",
            "confidence": 0.81,
            "cropBase64": "",
            "contextBase64": "",
            "cleanContextBase64": ""
          }]
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(DetailedPanelAnalysisResponse.self, from: json)
        XCTAssertTrue(decoded.analysisPerformed)
        XCTAssertEqual(decoded.analysisRequestId, "unit-test-request")
        XCTAssertEqual(decoded.results.first?.observedFrames, 4)
        XCTAssertEqual(decoded.results.first?.damage.damageType, "scratch")
    }

    func testAdjacentPanelFragmentsMergeAfterOverviewProjection() {
        func finding(panel: String, x1: Int, x2: Int) -> DetailedProjectedDamageFinding {
            DetailedProjectedDamageFinding(
                panelIds: [panel],
                observedFrames: 3,
                totalFrames: 5,
                persistence: 0.6,
                multiFrameStatus: "corroborated",
                projectionMethod: "feature_affine",
                projectionConfidence: 0.8,
                projectionInliers: 12,
                projectionInlierRatio: 0.6,
                panelValidation: "matched",
                projectionRequiresReview: false,
                projectionReason: "Feature projection matched the selected panel.",
                damage: DamageDetection(
                    angleIndex: 2,
                    angleName: "Left Side",
                    damageType: "scratch",
                    confidence: 0.8,
                    x1: x1,
                    y1: 300,
                    x2: x2,
                    y2: 350,
                    imageWidth: 1000,
                    imageHeight: 700
                )
            )
        }

        let merged = DetailedScanDuplicateMerger.merge([
            finding(panel: "left_front_door", x1: 400, x2: 505),
            finding(panel: "left_rear_door", x1: 510, x2: 620),
        ])
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(Set(merged[0].panelIds).count, 2)
    }

    @MainActor
    func testProjectedFindingDecodesBackendPanelValidationReceipt() throws {
        let json = """
        {
          "panelId": "left_front_door",
          "observedFrames": 4,
          "totalFrames": 5,
          "persistence": 0.8,
          "multiFrameStatus": "corroborated",
          "projectionMethod": "feature_affine",
          "projectionConfidence": 0.86,
          "projectionInliers": 18,
          "projectionInlierRatio": 0.72,
          "panelValidation": "matched",
          "projectionRequiresReview": false,
          "projectionReason": "Feature projection matched the selected panel.",
          "projectionVehicleMaskOverlap": 0.94,
          "projectionPanelZoneOverlap": 0.81,
          "projectionPanelZoneBounds": [100, 200, 700, 650],
          "angleIndex": 2,
          "angleName": "Left Side",
          "damageType": "scratch",
          "confidence": 0.83,
          "x1": 250,
          "y1": 310,
          "x2": 390,
          "y2": 350,
          "imageWidth": 1000,
          "imageHeight": 700,
          "cropBase64": "",
          "contextBase64": "",
          "cleanContextBase64": ""
        }
        """.data(using: .utf8)!

        let finding = try JSONDecoder().decode(DetailedProjectedDamageFinding.self, from: json)
        XCTAssertEqual(finding.panelValidation, "matched")
        XCTAssertFalse(finding.projectionRequiresReview)
        XCTAssertEqual(finding.projectionVehicleMaskOverlap, 0.94, accuracy: 0.001)
        XCTAssertEqual(finding.projectionPanelZoneOverlap, 0.81, accuracy: 0.001)
        XCTAssertEqual(finding.projectionPanelZoneBounds, [100, 200, 700, 650])
        XCTAssertFalse(DetailedProjectionReviewPolicy.requiresManualConfirmation(finding))
        XCTAssertTrue(
            DetailedProjectionReviewPolicy.canAccept(finding, manuallyConfirmed: false)
        )
    }

    @MainActor
    func testUnverifiedProjectionCannotBeAcceptedUntilManuallyConfirmed() {
        let finding = DetailedProjectedDamageFinding(
            panelIds: [DetailedVehiclePanel.leftFrontDoor.rawValue],
            observedFrames: 3,
            totalFrames: 5,
            persistence: 0.6,
            multiFrameStatus: "corroborated",
            projectionMethod: "feature_affine",
            projectionConfidence: 0.54,
            projectionInliers: 5,
            projectionInlierRatio: 0.25,
            panelValidation: "unverified",
            projectionRequiresReview: true,
            projectionReason: "The matched features did not overlap the selected panel.",
            damage: DamageDetection(
                angleIndex: 2,
                angleName: "Left Side",
                damageType: "scratch"
            )
        )

        XCTAssertTrue(DetailedProjectionReviewPolicy.requiresManualConfirmation(finding))
        XCTAssertFalse(
            DetailedProjectionReviewPolicy.canAccept(finding, manuallyConfirmed: false)
        )
        XCTAssertTrue(
            DetailedProjectionReviewPolicy.canAccept(finding, manuallyConfirmed: true)
        )
    }

    @MainActor
    func testOlderProjectionResponseDefaultsToManualReview() throws {
        let json = """
        {
          "panelId": "left_front_door",
          "observedFrames": 3,
          "totalFrames": 5,
          "persistence": 0.6,
          "multiFrameStatus": "corroborated",
          "projectionMethod": "feature_affine",
          "projectionConfidence": 0.75,
          "angleIndex": 2,
          "angleName": "Left Side",
          "damageType": "scratch",
          "confidence": 0.8,
          "cropBase64": "",
          "contextBase64": "",
          "cleanContextBase64": ""
        }
        """.data(using: .utf8)!

        let finding = try JSONDecoder().decode(DetailedProjectedDamageFinding.self, from: json)
        XCTAssertEqual(finding.panelValidation, "unverified")
        XCTAssertTrue(finding.projectionRequiresReview)
        XCTAssertFalse(
            DetailedProjectionReviewPolicy.canAccept(finding, manuallyConfirmed: false)
        )
    }

    @MainActor
    func testProjectedDetailedFindingRetainsOriginalCloseUpEvidence() {
        let source = DamageDetection(
            angleIndex: 2,
            angleName: "Left Side",
            damageType: "scratch",
            cropBase64: "original-detailed-close-up"
        )
        let projected = DamageDetection(
            angleIndex: 2,
            angleName: "Left Side",
            damageType: "scratch",
            cropBase64: "projected-overview-crop",
            x1: 100,
            y1: 100,
            x2: 200,
            y2: 160,
            imageWidth: 1000,
            imageHeight: 700
        )
        let finding = DetailedProjectedDamageFinding(
            panelIds: [DetailedVehiclePanel.leftFrontDoor.rawValue],
            observedFrames: 3,
            totalFrames: 5,
            persistence: 0.6,
            multiFrameStatus: "corroborated",
            projectionMethod: "feature_affine",
            projectionConfidence: 0.8,
            projectionInliers: 12,
            projectionInlierRatio: 0.7,
            damage: projected,
            sourceDamage: source
        )

        let retained = DetailedScanDuplicateMerger.merge([finding])
        XCTAssertEqual(retained.first?.damage.cropBase64, "projected-overview-crop")
        XCTAssertEqual(
            retained.first?.sourceDamage?.cropBase64,
            "original-detailed-close-up"
        )
    }

    func testBaselineUpdatesOnlyAfterNP299IsFiled() {
        XCTAssertEqual(
            DetailedVehicleScanSpecification.baselineUpdateTrigger,
            .np299ReportFiled
        )
        XCTAssertEqual(
            DetailedVehicleScanSpecification.duplicatePolicy,
            .mapToOverviewThenMerge
        )
    }

    @MainActor
    func testReviewedDetailedDamageAvoidsDuplicateOverviewCaseButKeepsManualCase() {
        func detection(x: CGFloat, source: DamageCaptureSource) -> MutableDamageDetection {
            MutableDamageDetection(
                angleIndex: 2,
                angleName: "Left Side",
                damageType: "scratch",
                confidence: 0.8,
                cropImage: nil,
                contextImage: nil,
                cleanContextImage: nil,
                normalizedBBox: CGRect(x: x, y: 0.30, width: 0.15, height: 0.08),
                captureSource: source
            )
        }

        let overview = detection(x: 0.20, source: .overviewAnalysis)
        let duplicateDetailed = detection(x: 0.21, source: .detailedMultiAngle)
        let manual = detection(x: 0.21, source: .manual)
        let result = DetailedFindingIntegrator.integrating(
            existing: [overview],
            outcome: DetailedScanReviewOutcome(
                acceptedFindings: [duplicateDetailed],
                manualDetections: [manual]
            )
        )

        XCTAssertEqual(result.count, 2)
        XCTAssertTrue(result.contains { $0.id == overview.id })
        XCTAssertTrue(result.contains { $0.id == manual.id })
        XCTAssertFalse(result.contains { $0.id == duplicateDetailed.id })
    }

    @MainActor
    func testDetailedEvidenceDescriptionRetainsViewCount() {
        let detection = MutableDamageDetection(
            angleIndex: 0,
            angleName: "Front",
            damageType: "dent",
            confidence: 0.75,
            cropImage: nil,
            contextImage: nil,
            cleanContextImage: nil,
            normalizedBBox: CGRect(x: 0.2, y: 0.3, width: 0.1, height: 0.1),
            captureSource: .detailedMultiAngle,
            observedFrameCount: 4,
            totalFrameCount: 5
        )

        XCTAssertEqual(
            detection.detailedEvidenceDescription,
            "Confirmed from 4 of 5 multi-angle views"
        )
    }

    func testPerformanceExample() throws {
        // This is an example of a performance test case.
        measure {
            // Put the code you want to measure the time of here.
        }
    }

}

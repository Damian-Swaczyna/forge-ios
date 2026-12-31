import Foundation
import UIKit
import Vision
import ForgeCore

/// Reads the text of a picture on the phone. The picture isn't kept and never leaves the phone.
enum ScreenshotReader {
    enum Failure: LocalizedError {
        case noPicture
        var errorDescription: String? { "Tego obrazu nie da się otworzyć." }
    }

    static func lines(in data: Data) async throws -> [WorkoutScreenshot.Line] {
        guard let picture = UIImage(data: data)?.cgImage else { throw Failure.noPicture }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        // Correction "repairs" units such as KM and KCAL.
        request.usesLanguageCorrection = false
        // Which languages there are depends on the version of iOS. The numbers are found without Polish too.
        let known = (try? request.supportedRecognitionLanguages()) ?? []
        let wanted = ["pl-PL", "en-US"].filter(known.contains)
        if !wanted.isEmpty { request.recognitionLanguages = wanted }
        try VNImageRequestHandler(cgImage: picture).perform([request])
        return (request.results ?? []).compactMap { found in
            guard let text = found.topCandidates(1).first?.string else { return nil }
            // Vision counts from the bottom.
            return WorkoutScreenshot.Line(text, x: found.boundingBox.minX, y: 1 - found.boundingBox.maxY)
        }
    }
}

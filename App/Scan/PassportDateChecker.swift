// Copyright (c) 2026 Samuel Yund.
// This Source Code Form is subject to the terms of the Mozilla Public License,
// v. 2.0, with the Commons Clause License Condition v1.0. If a copy of the
// license was not distributed with this file, see the LICENSE file at
// https://github.com/syund/cardinal.

import CardinalCore
import CoreGraphics
import Foundation

#if compiler(>=6.4)
    import FoundationModels
#endif

/// A second reading of each handwritten date, by Apple's on-device language model, which can
/// look at a photo from iOS 27 on devices with Apple Intelligence turned on. It runs on the
/// device: Cardinal never uses the Private Cloud Compute model. Handwriting read once is too
/// often wrong with full confidence, so the scan is offered only where the model can read too.
enum PassportDateChecker {
    enum Availability {
        case ready
        /// The device can run it, but Apple Intelligence is turned off.
        case turnedOff
        /// The model is still downloading or otherwise not ready yet.
        case preparing
        /// This device or iOS version can't read photos with it, so the scan isn't offered.
        case unsupported
    }

    static var availability: Availability {
        // UI tests and screenshots pick the state (Debug only), so they don't depend on the machine.
        switch LaunchArguments.string("scanAvailability") {
        case "ready": return .ready
        case "off": return .turnedOff
        case "preparing": return .preparing
        case "unsupported": return .unsupported
        default: break
        }
        #if compiler(>=6.4)
            if #available(iOS 27.0, macOS 27.0, *) {
                let model = SystemLanguageModel.default
                switch model.availability {
                case .available: return model.capabilities.contains(.vision) ? .ready : .unsupported
                case .unavailable(.appleIntelligenceNotEnabled): return .turnedOff
                case .unavailable(.modelNotReady): return .preparing
                case .unavailable: return .unsupported
                }
            }
        #endif
        return .unsupported
    }

    /// The model's reading of the date in a photo of one passport box, as it wrote it, or nil
    /// when it could not answer.
    static func read(_ box: CGImage) async -> String? {
        #if compiler(>=6.4)
            if #available(iOS 27.0, macOS 27.0, *) {
                let session = LanguageModelSession(
                    model: .default,
                    instructions:
                        "You read handwriting on photos of a paper stamp passport. US dates are written month/day/year."
                )
                let response = try? await session.respond(options: GenerationOptions(sampling: .greedy)) {
                    "This photo shows one box of the passport. A date may be handwritten near the printed word \"Date\". Reply with only that handwritten date as M/D/YYYY, or NONE if there is no handwritten date."
                    Attachment(box)
                }
                return response?.content
            }
        #endif
        return nil
    }
}

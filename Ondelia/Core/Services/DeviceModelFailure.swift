import Foundation
import FoundationModels

/// Why the on-device model gave no answer. iOS 27 throws other errors than iOS 26 for the same reasons.
enum DeviceModelFailure {
    /// More text than it has room for.
    case tooLong
    /// Busy, or in the background, where the system only lets a little through.
    case later
    /// Not on this device, or not yet.
    case unavailable
    case refused
    case other

    /// Nil when it is not the model's doing.
    init?(_ error: any Error) {
        if #available(iOS 27.0, *), let known = Self(current: error) {
            self = known
            return
        }
        guard let error = error as? LanguageModelSession.GenerationError else { return nil }
        self = switch error {
        case .exceededContextWindowSize: .tooLong
        case .rateLimited, .concurrentRequests: .later
        case .assetsUnavailable: .unavailable
        case .guardrailViolation, .refusal: .refused
        default: .other
        }
    }

    @available(iOS 27.0, *)
    private init?(current error: any Error) {
        switch error {
        case let error as LanguageModelError:
            self = switch error {
            case .contextSizeExceeded: .tooLong
            case .rateLimited, .timeout: .later
            case .guardrailViolation, .refusal: .refused
            default: .other
            }
        case LanguageModelSession.Error.concurrentRequests: self = .later
        case is SystemLanguageModel.Error: self = .unavailable
        default: return nil
        }
    }
}

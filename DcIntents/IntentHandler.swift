import Intents
import DcCore

// As an example, this class is set up to handle Message intents.
// You will want to replace this or add other intents as appropriate.
// The intents you wish to handle must be declared in the extension's Info.plist.

// You can test your example integration by saying things to Siri like:
// "Send a message using <myApp>"
// "<myApp> John saying hello"
// "Search for messages in <myApp>"

class IntentHandler: INExtension, INSendMessageIntentHandling {

    // MARK: - INSendMessageIntentHandling
    
    // Implement resolution methods to provide additional information about your intent (optional).
    func resolveRecipients(for intent: INSendMessageIntent) async -> [INSendMessageRecipientResolutionResult] {
        if intent.conversation != nil {
            return intent.recipients?.map { .success(with: $0) } ?? []
        } else if let recipients = intent.recipients?.nilIfEmpty {
            // Filter out recipients without dcContactIdentifier and unique them based on it
            let uniqueRecipients: [INPerson] = Array([String: INPerson](uniqueKeysWithValues: recipients.compactMap { r in
                r.dcContactIdentifier.map { ($0, r) }
            }).values)
            return switch uniqueRecipients.count {
            case 0: [.unsupported(forReason: .messagingServiceNotEnabledForRecipient)]
            case 1: uniqueRecipients.map { .success(with: $0) }
            default: [.disambiguation(with: uniqueRecipients)]
            }
        } else {
            return [.needsValue()]
        }
    }

    func resolveContent(for intent: INSendMessageIntent) async -> INStringResolutionResult {
        if let text = intent.content?.nilIfEmpty {
            .success(with: text)
        } else {
            .needsValue()
        }
    }

    func handle(intent: INSendMessageIntent) async -> INSendMessageIntentResponse {
        let userActivity = NSUserActivity(activityType: NSStringFromClass(INSendMessageIntent.self))
        return INSendMessageIntentResponse(code: .failureRequiringAppLaunch, userActivity: userActivity)
    }
}

/* Copyright © 2014-2026, Alf Watt (alf@istumbler.net) Avaliale under MIT Style license in README.md */
import Foundation

/// manages an exception by creating a recoverable NSError, which can then be presented to the user
@objc(ILExceptionRecovery)
public final class ILExceptionRecovery: NSObject {
    /// NSError userInfo key for the underlying exception we are recovering from
    @objc public static let underlyingExceptionKey = "ILUnderlyingException"

    /// takes the exception and the recovery attempter, and generates the recoverable error
    public typealias ErrorGenerator = (NSException, Any) -> NSError

    /// takes the error and the index of the recovery option picked, returns true if recovery was completely successful
    public typealias RecoveryAttempt = (NSError, Int) -> Bool

    @objc public var exceptionName = ""
    @objc public var exceptionReasonPattern = ""
    public var exceptionErrorGenerator: ErrorGenerator?
    public var exceptionRecoveryAttempt: RecoveryAttempt?

    // MARK: - Registry

    /// the handlers by exception name
    nonisolated(unsafe) private static var registry: [String: [ILExceptionRecovery]] = [:]

    /// replaces all the registered handlers
    public class func registerHandlers(_ handlers: [ILExceptionRecovery]) {
        registry = Dictionary(grouping: handlers, by: \.exceptionName)
    }

    /// the handlers for the exception name, or nil
    public class func registeredHandlers(forExceptionName name: String) -> [ILExceptionRecovery]? {
        registry[name]
    }

    /// the first handler which matches the exception, or nil
    public class func registeredHandler(for exception: NSException) -> ILExceptionRecovery? {
        registeredHandlers(forExceptionName: exception.name.rawValue)?.first { $0.canHandle(exception) }
    }

    // MARK: - System Exception Identification

    /// true if this is a common system exception which should not be reported, e.g. NSAccessibilityException
    public class func isCommonSystemException(_ exception: NSException) -> Bool {
        exception.name.rawValue == "NSAccessibilityException" // this is a frequent system exception
    }

    // MARK: - Test Exception and Recovery Handler

    private static let testExceptionName = "net.istumbler.labs.test.handled"
    private static let testExceptionReason = "Testing Handeled Exception"
    private static let testExceptionPattern = "Testing Handeled Exceptio?" // the ? makes it a pattern, not a string match

    public class func testException() -> NSException {
        NSException(name: NSExceptionName(testExceptionName), reason: testExceptionReason, userInfo: Bundle(for: self).infoDictionary)
    }

    public class func testRecovery() -> ILExceptionRecovery {
        handler(for: testExceptionName, pattern: testExceptionPattern, generator: { exception, recoveryAttempter in
            NSError(domain: "net.istumbler.handled", code: 1000, userInfo: [
                underlyingExceptionKey: exception,
                NSRecoveryAttempterErrorKey: recoveryAttempter,
                NSLocalizedDescriptionKey: "Testing ILExceptionRecovery",
                NSLocalizedFailureReasonErrorKey: "testing ILExceptionHandler infrastructure",
                NSLocalizedRecoverySuggestionErrorKey: "Still probably a good idea to report it.",
                NSLocalizedRecoveryOptionsErrorKey: ["Report", "Ignore"]
            ])
        }, recovery: { error, recoveryIndex in
            NSLog("net.istumbler.handled error: %@ index: %li", error, recoveryIndex)
            return recoveryIndex == 1 // ignore in this case is 'success' index
        })
    }

    // MARK: - Factory Method

    /// a handler for the exceptions with the name whose reasons match the regular expression
    public class func handler(for exceptionName: String, pattern: String,
                              generator: @escaping ErrorGenerator, recovery: @escaping RecoveryAttempt) -> ILExceptionRecovery {
        let handler = ILExceptionRecovery()
        handler.exceptionName = exceptionName
        handler.exceptionReasonPattern = pattern
        handler.exceptionErrorGenerator = generator
        handler.exceptionRecoveryAttempt = recovery
        return handler
    }

    // MARK: - Recovery Handling

    /// true if the handler can generate a recoverable error for the exception
    public func canHandle(_ exception: NSException) -> Bool {
        guard exception.name.rawValue == exceptionName else { return false }
        do {
            let regex = try NSRegularExpression(pattern: exceptionReasonPattern, options: .caseInsensitive)
            let reason = exception.reason ?? ""
            return regex.numberOfMatches(in: reason, options: .anchored, range: NSRange(location: 0, length: (reason as NSString).length)) > 0
        }
        catch {
            NSLog("error (%@) compiling regex for: %@ %@", error.localizedDescription, exceptionName, exceptionReasonPattern)
            return false
        }
    }

    /// a recoverable error for the exception, from the generator
    public func recoverableError(for exception: NSException) -> NSError? {
        exceptionErrorGenerator?(exception, self)
    }

    // MARK: - NSErrorRecoveryAttempting

    @objc public override func attemptRecovery(fromError error: Error, optionIndex recoveryOptionIndex: Int) -> Bool {
        exceptionRecoveryAttempt?(error as NSError, recoveryOptionIndex) ?? false
    }
}

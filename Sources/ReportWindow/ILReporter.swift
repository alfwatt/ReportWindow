/* Copyright © 2014-2026, Alf Watt (alf@istumbler.net) Avaliale under MIT Style license in README.md */
#if os(macOS)
import AppKit
import ExceptionHandling

/// Reports a macOS app's uncaught exceptions, the system's crash report from its last launch, and bugs, without being its
/// NSApplication: for an app whose principal class can't be `ILReportingApplication`, e.g. a SwiftUI `App`, which uses
/// SwiftUI's own NSApplication whatever its Info.plist's `NSPrincipalClass` says. Start it when the app launches:
///
///     ILReporter.shared.start()
///
/// and call `reportBug()` from a Report Bug… menu item. Errors aren't reported for it, as `ILReportingApplication` does
/// from `presentError(_:)`: report one with `report(_:)`.
@objc(ILReporter)
public final class ILReporter: NSObject {
    @objc public static let shared = ILReporter()

    /// the report on screen, kept until it closes
    public var reportWindow: ILReportWindow?
    private var isStarted = false

    /// handle uncaught exceptions, and a few seconds after launch, once the app's set up, offer to report its last crash
    @objc public func start() {
        guard !isStarted else { return }
        isStarted = true
        let handler = NSExceptionHandler.default()
        handler?.setExceptionHandlingMask(Int(NSHandleUncaughtExceptionMask | NSHandleUncaughtSystemExceptionMask
                                              | NSHandleUncaughtRuntimeErrorMask | NSHandleTopLevelExceptionMask))
        handler?.setDelegate(self)

        Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in
            self?.checkForNewCrash()
        }
    }

    /// prompt to report the last crash, unless there's a modal window on screen
    private func checkForNewCrash() {
        guard let latestSystemCrash = ILReportWindow.latestSystemCrashReport(), NSApp.modalWindow == nil else { return }
        let reportWindow = ILReportWindow.forSystemCrashReport(latestSystemCrash)
        self.reportWindow = reportWindow
        reportWindow.showWindow(self)
        reportWindow.window?.makeKeyAndOrderFront(self) // don't be modal
    }

    /// report the
    /// @param error provided
    @objc public func report(_ error: NSError) {
        let reportWindow = ILReportWindow.forError(error)
        self.reportWindow = reportWindow
        reportWindow.runModal()
    }

    /// report a bug, with modifiers held report test errors and exceptions, as `ILReportingApplication.reportBug(_:)` does:
    /// control a test error, control-shift a recoverable test error, option a test exception, option-shift a handled
    /// test exception, the current event's by default
    @objc public func reportBug(modifiers: NSEvent.ModifierFlags = NSApp.currentEvent?.modifierFlags ?? []) {
        if modifiers.contains(.control) {
            if modifiers.contains(.shift) { // a recoverable error, reported if it isn't recovered
                let error = NSError(domain: "net.istumbler.labs", code: -2, userInfo: [
                    NSRecoveryAttempterErrorKey: self,
                    NSLocalizedDescriptionKey: "Can you handle this error, man!?",
                    NSLocalizedFailureReasonErrorKey: "There is no Reason Here.",
                    NSLocalizedRecoverySuggestionErrorKey: "You're gonna wanna freak out.",
                    NSLocalizedRecoveryOptionsErrorKey: ["Ignore", "Report"]
                ])
                if !NSApp.presentError(error) {
                    report(error)
                }
            }
            else {
                report(NSError(domain: "net.istumbler.labs", code: -1, userInfo: [
                    NSLocalizedDescriptionKey: "This is a test error",
                    NSLocalizedFailureReasonErrorKey: "If this had been a real error, the reason would be displayed here."
                ]))
            }
        }
        else if modifiers.contains(.option) { // an exception, after the menu's action, so the exception handler has it
            DispatchQueue.main.async {
                if modifiers.contains(.shift) {
                    ILExceptionRecovery.testException().raise()
                }
                else {
                    NSException(name: NSExceptionName("net.istumbler.labs"), reason: "Test Exception", userInfo: nil).raise()
                }
            }
        }
        else { // just a bug report
            let reportWindow = ILReportWindow.forBug()
            self.reportWindow = reportWindow
            reportWindow.runModal()
        }
    }

    // MARK: - NSExceptionHandlerDelegate

    @objc(exceptionHandler:shouldHandleException:mask:)
    public override func exceptionHandler(_ sender: NSExceptionHandler, shouldHandle exception: NSException, mask aMask: Int) -> Bool {
        if ILExceptionRecovery.isCommonSystemException(exception) {
            return true
        }

        if let handler = ILExceptionRecovery.registeredHandler(for: exception), let recoverableError = handler.recoverableError(for: exception) {
            if NSApp.presentError(recoverableError) {
                return false // recovered, don't handle it
            }
            report(recoverableError)
            return true
        }

        // could not or did not recover, report the exception
        OperationQueue.main.addOperation { [weak self] in
            let reportWindow = ILReportWindow.forException(exception)
            self?.reportWindow = reportWindow
            reportWindow.runModal()
        }
        return false
    }

    // MARK: - NSErrorRecoveryAttempting

    public override func attemptRecovery(fromError error: Error, optionIndex recoveryOptionIndex: Int) -> Bool {
        recoveryOptionIndex == 0 // Ignore recovers, Report doesn't
    }
}
#endif

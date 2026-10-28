/* Copyright © 2014-2026, Alf Watt (alf@istumbler.net) Avaliale under MIT Style license in README.md */
#if os(macOS)
import AppKit
import ExceptionHandling

/// NSApplication subclass which reports errors and exceptions, and the system's crash reports from the last launch
@objc(ILReportingApplication)
open class ILReportingApplication: NSApplication {
    public var reportWindow: ILReportWindow?

    /// prompt to report the last crash, unless there's a modal window on screen
    private func checkForNewCrash() {
        guard let latestSystemCrash = ILReportWindow.latestSystemCrashReport(), modalWindow == nil else { return }
        let reportWindow = ILReportWindow.forSystemCrashReport(latestSystemCrash)
        self.reportWindow = reportWindow
        reportWindow.showWindow(self)
        reportWindow.window?.makeKeyAndOrderFront(self) // don't be modal
    }

    // MARK: - NSApplication

    open override func finishLaunching() {
        let handler = NSExceptionHandler.default()
        handler?.setExceptionHandlingMask(Int(NSHandleUncaughtExceptionMask | NSHandleUncaughtSystemExceptionMask
                                              | NSHandleUncaughtRuntimeErrorMask | NSHandleTopLevelExceptionMask))
        handler?.setDelegate(self)

        // after the run loop starts, so the app is set up before we check for a crash
        Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in
            self?.checkForNewCrash()
        }

        super.finishLaunching()
    }

    // MARK: - NSResponder

    /// present an error with a recovery attempter, report it if there's none or recovery fails
    open override func presentError(_ error: Error) -> Bool {
        let error = error as NSError
        var wasRecovered = false
        if error.userInfo[NSRecoveryAttempterErrorKey] != nil {
            wasRecovered = super.presentError(error)
        }
        if !wasRecovered {
            report(error)
        }
        return wasRecovered
    }

    open override func presentError(_ error: Error, modalFor window: NSWindow, delegate: Any?,
                                    didPresent didPresentSelector: Selector?, contextInfo: UnsafeMutableRawPointer?) {
        if (error as NSError).userInfo[NSRecoveryAttempterErrorKey] != nil {
            super.presentError(error, modalFor: window, delegate: delegate, didPresent: didPresentSelector, contextInfo: contextInfo)
        }
        else { // TODO do this attached to a window and inform the delegate of the success or failure
            report(error as NSError)
        }
    }

    private func report(_ error: NSError) {
        let reportWindow = ILReportWindow.forError(error)
        self.reportWindow = reportWindow
        reportWindow.runModal()
    }

    // MARK: - NSExceptionHandlerDelegate

    @objc(exceptionHandler:shouldHandleException:mask:)
    open override func exceptionHandler(_ sender: NSExceptionHandler, shouldHandle exception: NSException, mask aMask: Int) -> Bool {
        if ILExceptionRecovery.isCommonSystemException(exception) {
            return true
        }

        if let handler = ILExceptionRecovery.registeredHandler(for: exception), let recoverableError = handler.recoverableError(for: exception) {
            return !presentError(recoverableError) // presentError returns true if there was recovery, don't handle those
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

    open override func attemptRecovery(fromError error: Error, optionIndex recoveryOptionIndex: Int) -> Bool {
        NSLog("attemptRecoveryFromError: %@ optionIndex: %li", error as NSError, recoveryOptionIndex)
        return recoveryOptionIndex == 0
    }

    // MARK: - IBActions

    /// report a bug, with modifiers held report test errors and exceptions:
    /// control a test error, control-shift a recoverable test error, option a test exception, option-shift a handled test exception
    @IBAction open func reportBug(_ sender: Any?) {
        let flags = currentEvent?.modifierFlags ?? []
        if flags.contains(.control) {
            if flags.contains(.shift) { // report a recoverable error
                _ = presentError(NSError(domain: "net.istumbler.labs", code: -2, userInfo: [
                    NSRecoveryAttempterErrorKey: self,
                    NSLocalizedDescriptionKey: "Can you handle this error, man!?",
                    NSLocalizedFailureReasonErrorKey: "There is no Reason Here.",
                    NSLocalizedRecoverySuggestionErrorKey: "You're gonna wanna freak out.",
                    NSLocalizedRecoveryOptionsErrorKey: ["Ignore", "Report"]
                ]))
            }
            else {
                _ = presentError(NSError(domain: "net.istumbler.labs", code: -1, userInfo: [
                    NSLocalizedDescriptionKey: "This is a test error",
                    NSLocalizedFailureReasonErrorKey: "If this had been a real error, the reason would be displayed here."
                ]))
            }
        }
        else if flags.contains(.option) { // report an exception
            if flags.contains(.shift) {
                ILExceptionRecovery.testException().raise()
            }
            else {
                NSException(name: NSExceptionName("net.istumbler.labs"), reason: "Test Exception", userInfo: nil).raise()
            }
        }
        else { // just a bug report
            let reportWindow = ILReportWindow.forBug()
            self.reportWindow = reportWindow
            reportWindow.runModal()
        }
    }
}
#endif

/* Copyright © 2014-2026, Alf Watt (alf@istumbler.net) Avaliale under MIT Style license in README.md */
#if os(macOS)
import AppKit
import ExceptionHandling

extension ILReportWindow: NSWindowDelegate, NSTextFieldDelegate {

    /// return in the name or email moves to the next field, rather than sending the report before it's written
    public func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard commandSelector == #selector(NSResponder.insertNewline(_:)), control === fullname || control === emailaddress else {
            return false
        }
        window?.selectNextKeyView(control)
        return true
    }

    static let commentsAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont(name: "Menlo", size: 9) ?? NSFont.monospacedSystemFont(ofSize: 9, weight: .regular),
        .backgroundColor: NSColor.controlBackgroundColor,
        .foregroundColor: NSColor.controlTextColor
    ]

    // MARK: - Window

    /// the window: the headline and subhead, the name and email, the comments, then auto submit, the progress and status, cancel and send
    func setupControls() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 550, height: 500),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: true)
        window.title = ILReportWindow.localized(Strings.report)
        window.contentMinSize = NSSize(width: 550, height: 300)
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.delegate = self
        self.window = window

        headline.font = .boldSystemFont(ofSize: NSFont.systemFontSize)
        subhead.font = .systemFont(ofSize: NSFont.smallSystemFontSize)

        let nameLabel = NSTextField(labelWithString: ILReportWindow.localized(Strings.name))
        let emailLabel = NSTextField(labelWithString: ILReportWindow.localized(Strings.email))
        fullname.placeholderString = ILReportWindow.localized(Strings.namePlaceholder)
        emailaddress.placeholderString = ILReportWindow.localized(Strings.emailPlaceholder)
        let fields = NSGridView(views: [[nameLabel, fullname], [emailLabel, emailaddress]])
        fields.column(at: 0).xPlacement = .trailing
        fields.rowAlignment = .firstBaseline
        fields.columnSpacing = 8
        fields.rowSpacing = 8

        let caption = NSTextField(labelWithString: ILReportWindow.localized(Strings.commentsCaption))
        caption.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        commentsScroll.borderType = .bezelBorder
        comments.isRichText = false
        comments.allowsUndo = true
        comments.textContainerInset = NSSize(width: 4, height: 4)

        progress.style = .spinning
        progress.controlSize = .small
        progress.isDisplayedWhenStopped = false
        status.font = .systemFont(ofSize: NSFont.systemFontSize(for: .mini))
        status.textColor = .secondaryLabelColor
        status.lineBreakMode = .byTruncatingTail
        status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        cancel.target = self
        cancel.action = #selector(onCancel(_:))
        cancel.keyEquivalent = "\u{1b}"
        send.target = self
        send.action = #selector(onSend(_:))
        send.keyEquivalent = "\r"
        for button in [cancel, send] {
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 70).isActive = true
        }
        let buttons = NSStackView(views: [remember, NSView(), progress, status, cancel, send])
        buttons.spacing = 8
        buttons.setHuggingPriority(.defaultLow, for: .horizontal)

        let content = NSStackView(views: [headline, subhead, fields, caption, commentsScroll, buttons])
        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 8
        content.setCustomSpacing(16, after: subhead)
        content.setCustomSpacing(16, after: fields)
        content.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        content.translatesAutoresizingMaskIntoConstraints = false
        commentsScroll.setContentHuggingPriority(.defaultLow, for: .vertical)
        let contentView = NSView()
        contentView.addSubview(content)
        window.contentView = contentView

        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: contentView.topAnchor),
            content.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            headline.widthAnchor.constraint(equalTo: content.widthAnchor, constant: -40),
            subhead.widthAnchor.constraint(equalTo: headline.widthAnchor),
            fields.widthAnchor.constraint(equalTo: headline.widthAnchor),
            commentsScroll.widthAnchor.constraint(equalTo: headline.widthAnchor),
            commentsScroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 120),
            buttons.widthAnchor.constraint(equalTo: headline.widthAnchor)
        ])
        // the window is built in code, so it has no key view loop: tab from the name to the email, the comments, then the buttons
        fullname.nextKeyView = emailaddress
        emailaddress.nextKeyView = comments
        comments.nextKeyView = remember
        remember.nextKeyView = cancel
        cancel.nextKeyView = send
        send.nextKeyView = fullname
        fullname.delegate = self
        emailaddress.delegate = self
        window.initialFirstResponder = fullname
        window.center()
    }

    public override func showWindow(_ sender: Any?) {
        setupReport()
        ILReportWindow.presented.insert(self)
        super.showWindow(sender)
    }

    // MARK: - Platform

    func setTitles(report: String, headline: String, subhead: String, send: String, cancel: String? = nil) {
        window?.title = report
        headlineText = headline
        self.headline.stringValue = headline
        self.subhead.stringValue = subhead
        self.send.title = send
        if let cancel {
            self.cancel.title = cancel
        }
    }

    var nameText: String {
        get { fullname.stringValue }
        set { fullname.stringValue = newValue }
    }

    var emailText: String {
        get { emailaddress.stringValue }
        set { emailaddress.stringValue = newValue }
    }

    var statusText: String {
        get { status.stringValue }
        set { status.stringValue = newValue }
    }

    var commentsStorage: NSTextStorage {
        comments.textStorage!
    }

    /// the comments, auto submit and send are enabled once the report is gathered, and while it isn't being sent
    func setControlsEnabled(_ enabled: Bool) {
        comments.isEditable = enabled
        remember.isEnabled = enabled
        send.isEnabled = enabled
    }

    func startProgress() {
        progress.startAnimation(self)
    }

    func stopProgress() {
        progress.stopAnimation(self)
    }

    func selectComments(_ range: NSRange) {
        comments.setSelectedRange(range)
    }

    func rememberAutoSubmit() {
        if remember.state == .on {
            UserDefaults.standard.set(true, forKey: ILReportWindow.autoSubmitKey)
        }
        else {
            UserDefaults.standard.removeObject(forKey: ILReportWindow.autoSubmitKey)
        }
    }

    func confirmInsecureSend(_ completion: @escaping (Bool) -> Void) {
        let appName = Bundle.main.object(forInfoDictionaryKey: kCFBundleNameKey as String) as? String ?? ""
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = ILReportWindow.localized(Strings.insecureConnection)
        alert.informativeText = String(format: ILReportWindow.localized(Strings.insecureConnectionInformation), appName)
        alert.addButton(withTitle: ILReportWindow.localized(Strings.send))
        alert.addButton(withTitle: ILReportWindow.localized(Strings.cancel))
        guard let window else {
            completion(alert.runModal() == .alertFirstButtonReturn)
            return
        }
        alert.beginSheetModal(for: window) { response in
            completion(response == .alertFirstButtonReturn)
        }
    }

    /// suspend the exception handlers, show the window and begin its modal session
    func present() {
        savedUncaughtExceptionHandler = NSGetUncaughtExceptionHandler()
        NSSetUncaughtExceptionHandler(nil)
        let handler = NSExceptionHandler.default()
        savedExceptionDelegate = handler?.delegate()
        savedExceptionMask = handler?.exceptionHandlingMask() ?? 0
        handler?.setExceptionHandlingMask(0) // can't have a throw in the middle
        handler?.setDelegate(nil)

        // now it's safe to show the window, any issues in our code will be treated as if there is no handling, preventing recursion
        showWindow(self)
        window?.orderFrontRegardless()
        if let window {
            modalSession = NSApp.beginModalSession(for: window)
        }
    }

    func closeReport() {
        close()
    }

    // MARK: - NSWindowDelegate

    /// wait for the report to be gathered, end the modal session and restore the exception handlers
    public func windowWillClose(_ notification: Notification) {
        gatherQueue?.waitUntilAllOperationsAreFinished()
        if let modalSession {
            NSApp.endModalSession(modalSession)
            self.modalSession = nil
            let handler = NSExceptionHandler.default()
            handler?.setDelegate(savedExceptionDelegate)
            handler?.setExceptionHandlingMask(savedExceptionMask)
            NSSetUncaughtExceptionHandler(savedUncaughtExceptionHandler)
            savedExceptionDelegate = nil
        }
        ILReportWindow.presented.remove(self)
    }

    // MARK: - Utilities

    /// the system log's messages from the app, this can take some time as `log` is slow
    @objc public class func fetchSyslog() -> String? {
        // log show --info --debug --predicate 'process == "AppName" and senderImagePath endswith "AppName"' --last 1d --style syslog
        let appName = Bundle.main.executableURL?.lastPathComponent ?? ""
        let log = Process()
        let output = Pipe()
        log.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        log.arguments = ["show", "--predicate", "process == \"\(appName)\" and senderImagePath endswith \"\(appName)\"",
                         "--last", "1d", "--info", "--debug", "--style", "syslog"]
        log.standardInput = Pipe()
        log.standardOutput = output
        do {
            try log.run()
        }
        catch {
            NSLog("ILReportWindow can't read the system log: %@", error.localizedDescription)
            return nil
        }
        return String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)
    }

    /// clears the fatal signal handlers, so we don't crash all the way down, and relaunches the app once it has exited
    @objc public class func restartApp() {
        for fatalSignal in [SIGABRT, SIGBUS, SIGFPE, SIGILL, SIGSEGV, SIGTRAP] {
            signal(fatalSignal, SIG_DFL)
        }
        let appPath = "'" + Bundle.main.bundlePath.replacingOccurrences(of: "'", with: "'\\''") + "'"
        let script = "(while /bin/kill -0 \(ProcessInfo.processInfo.processIdentifier) >&/dev/null; do /bin/sleep 0.1; done; /usr/bin/open \(appPath)) &"
        if let shell = try? Process.run(URL(fileURLWithPath: "/bin/sh"), arguments: ["-c", script]) {
            shell.waitUntilExit()
        }
        exit(1)
    }
}
#endif

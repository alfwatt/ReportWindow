/* Copyright © 2014-2026, Alf Watt (alf@istumbler.net) Avaliale under MIT Style license in README.md */
import Foundation
#if os(macOS)
import AppKit
import ExceptionHandling
#elseif os(iOS)
import UIKit
#endif

#if os(macOS)
public typealias ILReportWindowBase = NSWindowController
#elseif os(iOS)
public typealias ILReportWindowBase = UIViewController
#endif

/// the report window for crashes, exceptions, errors and bugs, gathers the report and posts it to the app's ILReportWindowSubmitURLKey
@objc(ILReportWindow)
public final class ILReportWindow: ILReportWindowBase, URLSessionTaskDelegate, URLSessionDataDelegate {

    // MARK: - UserDefaults Keys

    /// Bool, true to send automatically, false to prompt (default)
    @objc public static let autoSubmitKey = "ILReportWindowAutoSubmitKey"
    /// Bool, true to suppress crash and exception reports, false to prompt (default)
    @objc public static let ignoreKey = "ILReportWindowIgnoreKey"
    /// the user's full name as a single string
    @objc public static let userFullNameKey = "ILReportWindowUserFullNameKey"
    /// the user's email address to include in reports
    @objc public static let userEmailKey = "ILReportWindowUserEmailKey"
    /// the exception, error and crash signatures which have already been reported
    @objc public static let reportedSignaturesKey = "ILReportWindowReportedSignaturesKey"
    /// Bool, true to delete crash reports when sucessfully submitted
    @objc public static let deleteSubmittedKey = "ILReportWindowDeleteSubmittedKey"

    // MARK: - Info.plist Keys

    /// the URL to submit reports to, must be set for the window to be presented
    @objc public static let submitURLKey = "ILReportWindowSubmitURLKey"
    /// the backup email for submissions
    @objc public static let submitEmailKey = "ILReportWindowSubmitEmailKey"
    /// Bool, true to suppress duplicate reports
    @objc public static let suppressDuplicatesKey = "ILReportWindowSuppressDuplicatesKey"

    /*
        !! ATTENTION !!

        Only set the following keys if your log output and defaults contain no user identifying information
        (account names, passwords, etc). The user's defaults can turn them off.
    */

    /// Bool, true to include the system log's messages from the app (macOS)
    @objc public static let includeSyslogKey = "ILReportWindowIncludeSyslogKey"
    /// Bool, true to include the app's preferences
    @objc public static let includeDefaultsKey = "ILReportWindowIncludeDefaultsKey"
    /// the seconds before an automatically submitted report restarts the app, 60 by default
    @objc public static let autoRestartSecondsKey = "ILReportWindowAutoRestartSecondsKey"

    // MARK: - NSError userInfo Keys

    /// Bool, true in an error's userInfo presents it as a bug report
    @objc public static let treatErrorAsBugKey = "ILReportWindowTreatErrorAsBugKey"

    // MARK: - Modes

    @objc(ILReportWindowMode)
    public enum Mode: Int, Sendable {
        case crash, error, exception, bug
    }

    // MARK: - Localized Strings

    enum Strings {
        static let cancel = "ILReportWindowCancelString"
        static let send = "ILReportWindowSendString"
        static let email = "ILReportWindowEmailString"
        static let crashReport = "ILReportWindowCrashReportString"
        static let exceptionReport = "ILReportWindowExceptionReportString"
        static let errorReport = "ILReportWindowErrorReportString"
        static let bugReport = "ILReportWindowBugReportString"
        static let crashed = "ILReportWindowCrashedString"
        static let raisedException = "ILReportWindowRaisedExceptionString"
        static let reportedError = "ILReportWindowReportedErrorString"
        static let reportingBug = "ILReportWindowReportingBugString"
        static let reportDisposition = "ILReportWindowCrashDispositionString"
        static let errorDisposition = "ILReportWindowErrorDispositionString"
        static let bugDisposition = "ILReportWindowBugDispositionString"
        static let report = "ILReportWindowReportString"
        static let restart = "ILReportWindowRestartString"
        static let ignore = "ILReportWindowIgnoreString"
        static let comments = "ILReportWindowCommentsString"
        static let insecureConnection = "ILReportWindowInsecureConnectionString"
        static let insecureConnectionInformation = "ILReportWindowInsecureConnectionInformationString%@"
        static let restartIn = "ILReportWindowRestartInString"
        static let seconds = "ILReportWindowSecondsString"
        static let name = "ILReportWindowNameString"
        static let namePlaceholder = "ILReportWindowNamePlaceholderString"
        static let emailPlaceholder = "ILReportWindowEmailPlaceholderString"
        static let commentsCaption = "ILReportWindowCommentsCaptionString"
        static let autoSubmit = "ILReportWindowAutoSubmitString"
        static let buildingReport = "ILReportWindowBuildingReportString"
    }

    #if SWIFT_PACKAGE
    static let bundle = Bundle.module
    #else
    static let bundle = Bundle(for: ILReportWindow.self)
    #endif

    /// ReportWindow's version, as in the release history in README.md and `CFBundleShortVersionString` in Info.plist,
    /// which a Swift package leaves out: its `Bundle.module` is the resources bundle, which has no version
    @objc public static let reportWindowVersion = "2.0.0"

    static func localized(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: "", table: "ReportWindow")
    }

    // MARK: - Properties

    public internal(set) var mode: Mode
    public internal(set) var error: NSError?
    public internal(set) var exception: NSException?
    /// a crash report the app collected itself, e.g. from MetricKit, shown and sent with the comments
    public internal(set) var crashReport: String?
    /// a signature for the crash report, so it's reported once
    public internal(set) var crashSignature: String?
    /// the files sent with the report, listed in its comments: the system log, the latest system crash report, the app's defaults
    public internal(set) var attachments: [ILReportAttachment] = []

    /// packages the attachments for the post, e.g. in an archive or a format of its own, otherwise each is posted as an `attachment` file
    nonisolated(unsafe) public static var packager: ILReportPackager?

    var gatherQueue: OperationQueue?
    /// the window's headline, the report's title
    var headlineText = ""
    /// the report is filled in once, when it's first shown
    var isReportSetUp = false
    private var autoRestartSeconds = 0
    private var autoRestartTimer: Timer?
    private var receivedBytes = 0

    /// the reports on screen, kept until they close
    nonisolated(unsafe) static var presented = Set<ILReportWindow>()

    // MARK: - Controls

    #if os(macOS)
    let headline = NSTextField(wrappingLabelWithString: "")
    let subhead = NSTextField(wrappingLabelWithString: "")
    let fullname = NSTextField()
    let emailaddress = NSTextField()
    let commentsScroll = NSTextView.scrollableTextView()
    var comments: NSTextView { commentsScroll.documentView as! NSTextView }
    let status = NSTextField(labelWithString: "")
    let progress = NSProgressIndicator()
    let remember = NSButton(checkboxWithTitle: ILReportWindow.localized(Strings.autoSubmit), target: nil, action: nil)
    let cancel = NSButton(title: ILReportWindow.localized(Strings.cancel), target: nil, action: nil)
    let send = NSButton(title: ILReportWindow.localized(Strings.send), target: nil, action: nil)
    var modalSession: NSApplication.ModalSession?
    var savedExceptionDelegate: Any?
    var savedExceptionMask = 0
    var savedUncaughtExceptionHandler: (@convention(c) (NSException) -> Void)?
    #elseif os(iOS)
    let subhead = UILabel()
    let fullname = UITextField()
    let emailaddress = UITextField()
    let commentsCaption = UILabel()
    let comments = UITextView()
    let status = UILabel()
    let progress = UIActivityIndicatorView(style: .medium)
    let cancel = UIBarButtonItem(title: ILReportWindow.localized(Strings.cancel), style: .plain, target: nil, action: nil)
    let send = UIBarButtonItem(title: ILReportWindow.localized(Strings.send), style: .done, target: nil, action: nil)
    #endif

    // MARK: - Factory Methods

    init(mode: Mode) {
        self.mode = mode
        #if os(macOS)
        super.init(window: nil)
        #elseif os(iOS)
        super.init(nibName: nil, bundle: nil)
        #endif
        setupControls()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("ILReportWindow builds its own interface")
    }

    @objc public class func forSystemCrashReport(_ crashReportPath: String?) -> ILReportWindow {
        ILReportWindow(mode: .crash)
    }

    /// a report of a crash the app collected itself, e.g. from MetricKit on iOS, which can't read the system's crash reports
    @objc public class func forCrashReport(_ crashReport: String, signature: String?) -> ILReportWindow {
        let window = ILReportWindow(mode: .crash)
        window.crashReport = crashReport
        window.crashSignature = signature
        return window
    }

    @objc public class func forError(_ error: NSError) -> ILReportWindow {
        let window = ILReportWindow(mode: (error.userInfo[treatErrorAsBugKey] as? Bool ?? false) ? .bug : .error)
        window.error = error
        return window
    }

    @objc public class func forException(_ exception: NSException) -> ILReportWindow {
        let window = ILReportWindow(mode: .exception)
        window.exception = exception
        return window
    }

    @objc public class func forBug() -> ILReportWindow {
        ILReportWindow(mode: .bug)
    }

    // MARK: - Features

    /// true if the user has set the default to false
    static func isFeatureExplicitlyDisabled(_ key: String) -> Bool {
        UserDefaults.standard.object(forKey: key) != nil && !UserDefaults.standard.bool(forKey: key)
    }

    /// true if the feature is on in the app's info dictionary, and the user hasn't turned it off
    static func isFeatureEnabled(_ key: String) -> Bool {
        (Bundle.main.object(forInfoDictionaryKey: key) as? Bool ?? false) && !isFeatureExplicitlyDisabled(key)
    }

    // MARK: - Exceptions

    /// a report of the exception, with its stack trace and all the available details
    @objc public class func exceptionReport(_ exception: NSException) -> String {
        var report = "signature: \(exceptionSignature(exception))\n\n\(exception.name.rawValue) \(exception.reason ?? "")\n\n\(exception.userInfo ?? [:])\n\n"
        var symbols = exception.callStackSymbols
        #if os(macOS)
        if symbols.isEmpty, let stackTrace = exception.userInfo?[NSStackTraceKey] as? String { // the exception handler's addresses
            symbols = symbolicate(stackTrace)
        }
        #endif
        for symbol in symbols {
            report += symbol + "\n"
        }
        return report
    }

    #if os(macOS)
    /// symbolicate the hex addresses of a stack trace with backtrace_symbols
    static func symbolicate(_ stackTrace: String) -> [String] {
        var frames: [UnsafeMutableRawPointer?] = stackTrace.split(whereSeparator: \.isWhitespace).compactMap {
            UInt($0.hasPrefix("0x") ? String($0.dropFirst(2)) : String($0), radix: 16).map { UnsafeMutableRawPointer(bitPattern: $0) }
        }
        guard !frames.isEmpty, let strings = backtrace_symbols(&frames, Int32(frames.count)) else { return [] }
        defer { free(strings) }
        return (0..<frames.count).compactMap { strings[$0].map { String(cString: $0) } }
    }
    #endif

    /// a unique signature for an exception
    @objc public class func exceptionSignature(_ exception: NSException) -> String {
        "\(type(of: exception))-\(exception.name.rawValue)-\(exception.reason ?? "(null)")"
    }

    // MARK: - Errors

    /// a report of the error with all nested errors and available details
    @objc public class func errorReport(_ error: NSError) -> String {
        var report = "\(error.domain): \(error.code)\n\n\(error.userInfo)"
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError { // we have to go deeper
            report += "\n\n- Underlying Error -\n\n" + errorReport(underlying)
        }
        return report
    }

    /// a unique signature for a particular error
    @objc public class func errorSignature(_ error: NSError) -> String {
        "\(type(of: error))++\(error.domain)++\(error.code)"
    }

    // MARK: - System Crash Reports

    /// the paths of the system's crash reports for the app, in the library folders' Logs/DiagnosticReports
    @objc public class func systemCrashReports() -> [String] {
        guard let appName = Bundle.main.object(forInfoDictionaryKey: kCFBundleExecutableKey as String) as? String else { return [] }
        var reports: [String] = []
        for library in NSSearchPathForDirectoriesInDomains(.libraryDirectory, .allDomainsMask, true) {
            let reportsPath = (library as NSString).appendingPathComponent("Logs/DiagnosticReports")
            for fileName in (try? FileManager.default.contentsOfDirectory(atPath: reportsPath)) ?? [] where fileName.hasPrefix(appName) {
                reports.append((reportsPath as NSString).appendingPathComponent(fileName)) // iStumbler_2014-12-07-130612_galaxy.crash for e.g.
            }
        }
        return reports
    }

    /// the newest system crash report which hasn't been reported, or nil
    @objc public class func latestSystemCrashReport() -> String? {
        func modified(_ path: String) -> Date {
            (try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date) ?? .distantPast
        }
        guard let latest = systemCrashReports().max(by: { modified($0) < modified($1) }) else { return nil }
        if isFeatureEnabled(suppressDuplicatesKey), UserDefaults.standard.stringArray(forKey: reportedSignaturesKey)?.contains(latest) == true {
            NSLog("%@ suppressing: %@", String(describing: self), latest)
            return nil
        }
        return latest
    }

    /// each crash is unique by its file name
    @objc public class func systemCrashReportSignature(_ filename: String) -> String {
        filename
    }

    /// moves the system's crash reports for the app to the trash
    @discardableResult
    @objc public class func clearSystemCrashReports() -> Bool {
        var allClear = true
        for reportPath in systemCrashReports() {
            do {
                try FileManager.default.trashItem(at: URL(fileURLWithPath: reportPath), resultingItemURL: nil)
            }
            catch {
                allClear = false
                NSLog("ILReportWindow error deleting system crash reports: %@", error.localizedDescription)
            }
        }
        return allClear
    }

    // MARK: - Utilities

    static func byteSize(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .memory)
    }

    /// the property list with any Data replaced by its size
    static func filterData(_ value: Any) -> Any {
        if let data = value as? Data {
            return "<\(byteSize(data.count)) data>"
        }
        else if let dictionary = value as? [String: Any] {
            return dictionary.mapValues(filterData)
        }
        else if let array = value as? [Any] {
            return array.map(filterData)
        }
        return value
    }

    // MARK: - Reporting

    var reportSignature: String? {
        switch mode {
        case .crash: return crashSignature ?? ILReportWindow.latestSystemCrashReport()
        case .exception: return exception.map(ILReportWindow.exceptionSignature)
        case .error: return error.map(ILReportWindow.errorSignature)
        case .bug: return nil
        }
    }

    /// true if the app's info dictionary has a submit URL
    var isConfigured: Bool {
        Bundle.main.object(forInfoDictionaryKey: ILReportWindow.submitURLKey) != nil
    }

    /// presents the report unless the user ignores reports or it was reported already, the exception handlers are suspended
    /// while it's on screen, so a problem in the report is treated as if there's no handling
    @objc public func runModal() {
        if UserDefaults.standard.bool(forKey: ILReportWindow.ignoreKey) && mode != .error && mode != .bug {
            return // quietly ignore crash and exception reports if the user doesn't care, the user asked for a bug report
        }
        if let signature = reportSignature, ILReportWindow.isFeatureEnabled(ILReportWindow.suppressDuplicatesKey),
           UserDefaults.standard.stringArray(forKey: ILReportWindow.reportedSignaturesKey)?.contains(signature) == true {
            NSLog("%@ suppressing: %@", String(describing: type(of: self)), signature)
            return
        }
        guard isConfigured else {
            NSLog("%@ please configure a %@ in your apps Info.plist", String(describing: type(of: self)), ILReportWindow.submitURLKey)
            return
        }
        present()
    }

    /// fill in the report for its mode, then gather the report, which can take some time
    func setupReport() {
        guard !isReportSetUp else { return }
        isReportSetUp = true
        let appName = Bundle.main.object(forInfoDictionaryKey: kCFBundleNameKey as String) as? String ?? ""
        let localized = ILReportWindow.localized

        // the name and email for users we know
        if let name = UserDefaults.standard.string(forKey: ILReportWindow.userFullNameKey) {
            nameText = name
        }
        if let email = UserDefaults.standard.string(forKey: ILReportWindow.userEmailKey) {
            emailText = email
        }

        switch mode {
        case .crash:
            setTitles(report: localized(Strings.crashReport), headline: "\(appName) \(localized(Strings.crashed))",
                      subhead: localized(Strings.reportDisposition), send: localized(Strings.send))
        case .error:
            var headline = "\(appName) \(localized(Strings.reportedError))"
            var subhead = localized(Strings.errorDisposition)
            if let error {
                headline += ": " + error.localizedDescription
                if let reason = error.localizedFailureReason {
                    subhead = reason + "\n" + subhead
                }
            }
            setTitles(report: localized(Strings.errorReport), headline: headline, subhead: subhead,
                      send: localized(Strings.restart), cancel: localized(Strings.ignore))
        case .exception:
            setTitles(report: localized(Strings.exceptionReport), headline: "\(appName) \(localized(Strings.raisedException))",
                      subhead: localized(Strings.errorDisposition), send: localized(Strings.restart), cancel: localized(Strings.ignore))
        case .bug:
            setTitles(report: localized(Strings.bugReport), headline: "\(localized(Strings.reportingBug)) \(appName)",
                      subhead: localized(Strings.bugDisposition), send: localized(Strings.report))
            #if os(macOS)
            remember.isHidden = true // automatic bug reporting *would* be an amazing feature though
            #endif
        }

        statusText = localized(Strings.buildingReport)
        setControlsEnabled(false)
        startProgress()

        // the comments, replacing any earlier report
        commentsStorage.setAttributedString(NSAttributedString())
        appendComments(localized(Strings.comments))
        if let error {
            appendComments("\n\n- Error -\n\n" + ILReportWindow.errorReport(error))
        }
        if let exception {
            appendComments("\n\n- Exception -\n\n" + ILReportWindow.exceptionReport(exception))
        }
        if let crashReport { // a report the app collected, e.g. from MetricKit
            appendComments("\n\n- Crash Report -\n\n" + crashReport)
        }
        attachments = []
        if ILReportWindow.isFeatureEnabled(ILReportWindow.includeDefaultsKey),
           let domain = Bundle.main.bundleIdentifier,
           let defaults = UserDefaults.standard.persistentDomain(forName: domain),
           let plist = try? PropertyListSerialization.data(fromPropertyList: ILReportWindow.filterData(defaults), format: .xml, options: 0) {
            // named as the defaults are in ~/Library/Preferences, by the app's domain
            attachments.append(ILReportAttachment(name: "\(domain).plist", contentType: "application/x-plist", data: plist))
        }

        // the following might take some time to gather, in a serial queue
        let gatherQueue = OperationQueue()
        gatherQueue.maxConcurrentOperationCount = 1
        self.gatherQueue = gatherQueue

        #if os(macOS) // iOS apps can't read the system's crash reports, the app passes its own in crashReport
        gatherQueue.addOperation { [weak self] in
            guard let reportPath = ILReportWindow.latestSystemCrashReport() else { return }
            let contents = (try? Data(contentsOf: URL(fileURLWithPath: reportPath))) ?? Data()
            OperationQueue.main.addOperation {
                self?.appendComments("\n\n- Latest Crash Report -\n\n\t\((reportPath as NSString).abbreviatingWithTildeInPath)\n")
                self?.attachments.append(ILReportAttachment(name: (reportPath as NSString).lastPathComponent, contentType: "text/plain; charset=utf-8", data: contents))
            }
        }
        gatherQueue.addOperation { [weak self] in
            let crashReports = ILReportWindow.systemCrashReports()
            guard !crashReports.isEmpty else { return }
            OperationQueue.main.addOperation {
                self?.appendComments("\n\n- Crash Reports -\n\n" + crashReports.map { "\t\(($0 as NSString).abbreviatingWithTildeInPath)\n" }.joined()) // ~, not the user's name
            }
        }
        if ILReportWindow.isFeatureEnabled(ILReportWindow.includeSyslogKey) {
            gatherQueue.addOperation { [weak self] in
                guard let log = ILReportWindow.fetchSyslog(), !log.isEmpty else { return }
                OperationQueue.main.addOperation {
                    self?.attachments.append(ILReportAttachment(name: "system.log", contentType: "text/plain; charset=utf-8", data: Data(log.utf8)))
                }
            }
        }
        #endif

        // last in the queue, enable the window once the report is gathered
        gatherQueue.addOperation { [weak self] in
            OperationQueue.main.addOperation {
                self?.reportGathered()
            }
        }
    }

    /// record the signature, enable the window and select the comments prompt, then send it if the user asked for that
    private func reportGathered() {
        if ILReportWindow.isFeatureEnabled(ILReportWindow.suppressDuplicatesKey), let signature = reportSignature {
            // record the signature now, so that if user cancels, they won't be prompted again
            var reported = UserDefaults.standard.stringArray(forKey: ILReportWindow.reportedSignaturesKey) ?? []
            if !reported.contains(signature) {
                reported.append(signature)
            }
            UserDefaults.standard.set(reported, forKey: ILReportWindow.reportedSignaturesKey)
            UserDefaults.standard.synchronize() // imporant cause we might quit the app next
        }

        if !attachments.isEmpty { // the text-only report lists the files sent with it
            appendComments("\n\n- Attachments -\n\n" + attachments.map { "\t\($0.name) \(ILReportWindow.byteSize($0.data.count))\n" }.joined())
        }

        statusText = ""
        setControlsEnabled(true)
        stopProgress()
        let prompt = commentsStorage.string as NSString
        selectComments(NSRange(location: 0, length: prompt.rangeOfCharacter(from: .newlines).location)) // the prompt, for replacement

        let autoSubmit = UserDefaults.standard.bool(forKey: ILReportWindow.autoSubmitKey)
        #if os(macOS)
        remember.state = autoSubmit ? .on : .off
        #endif
        if autoSubmit && mode != .bug { // send the report, showing them that we're doing it, they can cancel and add comments
            DispatchQueue.main.async { [weak self] in
                self?.onSend(nil)
            }
        }
    }

    func appendComments(_ text: String) {
        commentsStorage.append(NSAttributedString(string: text, attributes: ILReportWindow.commentsAttributes))
    }

    // MARK: - Sending

    func sendReport() {
        guard let urlString = Bundle.main.object(forInfoDictionaryKey: ILReportWindow.submitURLKey) as? String,
              let url = URL(string: urlString) else {
            NSLog("%@ %@ must be set to send a report!", String(describing: type(of: self)), ILReportWindow.submitURLKey)
            dismissReport() // developer error, immediate close
            return
        }

        switch url.scheme {
        case "https": // post the report immediately
            postReport(to: url)
        case "http": // *just* http, ask the user for permission to send in the clear
            confirmInsecureSend { [weak self] confirmed in
                if confirmed {
                    self?.postReport(to: url)
                }
                else {
                    self?.dismissReport() // this is a user cancel, immediate close
                }
            }
        default:
            NSLog("%@ unkown scheme: %@ comments:\n\n%@", String(describing: type(of: self)), url.absoluteString, commentsStorage.string)
            #if os(macOS)
            NSSound.beep()
            #endif
            dismissReport() // invalid scheme in config, developer error, immediate close
        }
    }

    /// a from: line with the name and email the user provided, if any, to start the report
    var reporterLine: String {
        let name = nameText.trimmingCharacters(in: .whitespacesAndNewlines)
        let email = emailText.trimmingCharacters(in: .whitespacesAndNewlines)
        switch (name.isEmpty, email.isEmpty) {
        case (true, true): return ""
        case (false, true): return "from: \(name)\n\n"
        case (true, false): return "from: <\(email)>\n\n"
        case (false, false): return "from: \(name) <\(email)>\n\n"
        }
    }

    /// the report as it's sent, for the packager
    var report: ILReport {
        let info = Bundle.main.infoDictionary ?? [:]
        let shortVersion = info["CFBundleShortVersionString"] as? String ?? ""
        let build = info[kCFBundleVersionKey as String] as? String ?? ""
        let comments = commentsStorage.string
        let firstLine = comments.prefix { !$0.isNewline }.trimmingCharacters(in: .whitespaces)
        let name = nameText.trimmingCharacters(in: .whitespacesAndNewlines)
        let email = emailText.trimmingCharacters(in: .whitespacesAndNewlines)
        return ILReport(
            mode: mode, title: headlineText,
            summary: firstLine.isEmpty || firstLine == ILReportWindow.localized(Strings.comments) ? nil : firstLine,
            signature: reportSignature, reporterName: name.isEmpty ? nil : name, reporterEmail: email.isEmpty ? nil : email,
            text: reporterLine + comments, attachments: attachments,
            appName: info[kCFBundleNameKey as String] as? String ?? "", bundleIdentifier: Bundle.main.bundleIdentifier ?? "",
            appVersion: build.isEmpty || build == shortVersion ? shortVersion : "\(shortVersion) (\(build))",
            reporterVersion: ILReportWindow.reportWindowVersion,
            osVersion: ProcessInfo.processInfo.operatingSystemVersionString, date: Date())
    }

    /// each attachment as an `attachment` file, when there's no packager
    static func attachmentParts(_ report: ILReport) -> [ILReportPart] {
        report.attachments.map { ILReportPart(field: "attachment", filename: $0.name, contentType: $0.contentType, data: $0.data) }
    }

    /// post the report as multipart/form-data: the text-only report as `comments`, then the packager's files, or the attachments
    func postReport(to url: URL) {
        let report = self.report
        // the packager's parts and comments, or if there's none or it fails, the attachments and the text-only report
        var files = ILReportWindow.attachmentParts(report)
        var comments = report.text
        if let packager = ILReportWindow.packager {
            do {
                files = try packager.parts(for: report)
                comments = packager.comments(for: report)
            }
            catch {
                NSLog("%@ %@ couldn't package the report, sending the attachments: %@", String(describing: type(of: self)),
                      String(describing: type(of: packager)), String(describing: error))
            }
        }
        let parts = [ILReportPart(field: "comments", filename: nil, contentType: "text/plain; charset=utf-8", data: Data(comments.utf8))]
            + files
        let boundary = "ReportWindow-" + UUID().uuidString
        let body = ILReportPart.multipartBody(parts, boundary: boundary)
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringCacheData, timeoutInterval: 60)
        request.httpMethod = "POST"
        request.httpShouldHandleCookies = false
        request.addValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        receivedBytes = 0

        let session = URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
        session.uploadTask(with: request, from: body).resume()
        session.finishTasksAndInvalidate() // releases the session's delegate when the upload is done
    }

    /// trash the latest system crash report, then restart the app after an error or exception, or close
    func closeAfterReportComplete() {
        if let lastCrashReport = ILReportWindow.latestSystemCrashReport() {
            do {
                try FileManager.default.trashItem(at: URL(fileURLWithPath: lastCrashReport), resultingItemURL: nil)
            }
            catch {
                NSLog("%@ error %@ moving %@ to trash", String(describing: type(of: self)), error.localizedDescription, lastCrashReport)
            }
        }

        if mode == .error || mode == .exception {
            if UserDefaults.standard.bool(forKey: ILReportWindow.autoSubmitKey) { // count down to the restart, the user can skip it
                autoRestartSeconds = Bundle.main.object(forInfoDictionaryKey: ILReportWindow.autoRestartSecondsKey) as? Int ?? 60
                autoRestartTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                    self?.autoRestartTick()
                }
                setControlsEnabled(true) // enabled so the user can skip the timer
            }
            else { // the user hit restart
                ILReportWindow.restartOrExit()
            }
        }
        else {
            dismissReport() // just close in the case of a crash or bug report
        }
    }

    private func autoRestartTick() {
        autoRestartSeconds -= 1
        if autoRestartSeconds <= 0 {
            autoRestartTimer?.invalidate()
            autoRestartTimer = nil
            ILReportWindow.restartOrExit()
        }
        else {
            statusText = "\(ILReportWindow.localized(Strings.restartIn)) \(autoRestartSeconds) \(ILReportWindow.localized(Strings.seconds))"
        }
    }

    /// restart the Mac app, a debug build or an iOS app exits, an iOS app can't relaunch itself
    static func restartOrExit() {
        #if DEBUG || !os(macOS)
        exit(-1)
        #else
        restartApp()
        #endif
    }

    /// the report is done, take it off screen
    func dismissReport() {
        autoRestartTimer?.invalidate()
        autoRestartTimer = nil
        closeReport()
        ILReportWindow.presented.remove(self)
    }

    // MARK: - Actions

    @IBAction public func onCancel(_ sender: Any?) {
        #if os(macOS)
        rememberAutoSubmit()
        #endif
        setControlsEnabled(true)
        statusText = ""
        stopProgress()
        dismissReport() // user canceled or ignored, immediate close
    }

    @IBAction public func onSend(_ sender: Any?) {
        #if os(macOS)
        rememberAutoSubmit()
        #endif

        // keep the name and email the user provided
        let defaults = UserDefaults.standard
        if nameText != defaults.string(forKey: ILReportWindow.userFullNameKey) {
            defaults.set(nameText, forKey: ILReportWindow.userFullNameKey)
        }
        if emailText != defaults.string(forKey: ILReportWindow.userEmailKey) {
            defaults.set(emailText, forKey: ILReportWindow.userEmailKey)
        }

        if autoRestartTimer != nil { // the report was sent and the restart is counting down, skip to the end
            autoRestartSeconds = 1
            autoRestartTick()
        }
        else { // send it
            startProgress()
            setControlsEnabled(false)
            sendReport()
        }
    }

    // MARK: - URLSessionTaskDelegate

    public func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                           newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard response.statusCode == 302, let url = request.url else {
            completionHandler(request)
            return
        }
        NSLog("%@ error submitting a report: %li redirect: %@", String(describing: type(of: self)), response.statusCode, url.absoluteString)
        DispatchQueue.main.async { // show the page to the user
            #if os(macOS)
            NSWorkspace.shared.open(url)
            #elseif os(iOS)
            UIApplication.shared.open(url)
            #endif
        }
        completionHandler(nil)
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                           totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        DispatchQueue.main.async { [weak self] in
            self?.statusText = "\(ILReportWindow.byteSize(Int(totalBytesSent)))/\(ILReportWindow.byteSize(Int(totalBytesExpectedToSend))) ↑"
        }
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        DispatchQueue.main.async { [weak self] in // the session's delegate queue is in the background
            guard let self else { return }
            if let response = task.response as? HTTPURLResponse, response.statusCode == 200, error == nil {
                statusText = "✓"
                closeAfterReportComplete()
                return
            }
            stopProgress()
            setControlsEnabled(true)
            if let response = task.response as? HTTPURLResponse {
                statusText = "\(response.statusCode) ❌"
            }
            else {
                statusText = "❌"
                if let error {
                    appendComments("\n\n- Error -\n\n" + ILReportWindow.errorReport(error as NSError))
                }
            }
            UserDefaults.standard.set(false, forKey: ILReportWindow.autoSubmitKey) // disable auto-submit
        }
    }

    // MARK: - URLSessionDataDelegate

    public func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            receivedBytes += data.count
            statusText = "\(ILReportWindow.byteSize(receivedBytes)) ↓"
        }
    }
}

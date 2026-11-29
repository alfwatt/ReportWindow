/* Copyright © 2014-2026, Alf Watt (alf@istumbler.net) Avaliale under MIT Style license in README.md */
import Foundation

/// a file sent with a report, e.g. the system log, a crash report or the app's defaults, listed in the report's text
public struct ILReportAttachment: Sendable {
    /// the file's name, made safe to post: letters, digits, `.`, `-` and `_`
    public let name: String
    public let contentType: String
    public let data: Data

    public init(name: String, contentType: String, data: Data) {
        self.name = ILReportAttachment.safeName(name)
        self.contentType = contentType
        self.data = data
    }

    /// the name with any character the report server refuses replaced by `_`, and never `.` or `..`
    public static func safeName(_ name: String) -> String {
        let safe = String(name.map { ($0.isASCII && ($0.isLetter || $0.isNumber)) || "._-".contains($0) ? $0 : "_" })
        return safe.isEmpty || safe.allSatisfy({ $0 == "." }) ? "attachment" : safe
    }
}

/// one part of the multipart/form-data post, a field, or a file when it has a filename
public struct ILReportPart: Sendable {
    /// the form field's name, e.g. `comments` or `attachment`
    public let field: String
    /// the file's path relative to the report, e.g. `system.log` or `<uuid>/<hash>.log`, made of safe names
    public let filename: String?
    /// the file's own name, when its path doesn't give it, e.g. `system.log` for `<folder>/<hash>.log`, posted as the
    /// part's `Content-Description`, which the report server names it by in its mail
    public let name: String?
    public let contentType: String
    public let data: Data

    public init(field: String, filename: String?, name: String? = nil, contentType: String, data: Data) {
        self.field = field
        self.filename = filename
        self.name = name
        self.contentType = contentType
        self.data = data
    }

    /// the parts as a multipart/form-data body, separated by the `boundary`
    public static func multipartBody(_ parts: [ILReportPart], boundary: String) -> Data {
        var body = Data()
        for part in parts {
            var header = "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(quoted(part.field))\""
            if let filename = part.filename {
                header += "; filename=\"\(quoted(filename))\""
            }
            if let name = part.name {
                header += "\r\nContent-Description: \(quoted(name))"
            }
            header += "\r\nContent-Type: \(part.contentType)\r\n\r\n"
            body.append(Data(header.utf8))
            body.append(part.data)
            body.append(Data("\r\n".utf8))
        }
        body.append(Data("--\(boundary)--\r\n".utf8))
        return body
    }

    /// a header parameter's value, with quotes and line breaks percent encoded as browsers do
    static func quoted(_ value: String) -> String {
        value.replacingOccurrences(of: "\"", with: "%22").replacingOccurrences(of: "\r", with: "%0D").replacingOccurrences(of: "\n", with: "%0A")
    }
}

/// the report as it's sent, for an `ILReportPackager` to package
public struct ILReport: Sendable {
    public let mode: ILReportWindow.Mode
    /// the report window's headline, e.g. "iStumbler crashed"
    public let title: String
    /// the first line of the comments, unless it's still the prompt
    public let summary: String?
    /// the crash, exception or error signature, nil for a bug report
    public let signature: String?
    public let reporterName: String?
    public let reporterEmail: String?
    /// the text-only report, the from: line then the comments, which list the attachments
    public let text: String
    public let attachments: [ILReportAttachment]
    public let appName: String
    public let bundleIdentifier: String
    /// the app's short version and build, e.g. "1.2 (345)"
    public let appVersion: String
    /// ReportWindow's version
    public let reporterVersion: String
    public let osVersion: String
    public let date: Date

    public init(mode: ILReportWindow.Mode, title: String, summary: String?, signature: String?, reporterName: String?,
                reporterEmail: String?, text: String, attachments: [ILReportAttachment], appName: String, bundleIdentifier: String,
                appVersion: String, reporterVersion: String, osVersion: String, date: Date) {
        self.mode = mode
        self.title = title
        self.summary = summary
        self.signature = signature
        self.reporterName = reporterName
        self.reporterEmail = reporterEmail
        self.text = text
        self.attachments = attachments
        self.appName = appName
        self.bundleIdentifier = bundleIdentifier
        self.appVersion = appVersion
        self.reporterVersion = reporterVersion
        self.osVersion = osVersion
        self.date = date
    }
}

/// packages the report's attachments for the post, e.g. in an archive or a format of its own, set `ILReportWindow.packager` to use one
public protocol ILReportPackager {
    /// the file parts to post after the report's `comments`, in place of the attachments
    func parts(for report: ILReport) throws -> [ILReportPart]

    /// the `comments` to post with the packaged parts, which the report server saves and mails, e.g. a summary when the
    /// whole report is in the parts, by default the text-only report. Keep its `from:` line first, the server replies to it
    func comments(for report: ILReport) -> String
}

extension ILReportPackager {
    public func comments(for report: ILReport) -> String {
        report.text
    }
}

extension ILReportWindow.Mode: CustomStringConvertible {
    public var description: String {
        switch self {
        case .crash: "crash"
        case .error: "error"
        case .exception: "exception"
        case .bug: "bug"
        }
    }
}

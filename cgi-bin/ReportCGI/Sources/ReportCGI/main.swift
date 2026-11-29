/* Copyright © 2014-2026, Alf Watt (alf@istumbler.net) Avaliale under MIT Style license in README.md */
import Foundation

/// accepts the reports ReportWindow posts: multipart/form-data with a comments field and attached files, the comments as
/// percent encoded text/plain from earlier versions, or a form with a comments field, saves each to REPORTS_DIR as <serial>.log
/// and its files under REPORTS_DIR/<serial>/, mails the comments to REPORT_EMAIL if set, and answers 200 with the serial,
/// an error redirects to REPORT_ERROR_PAGE if set, which ReportWindow opens in the browser, or answers with its status

let environment = ProcessInfo.processInfo.environment
let reportsDirectory = environment["REPORTS_DIR"] ?? "/var/log/crashes"
let reportEmail = environment["REPORT_EMAIL"].flatMap { $0.isEmpty ? nil : $0 }
let reportSubject = environment["REPORT_SUBJECT"] ?? "Trouble Report: "
let errorPage = environment["REPORT_ERROR_PAGE"].flatMap { $0.isEmpty ? nil : $0 }
let sendmailPath = environment["SENDMAIL"] ?? "/usr/sbin/sendmail"
let maximumLength = 1_000_000 // about a meg is a reasonable limit for the text
let maximumMultipartLength = 20_000_000 // with the system log, a crash report and the defaults attached

struct ReportError: Error {
    let status: Int
    let reason: String
    let message: String

    static func badRequest(_ message: String) -> ReportError {
        ReportError(status: 400, reason: "Bad Request", message: message)
    }
}

/// a file posted with the report, saved at its path under the report's folder
struct Attachment {
    let path: String
    let data: Data
}

/// the report's comments and the files posted with it
struct Report {
    let comments: String
    let attachments: [Attachment]
}

func respond(status: Int, reason: String, body: String, location: String? = nil) {
    var response = "Status: \(status) \(reason)\r\nContent-Type: text/plain; charset=utf-8\r\n"
    if let location {
        response += "Location: \(location)\r\n"
    }
    response += "\r\n\(body)\n"
    FileHandle.standardOutput.write(Data(response.utf8))
}

func log(_ message: String) {
    FileHandle.standardError.write(Data("report-cgi: \(message)\n".utf8)) // to the web server's error log
}

/// a serial unique to the report, the time it arrived in UTC then random hex
func makeSerial(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(identifier: "UTC")
    formatter.dateFormat = "yyyyMMdd-HHmmss'Z'"
    return formatter.string(from: date) + "-" + String(format: "%06x", UInt32.random(in: 0...0xFFFFFF))
}

/// a field from a form, where + is a space
func formField(_ name: String, in body: String) -> String? {
    for pair in body.split(separator: "&") {
        let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
        if parts.count == 2, parts[0] == name {
            return String(parts[1]).replacingOccurrences(of: "+", with: " ").removingPercentEncoding
        }
    }
    return nil
}

/// the boundary parameter of a multipart content type, without quotes
func multipartBoundary(_ contentType: String) -> String? {
    for parameter in contentType.split(separator: ";").dropFirst() {
        let parameter = parameter.trimmingCharacters(in: .whitespaces)
        guard parameter.lowercased().hasPrefix("boundary=") else { continue }
        var boundary = String(parameter.dropFirst("boundary=".count))
        if boundary.count >= 2, boundary.hasPrefix("\""), boundary.hasSuffix("\"") {
            boundary = String(boundary.dropFirst().dropLast())
        }
        return boundary.isEmpty ? nil : boundary
    }
    return nil
}

/// a parameter's value in a part's Content-Disposition header, e.g. its name or filename
func dispositionParameter(_ key: String, in headers: String) -> String? {
    for line in headers.components(separatedBy: "\r\n") where line.lowercased().hasPrefix("content-disposition:") {
        for parameter in line.split(separator: ";").dropFirst() {
            let pair = parameter.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard pair.count == 2, pair[0].lowercased() == key else { continue }
            let value = pair[1]
            return value.count >= 2 && value.hasPrefix("\"") && value.hasSuffix("\"") ? String(value.dropFirst().dropLast()) : value
        }
    }
    return nil
}

/// true if the path is relative and made of names of letters, digits, `.`, `-` and `_`, other than `.` and `..`,
/// so the file is saved inside the report's folder
func isSafePath(_ path: String) -> Bool {
    let names = path.split(separator: "/", omittingEmptySubsequences: false)
    guard path.utf8.count <= 255, !names.isEmpty, names.count <= 8 else { return false }
    return names.allSatisfy { name in
        !name.isEmpty && name != "." && name != ".." && name.allSatisfy { ($0.isASCII && ($0.isLetter || $0.isNumber)) || "._-".contains($0) }
    }
}

/// the comments field and files of a multipart/form-data body
func readMultipart(_ body: Data, boundary: String) throws -> Report {
    let delimiter = Data("\r\n--\(boundary)".utf8)
    let headersEnd = Data("\r\n\r\n".utf8)
    let lineEnd = Data("\r\n".utf8)
    let finalDash = Data("--".utf8)
    var comments: String?
    var attachments: [Attachment] = []
    var paths = Set<String>()

    // the body starts with the first boundary, each part ends at the next, the last is followed by --
    let bytes = lineEnd + body
    guard var cursor = bytes.range(of: delimiter)?.upperBound else {
        throw ReportError.badRequest("the report has no parts")
    }
    while !bytes[cursor...].starts(with: finalDash) {
        guard bytes[cursor...].starts(with: lineEnd),
              let headersRange = bytes.range(of: headersEnd, in: (cursor + lineEnd.count)..<bytes.endIndex),
              let next = bytes.range(of: delimiter, in: headersRange.upperBound..<bytes.endIndex) else {
            throw ReportError.badRequest("the report's parts are incomplete")
        }
        let headers = String(decoding: bytes[(cursor + lineEnd.count)..<headersRange.lowerBound], as: UTF8.self)
        let content = Data(bytes[headersRange.upperBound..<next.lowerBound])
        cursor = next.upperBound

        if let path = dispositionParameter("filename", in: headers) {
            guard isSafePath(path) else {
                throw ReportError.badRequest("the attachment \(path) isn't a safe path")
            }
            guard paths.insert(path).inserted else {
                throw ReportError.badRequest("the attachment \(path) is posted twice")
            }
            attachments.append(Attachment(path: path, data: content))
        }
        else if dispositionParameter("name", in: headers) == "comments" {
            comments = String(decoding: content, as: UTF8.self)
        }
    }
    guard let comments else {
        throw ReportError.badRequest("the report has no comments")
    }
    return Report(comments: comments, attachments: attachments)
}

/// the report's text and files from the request
func readReport() throws -> Report {
    guard environment["REQUEST_METHOD"] == "POST" else {
        throw ReportError(status: 405, reason: "Method Not Allowed", message: "reports are posted")
    }
    let contentType = environment["CONTENT_TYPE"] ?? ""
    let isMultipart = contentType.lowercased().hasPrefix("multipart/form-data")
    let limit = isMultipart ? maximumMultipartLength : maximumLength
    let length = Int(environment["CONTENT_LENGTH"] ?? "") ?? 0
    guard length > 0 else {
        throw ReportError.badRequest("the report is empty")
    }
    guard length <= limit else {
        throw ReportError(status: 413, reason: "Content Too Large", message: "the report is \(length) bytes, more than \(limit)")
    }
    var body = Data()
    while body.count < length, let chunk = try FileHandle.standardInput.read(upToCount: length - body.count), !chunk.isEmpty {
        body.append(chunk)
    }

    if isMultipart { // ReportWindow's comments, not encoded, and its attachments
        guard let boundary = multipartBoundary(contentType) else {
            throw ReportError.badRequest("the report has no boundary")
        }
        return try readMultipart(body, boundary: boundary)
    }

    // a form's comments field, where + is a space, otherwise ReportWindow percent encodes the whole body, where + is a plus
    let text = String(decoding: body, as: UTF8.self)
    if contentType.hasPrefix("application/x-www-form-urlencoded") {
        guard let comments = formField("comments", in: text) else {
            throw ReportError.badRequest("the form has no comments")
        }
        return Report(comments: comments, attachments: [])
    }
    return Report(comments: text.removingPercentEncoding ?? text, attachments: [])
}

/// saves the attachments in the report's folder, each at its path, which `readMultipart` checked is inside it
func saveAttachments(_ attachments: [Attachment], serial: String) throws {
    let folder = URL(fileURLWithPath: reportsDirectory).appendingPathComponent(serial, isDirectory: true)
    for attachment in attachments {
        let url = folder.appendingPathComponent(attachment.path)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try attachment.data.write(to: url, options: .withoutOverwriting)
        }
        catch {
            log("can't save \(url.path): \(error)")
            throw ReportError(status: 500, reason: "Internal Server Error", message: "could not save the attachments of report \(serial)")
        }
    }
}

/// the email on the report's first line, which ReportWindow adds as from: Name <email> when the user gives one
func replyAddress(_ report: String) -> String? {
    let line = String(report.prefix { $0 != "\n" && $0 != "\r\n" })
    guard let pattern = try? Regex(#"from: [^\r\n]*<([^\s<>@]+@[^\s<>@]+)>"#),
          let match = try? pattern.wholeMatch(in: line) else { return nil }
    return match.output[1].substring.map(String.init)
}

/// the names a packager gives the files it posts by their hashes, e.g. `<uuid>/<hash>.plist` is `<bundle-id>.plist`,
/// from the `links` of each `<uuid>.lit` file posted with them
func attachmentNames(_ attachments: [Attachment]) -> [String: String] {
    var names: [String: String] = [:]
    for issue in attachments where issue.path.hasSuffix(".lit") {
        let folder = String(issue.path.dropLast(".lit".count))
        for line in String(decoding: issue.data, as: UTF8.self).split(separator: "\n") {
            guard let change = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let links = change["links"] as? [[String: Any]] else { continue }
            for link in links {
                if let file = link["file"] as? String, let name = link["name"] as? String {
                    names["\(folder)/\(file)"] = name
                }
            }
        }
    }
    return names
}

/// the attachment's file name in the mail, made of safe characters, as it's in a header
func mailFileName(_ path: String, names: [String: String]) -> String {
    let name = names[path] ?? String(path.split(separator: "/").last ?? "attachment")
    let safe = String(name.map { ($0.isASCII && ($0.isLetter || $0.isNumber)) || "._- ".contains($0) ? $0 : "_" })
    return safe.isEmpty ? "attachment" : safe
}

/// the attachment's content type, from its extension, not the one it was posted with, which goes in the mail's headers
func mailContentType(_ name: String) -> String {
    switch (name as NSString).pathExtension.lowercased() {
    case "log", "txt", "crash", "ips", "diag", "spin", "hang": "text/plain; charset=utf-8"
    case "plist": "application/x-plist"
    case "json", "lit": "application/json"
    case "zip": "application/zip"
    default: "application/octet-stream"
    }
}

/// a multipart/mixed mail body: the message, then each attachment, base64 encoded, the attachments after the first
/// `maximumMailAttachments` bytes are left out and listed at the end of the message
let maximumMailAttachments = 10_000_000

func mailBody(_ message: String, attachments: [Attachment], boundary: String) -> String {
    let names = attachmentNames(attachments)
    var attached: [Attachment] = []
    var omitted: [Attachment] = []
    var total = 0
    for attachment in attachments {
        total += attachment.data.count
        if total <= maximumMailAttachments { attached.append(attachment) } else { omitted.append(attachment) }
    }
    let note = omitted.isEmpty ? "" : "\n- Too Large To Mail -\n\n" + omitted.map { "\t\($0.path) \($0.data.count)\n" }.joined()
    var body = "--\(boundary)\nContent-Type: text/plain; charset=utf-8\nContent-Transfer-Encoding: 8bit\n\n\(message)\(note)\n"
    for attachment in attached {
        let name = mailFileName(attachment.path, names: names)
        body += "--\(boundary)\nContent-Type: \(mailContentType(name)); name=\"\(name)\"\n"
            + "Content-Disposition: attachment; filename=\"\(name)\"\nContent-Transfer-Encoding: base64\n\n"
            + attachment.data.base64EncodedString(options: [.lineLength76Characters, .endLineWithLineFeed]) + "\n"
    }
    return body + "--\(boundary)--\n"
}

func sendMail(_ message: String, attachments: [Attachment], serial: String, to address: String, replyTo: String?) throws {
    let sendmail = Process()
    sendmail.executableURL = URL(fileURLWithPath: sendmailPath)
    sendmail.arguments = ["-t", "-i"]
    let input = Pipe()
    sendmail.standardInput = input
    do {
        try sendmail.run()
        let headers = "To: \(address)\nFrom: \(address)\n" + (replyTo.map { "Reply-To: \($0)\n" } ?? "")
            + "Subject: \(reportSubject)\(serial)\nMIME-Version: 1.0\n"
        let mail: String
        if attachments.isEmpty {
            mail = headers + "Content-Type: text/plain; charset=utf-8\nContent-Transfer-Encoding: 8bit\n\n\(message)\n"
        }
        else { // a random boundary, which base64 can't contain, it has no -
            let boundary = "ReportCGI-\(UUID().uuidString)"
            mail = headers + "Content-Type: multipart/mixed; boundary=\"\(boundary)\"\n\n"
                + mailBody(message, attachments: attachments, boundary: boundary)
        }
        input.fileHandleForWriting.write(Data(mail.utf8))
        try input.fileHandleForWriting.close()
        sendmail.waitUntilExit()
    }
    catch {
        log("\(sendmailPath): \(error)")
    }
    guard sendmail.terminationReason == .exit, sendmail.terminationStatus == 0 else {
        throw ReportError(status: 500, reason: "Internal Server Error", message: "could not send mail to \(address) for case number \(serial)")
    }
}

let received = Date()
let serial = makeSerial(received)
do {
    let posted = try readReport()
    let report = posted.comments
    let attachmentLines = posted.attachments.map { "attachment: \(serial)/\($0.path) \($0.data.count)\n" }.joined()
    let message = "report: \(serial)\ndate: \(ISO8601DateFormatter().string(from: received))\n"
        + "remote: \(environment["REMOTE_ADDR"] ?? "")\nagent: \(environment["HTTP_USER_AGENT"] ?? "")\n\(attachmentLines)\n\(report)\n"

    // first save the report, before anything else can go wrong
    let reportURL = URL(fileURLWithPath: reportsDirectory).appendingPathComponent("\(serial).log")
    do {
        try Data(message.utf8).write(to: reportURL, options: .withoutOverwriting)
    }
    catch {
        log("can't save \(reportURL.path): \(error)")
        throw ReportError(status: 500, reason: "Internal Server Error", message: "could not save report \(serial)")
    }
    log("report: \(serial) size: \(report.utf8.count) saved: \(reportURL.path)")
    if !posted.attachments.isEmpty {
        try saveAttachments(posted.attachments, serial: serial)
        log("report: \(serial) attachments: \(posted.attachments.count)")
    }

    if let reportEmail {
        try sendMail(message, attachments: posted.attachments, serial: serial, to: reportEmail, replyTo: replyAddress(report))
    }
    respond(status: 200, reason: "OK", body: serial)
}
catch let error as ReportError {
    log("\(serial) \(error.status): \(error.message)")
    if let errorPage {
        let query = error.message.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        respond(status: 302, reason: "Found", body: error.message, location: "\(errorPage)?\(query)")
    }
    else {
        respond(status: error.status, reason: error.reason, body: error.message)
    }
}
catch {
    log("\(serial) \(error)")
    respond(status: 500, reason: "Internal Server Error", body: "could not read report \(serial)")
}

/* Copyright © 2014-2026, Alf Watt (alf@istumbler.net) Avaliale under MIT Style license in README.md */
import Foundation

/// accepts the reports ReportWindow posts: the comments as percent encoded text/plain, or a form with a comments field,
/// saves each to REPORTS_DIR as <serial>.log, mails it to REPORT_EMAIL if set, and answers 200 with the serial,
/// an error redirects to REPORT_ERROR_PAGE if set, which ReportWindow opens in the browser, or answers with its status

let environment = ProcessInfo.processInfo.environment
let reportsDirectory = environment["REPORTS_DIR"] ?? "/var/log/crashes"
let reportEmail = environment["REPORT_EMAIL"].flatMap { $0.isEmpty ? nil : $0 }
let reportSubject = environment["REPORT_SUBJECT"] ?? "Trouble Report: "
let errorPage = environment["REPORT_ERROR_PAGE"].flatMap { $0.isEmpty ? nil : $0 }
let sendmailPath = environment["SENDMAIL"] ?? "/usr/sbin/sendmail"
let maximumLength = 1_000_000 // about a meg is a reasonable limit

struct ReportError: Error {
    let status: Int
    let reason: String
    let message: String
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

/// the report's text from the request
func readReport() throws -> String {
    guard environment["REQUEST_METHOD"] == "POST" else {
        throw ReportError(status: 405, reason: "Method Not Allowed", message: "reports are posted")
    }
    let length = Int(environment["CONTENT_LENGTH"] ?? "") ?? 0
    guard length > 0 else {
        throw ReportError(status: 400, reason: "Bad Request", message: "the report is empty")
    }
    guard length <= maximumLength else {
        throw ReportError(status: 413, reason: "Content Too Large", message: "the report is \(length) bytes, more than \(maximumLength)")
    }
    var body = Data()
    while body.count < length, let chunk = try FileHandle.standardInput.read(upToCount: length - body.count), !chunk.isEmpty {
        body.append(chunk)
    }
    let text = String(decoding: body, as: UTF8.self)

    // a form's comments field, where + is a space, otherwise ReportWindow percent encodes the whole body, where + is a plus
    if environment["CONTENT_TYPE"]?.hasPrefix("application/x-www-form-urlencoded") == true {
        guard let comments = formField("comments", in: text) else {
            throw ReportError(status: 400, reason: "Bad Request", message: "the form has no comments")
        }
        return comments
    }
    return text.removingPercentEncoding ?? text
}

/// the email on the report's first line, which ReportWindow adds as from: Name <email> when the user gives one
func replyAddress(_ report: String) -> String? {
    let line = String(report.prefix { $0 != "\n" && $0 != "\r\n" })
    guard let pattern = try? Regex(#"from: [^\r\n]*<([^\s<>@]+@[^\s<>@]+)>"#),
          let match = try? pattern.wholeMatch(in: line) else { return nil }
    return match.output[1].substring.map(String.init)
}

func sendMail(_ message: String, serial: String, to address: String, replyTo: String?) throws {
    let sendmail = Process()
    sendmail.executableURL = URL(fileURLWithPath: sendmailPath)
    sendmail.arguments = ["-t", "-i"]
    let input = Pipe()
    sendmail.standardInput = input
    do {
        try sendmail.run()
        let mail = "To: \(address)\nFrom: \(address)\n" + (replyTo.map { "Reply-To: \($0)\n" } ?? "")
            + "Subject: \(reportSubject)\(serial)\nMIME-Version: 1.0\n"
            + "Content-Type: text/plain; charset=utf-8\nContent-Transfer-Encoding: 8bit\n\n\(message)\n"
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
    let report = try readReport()
    let message = "report: \(serial)\ndate: \(ISO8601DateFormatter().string(from: received))\n"
        + "remote: \(environment["REMOTE_ADDR"] ?? "")\nagent: \(environment["HTTP_USER_AGENT"] ?? "")\n\n\(report)\n"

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

    if let reportEmail {
        try sendMail(message, serial: serial, to: reportEmail, replyTo: replyAddress(report))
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

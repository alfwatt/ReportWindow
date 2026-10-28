#!/usr/bin/env python3
# Copyright © 2014-2026, Alf Watt (alf@istumbler.net) Avaliale under MIT Style license in README.md
#
# accepts the reports ReportWindow posts: the comments as percent encoded text/plain, or a form with a comments field,
# saves each to REPORTS_DIR as <serial>.log, mails it to REPORT_EMAIL if set, and answers 200 with the serial,
# an error redirects to REPORT_ERROR_PAGE if set, which ReportWindow opens in the browser, or answers with its status

import os
import re
import secrets
import subprocess
import sys
from datetime import datetime, timezone
from urllib.parse import parse_qs, quote, unquote

reports_dir = os.environ.get("REPORTS_DIR", "/var/log/crashes")
report_email = os.environ.get("REPORT_EMAIL")
report_subject = os.environ.get("REPORT_SUBJECT", "Trouble Report: ")
error_page = os.environ.get("REPORT_ERROR_PAGE")
sendmail = os.environ.get("SENDMAIL", "/usr/sbin/sendmail")
maximum_length = 1000000  # about a meg is a reasonable limit


class ReportError(Exception):
    def __init__(self, status, reason, message):
        super().__init__(message)
        self.status, self.reason, self.message = status, reason, message


def respond(status, reason, body, location=None):
    response = f"Status: {status} {reason}\r\nContent-Type: text/plain; charset=utf-8\r\n"
    if location:
        response += f"Location: {location}\r\n"
    sys.stdout.buffer.write((response + f"\r\n{body}\n").encode())


def log(message):
    print(f"crash.py: {message}", file=sys.stderr)  # to the web server's error log


def read_report():
    if os.environ.get("REQUEST_METHOD") != "POST":
        raise ReportError(405, "Method Not Allowed", "reports are posted")
    try:
        length = int(os.environ.get("CONTENT_LENGTH") or 0)
    except ValueError:
        length = 0
    if length <= 0:
        raise ReportError(400, "Bad Request", "the report is empty")
    if length > maximum_length:
        raise ReportError(413, "Content Too Large", f"the report is {length} bytes, more than {maximum_length}")
    text = sys.stdin.buffer.read(length).decode("utf-8", "replace")

    # a form's comments field, where + is a space, otherwise ReportWindow percent encodes the whole body, where + is a plus
    if os.environ.get("CONTENT_TYPE", "").startswith("application/x-www-form-urlencoded"):
        comments = parse_qs(text).get("comments")
        if not comments:
            raise ReportError(400, "Bad Request", "the form has no comments")
        return comments[0]
    return unquote(text)


def reply_address(report):
    """the email on the report's first line, which ReportWindow adds as from: Name <email> when the user gives one"""
    match = re.fullmatch(r"from: [^\r\n]*<([^\s<>@]+@[^\s<>@]+)>", report.split("\n", 1)[0])
    return match.group(1) if match else None


def send_mail(message, serial, address, reply_to):
    reply_header = f"Reply-To: {reply_to}\n" if reply_to else ""
    mail = (f"To: {address}\nFrom: {address}\n{reply_header}Subject: {report_subject}{serial}\nMIME-Version: 1.0\n"
            f"Content-Type: text/plain; charset=utf-8\nContent-Transfer-Encoding: 8bit\n\n{message}\n")
    try:
        subprocess.run([sendmail, "-t", "-i"], input=mail.encode(), check=True)
    except (OSError, subprocess.CalledProcessError) as error:
        log(f"{sendmail}: {error}")
        raise ReportError(500, "Internal Server Error", f"could not send mail to {address} for case number {serial}")


def main():
    received = datetime.now(timezone.utc)
    serial = received.strftime("%Y%m%d-%H%M%SZ") + "-" + secrets.token_hex(3)  # the time it arrived in UTC then random hex
    try:
        report = read_report()
        message = (f"report: {serial}\ndate: {received.isoformat(timespec='seconds')}\n"
                   f"remote: {os.environ.get('REMOTE_ADDR', '')}\nagent: {os.environ.get('HTTP_USER_AGENT', '')}\n\n{report}\n")

        # first save the report, before anything else can go wrong
        report_path = os.path.join(reports_dir, f"{serial}.log")
        try:
            with open(report_path, "x", encoding="utf-8") as file:
                file.write(message)
        except OSError as error:
            log(f"can't save {report_path}: {error}")
            raise ReportError(500, "Internal Server Error", f"could not save report {serial}")
        log(f"report: {serial} size: {len(report.encode())} saved: {report_path}")

        if report_email:
            send_mail(message, serial, report_email, reply_address(report))
        respond(200, "OK", serial)
    except ReportError as error:
        log(f"{serial} {error.status}: {error.message}")
        if error_page:
            respond(302, "Found", error.message, f"{error_page}?{quote(error.message)}")
        else:
            respond(error.status, error.reason, error.message)


if __name__ == "__main__":
    main()

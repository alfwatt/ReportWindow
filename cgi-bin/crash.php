<?php
// Copyright © 2014-2026, Alf Watt (alf@istumbler.net) Avaliale under MIT Style license in README.md
//
// accepts the reports ReportWindow posts: the comments as percent encoded text/plain, or a form with a comments field,
// saves each to REPORTS_DIR as <serial>.log, mails it to REPORT_EMAIL if set, and answers 200 with the serial,
// an error redirects to REPORT_ERROR_PAGE if set, which ReportWindow opens in the browser, or answers with its status

$reports_dir = getenv("REPORTS_DIR") ?: "/var/log/crashes";
$report_email = getenv("REPORT_EMAIL") ?: null;
$report_subject = getenv("REPORT_SUBJECT") ?: "Trouble Report: ";
$error_page = getenv("REPORT_ERROR_PAGE") ?: null;
$maximum_length = 1000000; // about a meg is a reasonable limit

// the time it arrived in UTC then random hex
$received = new DateTimeImmutable("now", new DateTimeZone("UTC"));
$serial = $received->format("Ymd-His\Z") . "-" . bin2hex(random_bytes(3));

function respond(int $status, string $body, ?string $location = null): void {
    http_response_code($status);
    header("Content-Type: text/plain; charset=utf-8");
    if ($location !== null) {
        header("Location: $location");
    }
    echo "$body\n";
}

function fail(int $status, string $message): void {
    global $serial, $error_page;
    error_log("crash.php: $serial $status: $message"); // to the web server's error log
    if ($error_page !== null) {
        respond(302, $message, "$error_page?" . rawurlencode($message));
    }
    else {
        respond($status, $message);
    }
}

function read_report(): ?string {
    global $maximum_length;
    if (($_SERVER["REQUEST_METHOD"] ?? "") !== "POST") {
        fail(405, "reports are posted");
        return null;
    }
    $length = (int)($_SERVER["CONTENT_LENGTH"] ?? 0);
    if ($length <= 0) {
        fail(400, "the report is empty");
        return null;
    }
    if ($length > $maximum_length) {
        fail(413, "the report is $length bytes, more than $maximum_length");
        return null;
    }

    // a form's comments field, where + is a space, otherwise ReportWindow percent encodes the whole body, where + is a plus
    if (str_starts_with($_SERVER["CONTENT_TYPE"] ?? "", "application/x-www-form-urlencoded")) {
        if (!isset($_POST["comments"])) {
            fail(400, "the form has no comments");
            return null;
        }
        return $_POST["comments"];
    }
    return rawurldecode(file_get_contents("php://input"));
}

$report = read_report();
if ($report === null) {
    return;
}
$message = "report: $serial\ndate: " . $received->format(DATE_ATOM)
    . "\nremote: " . ($_SERVER["REMOTE_ADDR"] ?? "") . "\nagent: " . ($_SERVER["HTTP_USER_AGENT"] ?? "") . "\n\n$report\n";

// first save the report, before anything else can go wrong
$report_path = "$reports_dir/$serial.log";
$file = @fopen($report_path, "x");
if ($file === false || fwrite($file, $message) === false) {
    error_log("crash.php: can't save $report_path");
    fail(500, "could not save report $serial");
    return;
}
fclose($file);
error_log("crash.php: report: $serial size: " . strlen($report) . " saved: $report_path");

if ($report_email !== null) {
    // the email on the report's first line, which ReportWindow adds as from: Name <email> when the user gives one
    $reply_to = "";
    if (preg_match('/^from: [^\r\n]*<([^\s<>@]+@[^\s<>@]+)>$/D', explode("\n", $report, 2)[0], $match)) {
        $reply_to = "Reply-To: $match[1]\r\n";
    }
    $headers = "From: $report_email\r\n{$reply_to}MIME-Version: 1.0\r\nContent-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: 8bit";
    if (!mail($report_email, $report_subject . $serial, $message, $headers)) {
        fail(500, "could not send mail to $report_email for case number $serial");
        return;
    }
}

respond(200, $serial);

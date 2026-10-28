# ReportWindow Servers

Four interchangeable ways to accept the reports ReportWindow posts to your app's `ILReportWindowSubmitURLKey`:

- `ReportCGI/`: a Swift CGI, builds on Linux and macOS
- `crash.py`: a Python 3 CGI, standard library only
- `crash.php`: a PHP script
- `crash.js`: a Node server, `PORT=8000 node crash.js`

## Protocol

ReportWindow posts the report as `text/plain`, the whole body percent encoded with URLQueryAllowed, so `+` is a plus.
If the user gave a name or email the report starts with a `from: Name <email>` line.
A form with a `comments` field (`application/x-www-form-urlencoded`) is accepted too. Each server:

1. saves the report to `REPORTS_DIR/<serial>.log`, with the date, remote address and user agent, the serial is the UTC time it arrived then random hex: `20261028-073154Z-302c70`
2. mails it to `REPORT_EMAIL`, if set, with a `Reply-To` of the email on the `from:` line
3. answers `200` with the serial

Errors answer `405` (not a POST), `400` (empty), `413` (over 1 MB) or `500` (can't save or mail). If `REPORT_ERROR_PAGE` is set
they redirect there instead, with the message as the query, and ReportWindow opens the page in the browser.

## Configuration

Environment variables, e.g. `SetEnv` in Apache:

| Variable | Default |
|---|---|
| `REPORTS_DIR` | `/var/log/crashes`, writable by the web server |
| `REPORT_EMAIL` | unset, no mail |
| `REPORT_SUBJECT` | `Trouble Report: ` then the serial |
| `REPORT_ERROR_PAGE` | unset, errors answer with their status |
| `SENDMAIL` | `/usr/sbin/sendmail` (PHP uses its `sendmail_path`) |
| `PORT`, `HOST` | `8000`, `127.0.0.1`, Node only |

## Swift CGI

    swift build -c release --package-path ReportCGI
    sudo install ReportCGI/.build/release/report-cgi /usr/lib/cgi-bin/report

Then in Apache, with `mod_cgi`:

    ScriptAlias /report /usr/lib/cgi-bin/report
    SetEnv REPORTS_DIR /var/log/crashes

The Linux binary links the Swift runtime, install the same toolchain on the server, or build with
`--static-swift-stdlib` to carry it in the binary.

## Testing

`test.sh` posts the same reports to all four and checks the answers and the saved reports, it needs python3, php and node:

    ./test.sh ReportCGI/.build/release/report-cgi

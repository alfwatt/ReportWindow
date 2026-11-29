# ReportWindow Servers

Four interchangeable ways to accept the reports ReportWindow posts to your app's `ILReportWindowSubmitURLKey`:

- `ReportCGI/`: a Swift CGI, builds on Linux and macOS
- `crash.py`: a Python 3 CGI, standard library only
- `crash.php`: a PHP script
- `crash.js`: a Node server, `PORT=8000 node crash.js`

## Protocol

ReportWindow posts the report as `multipart/form-data`:

- a `comments` field, the text-only report as UTF-8; if the user gave a name or email it starts with a `from: Name <email>` line,
  and it ends with a `- Attachments -` list of the files sent with it
- the files: the system log, the latest system crash report and the app's defaults as `attachment` files, e.g. `system.log`
  and `defaults.plist`, or the files of an `ILReportPackager`, e.g. LitReport's lit issue as `lit` files at their paths in its
  repository: `<issue-uuid>.lit` and `<issue-uuid>/<file-hash>.<ext>`

Earlier versions post `text/plain`, the whole body percent encoded with URLQueryAllowed, so `+` is a plus.
A form with a `comments` field (`application/x-www-form-urlencoded`) is accepted too. Each server:

1. saves the report to `REPORTS_DIR/<serial>.log`, with the date, remote address and user agent, the serial is the UTC time it arrived then random hex: `20261028-073154Z-302c70`
2. saves its files under `REPORTS_DIR/<serial>/` at their paths, listed as `attachment:` lines in the `.log`
3. mails the comments to `REPORT_EMAIL`, if set, with a `Reply-To` of the email on the `from:` line. ReportCGI attaches the
   files to the mail, up to 10 MB of them, each named as a lit issue posted with them names it, e.g. `defaults.plist`
   rather than `<file-hash>.plist`, and lists any it leaves out
4. answers `200` with the serial

Only ReportCGI takes `multipart/form-data` so far, `crash.py`, `crash.php` and `crash.js` take the text and the form.

A file's path must be relative, of names made of letters, digits, `.`, `-` and `_`, other than `.` and `..`, so it's saved inside
the report's folder. A report's lit issue is taken into a project's issues, with its attachments, with:

    lit take -path ~/Developer/Project -from REPORTS_DIR/<serial>/<issue-uuid>.lit

Errors answer `405` (not a POST), `400` (empty, no comments, or an unsafe or repeated path), `413` (text over 1 MB, multipart over 20 MB)
or `500` (can't save or mail). If `REPORT_ERROR_PAGE` is set they redirect there instead, with the message as the query, and
ReportWindow opens the page in the browser.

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

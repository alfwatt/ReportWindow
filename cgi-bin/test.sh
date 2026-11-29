#!/bin/bash
# posts the same reports to each of the scripts and checks the answers and saved reports, run it on Linux:
#     ./test.sh /path/to/report-cgi
# needs python3, php and node, the Swift CGI is built with: swift build -c release --package-path ReportCGI
set -u
here="$(cd "$(dirname "$0")" && pwd)"
swift_cgi="${1:-$here/ReportCGI/.build/release/report-cgi}"
work="$(mktemp -d)"
trap 'kill $(jobs -p) 2>/dev/null; rm -rf "$work"' EXIT
failures=0

# a sendmail that keeps the last mail, to check its headers
printf '#!/bin/sh\ncat > "%s/mail"\n' "$work" > "$work/sendmail"
chmod +x "$work/sendmail"
mail_to=reports@example.com

# what ReportWindow sends, the comments percent encoded with URLQueryAllowed: + & = stay as they are
comments=$'please enter any comments here + & = 100% ✓\n\n- Error -\n\nnet.istumbler.labs: -1'
encoded="$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe="!$&\x27()*+,;=:@/?-._~"), end="")' "$comments")"
# the from: line ReportWindow starts with when the user gives a name and email
from_encoded="$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe="!$&\x27()*+,;=:@/?-._~"), end="")' "from: Test User <user@example.com>"$'\n\n'"$comments")"
form="comments=$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote_plus(sys.argv[1]), end="")' "$comments")"

check() { # name, expected, actual
    if [ "$2" == "$3" ]; then echo "  ok   $1"; else echo "  FAIL $1: expected [$2] got [$3]"; failures=$((failures + 1)); fi
}

# a CGI: method, content type, body -> status line, then the saved report's comments
run_cgi() {
    local cgi="$1" method="$2" type="$3" body="$4" dir="$5"
    printf '%s' "$body" | env -i PATH="$PATH" REQUEST_METHOD="$method" CONTENT_TYPE="$type" CONTENT_LENGTH="${#body}" \
        REMOTE_ADDR=192.0.2.1 HTTP_USER_AGENT=test REPORTS_DIR="$dir" REPORT_ERROR_PAGE="${ERROR_PAGE:-}" \
        REPORT_EMAIL="$mail_to" SENDMAIL="$work/sendmail" $cgi 2>/dev/null \
        | sed -n '1s/^Status: \([0-9]*\).*/\1/p'
}

# a server: method, content type, body -> status
run_http() {
    local url="$1" method="$2" type="$3" body="$4"
    curl -s -o /dev/null -w '%{http_code}' -X "$method" -H "Content-Type: $type" -H "User-Agent: test" --data-binary "$body" "$url"
}

reply_to() { # the last mail's Reply-To
    tr -d '\r' < "$work/mail" | sed -n '1,/^$/s/^Reply-To: //p'
}

saved_comments() { # the report after its headers
    local file; file="$(ls -t "$1"/*.log 2>/dev/null | head -1)"
    [ -n "$file" ] && sed '1,/^$/d' "$file" | head -c -1
}

test_one() { # name, runner, target
    local name="$1" runner="$2" target="$3"; local dir="$work/$name"
    mkdir -p "$dir"
    echo "$name"
    check "post text/plain" 200 "$($runner "$target" POST text/plain "$encoded" "$dir")"
    check "saved comments" "$comments" "$(saved_comments "$dir")"
    check "no reply-to" "" "$(reply_to)"
    check "post with from" 200 "$($runner "$target" POST text/plain "$from_encoded" "$dir")"
    check "reply-to" user@example.com "$(reply_to)"
    rm -f "$dir"/*.log
    check "post form" 200 "$($runner "$target" POST application/x-www-form-urlencoded "$form" "$dir")"
    check "saved form comments" "$comments" "$(saved_comments "$dir")"
    check "get" 405 "$($runner "$target" GET text/plain "" "$dir")"
    check "empty" 400 "$($runner "$target" POST text/plain "" "$dir")"
    check "oversize" 413 "$($runner "$target" POST text/plain "$(head -c 1000001 /dev/zero | tr '\0' a)" "$dir")"
    chmod a-w "$dir"
    check "unwritable" 500 "$($runner "$target" POST text/plain "$encoded" "$dir")"
    chmod u+w "$dir"
}

test_one swift run_cgi "$swift_cgi"
test_one python run_cgi "python3 $here/crash.py"

# what ReportWindow sends now: multipart/form-data, the comments then the files, e.g. a packager's files
boundary=ReportWindow-test
multipart_part() { # field, filename or empty, then :name for its Content-Description, content
    printf -- '--%s\r\nContent-Disposition: form-data; name="%s"' "$boundary" "$1"
    [ -n "$2" ] && printf '; filename="%s"' "${2%%:*}"
    case "$2" in *:*) printf '\r\nContent-Description: %s' "${2#*:}";; esac
    printf '\r\nContent-Type: application/octet-stream\r\n\r\n%s\r\n' "$3"
}
multipart_post() { # dir, then field, filename and content for each part -> status
    local dir="$1"; shift
    { while [ $# -ge 3 ]; do multipart_part "$1" "$2" "$3"; shift 3; done; printf -- '--%s--\r\n' "$boundary"; } > "$work/multipart"
    env -i PATH="$PATH" REQUEST_METHOD=POST CONTENT_TYPE="multipart/form-data; boundary=$boundary" \
        CONTENT_LENGTH="$(wc -c < "$work/multipart" | tr -d ' ')" REMOTE_ADDR=192.0.2.1 HTTP_USER_AGENT=test REPORTS_DIR="$dir" \
        REPORT_EMAIL="$mail_to" SENDMAIL="$work/sendmail" $swift_cgi < "$work/multipart" 2>/dev/null \
        | sed -n '1s/^Status: \([0-9]*\).*/\1/p'
}
saved_file() { # dir, path -> the file saved under the newest report's folder
    local file; file="$(ls -t "$1"/*.log 2>/dev/null | head -1)"
    [ -n "$file" ] && cat "${file%.log}/$2" 2>/dev/null
}

echo "swift multipart"
dir="$work/multipart-reports"; mkdir -p "$dir"
index='{"files":["0650d6d7/vhZKGjqT.log"]}'
check "post multipart" 200 "$(multipart_post "$dir" comments "" "$comments" \
    package 0650d6d7.json "$index" package 0650d6d7/vhZKGjqT.log:system.log 'log line')"
check "saved multipart comments" "$comments" "$(saved_comments "$dir")"
check "saved package" "$index" "$(saved_file "$dir" 0650d6d7.json)"
check "saved package file" 'log line' "$(saved_file "$dir" 0650d6d7/vhZKGjqT.log)"
# the mail has the files attached, each by its own name, base64 encoded
check "mail is multipart" 1 "$(grep -c '^Content-Type: multipart/mixed; boundary=' "$work/mail")"
check "mail attaches the package" 1 "$(grep -c '^Content-Disposition: attachment; filename="0650d6d7.json"' "$work/mail")"
check "mail names the attachment" 1 "$(grep -c '^Content-Disposition: attachment; filename="system.log"' "$work/mail")"
check "mail attachment contents" 1 "$(grep -c '^bG9nIGxpbmU=$' "$work/mail")"
check "mail comments" 1 "$(grep -c '^please enter any comments here' "$work/mail")"
check "attachment" 200 "$(multipart_post "$dir" comments "" "$comments" attachment system.log 'log line')"
check "saved attachment" 'log line' "$(saved_file "$dir" system.log)"
check "zip attachment" 200 "$(multipart_post "$dir" comments "" "$comments" attachment archive.zip 'zip bytes')"
check "mail attaches a zip" 1 "$(grep -c '^Content-Type: application/zip; name="archive.zip"' "$work/mail")"
check "no comments" 400 "$(multipart_post "$dir" attachment system.log 'log line')"
check "parent path" 400 "$(multipart_post "$dir" comments "" "$comments" attachment ../escape.txt 'escaped')"
check "nothing escaped" "" "$(ls "$work/escape.txt" 2>/dev/null)"
check "absolute path" 400 "$(multipart_post "$dir" comments "" "$comments" attachment /tmp/escape.txt 'escaped')"
check "unsafe name" 400 "$(multipart_post "$dir" comments "" "$comments" attachment 'a b.txt' 'spaced')"
check "posted twice" 400 "$(multipart_post "$dir" comments "" "$comments" attachment a.txt 'one' attachment a.txt 'two')"

# PHP and Node are servers, the reports directory is fixed when they start
http_runner() { run_http "$1" "$2" "$3" "$4"; }
mkdir -p "$work/php" "$work/node"
REPORTS_DIR="$work/php" REPORT_EMAIL="$mail_to" php -d sendmail_path="$work/sendmail" -S 127.0.0.1:8471 "$here/crash.php" >/dev/null 2>&1 &
REPORTS_DIR="$work/node" REPORT_EMAIL="$mail_to" SENDMAIL="$work/sendmail" PORT=8472 node "$here/crash.js" >/dev/null 2>&1 &
sleep 1
test_server() { # name, url
    local name="$1" url="$2"; local dir="$work/$1"
    echo "$name"
    check "post text/plain" 200 "$(http_runner "$url" POST text/plain "$encoded")"
    check "saved comments" "$comments" "$(saved_comments "$dir")"
    check "no reply-to" "" "$(reply_to)"
    check "post with from" 200 "$(http_runner "$url" POST text/plain "$from_encoded")"
    check "reply-to" user@example.com "$(reply_to)"
    rm -f "$dir"/*.log
    check "post form" 200 "$(http_runner "$url" POST application/x-www-form-urlencoded "$form")"
    check "saved form comments" "$comments" "$(saved_comments "$dir")"
    check "get" 405 "$(curl -s -o /dev/null -w '%{http_code}' "$url")"
    check "empty" 400 "$(http_runner "$url" POST text/plain "")"
    check "oversize" 413 "$(head -c 1000001 /dev/zero | tr '\0' a | curl -s -o /dev/null -w '%{http_code}' -H 'Content-Type: text/plain' --data-binary @- "$url")"
    chmod a-w "$dir"
    check "unwritable" 500 "$(http_runner "$url" POST text/plain "$encoded")"
    chmod u+w "$dir"
}
test_server php http://127.0.0.1:8471/
test_server node http://127.0.0.1:8472/

echo "error page redirect"
ERROR_PAGE=https://example.com/error.html
check "swift" 302 "$(run_cgi "$swift_cgi" GET text/plain "" "$work/swift")"
check "python" 302 "$(run_cgi "python3 $here/crash.py" GET text/plain "" "$work/python")"

[ $failures -eq 0 ] && echo "all passed" || echo "$failures failed"
exit $failures

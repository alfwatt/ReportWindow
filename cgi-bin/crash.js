// Copyright © 2014-2026, Alf Watt (alf@istumbler.net) Avaliale under MIT Style license in README.md
//
// a Node server for the reports ReportWindow posts: the comments as percent encoded text/plain, or a form with a comments field,
// saves each to REPORTS_DIR as <serial>.log, mails it to REPORT_EMAIL if set, and answers 200 with the serial,
// an error redirects to REPORT_ERROR_PAGE if set, which ReportWindow opens in the browser, or answers with its status
//
//     PORT=8000 node crash.js

const crypto = require("crypto");
const fs = require("fs");
const http = require("http");
const path = require("path");
const { spawnSync } = require("child_process");

const reportsDir = process.env.REPORTS_DIR || "/var/log/crashes";
const reportEmail = process.env.REPORT_EMAIL || null;
const reportSubject = process.env.REPORT_SUBJECT || "Trouble Report: ";
const errorPage = process.env.REPORT_ERROR_PAGE || null;
const sendmail = process.env.SENDMAIL || "/usr/sbin/sendmail";
const port = Number(process.env.PORT || 8000);
const host = process.env.HOST || "127.0.0.1";
const maximumLength = 1000000; // about a meg is a reasonable limit

class ReportError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function log(message) {
  console.error(`crash.js: ${message}`);
}

// the time it arrived in UTC then random hex
function makeSerial(date) {
  const stamp = date.toISOString().replace(/[-:]/g, "").replace("T", "-").replace(/\.\d+Z$/, "Z");
  return `${stamp}-${crypto.randomBytes(3).toString("hex")}`;
}

// a form's comments field, where + is a space, otherwise ReportWindow percent encodes the whole body, where + is a plus
function reportText(request, body) {
  const text = body.toString("utf8");
  if ((request.headers["content-type"] || "").startsWith("application/x-www-form-urlencoded")) {
    const comments = new URLSearchParams(text).get("comments");
    if (comments === null) {
      throw new ReportError(400, "the form has no comments");
    }
    return comments;
  }
  try {
    return decodeURIComponent(text);
  }
  catch {
    return text;
  }
}

// the email on the report's first line, which ReportWindow adds as from: Name <email> when the user gives one
function replyAddress(report) {
  const match = report.split("\n", 1)[0].match(/^from: [^\r\n]*<([^\s<>@]+@[^\s<>@]+)>$/);
  return match ? match[1] : null;
}

function sendMail(message, serial, address, replyTo) {
  const replyHeader = replyTo ? `Reply-To: ${replyTo}\n` : "";
  const mail = `To: ${address}\nFrom: ${address}\n${replyHeader}Subject: ${reportSubject}${serial}\nMIME-Version: 1.0\n`
    + `Content-Type: text/plain; charset=utf-8\nContent-Transfer-Encoding: 8bit\n\n${message}\n`;
  const result = spawnSync(sendmail, ["-t", "-i"], { input: mail });
  if (result.error || result.status !== 0) {
    log(`${sendmail}: ${result.error || result.status}`);
    throw new ReportError(500, `could not send mail to ${address} for case number ${serial}`);
  }
}

function respond(response, status, body, location) {
  const headers = { "Content-Type": "text/plain; charset=utf-8" };
  if (location) {
    headers.Location = location;
  }
  response.writeHead(status, headers);
  response.end(`${body}\n`);
}

function save(request, response, body, received, serial) {
  try {
    const report = reportText(request, body);
    const message = `report: ${serial}\ndate: ${received.toISOString()}\n`
      + `remote: ${request.socket.remoteAddress || ""}\nagent: ${request.headers["user-agent"] || ""}\n\n${report}\n`;

    // first save the report, before anything else can go wrong
    const reportPath = path.join(reportsDir, `${serial}.log`);
    try {
      fs.writeFileSync(reportPath, message, { flag: "wx" });
    }
    catch (error) {
      log(`can't save ${reportPath}: ${error.message}`);
      throw new ReportError(500, `could not save report ${serial}`);
    }
    log(`report: ${serial} size: ${Buffer.byteLength(report)} saved: ${reportPath}`);

    if (reportEmail) {
      sendMail(message, serial, reportEmail, replyAddress(report));
    }
    respond(response, 200, serial);
  }
  catch (error) {
    fail(response, serial, error);
  }
}

function fail(response, serial, error) {
  const status = error instanceof ReportError ? error.status : 500;
  log(`${serial} ${status}: ${error.message}`);
  if (errorPage) {
    respond(response, 302, error.message, `${errorPage}?${encodeURIComponent(error.message)}`);
  }
  else {
    respond(response, status, error.message);
  }
}

const server = http.createServer((request, response) => {
  const received = new Date();
  const serial = makeSerial(received);
  if (request.method !== "POST") {
    return fail(response, serial, new ReportError(405, "reports are posted"));
  }
  const declared = Number(request.headers["content-length"] || 0);
  if (declared > maximumLength) {
    return fail(response, serial, new ReportError(413, `the report is ${declared} bytes, more than ${maximumLength}`));
  }

  const chunks = [];
  let length = 0;
  request.on("data", (chunk) => {
    length += chunk.length;
    if (length > maximumLength) {
      fail(response, serial, new ReportError(413, `the report is more than ${maximumLength} bytes`));
      request.destroy();
    }
    else {
      chunks.push(chunk);
    }
  });
  request.on("end", () => {
    if (response.headersSent) {
      return;
    }
    if (length === 0) {
      return fail(response, serial, new ReportError(400, "the report is empty"));
    }
    save(request, response, Buffer.concat(chunks), received, serial);
  });
});

server.listen(port, host, () => {
  log(`accepting reports at http://${host}:${port}/`);
});

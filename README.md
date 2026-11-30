# ReportWindow

iStumbler Labs Report Window for Crashes, Exceptions and Errors

Source: [GitLab](https://gitlab.com/alfwatt/reportwindow) - [GitHub](https://github.com/alfwatt/ReportWindow)

<a id="support"></a>
## Support ReportWindow!

Are you using ReportWindow in your apps? Would you like to help support the project and get a sponsor credit?

Visit our [Patreon Page](https://www.patreon.com/istumblerlabs) and patronize us in exchange for great rewards!


## Usage

ReportWindow is a Swift framework for macOS and iOS, its window and form are built in code.

With Swift Package Manager add the package to your project or `Package.swift`:

    .package(url: "https://github.com/alfwatt/ReportWindow.git", from: "2.0.0")

Or add ReportWindow.xcodeproj to your workspace and link ReportWindow.framework, the macOS build links ExceptionHandling.framework.


## Configuration

By adding specific keys to your Application's Info.plist file you can control the behavoiur of the ReportWindow.
`ILReportWindowSubmitURLKey` must be set for the window to be presented:

- `ILReportWindowSubmitURLKey` (`ILReportWindow.submitURLKey`) the http: or https: url to post reports to
- `ILReportWindowSuppressDuplicatesKey` report each crash, exception and error once
- `ILReportWindowIncludeSyslogKey` include the app's messages from the system log (macOS)
- `ILReportWindowIncludeDefaultsKey` include the app's preferences
- `ILReportWindowAutoRestartSecondsKey` the seconds before an automatically submitted report restarts the app, 60 by default

Only set the syslog and defaults keys if your log output and defaults contain no user identifying information,
the user's defaults can turn them off.

On macOS specify ILReportingApplication as the NSPrincipalClass in your app's Info.plist, and hook up a menu item
titled 'Report Bug…' to its action:

    @IBAction func reportBug(_ sender: Any?)

A SwiftUI `App` uses SwiftUI's own NSApplication whatever `NSPrincipalClass` says, so use `ILReporter` instead: start
it when the app launches, and call its `reportBug()` from a 'Report Bug…' command. It reports uncaught exceptions and
the last launch's crash; report errors with its `report(_:)`.

    init() {
        ILReporter.shared.start()
    }

    CommandGroup(after: .help) {
        Button("Report Bug…") { ILReporter.shared.reportBug() }
    }

You can then test the framework and your CGI installation by holding down the following keys when calling `reportBug`, either one:

- Option - Raise a Test Exception
- Option + Shift - Raise a Handled Test Exception
- Control - Report a Test Error
- Control + Shift - Report a Test Error with Recovery Options

On iOS present a report with `ILReportWindow.forBug().runModal()`, or a crash the app collected, e.g. from MetricKit,
with `ILReportWindow.forCrashReport(_:signature:)`.


## Servers

`cgi-bin` has a Swift CGI that builds on Linux, and Python, PHP and Node versions, to accept the reports, see its README.


## Classes

### ILReportWindow

Provides the controller for the report window interface and uploads the report to the URL you specify.

### ILExceptionRecovery

Provides an exception recovery mechanisim by converting recognized NSExceptions into NSErrors with recovery options.

### ILReportingApplication

NSApplication subclass which encapsulates all the reporting behaviour.


## L10N

Spanish translation by Juan Pablo Atienza Martínez


## Release History

### 2.0 - Swift, Swift Package Manager, no Screenshots
### 1.4 - ES Translation
### 1.3 - macOS 10.10 Support
### 1.2 - Remove Email Reporting Method
### 1.1 - Add ILReportingApplication
### 1.0 - First!


## License

    The MIT License (MIT)

    Copyright © 2014-2026 Alf Watt

    Permission is hereby granted, free of charge, to any person obtaining a copy
    of this software and associated documentation files (the "Software"), to deal
    in the Software without restriction, including without limitation the rights
    to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is
    furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all
    copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
    IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
    FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
    AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
    LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
    OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
    SOFTWARE.

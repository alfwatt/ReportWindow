#import <KitBridge/KitBridge.h>

// MARK: - NSUserDefaults keys

/// BOOL value, YES to send automatically, NO to prompt (default)
extern NSString* const ILReportWindowAutoSubmitKey;

/// BOOL value, YES to suppress dialog, NO to prompt (default)
extern NSString* const ILReportWindowIgnoreKey;

/// the users full name as a single string
extern NSString* const ILReportWindowUserFullNameKey;

/// if set the users default email address to include in reports
extern NSString* const ILReportWindowUserEmailKey;

/// BOOL: if set NO report all errors, YES suppress duplicates (default)
extern NSString* const ILReportWindowSuppressDuplicatesKey;

/// set of exception, error and crash signatures which we have already reported
extern NSString* const ILReportWindowReportedSignaturesKey;

/// BOOL: if set YES will delete crash reports when sucessfully submitted or emailed
extern NSString* const ILReportWindowDeleteSubmittedKey;

// MARK: - Info.plist keys

// One of theses keys must be defined for the window to be presented
// you may provide both (email will be backup if POST to URL fails)

/* @const ILReportWindowSubmitURLKey if set in the bundle's info dictionary
 the url to submit the crash report to, can be a mailto: url */
extern NSString* const ILReportWindowSubmitURLKey;

/* @const ILReportWindowSubmitEmailKey if set the backup email for submissions,
 if the primary URL is http and the user declines to upload */
extern NSString* const ILReportWindowSubmitEmailKey;

/*
    !! ATTENTION !!

    Only set the following keys if your log output, defaults and windows contain no
    user identifiying information (account names, passwords, etc).
     
    These keys can be set either in the Apps Info.plist or the NSUserDefaults, which
    will override the info plist entry.
*/

/// if set to YES then syslog messages with the applications bundle name in them are included
extern NSString* const ILReportWindowIncludeSyslogKey;

/// if set to YES then the applications preferences are included in the report
extern NSString* const ILReportWindowIncludeDefaultsKey;

/// if set to YES then screenshots of all open windows are included in exception and error reports
extern NSString* const ILReportWindowIncludeWindowScreenshotsKey;

/// if set overrades default of 60 before an automatic crash report will be submitted, and the window dismissed */
/// NB that this can block for some time as the system `log` tool is slow
extern NSString* const ILReportWindowAutoRestartSecondsKey;

// MARK: - NSError User Info Dictionary Keys

/// set in the info dictionry of an NSError and ILReport window will present it as a bug report
extern NSString* const ILReportWindowTreatErrorAsBugKey;

// MARK: - Screen Shot Dictionary Keys

extern NSString* const ILReportWindowTitle; // window title
extern NSString* const ILReportWindowFrame; // window frame for screenshot
extern NSString* const ILReportWindowInfo; // window identifier for screenshot
extern NSString* const ILReportWindowImage; // window image for screenshot

// MARK: - NSLocalizedStrings

extern NSString* const ILReportWindowCancelString; // = "Cancel";
extern NSString* const ILReportWindowSendString; // = "Send";
extern NSString* const ILReportWindowEmailString; // = "Email";
extern NSString* const ILReportWindowCrashReportString; // = "Crash Report";
extern NSString* const ILReportWindowExceptionReportString; // = "Exception Report";
extern NSString* const ILReportWindowErrorReportString; // = "Error Report";
extern NSString* const ILReportWindowBugReportString; // = "Bug Report";
extern NSString* const ILReportWindowCrashedString; // = "Crashed!";
extern NSString* const ILReportWindowRaisedExceptionString; // = AppName + "Raised an Exception";
extern NSString* const ILReportWindowReportedErrorString; // = AppName + "Reported an Error";
extern NSString* const ILReportWindowReportingBugString; // = "Bug Report for" + AppName;
extern NSString* const ILReportWindowReportDispositionString; // = "Click Send to send the report to the devleoper, or Cancel to ignore it.";
extern NSString* const ILReportWindowErrorDispositionString; // = "Click Restart to send the report to the devloper and restart the application, or Ingore it.";
extern NSString* const ILReportWindowBugDispositionString; // = "Click Send to send the report to the devleoper, or Cancel to delete it.";

extern NSString* const ILReportWindowReportString; // = @"Report";
extern NSString* const ILReportWindowRestartString; // = @"Restart";
extern NSString* const ILReportWindowQuitString; // = @"Quit";
extern NSString* const ILReportWindowIgnoreString; // = @"Ignore";
extern NSString* const ILReportWindowCommentsString; // = @"please enter any comments here";
extern NSString* const ILReportWindowSubmitFailedString; // = @"Submitting Report Failed";
extern NSString* const ILReportWindowInsecureConnectionString; // = @"Insecure Connection";
extern NSString* const ILReportWindowInsecureConnectionInformationString; // = @"%@ does not support secure crash reporting, your crash report will be sent in plaintext and may be observed while in transit."; // app name
extern NSString* const ILReportWindowInsecureConnectionEmailAlternateString; // = @"\n\nEmail may be more secure, depending on your provider.";

extern NSString* const ILReportWindowRestartInString; // = @"Restart in";
extern NSString* const ILReportWindowSecondsString; // = @"seconds";

// MARK: -

/** window mode */
typedef enum {
    ILReportWindowCrashMode,
    ILReportWindowErrorMode,
    ILReportWindowExceptionMode,
    ILReportWindowBugMode
}
ILReportWindowMode;

#if IL_APP_KIT
@interface ILReportWindow : NSWindowController <NSURLSessionTaskDelegate, NSURLSessionDataDelegate>
@property(nonatomic,assign) NSModalSession modalSession;
@property(nonatomic,retain) IBOutlet NSButton* screenshots;
@property(nonatomic,retain) IBOutlet NSButton* remember;
#elif IL_UI_KIT
@interface ILReportWindow : UIViewController <NSURLSessionTaskDelegate, NSURLSessionDataDelegate>
@property(nonatomic,retain) IBOutlet UIWindow* window;
#endif
@property(nonatomic,retain) IBOutlet ILProgressView* progress;
@property(nonatomic,retain) IBOutlet ILLabel* headline;
@property(nonatomic,retain) IBOutlet ILLabel* subhead;
@property(nonatomic,retain) IBOutlet ILTextField* fullname;
@property(nonatomic,retain) IBOutlet ILTextField* emailaddress;
@property(nonatomic,retain) IBOutlet ILTextView* comments;
@property(nonatomic,retain) IBOutlet ILLabel* status;
@property(nonatomic,retain) IBOutlet ILButton* cancel;
@property(nonatomic,retain) IBOutlet ILButton* send;
@property(nonatomic,assign) ILReportWindowMode mode;
@property(nonatomic,retain) NSString* reportUUID;
@property(nonatomic,retain) NSError* error;
@property(nonatomic,retain) NSException* exception;
/// a crash report the app collected itself, e.g. from MetricKit, shown and sent with the comments
@property(nonatomic,retain) NSString* crashReport;
/// a signature for the crash report, so it's reported once
@property(nonatomic,retain) NSString* crashSignature;
@property(nonatomic,retain) NSHTTPURLResponse* response;
@property(nonatomic,retain) NSMutableData* responseBody;
@property(nonatomic,assign) id exceptionDelegate;
@property(nonatomic,assign) NSUInteger exceptionMask;
@property(nonatomic,assign) NSUncaughtExceptionHandler* exceptionHandler;
@property(nonatomic,assign) NSUInteger autoRestartSeconds;
@property(nonatomic,assign) NSTimer* autoRestartTimer;

// MARK: - Exceptions

/** @param exception to build a report from
    @returns NSString* report of the provided exception with stack trace, and all avalaible details */
+ (NSString*) exceptionReport:(NSException*) exception;

/** @param exception to build a signature for
    @returns unique signature for an exception */
+ (NSString*) exceptionSignature:(NSException*) exception;

// MARK: - Errors

/** @param error to build a report from
    @returns report of the provided error with all nested errors and available details */
+ (NSString*) errorReport:(NSError*) error;

/** @param error to build a signature for
    @returns unique signature for a particular error */
+ (NSString*) errorSignature:(NSError*) error;

// MARK: - System Crash Reports

+ (NSArray*) systemCrashReports;
+ (NSString*) latestSystemCrashReport;
+ (NSString*) systemCrashReportSignature:(NSString*) filename;
+ (BOOL) clearSystemCrashReports;

#if IL_APP_KIT
// MARK: - Screenshots

/** @param window -- the NSWindow* to make a screenshot of
    @returns NSImage* -- the screenshot
*/
+ (NSImage*) screenshotWindow:(NSWindow*) window;

/** @returns an array of dictionaries containing window identifers, window frames and screenshots as PDF data using the following keys:
 
    ILReportWindowIdentifier - [window identifier] of the window
    ILReportWindowFrame - NNStringFromRect([window frame]) of the window
    ILReportPDFData - [window dataWithPDFInsideRect:[window frame]] of the window
*/
+ (NSArray*) windowScreenshots;

#endif

// MARK: - Utilities
#if IL_APP_KIT
/// NB that this can block for some time as the system `log` tool is slow
/// @returns contents of the system log which inlcude our application's name
+ (NSString*) fetchSyslog;

/// clears terminal signal handlers and restarts the app
+ (void) restartApp;
#endif

// MARK: - Factory Methods

+ (instancetype) windowForSystemCrashReport:(NSString*) crashReportPath;
/// a report of a crash the app collected itself, e.g. from MetricKit on iOS, which can't read the system's crash reports
+ (instancetype) windowForCrashReport:(NSString*) crashReport signature:(NSString*) signature;
+ (instancetype) windowForError:(NSError*) error;
+ (instancetype) windowForException:(NSException*) exception;
+ (instancetype) windowForBug;

//MARK: - Modal Reporting

/// unregisters exception delegate, runs dialog in modal session
- (void) runModal;

//MARK: - IBActions

- (IBAction)onCancel:(id)sender;
- (IBAction)onSend:(id)sender;

@end

/* Copyright © 2014-2024, Alf Watt (alf@istumbler.net) Avaliale under MIT Style license in README.md */

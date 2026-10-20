#import "ILReportWindow.h"

#import <execinfo.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreGraphics/CoreGraphics.h>

#if IL_APP_KIT
#import <ExceptionHandling/ExceptionHandling.h>
#endif

// MARK: - NSUserDefaults keys

NSString* const ILReportWindowAutoSubmitKey = @"ILReportWindowAutoSubmitKey";
NSString* const ILReportWindowIgnoreKey = @"ILReportWindowIgnoreKey";
NSString* const ILReportWindowUserFullNameKey = @"ILReportWindowUserFullNameKey";
NSString* const ILReportWindowUserEmailKey = @"ILReportWindowUserEmailKey";
NSString* const ILReportWindowReportedSignaturesKey = @"ILReportWindowReportedSignaturesKey";
NSString* const ILReportWindowDeleteSubmittedKey = @"ILReportWindowDeleteSubmittedKey";

// MARK: - Info.plist keys

NSString* const ILReportWindowSubmitURLKey = @"ILReportWindowSubmitURLKey";
NSString* const ILReportWindowSubmitEmailKey = @"ILReportWindowSubmitEmailKey";

NSString* const ILReportWindowSuppressDuplicatesKey = @"ILReportWindowSuppressDuplicatesKey";

NSString* const ILReportWindowIncludeSyslogKey = @"ILReportWindowIncludeSyslogKey";
NSString* const ILReportWindowIncludeDefaultsKey = @"ILReportWindowIncludeDefaultsKey";
NSString* const ILReportWindowIncludeWindowScreenshotsKey = @"ILReportWindowIncludeWindowScreenshotsKey";

NSString* const ILReportWindowAutoRestartSecondsKey = @"ILReportWindowAutoRestartSecondsKey";
NSString* const ILReportWindowTreatErrorAsBugKey = @"ILReportWindowTreatErrorAsBugKey";

NSString* const ILReportWindowTitle = @"ILReportWindowTitle";
NSString* const ILReportWindowFrame = @"ILReportWindowFrame";
NSString* const ILReportWindowInfo = @"ILReportWindowInfo";
NSString* const ILReportWindowImage = @"ILReportWindowImage";

// MARK: - NSLocalizedStrings

NSString* const ILReportWindowInsecureConnectionString = @"ILReportWindowInsecureConnectionString";
NSString* const ILReportWindowInsecureConnectionInformationString = @"ILReportWindowInsecureConnectionInformationString%@";
NSString* const ILReportWindowInsecureConnectionEmailAlternateString = @"ILReportWindowInsecureConnectionEmailAlternateString";
NSString* const ILReportWindowCancelString = @"ILReportWindowCancelString";
NSString* const ILReportWindowSendString = @"ILReportWindowSendString";
NSString* const ILReportWindowEmailString = @"ILReportWindowEmailString";
NSString* const ILReportWindowCrashReportString = @"ILReportWindowCrashReportString";
NSString* const ILReportWindowBugReportString = @"ILReportWindowBugReportString";
NSString* const ILReportWindowExceptionReportString = @"ILReportWindowExceptionReportString";
NSString* const ILReportWindowErrorReportString = @"ILReportWindowErrorReportString";
NSString* const ILReportWindowCrashedString = @"ILReportWindowCrashedString";
NSString* const ILReportWindowRaisedExceptionString = @"ILReportWindowRaisedExceptionString";
NSString* const ILReportWindowReportedErrorString = @"ILReportWindowReportedErrorString";
NSString* const ILReportWindowReportingBugString = @"ILReportWindowReportingBugString";
NSString* const ILReportWindowReportDispositionString = @"ILReportWindowCrashDispositionString";
NSString* const ILReportWindowErrorDispositionString = @"ILReportWindowErrorDispositionString";
NSString* const ILReportWindowBugDispositionString = @"ILReportWindowBugDispositionString";
NSString* const ILReportWindowReportString = @"ILReportWindowReportString";
NSString* const ILReportWindowRestartString = @"ILReportWindowRestartString";
NSString* const ILReportWindowQuitString = @"ILReportWindowQuitString";
NSString* const ILReportWindowIgnoreString = @"ILReportWindowIgnoreString";
NSString* const ILReportWindowCommentsString = @"ILReportWindowCommentsString";
NSString* const ILReportWindowSubmitFailedString = @"ILReportWindowSubmitFailedString";
NSString* const ILReportWindowRestartInString = @"ILReportWindowRestartInString";
NSString* const ILReportWindowSecondsString = @"ILReportWindowSecondsString";

#define ILLocalizedString(key) [[NSBundle bundleForClass:self.class] localizedStringForKey:(key) value:@"" table:@"ReportWindow"]

// MARK: - Private

@interface ILReportWindow ()
@property(nonatomic, retain) NSOperationQueue* gatherQueue;

@end

// MARK: -

@implementation ILReportWindow

+ (BOOL) isFeatureExplicitlyDisabled:(NSString*) key {
    BOOL explicit = NO;

    if( [NSUserDefaults.standardUserDefaults objectForKey:key]) { // the key exists
        explicit = ![NSUserDefaults.standardUserDefaults boolForKey:key]; // if set to 'NO' it's explicit
    }

    return explicit;
}

+ (BOOL) isFeatureEnabled:(NSString*) key {
    BOOL enabled = NO;
    
    if( [[[[NSBundle mainBundle] infoDictionary] objectForKey:key] boolValue]) {
        enabled = YES;
    }
    
    // if the feature is turned on in the info dictionary, and the user has set a default as NO, disable it
    if( enabled && [self isFeatureExplicitlyDisabled:key]) {
        enabled = NO;
    }
    
    return enabled;
}

// MARK: - Exceptions

+ (NSString*) exceptionReport:(NSException*) exception {
    // report the exception, name, reason and user info
    NSMutableString* report = [NSMutableString new];
    [report appendString:[NSString stringWithFormat:@"signature: %@\n\n%@ %@\n\n%@\n\n",
                          [self exceptionSignature:exception],
                          exception.name, exception.reason, exception.userInfo]];

#if IL_APP_KIT
    // symbolicate the stack trace using backtrace_symbols
    NSString *stackTrace = [[exception userInfo] objectForKey:NSStackTraceKey];
    NSScanner *scanner = [NSScanner scannerWithString:stackTrace];
    NSMutableArray *addresses = [NSMutableArray new];
    NSString *token;
    while ([scanner scanUpToCharactersFromSet:[NSCharacterSet whitespaceAndNewlineCharacterSet] intoString:&token]) {
        [addresses addObject:token];
    }
    
    NSUInteger numFrames = [addresses count];
    if (numFrames > 0) {
        void **frames = (void **)malloc(sizeof(void *) * numFrames);
        NSUInteger i, parsedFrames;
        
        for (i = 0, parsedFrames = 0; i < numFrames; i++) {
            NSString *address = [addresses objectAtIndex:i];
            NSScanner* addressScanner = [NSScanner scannerWithString:address];
            
            if (![addressScanner scanHexLongLong:(unsigned long long *)&frames[parsedFrames]]) {
                NSLog(@"%@ failed to parse frame address '%@'", [self className], address);
                break;
            }
            
            parsedFrames++;
        }
        
        if (parsedFrames > 0) {
            char **frameStrings = backtrace_symbols(frames, (int)parsedFrames);
            if (frameStrings) {
                for (unsigned i = 0; i < numFrames && frameStrings[i] ; i++) {
                    [report appendString:[NSString stringWithUTF8String:(char *)frameStrings[i]]];
                    [report appendString:@"\n"];
                }
                free(frameStrings);
            }
        }
        
        free(frames);
    }
#endif
    return report;
}

+ (NSString*) exceptionSignature:(NSException*) exception {
    // if the addresses inside of our app are reported consistently (i.e. not aslrd out into hyperspace) we can use them
    // as entry/exit markers for the exception and base the signature on those addresses, the exeption class and name
    return [NSString stringWithFormat:@"%@-%@-%@", exception.class, exception.name, exception.reason];
}

// MARK: - Errors

+ (NSString*) errorReport:(NSError*) error {
    NSMutableString* report = [NSMutableString new];
    [report appendString:[NSString stringWithFormat:@"%@: %li\n\n%@", error.domain, (long)error.code, error.userInfo]];
    if ((error = [[error userInfo] objectForKey:NSUnderlyingErrorKey]) ) { // we have to go deeper
        [report appendString:[NSString stringWithFormat:@"\n\n- Underlying Error -\n\n"]];
        [report appendString:[self errorReport:error]];
    }
    return report;
}

+ (NSString*) errorSignature:(NSError*) error {
    return [NSString stringWithFormat:@"%@++%@++%li", error.class, error.domain, (long)error.code];
}

// MARK: - System Crash Reports

+ (NSArray*) systemCrashReports {
    NSMutableArray* reports = NSMutableArray.new;
    NSString* appName = NSBundle.mainBundle.infoDictionary[(id)kCFBundleExecutableKey];
    NSError* error = nil;

    // find the report directory in the users's library folder
    for (NSString* libraryDirectory in NSSearchPathForDirectoriesInDomains(NSLibraryDirectory,NSAllDomainsMask, YES)) {
        NSString* reportsPath = [libraryDirectory stringByAppendingPathComponent:@"Logs/DiagnosticReports"];
        
        // iStumbler_2014-12-07-130612_galaxy.crash for .e.g.
        for (NSString* fileName in [NSFileManager.defaultManager contentsOfDirectoryAtPath:reportsPath error:&error]) {
            if ([fileName rangeOfString:appName].location == 0) {
                [reports addObject:[reportsPath stringByAppendingPathComponent:fileName]];
            }
        }
    }
    
    // get a list of the filenames
    return reports;
}

+ (NSString*) latestSystemCrashReport {
    // process the list of filenames, from systemCrashReports, finde the most recent
    // iStumbler_2014-12-07-130612_galaxy.crash for .e.g.
    NSString* latest = nil;
    NSDate* latestDate = nil;
    for (NSString* filename in [ILReportWindow systemCrashReports]) { // when in doubt
        NSArray* components = [[filename lastPathComponent] componentsSeparatedByString:@"_"];
        NSString* reportDateString = [components objectAtIndex:1];
        NSDateFormatter* dateFormatter = [NSDateFormatter new];
        NSDate* reportDate = [dateFormatter dateFromString:reportDateString];
        
        if (!latestDate || [latestDate timeIntervalSinceDate:reportDate] > 0) {
            latestDate = reportDate;
            latest = filename;
        }
    }

    // check to see if it's aleaday been reported, though
    if ([ILReportWindow isFeatureEnabled:ILReportWindowSuppressDuplicatesKey]) {
        NSArray* signatures = [NSUserDefaults.standardUserDefaults arrayForKey:ILReportWindowReportedSignaturesKey];
        if (signatures && [signatures containsObject:latest]) {
            NSLog(@"%@ suppressing: %@", self.class, latest);
            latest = nil;
        }
    }

    return latest;
}

+ (NSString*) systemCrashReportSignature:(NSString*) filename {
    return filename; // make each crash unique by it's filename
}

+ (BOOL) clearSystemCrashReports {
    BOOL allClear = YES;
    for (NSString* reportPath in ILReportWindow.systemCrashReports) {
        NSError* trashError = nil;
        allClear = [NSFileManager.defaultManager trashItemAtURL:[NSURL fileURLWithPath:reportPath] resultingItemURL:nil error:&trashError];
        if (!allClear && trashError) {
            NSLog(@"ILReportWindow error deleting system crash reportes: %@", trashError.description);
        }
    }
    return allClear;
}

// MARK: - Screenshots
#if IL_APP_KIT

+ (NSImage*) screenshotWindow:(NSWindow*) window {
    CGWindowID windowID = (CGWindowID)[window windowNumber];
    CGWindowImageOption imageOptions = kCGWindowImageDefault;
    CGWindowListOption singleWindowListOptions = kCGWindowListOptionIncludingWindow;
    CGRect imageBounds = CGRectNull;
    CGImageRef windowImageRef = CGWindowListCreateImage(imageBounds, singleWindowListOptions, windowID, imageOptions);
    NSImage * windowImage = [[NSImage alloc] initWithCGImage:windowImageRef size:[window frame].size];
    [windowImage setCacheMode:NSImageCacheNever];

exit:
    CFRelease( windowImageRef);
    return windowImage;
}

+ (NSArray*) windowScreenshots {
    NSMutableArray* screenShots = [NSMutableArray new];
    for (NSWindow* window in [NSApp windows]) {
        if (![window isKindOfClass:NSClassFromString(@"NSCarbonMenuWindow")] // don't screenshot the menus
        &&  ![[window windowController] isKindOfClass:[ILReportWindow class]] // or this error report itself
        &&  [window isVisible]) { // ignore offscreen windows
            NSDictionary* windowInfo = @{
                ILReportWindowTitle: [window title],
                ILReportWindowFrame: NSStringFromRect([window frame]),
                ILReportWindowImage: [ILReportWindow screenshotWindow:window]
            };
            [screenShots addObject:windowInfo];
        }
    }
    return screenShots;
}

#endif

// MARK: - Utilities
#if IL_APP_KIT

// log show --info --debug --predicate 'process == "AppName" and senderImagePath endswith "AppName"' --last 12h --style syslog
+ (NSString*) fetchSyslog { // grep the syslog for any messages pertaining to us and return the messages {
    NSString* appName = NSBundle.mainBundle.executablePath.lastPathComponent;
    NSTask* grep = 	NSTask.new;
    NSPipe* output = NSPipe.new;
    NSString* predicate = [NSString stringWithFormat:@"process == \"%@\" and senderImagePath endswith \"%@\"", appName, appName];
    [grep setLaunchPath:@"/usr/bin/log"];
    [grep setArguments:@[@"show", @"--predicate", predicate, @"--last", @"1d", @"--info", @"--debug", @"--style", @"syslog"]];
    [grep setStandardInput:NSPipe.new];
    [grep setStandardOutput:output];
    [grep launch];
    NSString* logLines = [NSString.alloc initWithData:[[output fileHandleForReading] readDataToEndOfFile] encoding:NSUTF8StringEncoding];
    return logLines;
}

+ (void) restartApp {
    static int fatal_signals[] = {SIGABRT, SIGBUS, SIGFPE, SIGILL, SIGSEGV, SIGTRAP};
    static int fatal_signals_count = (sizeof(fatal_signals) / sizeof(fatal_signals[0]));
    
    // clear out all the fatal signal handlers, so we don't end up crashing all the way down
    for (int i = 0; i < fatal_signals_count; i++) {
        struct sigaction sa;
        
        memset(&sa, 0, sizeof(sa));
        sa.sa_handler = SIG_DFL;
        sigemptyset(&sa.sa_mask);
        
        sigaction(fatal_signals[i], &sa, NULL);
    }
    
    NSString* shellEscapedAppPath = [NSString stringWithFormat:@"'%@'", [NSBundle.mainBundle.bundlePath stringByReplacingOccurrencesOfString:@"'" withString:@"'\\''"]];
    NSString *script = [NSString stringWithFormat:@"(while /bin/kill -0 %d >&/dev/null; do /bin/sleep 0.1; done; /usr/bin/open %@) &", NSProcessInfo.processInfo.processIdentifier, shellEscapedAppPath];
    [[NSTask launchedTaskWithLaunchPath:@"/bin/sh" arguments:@[@"-c", script]] waitUntilExit];
    exit(1);
}
#endif

// MARK: -

+ (NSString*) byteSizeAsString:(NSInteger) fsSize {
    static const int KILO = 1024;
    
    if (fsSize == 0) {
        return NSLocalizedStringFromTableInBundle( @"", nil, [NSBundle bundleForClass:self.class], @"File size, for empty files and directories");
    }
    
    if (fsSize < KILO) {
        return [NSString stringWithFormat:NSLocalizedStringFromTableInBundle( @"%li Bytes", nil, [NSBundle bundleForClass:self.class], @"File size, for items that are less than 1 kilobyte"), (long)fsSize];
    }
    
    double numK = (double) fsSize / KILO;
    if (numK < KILO) {
        return [NSString stringWithFormat:NSLocalizedStringFromTableInBundle( @"%.1f KB", nil, [NSBundle bundleForClass:self.class], @"File size in Kilobytes"), numK];
    }
    
    double numMB = numK / KILO;
    if (numMB < KILO) {
        return [NSString stringWithFormat:NSLocalizedStringFromTableInBundle(@"%.1f MB", nil, [NSBundle bundleForClass:self.class], @"File size in Megabytes"), numMB];
    }
    
    double numGB = numMB / KILO;
    if (numGB < KILO) {
        return [NSString stringWithFormat:NSLocalizedStringFromTableInBundle( @"%.1f GB", nil, [NSBundle bundleForClass:self.class], @"File size in Gigabytes"), numGB];
    }
    
    double numTB = numGB / KILO;
    if (numTB < KILO) {
        return [NSString stringWithFormat:NSLocalizedStringFromTableInBundle( @"%.1f TB", nil, [NSBundle bundleForClass:self.class], @"File size in Terrabytes"), numTB];
    }
    
    double numPB = numTB / KILO;
    if (numPB < KILO) {
        return [NSString stringWithFormat:NSLocalizedStringFromTableInBundle( @"%.1f PB", nil, [NSBundle bundleForClass:self.class], @"File size in Petabytes"), numPB];
    }
    
    double numEB = numPB / KILO;
    if (numEB < KILO) {
        return [NSString stringWithFormat:NSLocalizedStringFromTableInBundle( @"%.1f EB", nil, [NSBundle bundleForClass:self.class], @"File size in Exabytes"), numEB];
    }
    
    return NSLocalizedStringFromTableInBundle(@"Large", nil, [NSBundle bundleForClass:self.class],  @"File size, for really large files");
}
/*
 @param array of plist entries (String, Number, Array, Dictionary, Data)
 @return array of plist entries but with all Data elements replaced with "%lu bytes"
 */
+ (NSArray*) filterDataFromArray:(NSArray*) array {
    NSMutableArray* filtered = NSMutableArray.new;

    for (id item in array) {
        if ([item isKindOfClass:NSData.class]) {
            [filtered addObject:[NSString stringWithFormat:@"<%@ data>", [self byteSizeAsString:[item length]]]];
        }
        else if ([item isKindOfClass:NSDictionary.class]) {
            [filtered addObject:[self filterDataFromDictionary:item]];
        }
        else if ([item isKindOfClass:NSArray.class]) {
            [filtered addObject:[self filterDataFromArray:item]];
        }
        else {
            [filtered addObject:item];
        }
    }
    return filtered;
}

/*
 @param plist an NSDictionary contianing plist entries (String, Number, Array, Dictionary, Data)
 @returns an NSDictionary with any NSData elements replaced with: "%lu bytes"
 */
+ (NSDictionary*) filterDataFromDictionary:(NSDictionary*) dictionary {
    NSMutableDictionary* filtered = NSMutableDictionary.new;

    for (NSString* key in dictionary.allKeys) {
        id value = [dictionary objectForKey:key];
        if ([value isKindOfClass:NSData.class]) {
            value = [NSString stringWithFormat:@"<%@ data>", [self byteSizeAsString:[value length]]];
        }
        else if ([value isKindOfClass:NSDictionary.class]) {
            value = [self filterDataFromDictionary:value];
        }
        else if ([value isKindOfClass:NSArray.class]) {
            value = [self filterDataFromArray:value];
        }
        [filtered setObject:value forKey:key];
    }

    return filtered;
}

// MARK: - Factory Methods

/// a report window from the platform's nib
+ (instancetype) reportWindow {
#if IL_APP_KIT
    return [ILReportWindow.alloc initWithWindowNibName:self.className];
#elif IL_UI_KIT
    return [ILReportWindow.alloc initWithNibName:NSStringFromClass(self) bundle:[NSBundle bundleForClass:self]];
#endif
}

+ (instancetype) windowForSystemCrashReport:(NSString*) crashReportPath {
    ILReportWindow* window = [self reportWindow];
    window.mode = ILReportWindowCrashMode;
    return window;
}

+ (instancetype) windowForCrashReport:(NSString*) crashReport signature:(NSString*) signature {
    ILReportWindow* window = [self reportWindow];
    window.mode = ILReportWindowCrashMode;
    window.crashReport = crashReport;
    window.crashSignature = signature;
    return window;
}

+ (instancetype) windowForError:(NSError*) error {
    ILReportWindow* window = [self reportWindow];
    window.mode = ([[error.userInfo objectForKey:ILReportWindowTreatErrorAsBugKey] boolValue] ? ILReportWindowBugMode : ILReportWindowErrorMode);
    window.error = error;
    return window;
}

+ (instancetype) windowForException:(NSException*) exception {
    ILReportWindow* window = [self reportWindow];
    window.mode = ILReportWindowExceptionMode;
    window.exception = exception;
    return window;
}

+ (instancetype) windowForBug {
    ILReportWindow* window = [self reportWindow];
    window.mode = ILReportWindowBugMode;
    return window;
}

+ (NSDictionary*) commentsAttributes {
    static NSDictionary* commentsAttributes;
    if (!commentsAttributes) {
#if IL_APP_KIT
        commentsAttributes = @{
            NSFontAttributeName: [ILFont fontWithName:@"Menlo" size:9],
            NSBackgroundColorAttributeName: ILColor.controlBackgroundColor,
            NSForegroundColorAttributeName: ILColor.controlTextColor
        };
#elif IL_UI_KIT // on the text view's background, in the system's colors
        commentsAttributes = @{
            NSFontAttributeName: [UIFont monospacedSystemFontOfSize:[UIFont preferredFontForTextStyle:UIFontTextStyleCaption1].pointSize weight:UIFontWeightRegular],
            NSForegroundColorAttributeName: UIColor.labelColor
        };
#endif
    }
    return commentsAttributes;
}

// MARK: - 

- (void) takeScreenshots {
#if IL_APP_KIT
    NSArray* screenshots = [ILReportWindow windowScreenshots]; // TODO process these for size, maybe 8-bit greyscale?
    for (NSDictionary* screenshot in screenshots) {
        [self.comments.textStorage appendAttributedString:[NSAttributedString.alloc initWithString:@"\n\n- Window Screenshot -\n\n" attributes:ILReportWindow.commentsAttributes]];

        for( NSString* key in @[ILReportWindowTitle, ILReportWindowFrame]) {
            NSString* comments = [NSString stringWithFormat:@"\t%@\t%@\n", ILLocalizedString(key), [screenshot objectForKey:key]];
            [self.comments.textStorage appendAttributedString:[NSAttributedString.alloc initWithString:comments attributes:ILReportWindow.commentsAttributes]];
        }

        NSImage* screenshotImage = [screenshot objectForKey:ILReportWindowImage];
        NSTextAttachmentCell* screenshotCell = [NSTextAttachmentCell.alloc initImageCell:screenshotImage];
        NSTextAttachment* attachment = [NSTextAttachment new];
        [attachment setAttachmentCell:screenshotCell];
        [self.comments.textStorage appendAttributedString:[NSAttributedString attributedStringWithAttachment:attachment]];
    }
#endif
}

- (NSString*) reportSignature {
    NSString* reportSignature = nil;

    if (self.mode == ILReportWindowCrashMode) {
        reportSignature = (self.crashSignature ?: [ILReportWindow latestSystemCrashReport]);
    }
    else if (self.mode == ILReportWindowExceptionMode) {
        reportSignature = [ILReportWindow exceptionSignature:self.exception];
    }
    else if (self.mode == ILReportWindowErrorMode) {
        reportSignature = [ILReportWindow errorSignature:self.error];
    }
    // else generate a a UUID or timestamp for a bug report?
    
    return reportSignature;
}

- (BOOL) checkConfig { // check for email or submit urls, one is enough {
    return [NSBundle.mainBundle.infoDictionary.allKeys containsObject:ILReportWindowSubmitURLKey];
}

- (void) runModal {
    NSString* reportSignature = self.reportSignature; // snapshot the value
    
    if ([NSUserDefaults.standardUserDefaults boolForKey:ILReportWindowIgnoreKey]
        && self.mode != ILReportWindowErrorMode && self.mode != ILReportWindowBugMode) {
        return; // quietly ignore crash and exception reports if the user doesn't care, the user asked for a bug report
    }
    else if (reportSignature && [ILReportWindow isFeatureEnabled:ILReportWindowSuppressDuplicatesKey]
      && [[NSUserDefaults.standardUserDefaults arrayForKey:ILReportWindowReportedSignaturesKey] containsObject:reportSignature]) {
        NSLog(@"%@ suppressing: %@", self.class, reportSignature);
        return;
    }
    
    if (self.checkConfig) {
        // clear the underlying exception handler
        self.exceptionHandler = NSGetUncaughtExceptionHandler();
        NSSetUncaughtExceptionHandler(nil);
        
#if IL_APP_KIT
        // reset the NSExceptionHandler delegate and mask
        self.exceptionDelegate = NSExceptionHandler.defaultExceptionHandler.delegate;
        self.exceptionMask = NSExceptionHandler.defaultExceptionHandler.exceptionHandlingMask;
        [NSExceptionHandler.defaultExceptionHandler setExceptionHandlingMask:0]; // can't have a throw in the middle
        [NSExceptionHandler.defaultExceptionHandler setDelegate:nil]; // can't have a throw in the middle
        
        // now it's safe to show the window, any issues in our code will be treated as if there is no handling, preventing recursion
        [super showWindow:self];
        [self.window orderFrontRegardless];
        self.modalSession = [NSApp beginModalSessionForWindow:self.window];
#elif IL_UI_KIT
        // present over the front-most view controller of the key window
        UIViewController* presenter = nil;
        for (UIScene* scene in UIApplication.sharedApplication.connectedScenes) {
            if ([scene isKindOfClass:UIWindowScene.class] && scene.activationState == UISceneActivationStateForegroundActive) {
                presenter = ((UIWindowScene*)scene).keyWindow.rootViewController;
                break;
            }
        }
        while (presenter.presentedViewController) {
            presenter = presenter.presentedViewController;
        }
        if (presenter) { // a sheet with cancel and send in its navigation bar
            UINavigationController* sheet = [UINavigationController.alloc initWithRootViewController:self];
            sheet.modalPresentationStyle = UIModalPresentationPageSheet;
            sheet.modalInPresentation = YES; // dismissed by cancel or send
            [presenter presentViewController:sheet animated:YES completion:nil];
        }
        else NSLog(@"%@ no window to present the report in", self.class);
#endif
    }
    else NSLog(@"%@ please configure a %@ in your apps Info.plist", self.class, ILReportWindowSubmitURLKey);
}

// TODO run modal for window with parameters 

- (void) prepareReportData {
    CFUUIDRef uuid = CFUUIDCreate(kCFAllocatorDefault);
    self.reportUUID = [NSString stringWithString:CFBridgingRelease(CFUUIDCreateString(kCFAllocatorDefault,uuid))];
    if(uuid) CFRelease(uuid);

}

// http://tools.ietf.org/html/rfc1867
// the user has apporved the url if it's not secure, go ahead and upload via http or https
// setup to post the form, generate a UUID for the report, create the boundary and attache the file if needed
- (void) postReportToWebServer:(NSURL*) approvedURL {
    BOOL multipart = NO;
    NSMutableURLRequest* uploadRequest = [NSMutableURLRequest new];
    [uploadRequest setURL:approvedURL];
    NSString* encodedComments = [self.comments.textStorage.string stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSMutableString* requestBody = [NSMutableString new];

    if (multipart) {
        NSString *boundary = [NSString stringWithFormat:@"++%@", self.reportUUID];
        NSString *boundaryLine = [NSString stringWithFormat:@"--%@\r\n", boundary];
        NSString *contentType = [NSString stringWithFormat:@"multipart/form-data; boundary=%@", boundary];
        
        // put the comments into the primary form-data field
        [uploadRequest addValue:contentType forHTTPHeaderField:@"Content-Type"];
        [requestBody appendString:boundaryLine];
        [requestBody appendString:@"Content-Disposition: form-data; name=\"comments\"\r\n\r\n"];
        [requestBody appendString:encodedComments];
        [requestBody appendString:@"\r\n"];

    
        // TODO send any text attachments in the report

        [requestBody appendString:boundaryLine];
        [requestBody appendString:@"\r\n"];
    }
    else {
        [uploadRequest addValue:@"text/plain" forHTTPHeaderField:@"Content-Type"];
        [requestBody appendString:encodedComments];
    }
    
    uploadRequest.cachePolicy = NSURLRequestReloadIgnoringCacheData;
    uploadRequest.HTTPShouldHandleCookies = NO;
    uploadRequest.timeoutInterval = 30;
    uploadRequest.HTTPMethod = @"POST";
    uploadRequest.HTTPBody = [requestBody dataUsingEncoding:NSUTF8StringEncoding]; // post data
    
    NSURLSession* session = [NSURLSession sessionWithConfiguration:NSURLSessionConfiguration.ephemeralSessionConfiguration delegate:self delegateQueue:nil];
    NSURLSessionUploadTask* upload = [session uploadTaskWithRequest:uploadRequest fromData:[requestBody dataUsingEncoding:NSUTF8StringEncoding]];
    [upload resume];
}

- (void) emailReportTo:(NSURL*) mailtoURL {
    
#ifdef SCRIPTING_SUPPORT
    /* set ourself as the delegate to receive any errors */
    // TODO extract text attachments and make them email attachments
    // mail.delegate = self;
    NSString* attachmentFilePath = nil;

    /* create a Scripting Bridge object for talking to the Mail application */
    MailApplication *mail = [SBApplication applicationWithBundleIdentifier:@"com.apple.Mail"];
    
    /* create a new outgoing message object */
    MailOutgoingMessage *emailMessage = [[[mail classForScriptingClass:@"outgoing message"] alloc] initWithProperties:
                                         [NSDictionary dictionaryWithObjectsAndKeys:
                                          [NSString stringWithFormat:@"Crash Report: %@", self.reportUUID], @"subject",
                                          self.comments.textStorage.string, @"content",
                                          nil]];
    
    /* add the object to the mail app  */
    [[mail outgoingMessages] addObject: emailMessage];
    
    /* set the sender, show the message */
    emailMessage.visible = YES;
    
    /* Test for errors */
    if ( [mail lastError] != nil )
        return;
    
    /* create a new recipient and add it to the recipients list */
    MailToRecipient *theRecipient = [[[mail classForScriptingClass:@"to recipient"] alloc] initWithProperties:
                                     [NSDictionary dictionaryWithObjectsAndKeys:
                                      mailtoURL.resourceSpecifier, @"address",
                                      nil]];
    [emailMessage.toRecipients addObject: theRecipient];
    
    /* Test for errors */
    if ( [mail lastError] != nil )
        return;
    
    /* add an attachment, if one was specified */
    
    if ( [attachmentFilePath length] > 0 ) {
        MailAttachment *theAttachment;
        
        theAttachment = [[[mail classForScriptingClass:@"attachment"] alloc] initWithProperties:
                         [NSDictionary dictionaryWithObjectsAndKeys:
                          [NSURL URLWithString:attachmentFilePath], @"fileName",
                          nil]];
        
        /* add it to the list of attachments */
        [[emailMessage.content attachments] addObject: theAttachment];
        
        /* Test for errors */
        if ( [mail lastError] != nil )
            return;
    }
    /* send the message */
    [emailMessage send];
#endif
    [self closeAfterReportComplete];
}

- (void) sendReport {
    // get the submission url
    NSURL* url = [NSURL URLWithString:NSBundle.mainBundle.infoDictionary[ILReportWindowSubmitURLKey]];

    if (!url) {
        NSLog(@"%@ %@must be set to send a report!", self.class, ILReportWindowSubmitURLKey);
#if IL_APP_KIT
        [self close]; // developer error, immediate close
#endif
        return;
    }
    
    // create the UUID for the report
    self.reportUUID = NSUUID.new.UUIDString;
    
    /* if it's a mailto: create an email message with the support address
    if ([url.scheme isEqualToString:@"mailto"]) {
        [self emailReportTo:url];
    }
    else */
    if ([url.scheme isEqualToString:@"https"]) { // if it's HTTPS post the crash report immediatly
        [self postReportToWebServer:url];
    }
    else if ([url.scheme isEqualToString:@"http"]) { // it it's *just* HTTP prompt the user for permission to send in the clear
#if IL_APP_KIT
        NSString* appName = [NSBundle.mainBundle.infoDictionary objectForKey:(NSString*)kCFBundleNameKey];
        NSAlert* plaintextAlert = NSAlert.new;
        plaintextAlert.alertStyle = NSAlertStyleCritical;
        plaintextAlert.messageText = ILLocalizedString(ILReportWindowInsecureConnectionString);
        plaintextAlert.informativeText = [NSString stringWithFormat:ILLocalizedString(ILReportWindowInsecureConnectionInformationString), appName];
        [plaintextAlert addButtonWithTitle:ILLocalizedString(ILReportWindowSendString)];
        [plaintextAlert addButtonWithTitle:ILLocalizedString(ILReportWindowCancelString)];

        [plaintextAlert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse returnCode) {
            if (returnCode == NSAlertFirstButtonReturn) {
                [self close]; // this is a user cancel, immediate close
            }
            else if (returnCode == NSAlertSecondButtonReturn) {
                [self postReportToWebServer:url];
            }
        }];
#endif
    }
    else {
#if IL_APP_KIT
        NSBeep();
        NSLog(@"%@ unkown scheme: %@ comments:\n\n%@", self.class, url, self.comments.textStorage.string);
        [self close]; // invalid scheme in config, developer error, immediate close
#endif
    }
}

- (void) closeAfterReportComplete {
    // assuming everything went well, trash the latest system crash report
    NSString* lastCrashReport = [ILReportWindow latestSystemCrashReport];
    if (lastCrashReport) {
        NSFileManager* fm = [NSFileManager defaultManager];
        NSError* error = nil;
        NSURL* trashed = nil;
        if(![fm trashItemAtURL:[NSURL fileURLWithPath:lastCrashReport] resultingItemURL:&trashed error:&error]) {
            NSLog(@"%@ error %@ moving %@ to trash %@", self.class, error, lastCrashReport, trashed);
        }
    }

    // if we want to auto-submit an error or exception, then start a timer before restarting the app
    if ([NSUserDefaults.standardUserDefaults boolForKey:ILReportWindowAutoSubmitKey]
     && (self.mode == ILReportWindowErrorMode || self.mode == ILReportWindowExceptionMode)) {
        NSDictionary* info = [NSBundle.mainBundle infoDictionary];
        self.autoRestartSeconds = ([info.allKeys containsObject:ILReportWindowAutoRestartSecondsKey]
                               ? [info[ILReportWindowAutoRestartSecondsKey] unsignedIntegerValue]
                               : 60); // default to one minute

        self.autoRestartTimer = [NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(autoRestartTimer:) userInfo:nil repeats:YES];
        self.send.enabled = YES; // enabled so the user can skip the timer
#if IL_APP_KIT
        self.remember.enabled = YES; // enabled so the user can skip the timer
#endif
    }
    else if( self.mode == ILReportWindowErrorMode || self.mode == ILReportWindowExceptionMode) { // user prompted hit submit button
#if defined(DEBUG) || !IL_APP_KIT
        exit(-1); // an iOS app can't relaunch itself
#else
        [ILReportWindow restartApp];
#endif
    }
    else {
#if IL_APP_KIT
        [self close]; // just close in the case of a crash or bug report
#elif IL_UI_KIT
        [self dismissViewControllerAnimated:YES completion:nil];
#endif
    }
}

// MARK: - NSNibAwakening

- (void) awakeFromNib {
    [super awakeFromNib];
#if IL_APP_KIT
    [self setupReport];
#endif
}

/// fill in the window for the report's mode and gather the report, from the window's nib on the Mac, when the view loads on iOS
- (void) setupReport {
    // setup the headline from the app name and event message
    NSString* appName = [NSBundle.mainBundle.infoDictionary objectForKey:(NSString*)kCFBundleNameKey];
 
    // setup the username and email fields for uesrs we know them from
    NSString* defaultsUsername = [NSUserDefaults.standardUserDefaults stringForKey:ILReportWindowUserFullNameKey];
    NSString* defaultsEmail = [NSUserDefaults.standardUserDefaults stringForKey:ILReportWindowUserEmailKey];

    if (defaultsUsername) {
#if IL_APP_KIT
        self.fullname.stringValue = defaultsUsername;
#elif IL_UI_KIT
        self.fullname.text = defaultsUsername;
#endif
    }
    
    if (defaultsEmail) {
#if IL_APP_KIT
        self.emailaddress.stringValue = defaultsEmail;
#elif IL_UI_KIT
        self.emailaddress.text = defaultsEmail;
#endif
    }
    
    // setup the window depending on the report mode
    if (self.mode == ILReportWindowCrashMode) {
#if IL_APP_KIT
        self.window.title = ILLocalizedString(ILReportWindowCrashReportString);
        self.screenshots.state = NSControlStateValueOff;
        self.screenshots.enabled = NO;
#endif
        self.send.title = ILLocalizedString(ILReportWindowSendString);
        self.headline.text = [NSString stringWithFormat:@"%@ %@", appName, ILLocalizedString(ILReportWindowCrashedString)];
        self.subhead.text = ILLocalizedString(ILReportWindowReportDispositionString);
    }
    else if (self.mode == ILReportWindowErrorMode) {
#if IL_APP_KIT
        self.window.title = ILLocalizedString(ILReportWindowErrorReportString);
#endif

        if (self.error && self.error.localizedDescription) { // add the description to the headline
            self.headline.text = [NSString stringWithFormat:@"%@ %@: %@",
                appName, ILLocalizedString(ILReportWindowReportedErrorString), self.error.localizedDescription];
        }
        else {
            self.headline.text = [NSString stringWithFormat:@"%@ %@", appName, ILLocalizedString(ILReportWindowReportedErrorString)];
        }

        if (self.error && self.error.localizedFailureReason) { // add the failure reason to the disposition
            self.subhead.text = [NSString stringWithFormat:@"%@\n%@",
                self.error.localizedFailureReason, ILLocalizedString(ILReportWindowErrorDispositionString)];
        }
        else {
            self.subhead.text = ILLocalizedString(ILReportWindowErrorDispositionString);
        }

        self.send.title = ILLocalizedString(ILReportWindowRestartString);
        self.cancel.title = ILLocalizedString(ILReportWindowIgnoreString);
#if IL_APP_KIT
        self.screenshots.state = NSControlStateValueOn;
        self.screenshots.enabled = YES;
#endif
    }
    else if (self.mode == ILReportWindowExceptionMode) {
#if IL_APP_KIT
        self.window.title = ILLocalizedString(ILReportWindowExceptionReportString);
#endif
        self.headline.text = [NSString stringWithFormat:@"%@ %@", appName, ILLocalizedString(ILReportWindowRaisedExceptionString)];
        self.subhead.text = ILLocalizedString(ILReportWindowErrorDispositionString);
        self.send.title = ILLocalizedString(ILReportWindowRestartString);
        self.cancel.title = ILLocalizedString(ILReportWindowIgnoreString);
#if IL_APP_KIT
        self.screenshots.state = NSControlStateValueOn;
        self.screenshots.enabled = YES;
#endif
    }
    else { // assume it's ILReportWindowBugMode
#if IL_APP_KIT
        self.window.title = ILLocalizedString(ILReportWindowBugReportString);
#endif
        self.headline.text = [NSString stringWithFormat:@"%@ %@", ILLocalizedString(ILReportWindowReportingBugString), appName];
        self.subhead.text = ILLocalizedString(ILReportWindowBugDispositionString);
        self.send.title = ILLocalizedString(ILReportWindowReportString);
#if IL_APP_KIT
        self.remember.hidden = YES; // automatic bug reporting *would* be an amazing feature though
        self.screenshots.state = NSControlStateValueOff;
        self.screenshots.enabled = YES;
#endif
    }

#if IL_APP_KIT
    // set the screenshots enabled based on app plist and user preference, show it as enabled
    if ([ILReportWindow isFeatureEnabled:ILReportWindowIncludeWindowScreenshotsKey]) {
        self.screenshots.enabled = YES;
        self.screenshots.state = NSControlStateValueOn;
    }

    [self.progress startAnimation:self];
#endif

    self.status.text = NSLocalizedStringFromTableInBundle(@"Building Report…", nil, [NSBundle bundleForClass:self.class], @"Building Report… Status");
    self.comments.editable = NO;
    self.send.enabled = NO;
#if IL_APP_KIT
    self.remember.enabled = NO;
#endif

    // fill in the comments section, replacing the nib's sample text
    [self.comments.textStorage setAttributedString:[NSAttributedString.alloc initWithString:@""]];
    [self.comments.textStorage appendAttributedString:[NSAttributedString.alloc initWithString:ILLocalizedString(ILReportWindowCommentsString) attributes:ILReportWindow.commentsAttributes]];
    
    // if the error wasn't explicity set, grab the last one
    if (self.error) {
        [self.comments.textStorage appendAttributedString:[NSAttributedString.alloc initWithString:@"\n\n- Error -\n\n" attributes:ILReportWindow.commentsAttributes]];
        [self.comments.textStorage appendAttributedString:[NSAttributedString.alloc initWithString:[ILReportWindow errorReport:self.error] attributes:ILReportWindow.commentsAttributes]];
    }
    
    if (self.exception) {
        [self.comments.textStorage appendAttributedString:[NSAttributedString.alloc initWithString:@"\n\n- Exception -\n\n" attributes:ILReportWindow.commentsAttributes]];
        [self.comments.textStorage appendAttributedString:[NSAttributedString.alloc initWithString:[ILReportWindow exceptionReport:self.exception] attributes:ILReportWindow.commentsAttributes]];
    }

    if (self.crashReport) { // a report the app collected, e.g. from MetricKit
        [self.comments.textStorage appendAttributedString:[NSAttributedString.alloc initWithString:@"\n\n- Crash Report -\n\n" attributes:ILReportWindow.commentsAttributes]];
        [self.comments.textStorage appendAttributedString:[NSAttributedString.alloc initWithString:self.crashReport attributes:ILReportWindow.commentsAttributes]];
    }

    if ([ILReportWindow isFeatureEnabled:ILReportWindowIncludeDefaultsKey]) {
        NSDictionary* defaultsDictionary = [NSUserDefaults.standardUserDefaults persistentDomainForName:[[NSBundle mainBundle] bundleIdentifier]];
        defaultsDictionary = [self.class filterDataFromDictionary:defaultsDictionary];
        NSString* defaultsString = [defaultsDictionary description];
        [self.comments.textStorage appendAttributedString:[NSAttributedString.alloc initWithString:@"\n\n- Application Defaults -\n\n" attributes:ILReportWindow.commentsAttributes]];
        [self.comments.textStorage appendAttributedString:[NSAttributedString.alloc initWithString:defaultsString attributes:ILReportWindow.commentsAttributes]];
    }
    
    // following report segments might take some time to gather, create a serial queue

    self.gatherQueue = [NSOperationQueue new];
    self.gatherQueue.maxConcurrentOperationCount = 1;

#if IL_APP_KIT // iOS apps can't read the system's crash reports, the app passes its own in crashReport
    // gather crash reports
    [self.gatherQueue addOperationWithBlock:^{
        NSString* reportPath = [ILReportWindow latestSystemCrashReport];
        if (reportPath) {
            [[NSOperationQueue mainQueue] addOperationWithBlock:^{
                [self.comments.textStorage appendAttributedString:[NSAttributedString.alloc initWithString:@"\n\n- Latest Crash Report -\n\n" attributes:ILReportWindow.commentsAttributes]];

                [self.comments.textStorage appendAttributedString:[NSAttributedString.alloc initWithString:[NSString stringWithFormat:@"\t%@\n",reportPath] attributes:ILReportWindow.commentsAttributes]];

                NSString* reportContents = [NSString stringWithContentsOfFile:reportPath encoding:NSUTF8StringEncoding error:nil];
                [self.comments.textStorage appendAttributedString:[NSAttributedString.alloc initWithString:[NSString stringWithFormat:@"\n%@\n",reportContents] attributes:ILReportWindow.commentsAttributes]];
            }];
        }
    }];
    
    // list of system crash reports
    [self.gatherQueue addOperationWithBlock:^{
        NSArray* crashReports = [ILReportWindow systemCrashReports];
        
        if (crashReports && crashReports.count > 0) {
            [[NSOperationQueue mainQueue] addOperationWithBlock:^{
                [self.comments.textStorage appendAttributedString:[NSAttributedString.alloc initWithString:@"\n\n- Crash Reports -\n\n" attributes:ILReportWindow.commentsAttributes]];

                for (NSString* reportPath in crashReports) {
                    [self.comments.textStorage appendAttributedString:[NSAttributedString.alloc initWithString:[NSString stringWithFormat:@"\t%@\n",reportPath] attributes:ILReportWindow.commentsAttributes]];
                }
            }];
        }
    }];
#endif

    if ([ILReportWindow isFeatureEnabled:ILReportWindowIncludeWindowScreenshotsKey]) {
        [self.gatherQueue addOperationWithBlock:^{
            [self takeScreenshots];
        }];
    }

#if IL_APP_KIT
    // if the keys are set in the main bundle info keys, include the syslog and user defaults
    if ([ILReportWindow isFeatureEnabled:ILReportWindowIncludeSyslogKey]) {
        [self.gatherQueue addOperationWithBlock:^{
            NSString* logString = [ILReportWindow fetchSyslog];
            if (logString && logString.length > 0) {
                [[NSOperationQueue mainQueue] addOperationWithBlock:^{
                    [self.comments.textStorage appendAttributedString:[NSAttributedString.alloc initWithString:@"\n\n- System Log -\n\n" attributes:ILReportWindow.commentsAttributes]];
                    [self.comments.textStorage appendAttributedString:[NSAttributedString.alloc initWithString:logString attributes:ILReportWindow.commentsAttributes]];
                }];
            }
        }];
    }
#endif

    // add this to the end of the gather queue, so that the UI will enable when other opations are complete
    [self.gatherQueue addOperationWithBlock:^{
        [[NSOperationQueue mainQueue] addOperationWithBlock:^{
            if ([ILReportWindow isFeatureEnabled:ILReportWindowSuppressDuplicatesKey]) {
                // record the signature now, so that if user cancels, they won't be prompted again
                NSString* reportSignature = [self reportSignature];
                if (reportSignature) {
                    NSArray* reported = [NSUserDefaults.standardUserDefaults arrayForKey:ILReportWindowReportedSignaturesKey];
                    if (reported) {
                        if (![reported containsObject:reportSignature]) {
                            reported = [reported arrayByAddingObject:reportSignature];
                        }
                    }
                    else {
                        reported = @[reportSignature];
                    }
                    
                    [NSUserDefaults.standardUserDefaults setObject:reported forKey:ILReportWindowReportedSignaturesKey];
                    [NSUserDefaults.standardUserDefaults synchronize]; // imporant cause we might quit the app next
                }
            }

            self.status.text = @"";
            self.comments.editable = YES;
#if IL_APP_KIT
            self.remember.enabled = YES;
#endif
            self.send.enabled = YES;
            [self.progress stopAnimating];
            // select the 'please enter any notes' line for replacment
            [self.comments setSelectedRange:NSMakeRange(0, [self.comments.textStorage.string rangeOfCharacterFromSet:[NSCharacterSet newlineCharacterSet]].location)];

            // automatically submit if configured to do so
            if ([NSUserDefaults.standardUserDefaults boolForKey:ILReportWindowAutoSubmitKey]) {
#if IL_APP_KIT
                self.remember.state = NSControlStateValueOn;
#endif
                if (self.mode != ILReportWindowBugMode) { // present the window and send the report, showing them that we're doing it, they can canel and add comments
                    [self performSelector:@selector(onSend:) withObject:self afterDelay:0];
                }
            }
#if IL_APP_KIT
            else self.remember.state = NSControlStateValueOff;
#endif
        }];
    }];
}

#if IL_UI_KIT
// MARK: - UIViewController

/// a view controller's nib doesn't awaken its owner's report, set it up when the view loads,
/// then lay out the nib's controls as an inset grouped form, with cancel and send in the navigation bar
- (void) viewDidLoad {
    [super viewDidLoad];
    [self setupReport];
    [self layoutForm];
}

- (void) layoutForm {
    UIView* root = self.view;
    UILabel* commentsCaption = [root viewWithTag:3];
    for (UIView* subview in root.subviews.copy) { // drop the nib's layout
        [subview removeFromSuperview];
    }
    root.backgroundColor = UIColor.systemGroupedBackgroundColor;

    // the headline is the title, cancel and send are in the navigation bar, enabled as the buttons are
    self.navigationItem.title = self.headline.text;
    UIBarButtonItem* cancelItem = [UIBarButtonItem.alloc initWithTitle:[self.cancel titleForState:UIControlStateNormal]
        style:UIBarButtonItemStylePlain target:self action:@selector(onCancel:)];
    UIBarButtonItem* sendItem = [UIBarButtonItem.alloc initWithTitle:[self.send titleForState:UIControlStateNormal]
        style:UIBarButtonItemStyleDone target:self action:@selector(onSend:)];
    sendItem.enabled = self.send.enabled;
    self.navigationItem.leftBarButtonItem = cancelItem;
    self.navigationItem.rightBarButtonItem = sendItem;
    [self.send addObserver:self forKeyPath:@"enabled" options:0 context:NULL];
    [self.cancel addObserver:self forKeyPath:@"enabled" options:0 context:NULL];

    // the subhead explains what's sent
    self.subhead.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.subhead.textColor = UIColor.secondaryLabelColor;
    self.subhead.numberOfLines = 0;

    // name and email in one rounded group, like a settings section
    self.fullname.borderStyle = UITextBorderStyleNone;
    self.fullname.textContentType = UITextContentTypeName;
    self.emailaddress.borderStyle = UITextBorderStyleNone;
    self.emailaddress.textContentType = UITextContentTypeEmailAddress;
    self.emailaddress.keyboardType = UIKeyboardTypeEmailAddress;
    self.emailaddress.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.emailaddress.autocorrectionType = UITextAutocorrectionTypeNo;
    UIView* separator = UIView.new;
    separator.backgroundColor = UIColor.separatorColor;
    UIStackView* fields = [UIStackView.alloc initWithArrangedSubviews:@[self.fullname, separator, self.emailaddress]];
    fields.axis = UILayoutConstraintAxisVertical;
    fields.layoutMarginsRelativeArrangement = YES;
    fields.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(0, 16, 0, 0);
    fields.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    fields.layer.cornerRadius = 10;

    // the comments and the report below them
    commentsCaption.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    commentsCaption.textColor = UIColor.secondaryLabelColor;
    commentsCaption.numberOfLines = 0;
    self.comments.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    self.comments.layer.cornerRadius = 10;
    self.comments.textContainerInset = UIEdgeInsetsMake(12, 12, 12, 12);

    // the progress and status while the report is gathered and sent
    self.progress.hidesWhenStopped = YES;
    self.status.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.status.textColor = UIColor.secondaryLabelColor;
    UIStackView* statusRow = [UIStackView.alloc initWithArrangedSubviews:@[self.progress, self.status]];
    statusRow.spacing = 8;

    UIStackView* form = [UIStackView.alloc initWithArrangedSubviews:@[self.subhead, fields, commentsCaption ?: UIView.new, self.comments, statusRow]];
    form.axis = UILayoutConstraintAxisVertical;
    form.spacing = 8;
    [form setCustomSpacing:24 afterView:self.subhead];
    [form setCustomSpacing:24 afterView:fields];
    form.layoutMarginsRelativeArrangement = YES;
    form.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(16, 20, 16, 20);
    form.translatesAutoresizingMaskIntoConstraints = NO;
    [root addSubview:form];

    for (UIView* view in @[self.fullname, self.emailaddress, separator, self.subhead, commentsCaption ?: UIView.new, self.comments, statusRow]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
    }
    [NSLayoutConstraint activateConstraints:@[
        [form.topAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.topAnchor],
        [form.leadingAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.leadingAnchor],
        [form.trailingAnchor constraintEqualToAnchor:root.safeAreaLayoutGuide.trailingAnchor],
        [form.bottomAnchor constraintEqualToAnchor:root.keyboardLayoutGuide.topAnchor], // the comments shrink above the keyboard
        [self.fullname.heightAnchor constraintGreaterThanOrEqualToConstant:44],
        [self.emailaddress.heightAnchor constraintGreaterThanOrEqualToConstant:44],
        [separator.heightAnchor constraintEqualToConstant:1.0 / UIScreen.mainScreen.scale],
        [self.comments.heightAnchor constraintGreaterThanOrEqualToConstant:120]
    ]];
    [self.comments setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisVertical];
    [self.comments setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisVertical];
}

/// keep the navigation bar's cancel and send enabled as the buttons are
- (void) observeValueForKeyPath:(NSString*) keyPath ofObject:(id) object change:(NSDictionary*) change context:(void*) context {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.navigationItem.rightBarButtonItem.enabled = self.send.enabled;
        self.navigationItem.leftBarButtonItem.enabled = self.cancel.enabled;
    });
}

- (void) dealloc {
    if (self.navigationItem.rightBarButtonItem) {
        [self.send removeObserver:self forKeyPath:@"enabled"];
        [self.cancel removeObserver:self forKeyPath:@"enabled"];
    }
}
#endif

// MARK: - NSWindowDelegate
#if IL_APP_KIT
- (void)windowWillClose:(NSNotification *)notification {
    if (self.gatherQueue) {
        [self.gatherQueue waitUntilAllOperationsAreFinished];
    }

    if (self.modalSession) {
        [NSApp endModalSession:self.modalSession];
        [[NSExceptionHandler defaultExceptionHandler] setDelegate:self.exceptionDelegate];
        [[NSExceptionHandler defaultExceptionHandler] setExceptionHandlingMask:self.exceptionMask];
        NSSetUncaughtExceptionHandler(self.exceptionHandler);
        self.exceptionDelegate = nil;
    }
}
#endif

// MARK: - IBActions

- (IBAction)onCancel:(id)sender {
#if IL_APP_KIT
    if (self.remember.state ) {
        [NSUserDefaults.standardUserDefaults setBool:YES forKey:ILReportWindowAutoSubmitKey];
    }
    else {
        [NSUserDefaults.standardUserDefaults removeObjectForKey:ILReportWindowAutoSubmitKey];
    }
#endif

    // are we currently sending? stop that
    self.comments.editable = YES;
#if IL_APP_KIT
    self.remember.enabled = YES;
#endif
    self.send.enabled = YES;
    self.status.text = @"";
    [self.progress stopAnimating];
    
#if IL_APP_KIT
    [self close]; // user canceled or ignored, immediate close
#elif IL_UI_KIT
    [self dismissViewControllerAnimated:YES completion:nil];
#endif
}

- (IBAction)onSend:(id)sender {
#if IL_APP_KIT
    if (self.remember.state ) {
        [NSUserDefaults.standardUserDefaults setBool:YES forKey:ILReportWindowAutoSubmitKey];
    }
    else {
        [NSUserDefaults.standardUserDefaults removeObjectForKey:ILReportWindowAutoSubmitKey];
    }
#endif

    // update the provided name and email if they differ from the defualts
    NSString* providedName = self.fullname.text;
    NSString* providedEmail = self.emailaddress.text;

    if (![providedName isEqualToString:[NSUserDefaults.standardUserDefaults stringForKey:ILReportWindowUserFullNameKey]]) {
        [NSUserDefaults.standardUserDefaults setObject:providedName forKey:ILReportWindowUserFullNameKey];
    }
    
    if (![providedEmail isEqualToString:[NSUserDefaults.standardUserDefaults stringForKey:ILReportWindowUserEmailKey]]) {
        [NSUserDefaults.standardUserDefaults setObject:providedEmail forKey:ILReportWindowUserEmailKey];
    }
    
    // if the auto-restart timer is counting down, we've already submitted the report
    if (self.autoRestartTimer) { // advance it to the end and fire it
        self.autoRestartSeconds = 1;
        [self autoRestartTimer:self.autoRestartTimer];
    }
    else { // user want's us to submit
        // start the progress indicator and disable various controls
        [self.progress startAnimating];
        self.comments.editable = NO;
#if IL_APP_KIT
        self.remember.enabled = NO;
#endif
        self.send.enabled = NO;

        // perform the upload
        [self sendReport];
    }
}

// MARK: - NSTimer

- (void) autoRestartTimer:(NSTimer*) timer {
    if( --self.autoRestartSeconds == 0 ) { // decrement and check
        [timer invalidate];
        self.autoRestartTimer = nil;
#ifdef DEBUG
        exit(-1);
#elif IL_APP_KIT
        [ILReportWindow restartApp];
#endif
    }
    else {
        self.status.text = [NSString stringWithFormat:@"%@ %lu %@",
            ILLocalizedString(ILReportWindowRestartInString),
            self.autoRestartSeconds,
            ILLocalizedString(ILReportWindowSecondsString)];
    }
}

// MARK: - NSURLSessionTaskDelegate

- (void) URLSession:(NSURLSession*)session
    task:(NSURLSessionTask*)task
    willPerformHTTPRedirection:(NSHTTPURLResponse*)redirect
    newRequest:(NSURLRequest*)request
    completionHandler:(void (^)(NSURLRequest* _Nullable))completionHandler {
    if (redirect && (redirect.statusCode == 302)) { // we got redirected
        //  display the page to the user
        NSLog(@"%@ error submitting a report: %li redirect: %@", self.class, (long)self.response.statusCode, redirect.URL);
#if IL_APP_KIT
        [NSWorkspace.sharedWorkspace openURL:redirect.URL];
#elif IL_UI_KIT
        [UIApplication.sharedApplication openURL:redirect.URL options:@{} completionHandler:nil];
#endif
    }
}

- (void) URLSession:(NSURLSession*)session
    task:(NSURLSessionTask*)task
    didSendBodyData:(int64_t)bytesSent
    totalBytesSent:(int64_t)totalBytesSent
    totalBytesExpectedToSend:(int64_t)totalBytesExpectedToSend {
    self.status.text = [NSString stringWithFormat:@"%@/%@ %C",
        [ILReportWindow byteSizeAsString:totalBytesSent],
        [ILReportWindow byteSizeAsString:totalBytesExpectedToSend],
        0x2191]; // UPWARDS ARROW Unicode: U+2191, UTF-8: E2 86 91
#if DEBUG
    NSLog(@"%@ post: %li/%li bytes", self.class, (long)totalBytesSent,(long)totalBytesExpectedToSend);
#endif
}

- (void) URLSession:(NSURLSession*)session task:(NSURLSessionTask*)task didCompleteWithError:(NSError*)error {
    if (!NSThread.isMainThread) { // the session's delegate queue is in the background, the window is updated on the main queue
        dispatch_async(dispatch_get_main_queue(), ^{
            [self URLSession:session task:task didCompleteWithError:error];
        });
        return;
    }

    if ([task.response isKindOfClass:[NSHTTPURLResponse class]]) {
        NSHTTPURLResponse* httpResponse = (NSHTTPURLResponse*)task.response;
        
        if (httpResponse.statusCode == 200) { // OK!
            self.status.text = [NSString stringWithFormat:@"%C", 0x2713]; // CHECK MARK Unicode: U+2713, UTF-8: E2 9C 93
            [self closeAfterReportComplete];
        }
        else { // not ok, present error
            [self.progress stopAnimating];
            self.status.text = [NSString stringWithFormat:@"%li %C", (long)httpResponse.statusCode, 0x274C]; // CROSS MARK Unicode: U+274C
            [NSUserDefaults.standardUserDefaults setBool:NO forKey:ILReportWindowAutoSubmitKey]; // disable auto-submit
        }
    }
}

// MARK: - NSURLSessionDataDelegate

- (void) URLSession:(NSURLSession*)session dataTask:(NSURLSessionDataTask*)dataTask didReceiveData:(NSData*)data {
    [self.responseBody appendData:data];
    self.status.text = [NSString stringWithFormat:@"%@ %C",
        [ILReportWindow byteSizeAsString:self.responseBody.length],
        0x2193]; //↓ DOWNWARDS ARROW Unicode: U+2193, UTF-8: E2 86 93
#if DEBUG
    NSLog(@"%@ read: %li bytes from: %@", self.class, (unsigned long)self.responseBody.length, dataTask.currentRequest.URL);
#endif
}

#if 0
// MARK: - 

//
- (void) connection:(NSURLConnection *)connection didReceiveResponse:(NSURLResponse *)URLresponse {
    if ([URLresponse isKindOfClass:NSHTTPURLResponse.class]) {
        self.response = (NSHTTPURLResponse*)URLresponse;
    }
}

//
- (void) connection:(NSURLConnection *)connection
    didSendBodyData:(NSInteger)bytesWritten
    totalBytesWritten:(NSInteger)totalBytesWritten
    totalBytesExpectedToWrite:(NSInteger)totalBytesExpectedToWrite {
    self.status.text = [NSString stringWithFormat:@"%@/%@ %C",
        [ILReportWindow byteSizeAsString:totalBytesWritten],
        [ILReportWindow byteSizeAsString:totalBytesExpectedToWrite],
        0x2191]; // UPWARDS ARROW Unicode: U+2191, UTF-8: E2 86 91
#if DEBUG
    NSLog(@"%@ post: %li/%li bytes", self.class, (long)totalBytesWritten,(long)totalBytesExpectedToWrite);
#endif
}

- (void)connection:(NSURLConnection *)connection didReceiveData:(NSData *)data {
    [self.responseBody appendData:data];
    self.status.text = [NSString stringWithFormat:@"%@ %C",
        [ILReportWindow byteSizeAsString:self.responseBody.length],
        0x2193]; //↓ DOWNWARDS ARROW Unicode: U+2193, UTF-8: E2 86 93
#if DEBUG
    NSLog(@"%@ read: %li bytes from: %@", self.class, (unsigned long)self.responseBody.length, connection.currentRequest.URL);
#endif
}

/* intercept redirects (we don't need to load the resulting page ourselves), if there was an error ask the workspace to open the URL */
- (NSURLRequest*) connection:(NSURLConnection*) connection willSendRequest:(NSURLRequest*) request redirectResponse:(NSURLResponse*) redirect {
    if (redirect && self.response.statusCode == 302 ) { // we got redirected
        //  display the page to the user
        NSLog(@"%@ error submitting a report: %li redirect: %@", self.class, (long)self.response.statusCode, redirect.URL);
#if IL_APP_KIT
        [NSWorkspace.sharedWorkspace openURL:redirect.URL];
#endif
        return nil;
        }
    }
    
    return request; // just return the request, either everything is OK or the web browser is showing the error
}

- (void)connectionDidFinishLoading:(NSURLConnection *) connection {
#if DEBUG
    NSLog(@"%@ report submitted status: %li from: %@", self.class, (long)self.response.statusCode, connection.currentRequest.URL);
#endif
    //    NSString* bodyString = [[NSString alloc] initWithData:self.responseBody encoding:NSUTF8StringEncoding];
    //    NSLog(@"%@ response body: %@", bodyString);
    
    if (self.response.statusCode == 200 ) { // OK!
        self.status.text = [NSString stringWithFormat:@"%C", 0x2713]; // CHECK MARK Unicode: U+2713, UTF-8: E2 9C 93
        [self closeAfterReportComplete];
    }
    else { // not ok, present error
        [self.progress stopAnimating];
        self.status.text = [NSString stringWithFormat:@"%li %C", (long)self.response.statusCode, 0x274C]; // CROSS MARK Unicode: U+274C
        [NSUserDefaults.standardUserDefaults setBool:NO forKey:ILReportWindowAutoSubmitKey]; // disable auto-submit
    }
}

- (void)connection:(NSURLConnection *)connection didFailWithError:(NSError *)connectionError {
#if IL_APP_KIT
    NSBeep();
#endif
    self.status.text = [NSString stringWithFormat:@"%C", 0x274C]; // CROSS MARK Unicode: U+274C
    
    if (connectionError) { // log it to the console
        NSLog(@"%@ connection to: %@ failed: %@", self.class, connection.currentRequest.URL, [ILReportWindow errorReport:connectionError]);
        [self.comments.textStorage appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n\n- Error -\n\n" attributes:ILReportWindow.commentsAttributes]];
        [self.comments.textStorage appendAttributedString:[[NSAttributedString alloc] initWithString:[ILReportWindow errorReport:connectionError] attributes:ILReportWindow.commentsAttributes]];
    }
}

- (BOOL)connectionShouldUseCredentialStorage:(NSURLConnection *)connection {
    return NO;
}
#endif

@end

/* Copyright © 2014-2018, Alf Watt (alf@istumbler.net) Avaliale under MIT Style license in README.md */

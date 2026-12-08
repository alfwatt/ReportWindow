/* Copyright © 2014-2026, Alf Watt (alf@istumbler.net) Avaliale under MIT Style license in README.md */
#if os(iOS)
import UIKit

extension ILReportWindow {

    /// on the text view's background, in the system's colors
    static let commentsAttributes: [NSAttributedString.Key: Any] = [
        .font: UIFont.monospacedSystemFont(ofSize: UIFont.preferredFont(forTextStyle: .caption1).pointSize, weight: .regular),
        .foregroundColor: UIColor.label
    ]

    // MARK: - Form

    func setupControls() {
        cancel.target = self
        cancel.action = #selector(onCancel(_:))
        send.target = self
        send.action = #selector(onSend(_:))
        navigationItem.leftBarButtonItem = cancel
        navigationItem.rightBarButtonItem = send
    }

    /// an inset grouped form: the subhead explains what's sent, the name and email in one rounded group, like a settings section,
    /// then the comments and the report below them, the progress and status, with cancel and send in the navigation bar
    public override func loadView() {
        let root = UIView()
        root.backgroundColor = .systemGroupedBackground
        view = root

        subhead.font = .preferredFont(forTextStyle: .footnote)
        subhead.textColor = .secondaryLabel
        subhead.numberOfLines = 0

        fullname.placeholder = ILReportWindow.localized(Strings.namePlaceholder)
        fullname.textContentType = .name
        emailaddress.placeholder = ILReportWindow.localized(Strings.emailPlaceholder)
        emailaddress.textContentType = .emailAddress
        emailaddress.keyboardType = .emailAddress
        emailaddress.autocapitalizationType = .none
        emailaddress.autocorrectionType = .no
        for field in [fullname, emailaddress] { // return moves from the name to the email, then to the comments
            field.returnKeyType = .next
            field.delegate = self
        }
        let separator = UIView()
        separator.backgroundColor = .separator
        let fields = UIStackView(arrangedSubviews: [fullname, separator, emailaddress])
        fields.axis = .vertical
        fields.isLayoutMarginsRelativeArrangement = true
        fields.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 0)
        fields.backgroundColor = .secondarySystemGroupedBackground
        fields.layer.cornerRadius = 10

        commentsCaption.text = ILReportWindow.localized(Strings.commentsCaption)
        commentsCaption.font = .preferredFont(forTextStyle: .footnote)
        commentsCaption.textColor = .secondaryLabel
        commentsCaption.numberOfLines = 0
        comments.backgroundColor = .secondarySystemGroupedBackground
        comments.layer.cornerRadius = 10
        comments.textContainerInset = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)

        progress.hidesWhenStopped = true
        status.font = .preferredFont(forTextStyle: .footnote)
        status.textColor = .secondaryLabel
        let statusRow = UIStackView(arrangedSubviews: [progress, status])
        statusRow.spacing = 8

        let form = UIStackView(arrangedSubviews: [subhead, fields, commentsCaption, comments, statusRow])
        form.axis = .vertical
        form.spacing = 8
        form.setCustomSpacing(24, after: subhead)
        form.setCustomSpacing(24, after: fields)
        form.isLayoutMarginsRelativeArrangement = true
        form.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 16, leading: 20, bottom: 16, trailing: 20)
        form.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(form)

        // the comments shrink above the keyboard; not required, since while the sheet slides up from below the window
        // the window's keyboard guide is above the sheet's safe area, and the form stays in the sheet instead
        let aboveKeyboard = form.bottomAnchor.constraint(equalTo: root.keyboardLayoutGuide.topAnchor)
        aboveKeyboard.priority = .required - 1
        NSLayoutConstraint.activate([
            form.topAnchor.constraint(equalTo: root.safeAreaLayoutGuide.topAnchor),
            form.leadingAnchor.constraint(equalTo: root.safeAreaLayoutGuide.leadingAnchor),
            form.trailingAnchor.constraint(equalTo: root.safeAreaLayoutGuide.trailingAnchor),
            aboveKeyboard,
            form.bottomAnchor.constraint(lessThanOrEqualTo: root.bottomAnchor),
            fullname.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            emailaddress.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            separator.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale),
            comments.heightAnchor.constraint(greaterThanOrEqualToConstant: 120)
        ])
        comments.setContentHuggingPriority(.defaultLow, for: .vertical)
        comments.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        setupReport()
    }

    // MARK: - Platform

    func setTitles(report: String, headline: String, subhead: String, send: String, cancel: String? = nil) {
        headlineText = headline
        navigationItem.title = headline // the headline is the title
        self.subhead.text = subhead
        self.send.title = send
        if let cancel {
            self.cancel.title = cancel
        }
    }

    var nameText: String {
        get { fullname.text ?? "" }
        set { fullname.text = newValue }
    }

    var emailText: String {
        get { emailaddress.text ?? "" }
        set { emailaddress.text = newValue }
    }

    var statusText: String {
        get { status.text ?? "" }
        set { status.text = newValue }
    }

    var commentsStorage: NSTextStorage {
        comments.textStorage
    }

    /// the comments and send are enabled once the report is gathered, and while it isn't being sent
    func setControlsEnabled(_ enabled: Bool) {
        comments.isEditable = enabled
        send.isEnabled = enabled
    }

    func startProgress() {
        progress.startAnimating()
    }

    func stopProgress() {
        progress.stopAnimating()
    }

    func selectComments(_ range: NSRange) {
        comments.selectedRange = range
    }

    func confirmInsecureSend(_ completion: @escaping (Bool) -> Void) {
        let appName = Bundle.main.object(forInfoDictionaryKey: kCFBundleNameKey as String) as? String ?? ""
        let alert = UIAlertController(title: ILReportWindow.localized(Strings.insecureConnection),
                                      message: String(format: ILReportWindow.localized(Strings.insecureConnectionInformation), appName),
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: ILReportWindow.localized(Strings.send), style: .destructive) { _ in completion(true) })
        alert.addAction(UIAlertAction(title: ILReportWindow.localized(Strings.cancel), style: .cancel) { _ in completion(false) })
        present(alert, animated: true)
    }

    /// a sheet with cancel and send in its navigation bar, over the front-most view controller of the key window
    func present() {
        let scene = UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive } as? UIWindowScene
        var presenter = scene?.keyWindow?.rootViewController
        while let presented = presenter?.presentedViewController {
            presenter = presented
        }
        guard let presenter else {
            NSLog("%@ no window to present the report in", String(describing: type(of: self)))
            return
        }
        let sheet = UINavigationController(rootViewController: self)
        sheet.modalPresentationStyle = .pageSheet
        sheet.isModalInPresentation = true // dismissed by cancel or send
        ILReportWindow.presented.insert(self)
        presenter.present(sheet, animated: true)
    }

    func closeReport() {
        dismiss(animated: true)
    }
}

extension ILReportWindow: UITextFieldDelegate {

    public func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField === fullname {
            emailaddress.becomeFirstResponder()
        }
        else {
            comments.becomeFirstResponder()
        }
        return false
    }
}
#endif

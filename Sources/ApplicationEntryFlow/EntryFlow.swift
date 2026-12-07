import UIKit
import WebKit
import ApplicationRuntimeConfiguration
import SecureSessionStorage
import WebScriptMessageBridge

@MainActor
public enum ApplicationEntryFlow {
    public static func makeRootViewController() -> UIViewController {
        LaunchRoutingViewController()
    }

    public static func makeWebViewController() -> UIViewController {
        let address = SecureSessionStorage.shared.readLoginAddress() ?? ""
        return makeWebViewController(path: address)
    }

    public static func makeWebViewController(path: String) -> UIViewController {
        let settings = RuntimeConfigurationCenter.requireSettings()
        let address = path.trimmingCharacters(in: .whitespacesAndNewlines)

        guard let url = URL(string: address),
              url.scheme?.lowercased() == "https",
              let host = url.host,
              !host.isEmpty,
              url.user == nil,
              url.password == nil else {
            return settings.makeLoginViewController()
        }

        return AccountWebViewController(
            pageURL: url,
            launchImage: settings.launchImage
        )
    }
}

@MainActor
private final class LaunchRoutingViewController: UIViewController {
    override func loadView() {
        let settings = RuntimeConfigurationCenter.requireSettings()
        let imageView = UIImageView(image: settings.launchImage)
        imageView.backgroundColor = .systemBackground
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        view = imageView
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        DispatchQueue.main.async { [weak self] in
            guard let self,
                  let window = self.viewIfLoaded?.window,
                  window.rootViewController === self else { return }

            window.rootViewController = ApplicationEntryFlow.makeWebViewController()
        }
    }
}

@MainActor
private final class AccountWebViewController: UIViewController,
                                              WKNavigationDelegate,
                                              UIScrollViewDelegate {
    private let pageURL: URL
    private let webView: WKWebView
    private let bridge: WebScriptMessageBridge
    private let coverView: UIImageView

    private let statusPanel = UIStackView()
    private let statusLabel = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private let retryButton = UIButton(type: .system)

    private var activeNavigation: WKNavigation?

    init(pageURL: URL, launchImage: UIImage?) {
        self.pageURL = pageURL
        self.coverView = UIImageView(image: launchImage)

        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []

        let webView = WKWebView(frame: .zero, configuration: configuration)
        self.webView = webView
        self.bridge = WebScriptMessageBridge(webView: webView)

        super.init(nibName: nil, bundle: nil)

        let handler = AccountPageMessageHandler(pageURL: pageURL, bridge: bridge)
        webView.configuration.userContentController.add(
            handler,
            name: WebScriptMessageBridge.messageHandlerName
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(pageURL:launchImage:)")
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        view.backgroundColor = .systemBackground

        webView.navigationDelegate = self
        webView.scrollView.delegate = self
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.alwaysBounceVertical = false
        webView.allowsBackForwardNavigationGestures = true

        coverView.contentMode = .scaleAspectFill
        coverView.clipsToBounds = true
        coverView.backgroundColor = .systemBackground
        coverView.isAccessibilityElement = false

        for layer in [webView as UIView, coverView as UIView] {
            layer.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(layer)

            NSLayoutConstraint.activate([
                layer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                layer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                layer.topAnchor.constraint(equalTo: view.topAnchor),
                layer.bottomAnchor.constraint(equalTo: view.bottomAnchor)
            ])
        }

        configureStatusPanel()
        loadAccountPage()
    }

    private func configureStatusPanel() {
        spinner.hidesWhenStopped = true
        spinner.isAccessibilityElement = true
        spinner.accessibilityLabel = "Loading"

        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.font = .preferredFont(forTextStyle: .callout)
        statusLabel.adjustsFontForContentSizeCategory = true

        retryButton.configuration = .borderedProminent()
        retryButton.setTitle("Try again", for: .normal)
        retryButton.addTarget(
            self,
            action: #selector(loadAccountPage),
            for: .touchUpInside
        )

        statusPanel.axis = .vertical
        statusPanel.alignment = .center
        statusPanel.spacing = 10
        statusPanel.isLayoutMarginsRelativeArrangement = true
        statusPanel.directionalLayoutMargins = .init(
            top: 12,
            leading: 18,
            bottom: 12,
            trailing: 18
        )
        statusPanel.backgroundColor = .secondarySystemBackground
        statusPanel.layer.cornerRadius = 12

        statusPanel.addArrangedSubview(spinner)
        statusPanel.addArrangedSubview(statusLabel)
        statusPanel.addArrangedSubview(retryButton)

        statusPanel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(statusPanel)

        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            statusPanel.centerXAnchor.constraint(equalTo: safeArea.centerXAnchor),
            statusPanel.leadingAnchor.constraint(
                greaterThanOrEqualTo: safeArea.leadingAnchor,
                constant: 20
            ),
            statusPanel.trailingAnchor.constraint(
                lessThanOrEqualTo: safeArea.trailingAnchor,
                constant: -20
            ),
            statusPanel.bottomAnchor.constraint(
                equalTo: safeArea.bottomAnchor,
                constant: -24
            )
        ])
    }

    @objc private func loadAccountPage() {
        coverView.isHidden = false
        statusPanel.isHidden = false

        statusLabel.text = nil
        statusLabel.isHidden = true
        retryButton.isHidden = true
        spinner.startAnimating()

        webView.accessibilityElementsHidden = true

        var request = URLRequest(url: pageURL)
        request.timeoutInterval = 30

        activeNavigation = webView.load(request)

        if activeNavigation == nil {
            showPageError("The page could not be opened.")
        }
    }

    private func showPageError(_ message: String) {
        activeNavigation = nil
        coverView.isHidden = false
        statusPanel.isHidden = false

        spinner.stopAnimating()
        statusLabel.text = message
        statusLabel.isHidden = false
        retryButton.isHidden = false

        webView.accessibilityElementsHidden = true
    }

    private func revealAccountPage() {
        spinner.stopAnimating()
        statusPanel.isHidden = true
        coverView.isHidden = true
        webView.accessibilityElementsHidden = false
    }

    func webView(
        _ webView: WKWebView,
        didStartProvisionalNavigation navigation: WKNavigation!
    ) {
        activeNavigation = navigation
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
    ) {
        if navigationResponse.isForMainFrame,
           let response = navigationResponse.response as? HTTPURLResponse,
           response.statusCode >= 400 {
            showPageError("The server returned HTTP \(response.statusCode).")
            decisionHandler(.cancel)
            return
        }

        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let navigation, navigation === activeNavigation else { return }

        if let currentURL = webView.url,
           AccountPageMessageHandler.hasSameOrigin(currentURL, as: pageURL) {
            bridge.publishPermissionState(webView: webView)
        }

        guard !coverView.isHidden else { return }

        let waitForFirstScreen = """
        const root = document.documentElement;
        const attribute = "data-beeaoe-ready";

        return await new Promise(resolve => {
            let finished = false;
            let framePending = false;

            function finish(ready) {
                if (finished) return;
                finished = true;
                observer.disconnect();
                clearTimeout(timeout);
                resolve(ready);
            }

            function checkReadiness() {
                if (finished || framePending) return;
                if (root.getAttribute(attribute) !== "true") return;

                framePending = true;
                requestAnimationFrame(() => {
                    requestAnimationFrame(() => {
                        framePending = false;
                        if (root.getAttribute(attribute) === "true") {
                            finish(true);
                        }
                    });
                });
            }

            const observer = new MutationObserver(checkReadiness);
            const timeout = setTimeout(() => finish(false), 30000);

            observer.observe(root, {
                attributes: true,
                attributeFilter: [attribute]
            });

            checkReadiness();
        });
        """

        webView.callAsyncJavaScript(
            waitForFirstScreen,
            arguments: [:],
            in: nil,
            contentWorld: .defaultClient
        ) { [weak self] result in
            guard let self, navigation === self.activeNavigation else { return }

            switch result {
            case .success(let value):
                if (value as? Bool) == true {
                    self.revealAccountPage()
                } else {
                    self.showPageError(
                        "The page took too long to display. Please try again."
                    )
                }

            case .failure:
                self.showPageError(
                    "The page could not finish displaying. Please try again."
                )
            }
        }
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        handleNavigationFailure(navigation, error: error)
    }

    func webView(
        _ webView: WKWebView,
        didFail navigation: WKNavigation!,
        withError error: Error
    ) {
        handleNavigationFailure(navigation, error: error)
    }

    private func handleNavigationFailure(
        _ navigation: WKNavigation?,
        error: Error
    ) {
        guard let navigation, navigation === activeNavigation else { return }

        let failure = error as NSError
        if failure.domain == NSURLErrorDomain,
           failure.code == NSURLErrorCancelled {
            return
        }

        showPageError(failure.localizedDescription)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        showPageError("The web page closed unexpectedly. Please try again.")
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if scrollView.contentOffset.y > 0 {
            scrollView.contentOffset = .zero
        }
    }
}

@MainActor
private final class AccountPageMessageHandler: NSObject, WKScriptMessageHandler {
    private let pageURL: URL
    private weak var bridge: WebScriptMessageBridge?

    init(pageURL: URL, bridge: WebScriptMessageBridge) {
        self.pageURL = pageURL
        self.bridge = bridge
        super.init()
    }

    static func hasSameOrigin(_ url: URL, as pageURL: URL) -> Bool {
        url.scheme?.lowercased() == "https"
            && url.host?.lowercased() == pageURL.host?.lowercased()
            && (url.port ?? 443) == (pageURL.port ?? 443)
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        let origin = message.frameInfo.securityOrigin

        guard message.frameInfo.isMainFrame,
              origin.protocol.lowercased() == "https",
              origin.host.lowercased() == pageURL.host?.lowercased(),
              (origin.port == 0 ? 443 : origin.port) == (pageURL.port ?? 443)
        else { return }

        bridge?.receive(message)
    }
}

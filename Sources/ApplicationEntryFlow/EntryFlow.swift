import UIKit
import WebKit
import ApplicationRuntimeConfiguration
import SecureSessionStorage
import WebScriptMessageBridge

@MainActor
public enum ApplicationEntryFlow {
    public static func makeRootViewController() -> UIViewController {
        _ = RuntimeConfigurationCenter.requireSettings()
        return LaunchRoutingViewController()
    }

    public static func makeWebViewController() -> UIViewController {
        let settings = RuntimeConfigurationCenter.requireSettings()
        let address = SecureSessionStorage.shared.readLoginAddress() ?? ""
        guard let url = URL(string: address) else { return settings.makeLoginViewController() }
        return AccountWebViewController(pageURL: url)
    }
}

private final class LaunchRoutingViewController: UIViewController {
    private lazy var launchImageView: UIImageView = {
        let image = UIImageView(frame: view.bounds)
        image.image = RuntimeConfigurationCenter.requireSettings().launchImage
        return image
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.addSubview(launchImageView)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        DispatchQueue.main.async { [weak self] in
            guard let window = self?.view.window else { return }
            window.rootViewController = ApplicationEntryFlow.makeWebViewController()
        }
    }
}

private final class AccountWebViewController: UIViewController, WKNavigationDelegate, UIScrollViewDelegate {
    private let pageURL: URL
    private var bridge: WebScriptMessageBridge!
    private lazy var webView: WKWebView = {
        let userContentController = WKUserContentController()
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = userContentController
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let view = WKWebView(frame: .zero, configuration: configuration)
        bridge = WebScriptMessageBridge(webView: view)
        userContentController.add(bridge, name: WebScriptMessageBridge.messageHandlerName)
        view.navigationDelegate = self
        view.scrollView.delegate = self
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.scrollView.alwaysBounceVertical = false
        view.allowsBackForwardNavigationGestures = true
        return view
    }()

    init(pageURL: URL) { self.pageURL = pageURL; super.init(nibName: nil, bundle: nil) }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("Use init(pageURL:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.addSubview(webView)
        webView.frame = view.bounds
        webView.load(URLRequest(url: pageURL))
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        bridge.publishPermissionState(webView: webView)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        bridge.receive(message)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let newOffset = scrollView.contentOffset
        if newOffset.y > 0 { scrollView.contentOffset = .zero }
    }

    deinit { webView.configuration.userContentController.removeScriptMessageHandler(forName: WebScriptMessageBridge.messageHandlerName) }
}

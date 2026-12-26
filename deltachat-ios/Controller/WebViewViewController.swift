import UIKit
@preconcurrency import WebKit
import DcCore

class WebViewViewController: UIViewController, WKNavigationDelegate {

    public lazy var webView: WKWebView = {
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = self
        view.isOpaque = false
        #if DEBUG
        if #available(iOS 16.4, *) {
            view.isInspectable = true
        }
        #endif
        return view
    }()

    lazy var searchController: UISearchController = {
        let searchController = UISearchController(searchResultsController: nil)
        searchController.obscuresBackgroundDuringPresentation = false
        searchController.searchBar.placeholder = String.localized("search")
        searchController.searchBar.delegate = self
        searchController.delegate = self
        searchController.searchBar.inputAccessoryView = searchAccessoryBar
        searchController.searchBar.autocorrectionType = .yes
        searchController.searchBar.keyboardType = .default
        return searchController
    }()

    public lazy var searchAccessoryBar: ChatSearchToolBar = {
        let view = ChatSearchToolBar()
        view.delegate = self
        view.translatesAutoresizingMaskIntoConstraints = false
        view.isEnabled = false
        return view
    }()

    private lazy var keyboardManager: KeyboardManager? = {
        let manager = KeyboardManager()
        return manager
    }()


    private var debounceTimer: Timer?
    private var initializedSearch = false
    open var allowSearch = false
    var dcContext: DcContext

    open var configuration: WKWebViewConfiguration {
        let config = WKWebViewConfiguration()
        let preferences = WKPreferences()

        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.preferences = preferences
        return config
    }

    init(dcContext: DcContext) {
        self.dcContext = dcContext
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = navigationAction.request.url {
            if url.scheme == "mailto" {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
                return
            }
        }
        if navigationAction.navigationType == .linkActivated,
           let url = navigationAction.request.url,
            url.host != nil,
            UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        webView.isOpaque = true
    }

    // MARK: - lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        setupSubviews()
        keyboardManager?.bind(to: webView.scrollView)
        let recalculateContentInset: (KeyboardNotification) -> Void = { [weak self] notification in
            guard let self else { return }
            webView.scrollView.contentInset.bottom = notification.endFrame.height
        }
        keyboardManager?.on(event: .didHide, do: recalculateContentInset)
        keyboardManager?.on(event: .didShow, do: recalculateContentInset)
    }

    // MARK: - setup + configuration
    private func setupSubviews() {
        view.addSubview(webView)
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 0).isActive = true
        webView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 0).isActive = true
        webView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: 0).isActive = true
        webView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: 0).isActive = true
        webView.scrollView.keyboardDismissMode = .interactive
        webView.scrollView.contentInset.bottom = 0

        if allowSearch {
            navigationItem.searchController = searchController
        }
    }

    private func initSearch() {
        guard let path = Bundle.main.url(forResource: "search", withExtension: "js", subdirectory: "Assets") else {
            logger.error("internal search js not found")
            return
        }

        guard let data = try? Data(contentsOf: path),
              let jsCode = String(data: data, encoding: .utf8) else {
            logger.error("could not load javascript")
            return
        }
        // inject the search code
        webView.evaluateJavaScript(jsCode, completionHandler: { _, error in
            logger.error("\(String(describing: error))")
        })
    }

    private func find(text: String) {
        highlightAllOccurencesOf(string: text)
        updateAccessoryBar()
    }

    private func highlightAllOccurencesOf(string: String) {
        // search function
        let searchString = "WKWebView_HighlightAllOccurencesOfString('\(string)')"
        // perform search
        webView.evaluateJavaScript(searchString, completionHandler: { _, error in
            logger.error("\(String(describing: error))")
        })
    }

    private func updateAccessoryBar() {
        handleSearchResultCount { [weak self] result in
            guard let self else { return }
            self.searchAccessoryBar.isEnabled = result > 0
            self.handleCurrentlySelected { [weak self] position in
                self?.searchAccessoryBar.updateSearchResult(sum: result, position: position == -1 ? 0 : position + 1)
            }
        }
    }

    private func handleSearchResultCount( completionHandler: @escaping (_ result: Int) -> Void) {
        getInt(key: "WKWebView_SearchResultCount", completionHandler: completionHandler)
    }

    private func handleCurrentlySelected( completionHandler: @escaping (_ result: Int) -> Void) {
        getInt(key: "WKWebView_CurrentlySelected", completionHandler: completionHandler)
    }

    private func getInt(key: String, completionHandler: @escaping (_ result: Int) -> Void) {
        webView.evaluateJavaScript(key) { (result, error) in
            if let error = error {
                logger.error("\(error)")
            } else if result != nil,
               let integerResult = result as? Int {
                    completionHandler(integerResult)
            }
        }
    }

    private func removeAllHighlights() {
        webView.evaluateJavaScript("WKWebView_RemoveAllHighlights()", completionHandler: nil)
        updateAccessoryBar()
    }

    private func searchNext() {
        webView.evaluateJavaScript("WKWebView_SearchNext()", completionHandler: nil)
        updateAccessoryBar()
    }

    private func searchPrevious() {
        webView.evaluateJavaScript("WKWebView_SearchPrev()", completionHandler: nil)
        updateAccessoryBar()
    }
}

extension WebViewViewController: UISearchBarDelegate, UISearchControllerDelegate {
    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        debounceTimer?.invalidate()
        debounceTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: false) { [weak self] _ in
            if searchText.isEmpty {
                self?.removeAllHighlights()
            } else {
                self?.find(text: searchText)
            }
        }
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        let text = searchController.searchBar.text ?? ""
        self.find(text: text)
    }

    func searchBarCancelButtonClicked(_ searchBar: UISearchBar) {
        self.removeAllHighlights()
    }

    func willPresentSearchController(_ searchController: UISearchController) {
        if !initializedSearch {
            initializedSearch = true
            initSearch()
        }
    }
}

extension WebViewViewController: ChatSearchDelegate {
    func onSearchPreviousPressed() {
        self.searchPrevious()
    }

    func onSearchNextPressed() {
        self.searchNext()
    }
}

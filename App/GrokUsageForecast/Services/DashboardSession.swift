import AppKit
import Foundation
import GrokUsageForecast
import WebKit

enum DashboardLoadFailure {
    case rateLimited
    case server
    case other
}

protocol DashboardSessionDelegate: AnyObject {
    func dashboardSessionDidReachDashboard()
    func dashboardSessionDidParse(_ dashboard: ParsedDashboard, at date: Date)
    func dashboardSessionDidConfirmUnchanged()
    func dashboardSessionDidFail(_ failure: DashboardLoadFailure)
    func dashboardSessionDidUpdateValidators(eTag: String?, lastModified: String?)
}

final class UsageScriptProxy: NSObject, WKScriptMessageHandler {
    weak var session: DashboardSession?

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        session?.receive(message)
    }
}

final class DashboardSession: NSObject, WKNavigationDelegate, WKUIDelegate {
    weak var delegate: DashboardSessionDelegate?
    let webView: WKWebView

    private let proxy = UsageScriptProxy()
    private var activeToken = 0
    private var settled = false

    override init() {
        let controller = WKUserContentController()
        let script = WKUserScript(
            source: DashboardScript.source,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        controller.addUserScript(script)
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = controller
        configuration.websiteDataStore = WKWebsiteDataStore.default()
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 960, height: 720), configuration: configuration)
        super.init()
        proxy.session = self
        controller.add(proxy, name: DashboardScript.handlerName)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
    }

    func load(eTag: String?, lastModified: String?) {
        guard let url = URL(string: "https://cursor.com/dashboard?tab=usage") else { return }
        settled = false
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if let eTag, !eTag.isEmpty {
            request.setValue(eTag, forHTTPHeaderField: "If-None-Match")
        }
        if let lastModified, !lastModified.isEmpty {
            request.setValue(lastModified, forHTTPHeaderField: "If-Modified-Since")
        }
        webView.load(request)
    }

    func clearDataStore(completion: @escaping () -> Void) {
        webView.stopLoading()
        settled = true
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        WKWebsiteDataStore.default().removeData(
            ofTypes: types,
            modifiedSince: .distantPast,
            completionHandler: completion
        )
    }

    func receive(_ message: WKScriptMessage) {
        guard message.name == DashboardScript.handlerName, !settled else { return }
        guard let body = message.body as? String else { return }
        guard let parsed = UsageParser.parseJSON(Data(body.utf8), now: Date()) else { return }
        settleParsed(parsed)
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
    ) {
        guard navigationResponse.isForMainFrame,
              let http = navigationResponse.response as? HTTPURLResponse else {
            decisionHandler(.allow)
            return
        }
        let status = http.statusCode
        if status == 304 {
            decisionHandler(.cancel)
            settleUnchanged()
            return
        }
        if status == 429 {
            decisionHandler(.cancel)
            settle(.rateLimited)
            return
        }
        if (500...599).contains(status) {
            decisionHandler(.cancel)
            settle(.server)
            return
        }
        if status >= 400 {
            decisionHandler(.cancel)
            settle(.other)
            return
        }
        if status == 200 {
            delegate?.dashboardSessionDidUpdateValidators(
                eTag: http.value(forHTTPHeaderField: "ETag"),
                lastModified: http.value(forHTTPHeaderField: "Last-Modified")
            )
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        activeToken += 1
        settled = false
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let url = webView.url else { return }
        if Self.isDashboard(url) {
            delegate?.dashboardSessionDidReachDashboard()
            scheduleHTMLFallback()
            return
        }
        if url.scheme == "https" || url.scheme == "http" {
            scheduleHTMLFallback()
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        failIfNeeded(error)
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        failIfNeeded(error)
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.targetFrame == nil {
            webView.load(navigationAction.request)
        }
        return nil
    }

    private func failIfNeeded(_ error: Error) {
        let code = (error as NSError).code
        if code == NSURLErrorCancelled { return }
        settle(.other)
    }

    private func scheduleHTMLFallback() {
        let token = activeToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            guard let self, self.activeToken == token, !self.settled else { return }
            self.readDOMText(token: token)
        }
    }

    private func readDOMText(token: Int) {
        webView.evaluateJavaScript(
            "document.documentElement ? document.documentElement.outerHTML : ''"
        ) { [weak self] result, _ in
            guard let self, self.activeToken == token, !self.settled else { return }
            let html = result as? String ?? ""
            if let parsed = UsageParser.parseHTML(html, now: Date()) {
                self.settleParsed(parsed)
            } else {
                self.settle(.other)
            }
        }
    }

    private func settleParsed(_ dashboard: ParsedDashboard) {
        guard !settled else { return }
        settled = true
        delegate?.dashboardSessionDidParse(dashboard, at: Date())
    }

    private func settleUnchanged() {
        guard !settled else { return }
        settled = true
        delegate?.dashboardSessionDidConfirmUnchanged()
    }

    private func settle(_ failure: DashboardLoadFailure) {
        guard !settled else { return }
        settled = true
        delegate?.dashboardSessionDidFail(failure)
    }

    private static func isDashboard(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        let isCursor = host == "cursor.com" || host.hasSuffix(".cursor.com")
        return isCursor && url.path.lowercased().contains("dashboard")
    }
}

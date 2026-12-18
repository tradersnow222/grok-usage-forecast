import AppKit
import Foundation
import GrokUsageForecast
import OSLog
import WebKit

enum DashboardLoadFailure {
    case rateLimited
    case server
    case other
}

protocol DashboardSessionDelegate: AnyObject {
    func dashboardSessionDidReachDashboard()
    func dashboardSessionDidResolveDashboard(_ url: URL)
    func dashboardSessionDidParse(_ dashboard: ParsedDashboard, at date: Date)
    func dashboardSessionDidFail(_ failure: DashboardLoadFailure)
    func dashboardSessionDidStall()
    func dashboardSessionDidUpdateValidators(eTag: String?, lastModified: String?)
    func dashboardSessionDidUpdateDiagnostic(_ diagnostic: UsageLoadDiagnostic)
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
    let logger = Logger(subsystem: "grok-usage-forecast", category: "dashboard")
    var loadToken = 0
    var pollGeneration = 0
    var settled = false
    var stalled = false
    var payloadCount = 0
    var notes: [String] = []
    var domTextLength = 0
    var domSample = ""
    var httpStatus: Int?
    var held = HeldUsageParse()
    var accepted: ParsedDashboard?
    var payloadSchemas: [String: String] = [:]
    var didReloadShellAfterNotModified = false
    var activeLoadURL = DashboardURL.entryURL
    var attemptedDirect = false
    var fellBackToEntry = false
    var followedCookieChain = false
    var cookieDestination: URL?
    var cookieGracePending = false
    private var popups: [ObjectIdentifier: OAuthPopup] = [:]

    override init() {
        let controller = WKUserContentController()
        controller.addUserScript(Self.script(DashboardScript.source))
        controller.addUserScript(Self.script(DashboardScript.focusSource))
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = controller
        configuration.websiteDataStore = WKWebsiteDataStore.default()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        configuration.applicationNameForUserAgent = "Version/17.6 Safari/605.1.15"
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 960, height: 720), configuration: configuration)
        super.init()
        proxy.session = self
        controller.add(proxy, name: DashboardScript.handlerName)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.focusRingType = .none
        webView.allowsBackForwardNavigationGestures = true
    }

    func load(eTag: String?, lastModified: String?, rememberedDashboard: URL?) {
        let url = DashboardURL.loadURL(remembered: rememberedDashboard)
        attemptedDirect = url != DashboardURL.entryURL
        fellBackToEntry = false
        beginNavigation(
            url,
            clearingFollow: true,
            cachePolicy: .reloadIgnoringLocalCacheData,
            eTag: eTag,
            lastModified: lastModified
        )
    }

    func clearDataStore(completion: @escaping () -> Void) {
        webView.stopLoading()
        settled = true
        held.clear()
        payloadSchemas = [:]
        closePopups()
        WKWebsiteDataStore.default().removeData(
            ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
            modifiedSince: .distantPast,
            completionHandler: completion
        )
    }

    func closePopups() {
        let open = Array(popups.values)
        popups.removeAll()
        for popup in open {
            popup.onClose = nil
            popup.window.close()
        }
    }

    func receive(_ message: WKScriptMessage) {
        guard message.name == DashboardScript.handlerName else { return }
        if settled, accepted?.resetRank == .weekly { return }
        if let source = message.webView, source !== webView { return }
        guard let raw = message.body as? String else { return }
        let captured = capture(raw)
        payloadCount += 1
        let path = URL(string: captured.url)?.path ?? ""
        let bodyData = Data(captured.body.utf8)
        let keys = UsageParser.topLevelKeys(in: bodyData)
        let lowered = (path + captured.body.prefix(1500)).lowercased()
        let interesting = lowered.contains("usage") || lowered.contains("grok")
            || lowered.contains("billing") || lowered.contains("plan")
        if interesting {
            let listed = keys.prefix(6).joined(separator: ", ")
            note("\(path.isEmpty ? "response" : path) \(listed)".trimmingCharacters(in: .whitespaces))
        }
        if DashboardURL.isUsageAPI(path),
           let summary = UsageLoadDiagnostic.schemaSummary(of: bodyData) {
            payloadSchemas[path] = summary
        }
        captureCookieChain(urlString: captured.url, body: bodyData)
        let parsed = UsageParser.parseJSON(bodyData, now: Date())
            ?? (interesting ? UsageParser.parseHTML(captured.body, now: Date()) : nil)
        switch held.receive(parsed: parsed, pageURL: webView.url, payloadPath: path) {
        case .waiting:
            if !settled { publish("Waiting for usage") }
        case .hold:
            if !settled {
                note("held parse until dashboard")
                publish("Held usage response")
            }
        case .settle(let dashboard):
            if !settled { publish("Parsed usage response") }
            adopt(dashboard)
        }
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
    ) {
        guard webView === self.webView,
              navigationResponse.isForMainFrame,
              let http = navigationResponse.response as? HTTPURLResponse else {
            decisionHandler(.allow)
            return
        }
        let status = http.statusCode
        httpStatus = status
        if status == 304 {
            publish("Not modified")
            switch RefreshPolicy.htmlShellLoad(
                statusCode: status,
                didReloadAfterNotModified: didReloadShellAfterNotModified
            ) {
            case .reloadForLiveUsage:
                decisionHandler(.cancel)
                didReloadShellAfterNotModified = true
                var request = URLRequest(url: activeLoadURL)
                request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
                webView.load(request)
            case .failed:
                decisionHandler(.cancel)
                settle(.other)
            case .fetch:
                decisionHandler(.allow)
            }
            return
        }
        if status == 429 {
            decisionHandler(.cancel)
            publish("Rate limited")
            settle(.rateLimited)
            return
        }
        if (500...599).contains(status) {
            decisionHandler(.cancel)
            publish("Server error")
            settle(.server)
            return
        }
        if status >= 400 {
            decisionHandler(.cancel)
            publish("HTTP \(status)")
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

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView === self.webView else { return }
        guard let url = webView.url else { return }
        if DashboardURL.shouldFallbackToEntry(
            pageURL: url,
            attemptedDirect: attemptedDirect || followedCookieChain,
            alreadyFellBack: fellBackToEntry
        ) {
            fellBackToEntry = true
            followedCookieChain = false
            note("direct load redirected to sign-in")
            beginNavigation(
                DashboardURL.entryURL,
                clearingFollow: true,
                cachePolicy: .reloadIgnoringLocalCacheData,
                eTag: nil,
                lastModified: nil
            )
            return
        }
        // A cookie-chain didFinish is not the dashboard. Wait out the hop, then follow dest.
        if DashboardURL.isIntermediateHop(url, domLength: 0) {
            publish("Waiting for usage")
            scheduleCookieChainGrace()
            return
        }
        if let resolved = DashboardURL.rememberableDashboardURL(url) {
            delegate?.dashboardSessionDidResolveDashboard(resolved)
        }
        if DashboardURL.isDashboard(url) {
            delegate?.dashboardSessionDidReachDashboard()
            if replayHeldParse(), accepted?.resetRank == .weekly { return }
        }
        guard url.scheme == "https" || url.scheme == "http" else { return }
        schedulePolls()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        failIfNeeded(webView, error)
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        failIfNeeded(webView, error)
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        guard navigationAction.targetFrame == nil else { return nil }
        let popup = OAuthPopup(configuration: configuration, features: windowFeatures)
        popup.webView.navigationDelegate = self
        popup.webView.uiDelegate = self
        popup.onClose = { [weak self] webView in
            self?.popups.removeValue(forKey: ObjectIdentifier(webView))
        }
        popups[ObjectIdentifier(popup.webView)] = popup
        popup.show()
        return popup.webView
    }

    func webViewDidClose(_ webView: WKWebView) {
        guard let popup = popups.removeValue(forKey: ObjectIdentifier(webView)) else { return }
        popup.onClose = nil
        popup.window.close()
    }

    private static func script(_ source: String) -> WKUserScript {
        WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: false)
    }

    private func failIfNeeded(_ webView: WKWebView, _ error: Error) {
        guard webView === self.webView else { return }
        let code = (error as NSError).code
        if code == NSURLErrorCancelled { return }
        publish("Navigation error \(code)")
        settle(.other)
    }

}

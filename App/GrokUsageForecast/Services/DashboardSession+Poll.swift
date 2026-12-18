import Foundation
import GrokUsageForecast
import OSLog
import WebKit

extension DashboardSession {
    func schedulePolls() {
        pollGeneration += 1
        let generation = pollGeneration
        let token = loadToken
        for delay in [1.0, 3.0, 6.0, 10.0, 15.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.poll(token: token, generation: generation, isLast: delay == 15)
            }
        }
    }

    func poll(token: Int, generation: Int, isLast: Bool) {
        guard token == loadToken, generation == pollGeneration else { return }
        if settled, accepted?.resetRank == .weekly { return }
        webView.evaluateJavaScript(Self.readDocument) { [weak self] result, _ in
            self?.consume(result: result, token: token, generation: generation, isLast: isLast)
        }
    }

    func consume(result: Any?, token: Int, generation: Int, isLast: Bool) {
        guard token == loadToken, generation == pollGeneration else { return }
        if settled, accepted?.resetRank == .weekly { return }
        let document = documentParts(result)
        domTextLength = document.text.count
        domSample = UsageLoadDiagnostic.usageSection(in: document.text)
        if let parsed = UsageParser.parseHTML(document.text, now: Date())
            ?? UsageParser.parseHTML(document.html, now: Date()),
           DashboardURL.canSettle(pageURL: webView.url, payloadPath: "") {
            let merged = (held.pending ?? accepted)?.merging(latest: parsed) ?? parsed
            held.clear()
            if !settled { publish("Parsed dashboard text") }
            adopt(merged)
            return
        }
        if replayHeldParse() { return }
        if settled { return }
        if cookieGracePending, let pageURL = webView.url, DashboardURL.isIntermediateHop(pageURL, domLength: document.text.count) {
            publish(document.text.isEmpty ? "Waiting for usage" : "No usage percent yet")
            return
        }
        guard isLast, !stalled else {
            publish(document.text.isEmpty ? "Waiting for the page" : "No usage percent yet")
            return
        }
        stalled = true
        publish("No usage percent in the dashboard text")
        delegate?.dashboardSessionDidStall()
    }

    func documentParts(_ result: Any?) -> (text: String, html: String) {
        guard let raw = result as? String,
              let data = raw.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return ("", "")
        }
        return (object["text"] as? String ?? "", object["html"] as? String ?? "")
    }

    func capture(_ raw: String) -> (url: String, body: String) {
        guard let data = raw.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["source"] as? String == "guf",
              let body = object["body"] as? String else {
            return ("", raw)
        }
        return (object["url"] as? String ?? "", body)
    }

    func replayHeldParse() -> Bool {
        guard !settled, let url = webView.url else { return false }
        guard let dashboard = held.replayIfReady(pageURL: url) else { return false }
        publish("Parsed usage response")
        adopt(dashboard)
        return true
    }

    func adopt(_ dashboard: ParsedDashboard) {
        let merged = accepted?.merging(latest: dashboard) ?? dashboard
        let improved = merged.resetRank > (accepted?.resetRank ?? .none) || merged.cycleReset != accepted?.cycleReset
        accepted = merged
        if !settled {
            settleParsed(merged)
            return
        }
        if improved {
            delegate?.dashboardSessionDidParse(merged, at: Date())
        }
    }

    func publish(_ outcome: String) {
        let parts = UsageLoadDiagnostic.urlParts(host: webView.url?.host, path: webView.url?.path)
        let diagnostic = UsageLoadDiagnostic(
            attemptedAt: Date(),
            outcome: outcome,
            httpStatus: httpStatus,
            urlHost: parts.host,
            urlPath: parts.path,
            payloadCount: payloadCount,
            domTextLength: domTextLength,
            notes: notes,
            domSample: domSample,
            payloadSchemas: payloadSchemas.keys.sorted().compactMap { path in
                guard let summary = payloadSchemas[path] else { return nil }
                return "\(path) \(summary)"
            }
        )
        logger.notice(
            "outcome \(outcome, privacy: .public) http \(self.httpStatus ?? 0, privacy: .public) path \(parts.path, privacy: .public) payloads \(self.payloadCount, privacy: .public) dom \(self.domTextLength, privacy: .public)"
        )
        delegate?.dashboardSessionDidUpdateDiagnostic(diagnostic)
    }

    func note(_ line: String) {
        notes.append(line)
        if notes.count > 8 {
            notes.removeFirst(notes.count - 8)
        }
    }

    func settleParsed(_ dashboard: ParsedDashboard) {
        guard !settled else { return }
        settled = true
        held.clear()
        delegate?.dashboardSessionDidParse(dashboard, at: Date())
    }

    func captureCookieChain(urlString: String, body: Data) {
        let lowered = urlString.lowercased()
        guard lowered.contains("cookie-chain") || lowered.contains("accounts.spacexsi.com") else { return }
        if let destination = DashboardURL.cookieChainDestination(in: body) {
            cookieDestination = destination
        }
    }

    func scheduleCookieChainGrace() {
        guard !cookieGracePending else { return }
        cookieGracePending = true
        pollGeneration += 1
        let generation = pollGeneration
        let token = loadToken
        for delay in [1.0, 3.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.poll(token: token, generation: generation, isLast: false)
            }
        }
        let grace = DashboardURL.cookieChainGraceSeconds
        DispatchQueue.main.asyncAfter(deadline: .now() + grace) { [weak self] in
            self?.followCookieChainIfStuck(token: token, generation: generation)
        }
    }

    func followCookieChainIfStuck(token: Int, generation: Int) {
        guard token == loadToken, generation == pollGeneration, !settled else { return }
        cookieGracePending = false
        let destination = DashboardURL.navigationAfterCookieChain(
            pageURL: webView.url,
            domLength: domTextLength,
            destination: cookieDestination
        )
        if let destination, !followedCookieChain {
            followedCookieChain = true
            note("cookie-chain dest")
            beginNavigation(
                destination,
                clearingFollow: false,
                cachePolicy: .reloadIgnoringLocalCacheData,
                eTag: nil,
                lastModified: nil
            )
            return
        }
        if let url = webView.url, DashboardURL.isIntermediateHop(url, domLength: domTextLength) {
            schedulePolls()
        }
    }

    func beginNavigation(
        _ url: URL,
        clearingFollow: Bool,
        cachePolicy: URLRequest.CachePolicy,
        eTag: String?,
        lastModified: String?
    ) {
        if clearingFollow {
            followedCookieChain = false
            didReloadShellAfterNotModified = false
        }
        activeLoadURL = url
        loadToken += 1
        pollGeneration += 1
        settled = false
        stalled = false
        payloadCount = 0
        notes = []
        domTextLength = 0
        domSample = ""
        httpStatus = nil
        held.clear()
        accepted = nil
        payloadSchemas = [:]
        cookieDestination = nil
        cookieGracePending = false
        var request = URLRequest(url: url)
        request.cachePolicy = cachePolicy
        let headers = RefreshPolicy.spaShellConditionalHeaders(eTag: eTag, lastModified: lastModified)
        if let match = headers["If-None-Match"], !match.isEmpty {
            request.setValue(match, forHTTPHeaderField: "If-None-Match")
        }
        if let since = headers["If-Modified-Since"], !since.isEmpty {
            request.setValue(since, forHTTPHeaderField: "If-Modified-Since")
        }
        publish("Loading")
        webView.load(request)
    }

    func settle(_ failure: DashboardLoadFailure) {
        guard !settled else { return }
        settled = true
        delegate?.dashboardSessionDidFail(failure)
    }

    static let readDocument = """
    (() => {
      var text = document.body && document.body.innerText ? document.body.innerText : "";
      var html = document.documentElement ? document.documentElement.outerHTML : "";
      if (text.length > 200000) { text = text.slice(0, 200000); }
      if (html.length > 400000) { html = html.slice(0, 400000); }
      return JSON.stringify({ text: text, html: html });
    })()
    """
}

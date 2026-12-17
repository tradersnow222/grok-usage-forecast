import Foundation

enum DashboardScript {
    static let handlerName = "usagePayload"

    static let source = """
    (function () {
      if (window.__grokUsageForecastHooked) { return; }
      window.__grokUsageForecastHooked = true;
      function post(text) {
        if (typeof text !== "string" || text.length === 0 || text.length > 2000000) { return; }
        try {
          window.webkit.messageHandlers.usagePayload.postMessage(text);
        } catch (ignored) {}
      }
      if (typeof window.fetch === "function") {
        var originalFetch = window.fetch;
        window.fetch = function () {
          return originalFetch.apply(this, arguments).then(function (response) {
            try {
              response.clone().text().then(post).catch(function () {});
            } catch (ignored) {}
            return response;
          });
        };
      }
      var originalSend = XMLHttpRequest.prototype.send;
      XMLHttpRequest.prototype.send = function () {
        this.addEventListener("load", function () {
          post(typeof this.responseText === "string" ? this.responseText : "");
        });
        return originalSend.apply(this, arguments);
      };
    })();
    """
}

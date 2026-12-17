import Foundation

enum DashboardScript {
    static let handlerName = "usagePayload"

    // Fetches and XHR responses are posted as a small envelope so the session
    // can record the path and keys without treating the envelope as usage JSON.
    static let source = """
    (function () {
      if (window.__grokUsageForecastHooked) { return; }
      window.__grokUsageForecastHooked = true;
      function requestURL(input) {
        try {
          if (typeof input === "string") { return input; }
          if (input && typeof input.url === "string") { return input.url; }
        } catch (ignored) {}
        return "";
      }
      function post(text, url) {
        if (typeof text !== "string" || text.length === 0) { return; }
        var body = text.length > 500000 ? text.slice(0, 500000) : text;
        var clean = "";
        try {
          clean = String(url || "").split("#")[0].split("?")[0];
        } catch (ignored) {}
        var message = JSON.stringify({ source: "guf", url: clean, body: body });
        try {
          window.webkit.messageHandlers.usagePayload.postMessage(message);
        } catch (ignored) {}
      }
      if (typeof window.fetch === "function") {
        var originalFetch = window.fetch;
        window.fetch = function () {
          var url = requestURL(arguments[0]);
          return originalFetch.apply(this, arguments).then(function (response) {
            try {
              var finalURL = response && typeof response.url === "string" && response.url ? response.url : url;
              response.clone().text().then(function (text) { post(text, finalURL); }).catch(function () {});
            } catch (ignored) {}
            return response;
          });
        };
      }
      var originalSend = XMLHttpRequest.prototype.send;
      XMLHttpRequest.prototype.send = function () {
        this.addEventListener("load", function () {
          var url = "";
          try { url = this.responseURL || ""; } catch (ignored) {}
          var text = "";
          try {
            text = typeof this.responseText === "string" ? this.responseText : "";
          } catch (ignored) {}
          post(text, url);
        });
        return originalSend.apply(this, arguments);
      };
    })();
    """

    // WebKit draws outline-style:auto outside a pill. overflow:hidden clips it
    // into faint side brackets. Pointer focus clears that ring. Tab keeps an
    // inset ring so keyboard users still see focus. Text fields are untouched.
    static let focusSource = """
    (function () {
      if (window.__gufFocus) { return; }
      window.__gufFocus = true;
      var keyboard = false;
      function buttonish(el) {
        if (!el || el.nodeType !== 1) { return false; }
        var tag = (el.tagName || "").toUpperCase();
        var role = el.getAttribute ? el.getAttribute("role") : "";
        var type = (el.getAttribute ? (el.getAttribute("type") || "") : "").toLowerCase();
        return tag === "BUTTON" || tag === "A" || role === "button" || type === "button" || type === "submit";
      }
      function paint(el) {
        if (!buttonish(el)) { return; }
        if (keyboard) {
          el.style.setProperty("outline", "2px solid -webkit-focus-ring-color", "important");
          el.style.setProperty("outline-offset", "-2px", "important");
        } else {
          el.style.setProperty("outline", "none", "important");
          el.style.setProperty("outline-offset", "0px", "important");
        }
      }
      document.addEventListener("keydown", function (event) {
        if (event.key === "Tab" || event.key === "ArrowDown" || event.key === "ArrowUp") {
          keyboard = true;
        }
      }, true);
      document.addEventListener("mousedown", function () { keyboard = false; }, true);
      document.addEventListener("focusin", function (event) { paint(event.target); }, true);
    })();
    """
}

/*
 * media-detector.js
 *
 * Injected into every frame at document start. Detects playable media on the page and
 * reports it to the native app via window.webkit.messageHandlers.mediaFound.
 *
 * Detection strategy (covers direct files and HLS):
 *   1. Wrap window.fetch and XMLHttpRequest.open to catch media URLs requested by
 *      players (this is how most HLS .m3u8 playlists are discovered).
 *   2. Scan <video>/<source> elements for src / currentSrc.
 *   3. Patch the HTMLMediaElement `src` setter to catch programmatic assignments.
 *   4. A MutationObserver re-scans when the DOM changes.
 */
(function () {
  "use strict";

  if (window.__videoBrowserMediaDetectorInstalled) return;
  window.__videoBrowserMediaDetectorInstalled = true;

  var MEDIA_RE = /\.(m3u8|mpd|mp4|m4v|webm|mov|m4s|ts)(\?|#|$)/i;
  var seen = Object.create(null);

  function classify(url) {
    if (/\.m3u8(\?|#|$)/i.test(url)) return "hls";
    return "direct";
  }

  function report(url) {
    try {
      if (!url || typeof url !== "string") return;
      // Resolve relative URLs against the page.
      var resolved = new URL(url, document.baseURI).href;
      if (!/^https?:/i.test(resolved)) return;          // ignore blob:/data:
      if (!MEDIA_RE.test(resolved)) return;
      if (seen[resolved]) return;
      seen[resolved] = true;

      var payload = {
        url: resolved,
        kind: classify(resolved),
        title: document.title || null,
        pageURL: location.href,
      };
      if (window.webkit &&
          window.webkit.messageHandlers &&
          window.webkit.messageHandlers.mediaFound) {
        window.webkit.messageHandlers.mediaFound.postMessage(payload);
      }
    } catch (e) {
      /* never let detection throw into page scripts */
    }
  }

  // 1a. fetch
  if (window.fetch) {
    var originalFetch = window.fetch;
    window.fetch = function (input) {
      try {
        var u = (typeof input === "string") ? input
              : (input && input.url) ? input.url : null;
        report(u);
      } catch (e) {}
      return originalFetch.apply(this, arguments);
    };
  }

  // 1b. XMLHttpRequest
  if (window.XMLHttpRequest) {
    var originalOpen = XMLHttpRequest.prototype.open;
    XMLHttpRequest.prototype.open = function (method, url) {
      try { report(url); } catch (e) {}
      return originalOpen.apply(this, arguments);
    };
  }

  // 2. Scan existing <video>/<source> elements.
  function scan() {
    var videos = document.querySelectorAll("video, source");
    for (var i = 0; i < videos.length; i++) {
      var el = videos[i];
      if (el.currentSrc) report(el.currentSrc);
      if (el.src) report(el.src);
      var srcAttr = el.getAttribute && el.getAttribute("src");
      if (srcAttr) report(srcAttr);
    }
  }

  // 3. Patch the HTMLMediaElement src setter.
  try {
    var proto = window.HTMLMediaElement && HTMLMediaElement.prototype;
    if (proto) {
      var desc = Object.getOwnPropertyDescriptor(proto, "src");
      if (desc && desc.set) {
        Object.defineProperty(proto, "src", {
          get: desc.get,
          set: function (value) {
            try { report(value); } catch (e) {}
            return desc.set.call(this, value);
          },
          configurable: true,
          enumerable: desc.enumerable,
        });
      }
    }
  } catch (e) {}

  // 4. Observe DOM changes and run an initial + periodic scan.
  function startObserving() {
    try {
      var observer = new MutationObserver(function () { scan(); });
      observer.observe(document.documentElement || document, {
        childList: true, subtree: true, attributes: true,
        attributeFilter: ["src"],
      });
    } catch (e) {}
    scan();
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", startObserving);
  } else {
    startObserving();
  }
  // A few delayed scans catch lazily-initialised players.
  setTimeout(scan, 1500);
  setTimeout(scan, 4000);
})();

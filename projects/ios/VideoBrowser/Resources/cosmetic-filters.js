/*
 * cosmetic-filters.js
 *
 * Injected at document end when cosmetic filtering is enabled. Network-level blocking
 * (WKContentRuleList) stops ad resources from loading; this complements it by hiding the
 * empty containers / placeholders that ads would have occupied, plus a small set of
 * generic ad selectors. A light MutationObserver re-applies the rules to dynamic content.
 *
 * Kept intentionally conservative to avoid breaking page layout.
 */
(function () {
  "use strict";

  if (window.__videoBrowserCosmeticInstalled) return;
  window.__videoBrowserCosmeticInstalled = true;

  var SELECTORS = [
    "[id^='google_ads_']",
    "[id^='div-gpt-ad']",
    "iframe[src*='doubleclick.net']",
    "iframe[src*='googlesyndication']",
    "ins.adsbygoogle",
    ".ad-banner",
    ".ad-container",
    ".advertisement",
    ".ad-slot",
    "[class*='sponsored-ad']",
    "[aria-label='advertisement']",
  ];

  var css = SELECTORS.join(",") +
    "{display:none !important;visibility:hidden !important;height:0 !important;}";

  function injectStyle() {
    if (document.getElementById("__vb_cosmetic_style")) return;
    var style = document.createElement("style");
    style.id = "__vb_cosmetic_style";
    style.textContent = css;
    (document.head || document.documentElement).appendChild(style);
  }

  injectStyle();

  // Re-inject if the page replaces <head> (some SPAs do) and keep the rules applied.
  try {
    var observer = new MutationObserver(function () { injectStyle(); });
    observer.observe(document.documentElement || document, {
      childList: true, subtree: true,
    });
  } catch (e) {}
})();

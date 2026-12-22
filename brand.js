// brand.js — Injects frontdoor branding into the page at load time.
// Reads URL query parameters:
//
//   ?brandName=Acme&caption=Welcome&accentColor=%230f766e&logoUrl=https://...
//
// Falls back to data-* attributes on <body> if present, otherwise to
// defaults. Intended to be post-processed by the edge controller or served
// as-is for per-domain branding without rebuilding the image.
(function () {
  function getParam(name) {
    const m = new URLSearchParams(window.location.search).get(name);
    return m ? decodeURIComponent(m) : null;
  }

  function setIf(el, val, attr) {
    if (!el || !val) return;
    if (attr) el.setAttribute(attr, val);
    else el.textContent = val;
  }

  const brandName = getParam("brandName") || document.body.dataset.brandName;
  const caption = getParam("caption") || document.body.dataset.caption;
  const accentColor = getParam("accentColor") || document.body.dataset.accentColor;
  const logoUrl = getParam("logoUrl") || document.body.dataset.logoUrl;

  const root = document.documentElement;
  if (accentColor) root.style.setProperty("--accent", accentColor);

  const brandEl = document.getElementById("page-brand");
  const captionEl = document.getElementById("page-caption");
  const logoEl = document.getElementById("page-logo");
  const titleEl = document.getElementById("page-title");

  if (brandName) {
    setIf(brandEl, brandName);
    setIf(titleEl, brandName + " — Front Door");
  }
  if (caption) setIf(captionEl, caption);
  if (logoUrl) {
    setIf(logoEl, logoUrl, "src");
    logoEl.style.display = "block";
  }
})();

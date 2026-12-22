// Mode comes from the browser's media engine, not window.innerWidth reads:
// iOS fires orientationchange while innerWidth still holds the old size, and
// a PWA launch viewport can settle after first paint without a resize. A
// stale read flips the shell once and nothing flips it back.
const mobileQuery = window.matchMedia("(max-width: 699px)");

export function isMobileViewport(): boolean {
  return mobileQuery.matches;
}

export function onMobileViewportChange(check: () => void): void {
  if (typeof mobileQuery.addEventListener === "function") {
    mobileQuery.addEventListener("change", check);
  } else {
    mobileQuery.addListener(check);
  }
  window.addEventListener("resize", check);
  window.addEventListener("orientationchange", () => {
    check();
    window.setTimeout(check, 300);
  });
  window.addEventListener("pageshow", check);
  window.visualViewport?.addEventListener("resize", check);
  document.addEventListener("visibilitychange", () => {
    if (document.visibilityState === "visible") check();
  });
}

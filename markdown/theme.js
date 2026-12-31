// Light or dark: as you chose with the button in the bar, or else as the system. Runs before the page is drawn, so that a
// dark page does not start with a white flash.

(function () {
  "use strict";

  const system = window.matchMedia("(prefers-color-scheme: dark)");

  // In a cookie, because the port, and so the storage of the page, is another one for each Neovim
  const chosen = () => (/markdown_theme=(light|dark)/.exec(document.cookie) || [])[1];
  const current = () => chosen() || (system.matches ? "dark" : "light");

  function show() {
    const theme = current();
    document.documentElement.dataset.theme = theme;
    const button = document.getElementById("page-theme");
    if (!button) return;
    button.textContent = theme === "dark" ? "☀" : "☾";
    button.title = theme === "dark" ? "Light page" : "Dark page";
  }

  show();
  system.addEventListener("change", show);
  window.addEventListener("focus", show); // another tab may have changed it
  document.addEventListener("DOMContentLoaded", () => {
    show();
    document.getElementById("page-theme").onclick = () => {
      const theme = current() === "dark" ? "light" : "dark";
      document.cookie = `markdown_theme=${theme}; max-age=31536000; path=/; samesite=strict`;
      show();
    };
  });
})();

// The theme that you choose in the bar, and its dark or light colors. Runs before the page is drawn, so that a dark page does
// not start with a white flash. The colors are in the folder "themes".

(function () {
  "use strict";

  const THEMES = ["brogrammer", "tokyonight", "catppuccin", "word"];

  // In cookies, because the port, and so the storage of the page, is another one for each Neovim
  function read(name) {
    const found = document.cookie.split("; ").find((cookie) => cookie.startsWith(name + "="));
    return found && found.slice(name.length + 1);
  }
  function remember(name, value) {
    document.cookie = `${name}=${value}; max-age=31536000; path=/; samesite=strict`;
  }

  function current() {
    const chosen = read("markdown_theme");
    const theme = THEMES.includes(chosen) ? chosen : THEMES[0];
    // Each theme remembers its own. A Word document starts white.
    const mode = read("markdown_mode_" + theme) || (theme === "word" ? "light" : "dark");
    return { theme, mode };
  }

  function show() {
    const { theme, mode } = current();
    Object.assign(document.documentElement.dataset, { theme, mode });
    const button = document.getElementById("page-mode");
    if (!button) return;
    document.getElementById("page-theme").value = theme;
    button.textContent = mode === "dark" ? "☀" : "☾";
    button.title = mode === "dark" ? "Light colors" : "Dark colors";
  }

  show();
  window.addEventListener("focus", show); // another tab may have changed it
  document.addEventListener("DOMContentLoaded", () => {
    show();
    const menu = document.getElementById("page-theme");
    menu.onchange = () => {
      remember("markdown_theme", menu.value);
      show();
    };
    document.getElementById("page-mode").onclick = () => {
      const { theme, mode } = current();
      remember("markdown_mode_" + theme, mode === "dark" ? "light" : "dark");
      show();
    };
  });
})();

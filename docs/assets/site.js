// Reads the latest release from the GitHub API to show its version and size and link
// its DMG. Without JavaScript (or if the API is unreachable) the page keeps the version
// it was built with and the /releases/latest/download/MacSenses.dmg link.
(function () {
  var REPO = "rafabittt/macsenses";
  var lang = document.documentElement.lang;
  fetch("https://api.github.com/repos/" + REPO + "/releases/latest", { headers: { Accept: "application/vnd.github+json" } })
    .then(function (r) { if (!r.ok) throw new Error(r.status); return r.json(); })
    .then(function (j) {
      var dmg = (j.assets || []).filter(function (a) { return /\.dmg$/.test(a.name); })[0];
      var v = (j.tag_name || "").replace(/^v/, "");
      if (v) document.querySelectorAll("[data-version]").forEach(function (el) { el.textContent = v; });
      if (!dmg) return;
      document.querySelectorAll("[data-dl]").forEach(function (a) { a.href = dmg.browser_download_url; });
      var mb = (dmg.size / 1e6).toLocaleString(lang, { maximumFractionDigits: 1 }) + " MB";
      document.querySelectorAll("[data-size]").forEach(function (el) {
        el.textContent = mb;
        if (el.hidden) { el.hidden = false; el.textContent = " · " + mb; }
      });
    })
    .catch(function () {});
})();

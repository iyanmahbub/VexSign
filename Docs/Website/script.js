// VexSign product site: release sync and setup tabs.
// The page must stay fully usable without this file — every enhancement here
// upgrades static defaults rather than creating them.

(function () {
  "use strict";

  // ---- Live release sync ----------------------------------------------------
  // Pulls the latest published release so the hero, setup pane and nav buttons
  // always point at the current download. Static defaults already say
  // "v1.0.0" and link to releases/latest, so a failed fetch changes nothing.
  function syncRelease() {
    fetch("https://api.github.com/repos/raynmahbub/VexSign/releases/latest", {
      headers: { Accept: "application/vnd.github+json" }
    })
      .then(function (response) {
        if (!response.ok) {
          throw new Error("release lookup failed");
        }
        return response.json();
      })
      .then(function (release) {
        var version = (release.tag_name || "").replace(/^v/, "");
        if (version) {
          var label = document.getElementById("version");
          if (label) {
            label.textContent = "v" + version + " · iOS 26/27 ready";
          }
        }
        var asset = (release.assets || []).find(function (item) {
          return /\.ipa$/i.test(item.name || "");
        });
        var target = asset ? asset.browser_download_url : release.html_url;
        ["download-link", "setup-download-link", "nav-download"].forEach(function (id) {
          var link = document.getElementById(id);
          if (link && target) {
            link.href = target;
          }
        });
      })
      .catch(function () {
        // Offline or rate-limited: keep the static defaults.
      });
  }

  // ---- Segmented setup tabs -------------------------------------------------
  function wireTabs() {
    var buttons = document.querySelectorAll(".segmented .seg");
    buttons.forEach(function (button) {
      button.addEventListener("click", function () {
        buttons.forEach(function (other) {
          other.classList.remove("on");
          other.setAttribute("aria-selected", "false");
        });
        button.classList.add("on");
        button.setAttribute("aria-selected", "true");
        document.querySelectorAll(".pane").forEach(function (pane) {
          pane.classList.toggle("on", pane.id === button.dataset.pane);
        });
      });
    });
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", function () {
      syncRelease();
      wireTabs();
    });
  } else {
    syncRelease();
    wireTabs();
  }
})();

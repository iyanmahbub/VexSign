(function () {
  var badge = document.getElementById("release-badge");
  var dlBtn = document.getElementById("download-ipa");
  fetch("https://api.github.com/repos/iyanmahbub/VexSign/releases/latest")
    .then(function (r) { return r.ok ? r.json() : null; })
    .then(function (data) {
      if (!data || !data.tag_name) return;
      if (badge) badge.textContent = data.tag_name;
      if (dlBtn && data.html_url) dlBtn.href = data.html_url;
    })
    .catch(function () {});

  var copyBtn = document.getElementById("copy-btn");
  var repoUrl = document.getElementById("repo-url");
  if (copyBtn && repoUrl) {
    copyBtn.addEventListener("click", function () {
      if (navigator.clipboard) {
        navigator.clipboard.writeText(repoUrl.textContent).then(function () {
          copyBtn.textContent = "Copied";
          setTimeout(function () { copyBtn.textContent = "Copy"; }, 1600);
        });
      }
    });
  }

  var panels = {
    p12: "<p>Import your <code>.p12</code> certificate and <code>.mobileprovision</code> profile in <strong>Settings &rarr; Certificates</strong>, then sign any IPA in Library.</p>",
    free: "<p>Sign in with your Apple Account in <strong>Settings &rarr; Signing Methods</strong> to generate a 7-day development profile on-device.</p>",
    shortcut: "<p>Use the <strong>Refresh Expiring Apps</strong> Control Center widget or Shortcuts trigger to renew expiring apps.</p>",
    source: "<p>Run <code>git clone https://github.com/iyanmahbub/VexSign.git &amp;&amp; cd VexSign &amp;&amp; make bootstrap &amp;&amp; make verify</code>.</p>"
  };

  var tabPanel = document.getElementById("tab-panel");
  document.querySelectorAll(".seg-btn").forEach(function (btn) {
    btn.addEventListener("click", function () {
      document.querySelectorAll(".seg-btn").forEach(function (b) { b.classList.remove("active"); });
      btn.classList.add("active");
      if (tabPanel && panels[btn.dataset.tab]) {
        tabPanel.innerHTML = panels[btn.dataset.tab];
      }
    });
  });
})();

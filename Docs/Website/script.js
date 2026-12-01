const release = document.querySelector('#release');
const download = document.querySelector('#download');
fetch('https://api.github.com/repos/iyanmahbub/VexSign/releases/latest', { headers: { Accept: 'application/vnd.github+json' } })
  .then(response => { if (!response.ok) throw new Error('Release unavailable'); return response.json(); })
  .then(data => {
    if (typeof data.tag_name === 'string') release.firstChild.textContent = `${data.tag_name} `;
    const asset = Array.isArray(data.assets) && data.assets.find(item => typeof item.name === 'string' && item.name.endsWith('.ipa') && typeof item.browser_download_url === 'string' && item.browser_download_url.startsWith('https://github.com/iyanmahbub/VexSign/releases/download/'));
    if (asset) download.href = asset.browser_download_url;
  }).catch(() => {});
const copy = document.querySelector('#copy');
copy.addEventListener('click', async () => {
  try { await navigator.clipboard.writeText(document.querySelector('#source-url').textContent); copy.textContent = 'Copied'; }
  catch { copy.textContent = 'Select URL'; }
  setTimeout(() => { copy.textContent = 'Copy'; }, 2500);
});
const tabs = [...document.querySelectorAll('[role="tab"]')];
function selectTab(tab) {
  tabs.forEach(item => { const selected = item === tab; item.setAttribute('aria-selected', String(selected)); item.tabIndex = selected ? 0 : -1; document.getElementById(item.getAttribute('aria-controls')).hidden = !selected; });
}
tabs.forEach((tab, index) => {
  tab.addEventListener('click', () => selectTab(tab));
  tab.addEventListener('keydown', event => {
    if (!['ArrowLeft', 'ArrowRight', 'Home', 'End'].includes(event.key)) return;
    event.preventDefault();
    const next = event.key === 'Home' ? 0 : event.key === 'End' ? tabs.length - 1 : (index + (event.key === 'ArrowRight' ? 1 : -1) + tabs.length) % tabs.length;
    selectTab(tabs[next]); tabs[next].focus();
  });
});

// ==UserScript==
// @name         Profile Scout
// @namespace    https://github.com/thesylusx/EyeLoader
// @version      0.1.0
// @description  Mobile-first profile search and visible-media organizer.
// @match        https://www.instagram.com/*
// @match        https://onlyfans.com/*
// @match        https://www.onlyfans.com/*
// @match        https://fansly.com/*
// @match        https://www.privacy.com/*
// @grant        GM_getValue
// @grant        GM_setValue
// @grant        GM_openInTab
// @grant        GM_registerMenuCommand
// @run-at       document-end
// ==/UserScript==

(function () {
  'use strict';
  if (window.top !== window.self) return;
  const VERSION = '0.1.0';
  const KEY = 'profileScout.v1';
  const HOSTS = {
    'instagram.com': 'Instagram',
    'onlyfans.com': 'OnlyFans',
    'fansly.com': 'Fansly',
    'privacy.com': 'Privacy'
  };
  const defaults = {
    enabled: true, button: true, autoScan: true, showThumbnails: true,
    provider: 'https://simpcity.su/search/?q={query}',
    providers: [], history: [], favorites: [], media: [], albums: [],
    maxMedia: 500
  };
  const read = () => {
    try { const v = GM_getValue(KEY, {}); return Object.assign({}, defaults, v || {}); }
    catch (_) { try { return Object.assign({}, defaults, JSON.parse(localStorage.getItem(KEY) || '{}')); } catch (_) { return Object.assign({}, defaults); } }
  };
  let state = read();
  const save = () => { try { GM_setValue(KEY, state); } catch (_) { try { localStorage.setItem(KEY, JSON.stringify(state)); } catch (_) {} } };
  const host = location.hostname.replace(/^www\./, '').toLowerCase();
  const platform = Object.keys(HOSTS).find(h => host === h || host.endsWith('.' + h));
  if (!platform || !state.enabled) return;
  const platformName = HOSTS[platform];

  function usernameFromURL() {
    const parts = location.pathname.split('/').filter(Boolean);
    if (!parts.length) return '';
    const reserved = new Set(['accounts','about','explore','reels','stories','p','post','login','signup','discover','search','my','messages','notifications','settings','privacy','terms']);
    let candidate = parts[0].replace(/^@/, '').trim();
    if (reserved.has(candidate.toLowerCase())) return '';
    if (platform === 'instagram.com' && ['p','reel','tv'].includes(candidate.toLowerCase())) return '';
    return /^[a-zA-Z0-9._-]{1,64}$/.test(candidate) ? candidate : '';
  }
  let username = usernameFromURL();
  const profileURL = () => location.origin + '/' + encodeURIComponent(username);
  const searchURL = (template, query) => {
    const encoded = encodeURIComponent(query);
    return template.replace(/\{query\}/g, encoded);
  };
  const open = (url) => {
    try { if (typeof GM_openInTab === 'function') GM_openInTab(url, { active: true, insert: true }); else window.open(url, '_blank', 'noopener'); }
    catch (_) { window.open(url, '_blank', 'noopener'); }
  };
  function addHistory(query, url) {
    state.history.unshift({ query, url, platform, at: Date.now() });
    state.history = state.history.slice(0, 100); save();
  }
  function esc(s) { return String(s).replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])); }

  const style = document.createElement('style');
  style.textContent = `
  #ps-root{position:fixed;z-index:2147483646;right:14px;bottom:calc(18px + env(safe-area-inset-bottom));font:14px -apple-system,BlinkMacSystemFont,sans-serif;color:#f7f7fb}
  #ps-fab{width:52px;height:52px;border:0;border-radius:50%;background:#6558e8;color:white;font-size:23px;box-shadow:0 5px 22px #0006}
  #ps-panel{display:none;position:absolute;right:0;bottom:62px;width:min(350px,calc(100vw - 24px));max-height:min(72vh,620px);overflow:auto;background:#171821;border:1px solid #3a3b49;border-radius:18px;padding:14px;box-shadow:0 12px 40px #0008}
  #ps-panel.open{display:block} #ps-panel h3{margin:0 0 8px;font-size:17px} #ps-panel p{margin:5px 0;color:#b8bac8;font-size:12px}
  #ps-panel input,#ps-panel button,#ps-panel select{font:inherit} #ps-panel input{box-sizing:border-box;width:100%;padding:10px;border-radius:9px;border:1px solid #505163;background:#222431;color:white;margin:5px 0}
  .ps-row{display:flex;gap:7px;margin:8px 0}.ps-row button{flex:1}.ps-btn{border:0;border-radius:9px;padding:10px;background:#6558e8;color:white}.ps-secondary{background:#303241!important;color:#f3f3f8!important}
  .ps-stat{font-size:12px;color:#b8bac8}.ps-list{max-height:130px;overflow:auto;font-size:12px}.ps-item{padding:6px 0;border-bottom:1px solid #333542;overflow-wrap:anywhere}
  #ps-panel label{display:block;font-size:12px;color:#b8bac8;margin-top:7px}
  `;
  (document.head || document.documentElement).appendChild(style);
  const root = document.createElement('div'); root.id = 'ps-root';
  root.innerHTML = `
    <section id="ps-panel" aria-label="Profile Scout">
      <h3>Profile Scout <span style="font-size:10px;color:#9b9daa">v${VERSION}</span></h3>
      <p id="ps-profile"></p>
      <label>Username</label><input id="ps-user" autocomplete="off" autocapitalize="none" spellcheck="false">
      <div class="ps-row"><button class="ps-btn" id="ps-search">Search profile</button><button class="ps-btn ps-secondary" id="ps-fav">☆ Favorite</button></div>
      <div class="ps-row"><button class="ps-btn ps-secondary" id="ps-scan">Scan visible media</button><button class="ps-btn ps-secondary" id="ps-export">Export library</button></div>
      <p class="ps-stat" id="ps-count"></p><div class="ps-list" id="ps-media"></div>
      <label>Search provider URL (use {query})</label><input id="ps-provider">
      <div class="ps-row"><button class="ps-btn ps-secondary" id="ps-save">Save settings</button><button class="ps-btn ps-secondary" id="ps-history">Recent searches</button></div>
      <div class="ps-list" id="ps-history-list"></div>
      <p>Only media currently exposed in this page is listed. No login, paywall or access-control bypass.</p>
    </section>
    <button id="ps-fab" aria-label="Open Profile Scout" title="Profile Scout">⌕</button>`;
  document.documentElement.appendChild(root);
  const $ = id => root.querySelector('#' + id);
  $('ps-user').value = username;
  $('ps-provider').value = state.provider;
  function render() {
    $('ps-profile').textContent = platformName + (username ? ' · @' + username : ' · no profile username detected');
    $('ps-count').textContent = state.media.length + ' saved media records · ' + state.favorites.length + ' favorites';
    $('ps-media').innerHTML = state.media.slice(0, 30).map((m,i) => '<div class="ps-item">' + esc(m.kind.toUpperCase()) + ' · ' + esc(m.url.slice(0,110)) + '<button data-open="' + i + '" class="ps-btn ps-secondary" style="float:right;padding:3px 7px">Open</button></div>').join('');
  }
  function doSearch() {
    username = $('ps-user').value.trim().replace(/^@/, '');
    if (!/^[a-zA-Z0-9._-]{1,64}$/.test(username)) { alert('Please enter a valid username.'); return; }
    const query = username + ' ' + platformName;
    const url = searchURL(state.provider, query);
    if (!/^https:\/\//i.test(url)) { alert('Provider URL must use HTTPS.'); return; }
    addHistory(query, url); open(url); render();
  }
  function favorite() {
    username = $('ps-user').value.trim().replace(/^@/, '');
    if (!username) return;
    const id = platform + ':' + username.toLowerCase();
    const at = state.favorites.findIndex(x => x.id === id);
    if (at >= 0) state.favorites.splice(at,1);
    else state.favorites.unshift({id,platform,username,url:location.origin+'/'+username,at:Date.now()});
    save(); render(); $('ps-fav').textContent = at >= 0 ? '☆ Favorite' : '★ Saved';
  }
  function scan() {
    const found = [];
    const add = (url, kind) => {
      try {
        const u = new URL(url, location.href);
        if (!['http:','https:','blob:'].includes(u.protocol)) return;
        if (u.protocol === 'blob:') return;
        if (!found.some(x => x.url === u.href)) found.push({url:u.href,kind,platform,username,source:location.href,seenAt:Date.now()});
      } catch (_) {}
    };
    document.querySelectorAll('img').forEach(el => {
      if (el.currentSrc || el.src) {
        const r = el.getBoundingClientRect();
        if (r.width >= 80 && r.height >= 80) add(el.currentSrc || el.src,'image');
      }
    });
    document.querySelectorAll('video').forEach(el => {
      if (el.currentSrc) add(el.currentSrc,'video');
      el.querySelectorAll('source[src]').forEach(s => add(s.src,'video'));
    });
    document.querySelectorAll('audio').forEach(el => {
      if (el.currentSrc) add(el.currentSrc,'audio');
      el.querySelectorAll('source[src]').forEach(s => add(s.src,'audio'));
    });
    for (const item of found) {
      if (!state.media.some(x => x.url === item.url)) state.media.unshift(item);
    }
    state.media = state.media.slice(0, Math.max(50, Math.min(2000, Number(state.maxMedia)||500)));
    save(); render();
  }
  $('ps-fab').addEventListener('click', () => $('ps-panel').classList.toggle('open'));
  $('ps-search').addEventListener('click', doSearch);
  $('ps-fav').addEventListener('click', favorite);
  $('ps-scan').addEventListener('click', scan);
  $('ps-save').addEventListener('click', () => {
    const p = $('ps-provider').value.trim();
    if (!p.includes('{query}') || !/^https:\/\//i.test(p)) { alert('Use an HTTPS URL containing {query}.'); return; }
    state.provider = p; save(); alert('Settings saved.');
  });
  $('ps-export').addEventListener('click', () => {
    const blob = new Blob([JSON.stringify({version:VERSION,exportedAt:new Date().toISOString(),media:state.media,favorites:state.favorites,history:state.history},null,2)],{type:'application/json'});
    const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = 'profile-scout-library.json'; a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1500);
  });
  $('ps-history').addEventListener('click', () => {
    $('ps-history-list').innerHTML = state.history.slice(0,20).map(h => '<div class="ps-item">' + esc(h.query) + ' · ' + esc(new Date(h.at).toLocaleString()) + '</div>').join('');
  });
  $('ps-media').addEventListener('click', e => {
    const i = e.target && e.target.getAttribute('data-open');
    if (i !== null && i !== undefined && state.media[Number(i)]) open(state.media[Number(i)].url);
  });
  if (typeof GM_registerMenuCommand === 'function') {
    try { GM_registerMenuCommand('Open Profile Scout', () => $('ps-panel').classList.add('open')); } catch (_) {}
    try { GM_registerMenuCommand('Scan visible media', scan); } catch (_) {}
  }
  if (state.autoScan) {
    let timer = 0;
    const observer = new MutationObserver(() => {
      clearTimeout(timer); timer = setTimeout(() => { if ($('ps-panel').classList.contains('open')) scan(); }, 900);
    });
    observer.observe(document.documentElement, {childList:true,subtree:true});
  }
  window.addEventListener('popstate', () => { username = usernameFromURL(); $('ps-user').value = username; render(); });
  render();
})();

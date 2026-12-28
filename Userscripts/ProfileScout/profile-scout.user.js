// ==UserScript==
// @name         Profile Scout
// @namespace    https://github.com/thesylusx/EyeLoader
// @version      0.2.0
// @description  Mobile-first profile search, favorites and visible-media organizer.
// @match        https://www.instagram.com/*
// @match        https://onlyfans.com/*
// @match        https://www.onlyfans.com/*
// @match        https://fansly.com/*
// @match        https://privacy.com/*
// @match        https://www.privacy.com/*
// @grant        GM_getValue
// @grant        GM_setValue
// @grant        GM_download
// @grant        GM_openInTab
// @grant        GM_registerMenuCommand
// @run-at       document-end
// ==/UserScript==

(function () {
  'use strict';
  const VERSION = '0.2.0';
  const KEY = 'profileScout.v2';
  const SITES = [
    {host:'instagram.com',name:'Instagram',reserved:['accounts','about','explore','reels','stories','p','reel','tv','direct','legal','developer','web','challenge']},
    {host:'onlyfans.com',name:'OnlyFans',reserved:['my','login','signup','logout','posts','notifications','messages','subscriptions','bookmarks','settings','privacy','terms','help']},
    {host:'fansly.com',name:'Fansly',reserved:['login','signup','home','search','messages','notifications','settings','privacy','terms']},
    {host:'privacy.com',name:'Privacy',reserved:['login','signup','about','help','terms','privacy','settings']}
  ];
  const defaults = {enabled:true,autoScan:false,provider:'https://www.google.com/search?q={query}',history:[],favorites:[],media:[],albums:[{id:'inbox',name:'Inbox'}]};
  const copyDefaults = () => JSON.parse(JSON.stringify(defaults));
  function load() {
    try {
      const data = typeof GM_getValue === 'function' ? GM_getValue(KEY,null) : JSON.parse(localStorage.getItem(KEY)||'null');
      return Object.assign(copyDefaults(),data && typeof data === 'object' ? data : {});
    } catch (_) { return copyDefaults(); }
  }
  let state = load();
  for (const key of ['history','favorites','media','albums']) {
    if (!Array.isArray(state[key])) state[key] = [];
  }
  if (!state.albums.some(album => album && album.id === 'inbox')) state.albums.unshift({id:'inbox',name:'Inbox'});
  if (typeof state.provider !== 'string') state.provider = defaults.provider;
  function save() {
    try { if (typeof GM_setValue === 'function') GM_setValue(KEY,state); else localStorage.setItem(KEY,JSON.stringify(state)); }
    catch (e) { console.warn('[Profile Scout] Storage failed',e); }
  }
  const host = location.hostname.toLowerCase().replace(/^www\./,'');
  const site = SITES.find(s => host === s.host || host.endsWith('.'+s.host));
  if (!site || !state.enabled || window.top !== window.self) return;
  const valid = s => /^[a-zA-Z0-9._-]{1,64}$/.test(s);
  function detect() {
    const part = location.pathname.split('/').filter(Boolean)[0] || '';
    let name;
    try { name = decodeURIComponent(part).replace(/^@/,''); } catch (_) { return ''; }
    if (!name || site.reserved.includes(name.toLowerCase())) return '';
    return valid(name) ? name : '';
  }
  let username = detect(), observer = null, scanTimer = 0;
  const hostNode = document.createElement('div');
  hostNode.style.cssText = 'all:initial;position:fixed;z-index:2147483647;right:12px;bottom:calc(14px + env(safe-area-inset-bottom))';
  const root = hostNode.attachShadow({mode:'closed'});
  const style = document.createElement('style');
  style.textContent = ':host{all:initial}*{box-sizing:border-box}button,input,select{font:inherit}.fab{width:52px;height:52px;border:0;border-radius:50%;background:#6657e8;color:white;font-size:24px;box-shadow:0 5px 22px #0007}.panel{display:none;position:absolute;right:0;bottom:62px;width:min(360px,calc(100vw - 24px));max-height:min(76vh,680px);overflow:auto;padding:14px;background:#171923;color:#f7f7fb;border:1px solid #3a3c4b;border-radius:18px;box-shadow:0 12px 40px #0009;font:14px -apple-system,BlinkMacSystemFont,sans-serif}.panel.open{display:block}.head,.actions{display:flex;align-items:center;gap:7px}.head{justify-content:space-between}.head h2{font-size:17px;margin:0}.muted,.tiny{color:#b7bac9;font-size:12px}.tiny{font-size:11px}.field{display:block;margin:10px 0 4px;color:#c7c9d4;font-size:12px}input,select{width:100%;min-height:40px;border:1px solid #4b4e60;border-radius:9px;background:#242735;color:white;padding:9px}.actions{margin:8px 0}.btn{flex:1;min-height:38px;border:0;border-radius:9px;background:#6657e8;color:white;padding:8px}.sub{background:#303342}.section{margin-top:13px;padding-top:10px;border-top:1px solid #363847}.item{display:flex;align-items:center;gap:5px;padding:7px 0;border-bottom:1px solid #303342;font-size:11px}.item span{flex:1;min-width:0;overflow-wrap:anywhere}.item button{border:0;border-radius:7px;background:#303342;color:white;padding:6px}';
  root.append(style);
  const panel = document.createElement('section'); panel.className='panel'; panel.setAttribute('aria-label','Profile Scout');
  const fab = document.createElement('button'); fab.className='fab'; fab.type='button'; fab.textContent='⌕'; fab.setAttribute('aria-label','Open Profile Scout');
  root.append(panel,fab); document.documentElement.append(hostNode);
  const make = (tag,cls,text) => { const n=document.createElement(tag); if(cls)n.className=cls; if(text!==undefined)n.textContent=text; return n; };
  const btn = (text,cls,fn) => { const n=make('button','btn '+(cls||''),text); n.type='button'; n.addEventListener('click',fn); return n; };
  function note(text) { const n=panel.querySelector('[data-status]'); if(n)n.textContent=text; }
  function profileURL(name) { return location.origin+'/'+encodeURIComponent(name); }
  function providerURL(query) {
    if (!String(state.provider).includes('{query}')) throw new Error('Provider URL-এ {query} থাকতে হবে।');
    const url=new URL(state.provider.replace(/\{query\}/g,encodeURIComponent(query)));
    if(url.protocol!=='https:')throw new Error('শুধু HTTPS search provider ব্যবহার করুন।');
    return url.href;
  }
  function open(rawURL) {
    let url;
    try { const parsed=new URL(rawURL,location.href); if(!['http:','https:'].includes(parsed.protocol))throw new Error('Only HTTP(S) links can be opened.'); url=parsed.href; }
    catch(error) { note(error.message||'Invalid link.'); return; }
    try { if(typeof GM_openInTab==='function')GM_openInTab(url,{active:true,insert:true}); else window.open(url,'_blank','noopener,noreferrer'); }
    catch(_){window.open(url,'_blank','noopener,noreferrer');}
  }
  function favorite(name) {
    const id=site.host+':'+name.toLowerCase(), i=state.favorites.findIndex(x=>x.id===id);
    if(i>=0)state.favorites.splice(i,1);
    else state.favorites.unshift({id,platform:site.name,username:name,url:profileURL(name),at:Date.now()});
    save(); render();
  }
  function addMedia(raw,kind) {
    try {
      const url=new URL(raw,location.href);
      if(!['http:','https:'].includes(url.protocol)||state.media.some(x=>x.url===url.href))return;
      state.media.unshift({id:'m'+Date.now().toString(36)+Math.random().toString(36).slice(2,7),url:url.href,kind,platform:site.name,username,pageURL:location.href,albumId:'inbox',addedAt:Date.now()});
    } catch(_){}
  }
  function scan() {
    const before=state.media.length;
    document.querySelectorAll('img').forEach(img=>{const r=img.getBoundingClientRect();if(r.width>=80&&r.height>=80&&img.currentSrc)addMedia(img.currentSrc,'image');});
    document.querySelectorAll('video,audio').forEach(media=>{
      if(media.currentSrc)addMedia(media.currentSrc,media.tagName.toLowerCase());
      media.querySelectorAll('source[src]').forEach(s=>addMedia(s.src,media.tagName.toLowerCase()));
    });
    state.media=state.media.slice(0,1000); save(); render();
    note((state.media.length-before)+' new media record(s) saved.');
  }
  function downloadMedia(item) {
    if (typeof GM_download !== 'function') { note('এই userscript manager GM_download সমর্থন করে না।'); return; }
    let parsed;
    try { parsed=new URL(item.url); if(!['http:','https:'].includes(parsed.protocol))throw new Error('Only HTTP(S) media can be downloaded.'); }
    catch(error) { note(error.message||'Invalid media URL.'); return; }
    const extension = parsed.pathname.split('/').pop().split('.').pop().replace(/[^a-z0-9]/gi,'').slice(0,8) || 'bin';
    const filename = ('ProfileScout_'+(item.username||'media')+'_'+item.id+'.'+extension).replace(/[^a-z0-9._-]/gi,'_');
    try {
      GM_download({url:parsed.href,name:filename,onload:()=>note('Download queued: '+filename),onerror:error=>note('Download failed: '+(error&&error.details||error&&error.error||'unknown error'))});
      note('Download requested: '+filename);
    } catch (error) { note('Download failed: '+error.message); }
  }
  function importJSON() {
    const picker=document.createElement('input'); picker.type='file'; picker.accept='application/json,.json';
    picker.addEventListener('change',async()=>{
      const file=picker.files&&picker.files[0]; if(!file)return;
      try {
        const data=JSON.parse(await file.text());
        if(!data||typeof data!=='object')throw new Error('Invalid backup file.');
        const media=Array.isArray(data.media)?data.media.filter(x=>{if(!x||typeof x.url!=='string')return false;try{return ['http:','https:'].includes(new URL(x.url).protocol);}catch(_){return false;}}):[];
        const favorites=Array.isArray(data.favorites)?data.favorites.filter(x=>x&&typeof x.username==='string'):[];
        const history=Array.isArray(data.history)?data.history.filter(x=>x&&typeof x.query==='string'):[];
        const albums=Array.isArray(data.albums)?data.albums.filter(x=>x&&typeof x.id==='string'&&typeof x.name==='string'):[];
        const known=new Set(state.media.map(x=>x.url));
        media.forEach(x=>{if(!known.has(x.url)){state.media.push(Object.assign({id:'m'+Date.now().toString(36)+Math.random().toString(36).slice(2,7),kind:'file',albumId:'inbox',addedAt:Date.now()},x));known.add(x.url);}});
        const favIds=new Set(state.favorites.map(x=>x.id));
        favorites.forEach(x=>{if(x.id&&!favIds.has(x.id)){state.favorites.push(x);favIds.add(x.id);}});
        state.history=history.concat(state.history).slice(0,100);
        const albumIds=new Set(state.albums.map(x=>x.id));
        albums.forEach(x=>{if(!albumIds.has(x.id)){state.albums.push(x);albumIds.add(x.id);}});
        state.media=state.media.slice(0,1000); save(); render(); note('Backup imported. Media: '+media.length+', favorites: '+favorites.length+'.');
      } catch(error) { note('Import failed: '+error.message); }
    });
    picker.click();
  }
  function exportJSON() {
    const blob=new Blob([JSON.stringify({app:'Profile Scout',version:VERSION,exportedAt:new Date().toISOString(),favorites:state.favorites,history:state.history,media:state.media,albums:state.albums},null,2)],{type:'application/json'});
    const url=URL.createObjectURL(blob), a=document.createElement('a'); a.href=url; a.download='profile-scout-library.json'; a.click(); setTimeout(()=>URL.revokeObjectURL(url),2000);
  }
  function renderHistory() {
    const old=panel.querySelector('[data-history]'); if(old)old.remove();
    const list=make('div',''); list.dataset.history='1';
    state.history.slice(0,20).forEach(x=>list.append(make('div','item',x.query+' · '+new Date(x.at).toLocaleString())));
    panel.append(list);
  }
  function render() {
    panel.replaceChildren();
    const head=make('div','head'); head.append(make('h2','','Profile Scout'),make('span','tiny','v'+VERSION)); panel.append(head);
    panel.append(make('p','muted',site.name+(username?' · @'+username:' · username পাওয়া যায়নি')));
    panel.append(make('label','field','Username'));
    const input=make('input'); input.value=username; input.autocapitalize='none'; input.autocomplete='off'; input.spellcheck=false; panel.append(input);
    const row=make('div','actions');
    row.append(btn('Search profile','',()=>{
      const name=input.value.trim().replace(/^@/,''); if(!valid(name))return note('সঠিক username লিখুন।');
      username=name;
      try { const url=providerURL(name+' '+site.name); state.history.unshift({query:name+' '+site.name,url,platform:site.name,at:Date.now()}); state.history=state.history.slice(0,100); save(); open(url); render(); }
      catch(e){note(e.message);}
    }));
    row.append(btn(state.favorites.some(x=>x.id===site.host+':'+input.value.trim().toLowerCase())?'★ Saved':'☆ Favorite','sub',()=>{const name=input.value.trim().replace(/^@/,'');if(valid(name))favorite(name);else note('আগে username লিখুন।');}));
    panel.append(row);
    const tools=make('div','actions'); tools.append(btn('Scan visible media','sub',scan),btn('Export JSON','sub',exportJSON),btn('Import JSON','sub',importJSON)); panel.append(tools);
    const status=make('p','muted',''); status.dataset.status='1'; panel.append(status);
    panel.append(make('div','section'));
    panel.append(make('label','field','Search provider URL ({query} required)'));
    const provider=make('input'); provider.value=state.provider; provider.autocapitalize='none'; panel.append(provider);
    const settings=make('div','actions');
    settings.append(btn('Save provider','sub',()=>{const previous=state.provider;state.provider=provider.value.trim();try{providerURL('test');save();note('Provider saved.');}catch(e){state.provider=previous;note(e.message);}}));
    settings.append(btn('History','sub',renderHistory)); panel.append(settings);
    panel.append(make('div','section'));
    panel.append(make('strong','','Library · '+state.media.length+' media · '+state.favorites.length+' favorites'));
    const album= document.createElement('select');
    state.albums.forEach(a=>{const o=document.createElement('option');o.value=a.id;o.textContent=a.name;album.append(o);});
    const albumRow=make('div','actions'); albumRow.append(album,btn('New album','sub',()=>{const name=prompt('Album name');if(!name||!name.trim())return;state.albums.push({id:'a'+Date.now().toString(36),name:name.trim().slice(0,50)});save();render();})); panel.append(albumRow);
    state.media.slice(0,25).forEach(item=>{
      const r=make('div','item'); r.append(make('span','',item.kind+' · '+item.url));
      r.append(btn('Move','sub',()=>{item.albumId=album.value;save();note('Album updated.');}));
      r.append(btn('Open','sub',()=>open(item.url)));
      r.append(btn('↓','sub',()=>downloadMedia(item)));
      r.append(btn('×','sub',()=>{state.media=state.media.filter(x=>x.id!==item.id);save();render();})); panel.append(r);
    });
    if(!state.media.length)panel.append(make('p','muted','এখনও media সংরক্ষণ করা হয়নি। Scan visible media চাপুন।'));
    panel.append(make('div','section'));
    panel.append(make('strong','','Favorites'));
    state.favorites.slice(0,20).forEach(item=>{
      const r=make('div','item'); r.append(make('span','',(item.platform||'Profile')+' · @'+item.username));
      r.append(btn('Open','sub',()=>open(item.url)));
      r.append(btn('×','sub',()=>{state.favorites=state.favorites.filter(x=>x.id!==item.id);save();render();}));
      panel.append(r);
    });
    if(!state.favorites.length)panel.append(make('p','muted','No favorites saved.'));
    panel.append(make('p','tiny','শুধু পেজে দৃশ্যমান/প্রকাশিত media URL রাখা হয়। Login, paywall বা access-control bypass করা হয় না।'));
  }
  fab.addEventListener('click',()=>{panel.classList.toggle('open');fab.setAttribute('aria-expanded',panel.classList.contains('open')?'true':'false');});
  if(typeof GM_registerMenuCommand==='function'){
    try{GM_registerMenuCommand('Open Profile Scout',()=>panel.classList.add('open'));}catch(_){}
    try{GM_registerMenuCommand('Scan visible media',scan);}catch(_){}
  }
  function routeChanged(){const next=detect();if(next!==username){username=next;if(panel.isConnected)render();}}
  const push=history.pushState, replace=history.replaceState;
  const wrappedPush=function(){const result=push.apply(this,arguments);queueMicrotask(routeChanged);return result;};
  const wrappedReplace=function(){const result=replace.apply(this,arguments);queueMicrotask(routeChanged);return result;};
  history.pushState=wrappedPush;
  history.replaceState=wrappedReplace;
  window.addEventListener('popstate',routeChanged);
  window.addEventListener('pagehide',()=>{if(observer)observer.disconnect();clearTimeout(scanTimer);if(history.pushState===wrappedPush)history.pushState=push;if(history.replaceState===wrappedReplace)history.replaceState=replace;hostNode.remove();},{once:true});
  if(state.autoScan){
    observer=new MutationObserver(()=>{if(!panel.classList.contains('open'))return;clearTimeout(scanTimer);scanTimer=setTimeout(scan,1200);});
    observer.observe(document.documentElement,{childList:true,subtree:true});
  }
  render();
})();

document.addEventListener('DOMContentLoaded', ()=>{
  document.documentElement.setAttribute('data-visible','0');
  if (app) app.classList.add('hidden');
  if (auth) auth.classList.add('hidden');
  const compose = document.querySelector('#compose'); if (compose) compose.classList.add('hidden');

});

let state = {
  mailbox: 'inbox',
  emails: [],
  selectedId: null,
  isOpen: false,
  isLoggedIn: false,
  address: null,
  accent: '#4f46e5',
  notify: true,
  signature: 'Regards,\nYour Name',
  labels: ['General','Work','Invoices'],
  filters: [{name: "Move 'Invoice' to Invoices", match: "subject contains 'invoice'", action: "apply label Invoices"}],
};

const $ = (s)=>document.querySelector(s);
const app = document.querySelector('#app');
const auth = document.querySelector('#auth');
const list = document.querySelector('#list');
const reader = document.querySelector('#reader');
const inboxView = document.querySelector('#inboxView');
const settingsView = document.querySelector('#settingsView');

function nui(name, data={}){
  const res = (typeof GetParentResourceName === 'function') ? GetParentResourceName() : 'qb-email';
  fetch(`https://${res}/${name}`, {method:'POST', body:JSON.stringify(data)});
}

function applyTheme(){
  document.documentElement.style.setProperty('--accent', state.accent);
}

function renderList(){
  list.innerHTML = '';
  state.emails.forEach(e=>{
    const el = document.createElement('div');
    el.className = 'emailItem' + (state.selectedId===e.id?' active':'');
    const date = e.timestamp || e.date || '';
    const subject = e.subject || '';
    const snippet = (e.message || '').slice(0, 80);

  const who = (state.mailbox === 'sent')
    ? ('To: ' + (e.receiver_address || e.receiver_identifier || 'Unknown'))
    : ('From: ' + (e.sender_address || e.sender_identifier || 'Unknown'));

    el.innerHTML = `<div class="emailHeader"><div>${who}</div><div class="date">${date}</div></div>
      <div class="emailSubject">${subject}</div>
      <div class="emailSnippet">${snippet}...</div>`;
    el.onclick = ()=>{ if(state.mailbox==='drafts'){ nui('openDraft', { id: e.id }); } else { state.selectedId = e.id; renderList(); renderReader(); } };
    list.appendChild(el);
  });
}

function renderReader(){
  if(!state.selectedId){
    reader.innerHTML = `<div class="empty"><div class="mailIcon">✉</div><div>Select an email to read</div></div>`;
    return;
  }
  const e = state.emails.find(x=>x.id===state.selectedId);
  if(!e){ return; }
  const sender = e.sender_identifier || e.sender || 'Unknown';
  const date = e.timestamp || e.date || '';
  const body = e.message || '';
  reader.innerHTML = `<div class="readerActions">${state.mailbox==="trash" ? '<button id="btnRestore" class="btn">Restore</button><button id="btnDelete" class="btn danger">Delete</button>' : (state.mailbox==="sent" ? '<button id="btnDelete" class="btn danger">Delete</button>' : '<button id="btnReply" class="btn accent">Reply</button><button id="btnDelete" class="btn danger">Delete</button>')}</div><h2 style="font-size:20px;
  
font-weight:800;margin:0 0 8px 0;">${e.subject||''}</h2>
    <div style="color:#94a3b8;font-size:12px;margin-bottom:12px;">From: ${sender} | ${date}</div>
    <pre style="white-space:pre-wrap;font-family:inherit;">${body}\n\n${state.signature}</pre>`;
}

function setView(name){
  state.mailbox = (name === 'sent') ? 'sent' : 'inbox';
  document.querySelectorAll('.nav li').forEach(li=>li.classList.remove('active'));
  const tab = document.querySelector(`.nav li[data-view="${name}"]`);
  if (tab) tab.classList.add('active');
  if(name==='inbox'){ inboxView.classList.remove('hidden'); settingsView.classList.add('hidden'); nui('getEmails'); }
  else if(name==='sent'){ inboxView.classList.remove('hidden'); settingsView.classList.add('hidden'); nui('getSent'); }
  else if(name==='drafts'){ inboxView.classList.remove('hidden'); settingsView.classList.add('hidden'); nui('getDrafts'); }
  else if(name==='trash'){ inboxView.classList.remove('hidden'); settingsView.classList.add('hidden'); state.mailbox='trash'; nui('getTrash'); }
  else { inboxView.classList.add('hidden'); settingsView.classList.remove('hidden'); }
}

function openUI(){
  app.classList.remove('hidden'); auth.classList.add('hidden'); state.isOpen=true;
  setView('inbox'); renderList(); renderReader(); applyTheme();
  nui('getEmails');
}

function openAuth(){
  app.classList.add('hidden'); auth.classList.remove('hidden'); state.isOpen=false;
}

document.addEventListener('DOMContentLoaded', ()=>{
  app.classList.add('hidden');
  auth.classList.add('hidden');
  const compose = document.querySelector('#compose'); if (compose) compose.classList.add('hidden');
});

window.addEventListener('message', (e)=>{
  const d = e.data||{};

  if (d.action === 'closeEmail') {
    document.documentElement.setAttribute('data-visible','0');
    if (app) app.classList.add('hidden');
    if (auth) auth.classList.add('hidden');
  }

  if (d.action === 'closeCompose') {
  const compose = document.querySelector('#compose');
  if (compose) compose.classList.add('hidden');
}


  if (d.action === 'hardHide') {
    if (app) app.classList.add('hidden');
    if (auth) auth.classList.add('hidden');
    const compose = document.querySelector('#compose'); if (compose) compose.classList.add('hidden');
    state.isOpen = false; state.isLoggedIn = false;
  }

  if(d.action==='open'){ document.documentElement.setAttribute('data-visible','1'); openUI(); }
  if(d.action==='sessionResult'){
    if(d.ok){ document.documentElement.setAttribute('data-visible','1'); state.isLoggedIn=true; state.address=d.address; openUI(); nui('getEmails'); }
    else { openAuth(); }
  }
  if(d.action==='loginOk'){ document.documentElement.setAttribute('data-visible','1');
    state.isLoggedIn=true; state.address=d.address; openUI(); nui('getEmails');
  }
  if(d.action==='loginFail'){
    alert(d.reason||'Login failed');
  }
  if(d.action==='emails'){
    state.emails = d.emails||[];
    if(state.emails[0]) state.selectedId = state.emails[0].id;
    renderList(); renderReader();
  }
  if(d.action==='newEmail'){
    state.emails.unshift(d.email); renderList();
  }
  if(d.action==='prefs'){
    if(d.prefs){ state.accent=d.prefs.accent||state.accent; state.notify=!!d.prefs.notify; state.signature=d.prefs.signature||state.signature; }
    applyTheme();
  }
});

// Sidebar nav
document.querySelectorAll('.nav li[data-view]').forEach(li=>{
  li.addEventListener('click', ()=>setView(li.dataset.view));
});

// Compose
const composeBtn = document.querySelector('#composeBtn');
if (composeBtn) composeBtn.onclick = ()=>{ document.querySelector('#compose').classList.remove('hidden'); };
const closeCompose = document.querySelector('#closeCompose');
if (closeCompose) closeCompose.onclick = ()=>{ document.querySelector('#compose').classList.add('hidden'); };
const sendBtn = document.querySelector('#send');
if (sendBtn) sendBtn.onclick = ()=>{
  const to = document.querySelector('#to').value;
  const subject = document.querySelector('#subject').value;
  const body = document.querySelector('#body').value;
  nui('sendEmail', { to, subject, message: body });
  document.querySelector('#compose').classList.add('hidden');
  document.querySelector('#to').value=''; document.querySelector('#subject').value=''; document.querySelector('#body').value='';
};

// Auth
let isRegister = false;
const toggleAuth = document.querySelector('#toggleAuth');
if (toggleAuth) toggleAuth.onclick = ()=>{
  isRegister = !isRegister;
  document.querySelector('.authTitle').textContent = isRegister ? 'Register' : 'Login';
  document.querySelector('#authSubmit').textContent = isRegister ? 'Register' : 'Login';
};
const authSubmit = document.querySelector('#authSubmit');
if (authSubmit) authSubmit.onclick = ()=>{
  const address = document.querySelector('#authAddress').value;
  const password = document.querySelector('#authPassword').value;
  if(isRegister){ nui('register', {address, password}); }
  else { nui('login', {address, password}); }
};

// Settings tabs
document.querySelectorAll('.tab').forEach(tab=>{
  tab.addEventListener('click', ()=>{
    document.querySelectorAll('.tab').forEach(t=>t.classList.remove('active'));
    document.querySelectorAll('.tabBody').forEach(b=>b.classList.add('hidden'));
    tab.classList.add('active');
    const body = document.querySelector('#tab-'+tab.dataset.tab);
    if (body) body.classList.remove('hidden');
  });
});

// Appearance swatches
const colors = ['#4f46e5','#ef4444','#10b981','#f59e0b','#06b6d4','#a855f7','#94a3b8'];
const sw = document.querySelector('#swatches');
if (sw) {
  colors.forEach(c=>{
    const el = document.createElement('div'); el.className='sw'; el.style.background=c;
    el.onclick = ()=>{ state.accent=c; applyTheme(); nui('savePrefs', {accent: state.accent, notify: state.notify, signature: state.signature, display_name: document.querySelector('#displayName')?.value}); };
    sw.appendChild(el);
  });
}

// Notifications toggle
const notifyToggle = document.querySelector('#notifyToggle');
if (notifyToggle) notifyToggle.onchange = ()=>{
  state.notify = notifyToggle.checked;
  nui('savePrefs', {accent: state.accent, notify: state.notify, signature: state.signature, display_name: document.querySelector('#displayName')?.value});
};

// Signature save
const signatureInput = document.querySelector('#signatureInput');
const saveSignature = document.querySelector('#saveSignature');
if (saveSignature) saveSignature.onclick = ()=>{
  state.signature = signatureInput.value;
  nui('savePrefs', {accent: state.accent, notify: state.notify, signature: state.signature, display_name: document.querySelector('#displayName')?.value});
};

// Account save
const saveAccount = document.querySelector('#saveAccount');
if (saveAccount) saveAccount.onclick = ()=>{
  nui('savePrefs', {accent: state.accent, notify: state.notify, signature: state.signature, display_name: document.querySelector('#displayName')?.value});
};

// Labels
const addLabelBtn = document.querySelector('#addLabel');
if (addLabelBtn) addLabelBtn.onclick = ()=>{
  const v = document.querySelector('#newLabel').value.trim(); if(!v) return;
  nui('addLabel', {name:v});
  const chip = document.createElement('span'); chip.className='chip'; chip.textContent=v; document.querySelector('#labels').appendChild(chip);
  document.querySelector('#newLabel').value='';
};

// Filters
const addFilterBtn = document.querySelector('#addFilter');
if (addFilterBtn) addFilterBtn.onclick = ()=>{
  const match = document.querySelector('#matchInput').value.trim();
  const action = document.querySelector('#actionInput').value.trim();
  if(!match || !action) return;
  nui('addFilter', {match, action});
  const el = document.createElement('div'); el.className='card'; el.innerHTML=`<div>${match}</div><div style="color:#94a3b8;font-size:12px;">then ${action}</div>`;
  document.querySelector('#filters').appendChild(el);
  document.querySelector('#matchInput').value=''; document.querySelector('#actionInput').value='';
};

// Back to inbox buttons
document.querySelectorAll('.backToInbox').forEach(b=>b.onclick=()=>setView('inbox'));

// Close button
const closeBtn = document.querySelector('#closePanel');
if (closeBtn) closeBtn.onclick = ()=>{
  nui('closeEmail');
  document.documentElement.setAttribute('data-visible','0');
  if (app) app.classList.add('hidden');
  if (auth) auth.classList.add('hidden');
};

// ESC to close
window.addEventListener('keydown', (ev)=>{
  if (ev.key === 'Escape') {
    nui('closeEmail');
    document.documentElement.setAttribute('data-visible','0');
    if (app) app.classList.add('hidden');
    if (auth) auth.classList.add('hidden');
  }
});

// Handle sent emails payload
window.addEventListener('message', (e)=>{
  const d = e.data||{};
  if(d.action==='sentEmails'){
    state.emails = d.emails||[];
    state.selectedId = state.emails[0] ? state.emails[0].id : null;
    renderList(); renderReader();
  }
});
// Open draft into composer
window.addEventListener('message', (e)=>{
  const d = e.data||{};
  if (d.action === 'openDraft') {
    const compose = document.querySelector('#compose'); 
    if (compose) compose.classList.remove('hidden');
    document.querySelector('#to').value = d.to || '';
    document.querySelector('#subject').value = d.subject || '';
    document.querySelector('#body').value = d.body || '';
    compose.dataset.draftId = d.id || '';
  }
});

// Save Draft
const saveDraftBtn = document.querySelector('#saveDraft');
if (saveDraftBtn) saveDraftBtn.onclick = ()=>{
  const compose = document.querySelector('#compose');
  const id = compose?.dataset?.draftId || null;
  const to = document.querySelector('#to').value;
  const subject = document.querySelector('#subject').value;
  const body = document.querySelector('#body').value;
  nui('saveDraft', { id, to, subject, body });
};

window.addEventListener('message', (e)=>{
  const d = e.data||{};
  if (d.action==='draftSaved') {
    // Stay in drafts and refresh list
    document.querySelector('#compose')?.classList.add('hidden');
    document.querySelector('#compose')?.removeAttribute('data-draft-id');
    state.mailbox = 'drafts';
    nui('getDrafts');
  }
});

window.addEventListener('message', (e)=>{
  const d = e.data||{};
  if (d.action==='drafts') {
    state.emails = d.emails || [];
    state.selectedId = null;
    renderList(); renderReader();
  }
});


// Attach actions after each render


// Global delegated click handler for reader action buttons
document.addEventListener('click', (ev)=>{
  const t = ev.target;
  if (!t) return;

  if (t.id === 'btnReply') {
    console.log('[qb-email] reply clicked');
    const e = state.emails.find(x=>x.id===state.selectedId);
    if (!e) return;
    // open compose modal
    const compose = document.querySelector('#compose');
    if (compose) compose.classList.remove('hidden');
    // fill inputs
    const to = document.getElementById('to');
    const subject = document.getElementById('subject');
    const body = document.getElementById('body');
    if (to) to.value = e.sender_address || e.sender_identifier || '';
    if (subject) subject.value = (e.subject && e.subject.startsWith('Re:') ? e.subject : 'Re: ' + (e.subject||''));
    const q = `\n\n--- On ${e.date||e.timestamp||''}, ${e.sender_identifier||''} wrote: ---\n${e.message||''}`;
    if (body) body.value = q;
    return;
  }

  if (t.id === 'btnDelete') {
    console.log('[qb-email] delete clicked');
    const e = state.emails.find(x=>x.id===state.selectedId);
    if (!e) return;
    nui('deleteEmail', { id: e.id, box: state.mailbox });
    // refresh list after a short delay
    setTimeout(()=>{ 
      if (state.mailbox === 'sent') nui('getSent'); else nui('getEmails'); 
    }, 150);
    return;
  }
});


// Deleted (Trash) payload
window.addEventListener('message', (e)=>{
  const d = e.data||{};
  if (d.action==='trashEmails') {
    state.emails = d.emails||[];
    state.selectedId = null;
    renderList(); renderReader();
  }
});


// Logout button handler
document.addEventListener('click', (ev)=>{
  const t = ev.target;
  if (t && t.id === 'logoutBtn') {
    nui('logout', {});
    // hide UI
    app.classList.add('hidden');
    auth.classList.remove('hidden');
    state.isLoggedIn = false;
    state.address = null;
  }
});

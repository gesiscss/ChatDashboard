// Forward encrypted donations and only the monitoring data enabled by the study.
(() => {
  const frame = () => document.getElementById('workspace');
  const participant = () => document.getElementById('participant');
  let ready = false;
  let pending = null;
  let failureCodes = [];
  let hashSelection = false;
  function finish(ok) {
    if (!pending) return;
    pending = null;
    if (ok) window.stopExitIntent = true;
    frame()?.contentWindow.postMessage({saved: ok}, location.origin);
  }
  $(document).on('shiny:disconnected', () => {
    ready = false;
    participant().inert = true;
  });
  // Returning through browser history after leaving the page is a new visit.
  window.addEventListener('pageshow', event => {
    if (event.persisted) location.reload();
  });
  Shiny.addCustomMessageHandler('visitReady', state => {
    ready = true;
    participant().hidden = false;
    participant().inert = false;
    // Reconcile a lost acknowledgement with the server before allowing a retry.
    if (pending) finish(state.saved === pending);
  });
  Shiny.addCustomMessageHandler('startLocal', config => {
    failureCodes = config.failureCodes || [];
    hashSelection = config.hashSelection === true;
    const child = frame();
    // Assigning even the same URL again destroys the running webR worker.
    if (child.hasAttribute('src')) return;
    child.onload = () => child.contentWindow.postMessage({config}, location.origin);
    child.src = 'local/index.html?v=selection';
  });
  window.addEventListener('message', event => {
    if (event.origin !== location.origin || event.source !== frame()?.contentWindow || pending) return;
    const {iv, session, data, failure, selectionHash} = event.data || {};
    if (!ready) {
      if (iv && session && data) frame().contentWindow.postMessage({saved:false}, location.origin);
      return;
    }
    if (failureCodes.includes(failure)) {
      Shiny.setInputValue('technicalFailure', failure, {priority:'event'});
      return;
    }
    if (![iv, session, data].every(s => typeof s === 'string' && /^[A-Za-z0-9+/]+=*$/.test(s))) return;
    const donation = {iv, session, data};
    if (hashSelection && typeof selectionHash === 'string' && /^[a-f0-9]{128}$/.test(selectionHash)) {
      donation.selectionHash = selectionHash;
    }
    pending = iv;
    Shiny.setInputValue('encryptedDonation', donation, {priority: 'event'});
    // Keep the ciphertext out of Shiny's cached inputs on reconnection.
    Shiny.setInputValue('encryptedDonation', null, {priority: 'event'});
  });
  Shiny.addCustomMessageHandler('donationResult', finish);
})();

if (document.currentScript.dataset.exitQuestionnaire === 'true') {
  window.modalOpen = false;
  window.stopExitIntent = false;
  let cooldown = false;
  document.addEventListener('mouseout', function(e){
    if (window.modalOpen || cooldown || window.stopExitIntent) return;
    if (!e.relatedTarget && e.clientY <= 0) {
      if (typeof Shiny !== 'undefined') {
        Shiny.setInputValue('exit_intent', Date.now(), {priority:'event'});
        window.modalOpen=true; cooldown=true; setTimeout(()=>cooldown=false, 3000);
      }
    }
  }, {passive:true});
}

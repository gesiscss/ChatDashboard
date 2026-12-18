import {Engine, encrypt} from './engine.js?v=selection';

const byId = id => document.getElementById(id);
const t = key => typeof key === 'number' ? cfg.text[key - 1] : cfg.copy[key];
let cfg, engine, info, table, sourceName, pending = false;
let confirmationTimer, currentPreview, failureCode;
const checked = new Set(), removed = new Set();

// All local jobs share webR's virtual filesystem. Serialize options and results.
let queue = Promise.resolve();
function local(job) {
  const result = queue.then(job);
  queue = result.catch(() => {});
  return result;
}

function status(key, error = false, code) {
  failureCode = code;
  const el = byId('status');
  el.textContent = key ? t(key) : '';
  el.classList.toggle('error', error);
  el.hidden = !key;
  if (error) window.scrollTo(0,0);
}

// Never pass an exception, filename or chat value to the parent.
function failure(code, message) {
  status(message, true, code);
  if (cfg.failureCodes?.includes(code)) parent.postMessage({failure:code}, location.origin);
}

function show(id) {
  document.querySelectorAll('main > section').forEach(section => section.hidden = section.id !== id);
  const title = t({choose:15, identify:87, review:28, results:46}[id]);
  // Update the visible navbar label only. Its Shiny value stays constant.
  const link = Array.from(parent.document.querySelectorAll('#ChatDashboard a'))
    .find(el => el.dataset.value === t(15));
  if (link) link.textContent = title;
  window.frameElement.title = title;
  parent.scrollTo(0,0);
  window.scrollTo(0,0);
}

async function parse() {
  const file = byId('file').files[0];
  if (!file) return status('fileError', true);
  if (!/\.(txt|zip)$/i.test(file.name)) return failure('FILE_UNSUPPORTED', 'fileError');
  if (!file.size) return failure('FILE_EMPTY', 'fileError');
  if (file.size > cfg.maxFileBytes) return failure('FILE_TOO_LARGE', 'fileError');
  byId('submit').disabled = true;
  let stage = 'RUNTIME_FAILED';
  try {
    if (!engine) {
      status('loading');
      const ready = new Engine();
      await ready.init(cfg);
      engine = ready;
    }
    status(1);
    stage = 'PARSING_FAILED';
    info = await engine.parse(file, byId('tz').value);
    if (!info.count) {
      if (cfg.consent != null) return failure('CONSENT_FILTER_EMPTY', 'empty');
      return status('empty', true);
    }
    stage = 'PREVIEW_FAILED';
    sourceName = file.name;
    byId('file').value = byId('filename').value = '';
    setupDonor();
    status();
  } catch {
    failure(stage, engine ? 'failed' : 'initError');
  } finally {
    byId('submit').disabled = false;
  }
}

function language() {
  return {
    search:t('table.search'), lengthMenu:t('table.lengthMenu'), info:t('table.info'),
    infoEmpty:t('table.infoEmpty'), infoFiltered:t('table.infoFiltered'),
    emptyTable:t('table.emptyTable'), zeroRecords:t('table.zeroRecords'),
    paginate:{previous:t('table.previous'),next:t('table.next'),first:t('table.first'),last:t('table.last')}
  };
}

function setupDonor() {
  show('identify');
  const list = byId('selection_frame');
  const select = byId('person_select');
  const tiles = info.people.map(person => {
    select.add(new Option(person.alias, person.id));
    const tile = document.createElement('button');
    tile.type = 'button';
    tile.className = 'sender-tile';
    tile.value = String(person.id);
    tile.setAttribute('aria-pressed','false');
    const alias = document.createElement('small');
    alias.textContent = person.alias;
    tile.append(document.createTextNode(person.name), alias);
    tile.onclick = () => select.selectize.setValue(tile.value);
    list.append(tile);
    return tile;
  });
  if (tiles.length > 10) {
    const search = document.createElement('input');
    search.type = 'search';
    search.className = 'form-control';
    search.placeholder = t('find');
    search.setAttribute('aria-label', t('find'));
    search.oninput = () => {
      const term = search.value.trim().toLowerCase();
      for (const tile of tiles) tile.hidden = !tile.textContent.toLowerCase().includes(term);
    };
    list.before(search);
  }
  $(select).selectize({onChange:value => {
    byId('person_submit').hidden = !value;
    for (const tile of tiles) tile.setAttribute('aria-pressed',String(tile.value === value));
  }});
  byId('person_submit').onclick = () => {
    show('review');
    const touch = matchMedia('(pointer: coarse)').matches;
    $('#show_vars').selectpicker({mobile:touch, selectedTextFormat:'count > 2',
      countSelectedText:t('columnCount')}).on('changed.bs.select', () => buildTable(true));
    buildTable();
  };
}

function selection() {
  return {columns:$('#show_vars').val(), removed:[...removed], donor:Number($('#person_select').val())};
}

function eligible(opt) {
  return opt.columns.filter(k => info.safe.includes(k));
}

function buttons() {
  const opt = selection();
  const empty = info.count <= removed.size || !opt.columns.length;
  const noColumns = cfg.save && !eligible(opt).length;
  byId('selectionCount').textContent = [
    t('remaining') + ': ' + (info.count - removed.size),
    checked.size ? t('marked') + ': ' + checked.size + '. ' + t('resolve') : '',
    noColumns ? t('noColumns') : ''
  ].filter(Boolean).join(' · ');
  byId('excludeRows').disabled = !checked.size || !opt.columns.length;
  byId('RestoreRows').disabled = !removed.size;
  byId('downloadSelection').classList.toggle('disabled', empty || !!checked.size);
  byId('donation').disabled = pending || empty || !!checked.size || noColumns ||
    (cfg.save && (!cfg.publicKey || !currentPreview?.ready));
}

function buildTable(keepPicker = false) {
  currentPreview = null;
  buttons();
  const opt = selection();
  const frame = byId('frame');
  const stacked = matchMedia('(max-width: 991px)').matches;
  // On narrow screens the table sits above the picker. Hold its space until webR replies.
  if (keepPicker && stacked && table) {
    frame.style.height = frame.getBoundingClientRect().height + 'px';
  }
  if (table) table.destroy();
  if (!opt.columns.length) {
    table = null;
    frame.textContent = t('columns.single');
    frame.style.height = '';
    return;
  }
  const element = document.createElement('table');
  element.className = 'display';
  element.style.width = '100%';
  frame.replaceChildren(element);
  const escape = $.fn.dataTable.render.text().display;
  table = $(element).DataTable({
    language:language(), ordering:false, scrollX:true, scrollY:stacked ? '60vh' : '750px', searchDelay:250,
    // DataTables delegates paging and search to local webR. No HTTP endpoint.
    serverSide:true,
    ajax: async (req, callback) => {
      if (!element.isConnected) return;
      // Searches and page changes can request another draw before webR finishes.
      const preview = {ready:false};
      currentPreview = preview;
      const isCurrent = () => element.isConnected && currentPreview === preview;
      buttons();
      try {
        const page = await local(() => engine.preview({...opt,query:req.search.value,
          offset:req.start,limit:req.length}));
        if (!isCurrent()) return;
        callback({draw:req.draw,recordsTotal:info.count-opt.removed.length,recordsFiltered:page.count,
          data:page.ids.map((id,i) => [id, ...page.cells.map(col => col[i])])});
        if (!isCurrent()) return;
        preview.ready = true;
        if (failureCode === 'PREVIEW_FAILED') status();
        buttons();
      } catch {
        if (isCurrent()) failure('PREVIEW_FAILED','failed');
      } finally {
        if (isCurrent() && frame.style.height) {
          // Keep the picker in place even when the new columns wrap onto fewer lines.
          const body = frame.querySelector('.dataTables_scrollBody');
          const height = frame.offsetHeight;
          frame.style.height = '';
          if (body && preview.ready) {
            const available = height - (frame.offsetHeight - body.offsetHeight);
            if (available > 0) body.style.minHeight = body.style.maxHeight = available + 'px';
          }
        }
      }
    },
    columns:[{title:''}, ...opt.columns.map(k => ({
      title:escape(cfg.uiLabels[k]), className:info.safe.includes(k) ? '' : 'private',
      render(value) {
        const text = String(value ?? '');
        return escape(text.length > 35 ? text.slice(0,50) + '...' : text);
      },
      createdCell(td,value) { if (value != null) td.title = String(value); }
    }))],
    rowCallback(row, data) {
      row.classList.toggle('selected',checked.has(data[0]));
      row.tabIndex = 0;
      row.setAttribute('aria-selected', String(checked.has(data[0])));
    }
  });
  $(element).on('click keydown','tbody tr',function(event) {
    if (event.type === 'keydown' && ![' ','Enter'].includes(event.key)) return;
    const id = table.row(this).data()?.[0];
    if (!id) return;
    event.preventDefault();
    checked.has(id) ? checked.delete(id) : checked.add(id);
    this.classList.toggle('selected',checked.has(id));
    this.setAttribute('aria-selected', String(checked.has(id)));
    buttons();
  });
}

function donationSummary(opt) {
  const summary = document.createElement('span');
  summary.className = 'donation-summary';
  function section(title, text) {
    const heading = document.createElement('strong');
    heading.textContent = title;
    const body = document.createElement('span');
    body.textContent = text;
    summary.append(heading, body);
  }
  const count = info.count - opt.removed.length;
  const rows = t(count === 1 ? 'oneRow' : 'rows').replace('{0}', String(count));
  const labels = keys => keys.map(k => cfg.uiLabels[k]).join(', ');
  const omitted = opt.columns.filter(k => !info.safe.includes(k));
  section(t(84), rows + '\n' + labels(eligible(opt)));
  if (omitted.length) section(t(85), labels(omitted));
  section(t(86), t('metadata'));
  return summary;
}

function setupReview() {
  byId('donation').disabled = cfg.save;
  byId('notice').textContent = !cfg.save ? t('demo') : !cfg.publicKey ? t('unavailable') : '';
  byId('backToSelection').onclick = () => byId('selectionCount').scrollIntoView({block:'center'});
  byId('excludeRows').onclick = () => {
    checked.forEach(id => removed.add(id));
    checked.clear();
    buildTable();
  };
  byId('RestoreRows').onclick = () => {
    removed.clear();
    checked.clear();
    buildTable();
  };
  for (const [id,mode] of [['downloadData','full'],['downloadSelection','selection']]) {
    const button = byId(id);
    button.classList.remove('disabled');
    button.removeAttribute('aria-disabled');
    button.tabIndex = 0;
    button.onclick = async event => {
      event.preventDefault();
      if (button.classList.contains('disabled')) return;
      try {
        const options = {...selection(), mode};
        const data = await local(() => engine.file(options));
        const link = document.createElement('a');
        link.href = URL.createObjectURL(new Blob([data], {type:'application/octet-stream'}));
        link.download = sourceName + (mode === 'full' ? '_parsed.rds' : '_parsed_selection.rds');
        document.body.append(link);
        link.click();
        link.remove();
        setTimeout(() => URL.revokeObjectURL(link.href),60000);
      } catch { status('failed',true); }
    };
  }
  byId('donation').onclick = () => {
    if (byId('donation').disabled) return;
    const preview = currentPreview;
    const opt = selection();
    swal({title:t(cfg.save ? 81 : 'confirm.localTitle'),text:t(cfg.save ? 'encrypted' : 'plots'),type:'success',
      showCancelButton:true,confirmButtonText:t(cfg.save ? 82 : 'confirm.start'),
      cancelButtonText:t(cfg.save ? 'confirm.edit' : 'confirm.back'),allowEscapeKey:false,allowOutsideClick:false}, ok => {
      if (ok) cfg.save ? donate(opt, preview) : results();
    });
    // SweetAlert focuses the last button, which can hide the summary on phones.
    const dialog = document.querySelector('.sweet-alert');
    if (cfg.save) dialog.querySelector('p').replaceChildren(donationSummary(opt),t('encrypted'));
    dialog.tabIndex = -1;
    dialog.focus({preventScroll:true});
    dialog.scrollTop = 0;
  };
}

function setPending(value) {
  pending = value;
  byId('review').hidden = value;
  buttons();
}

async function donate(opt, preview) {
  if (pending || !cfg.save || !cfg.publicKey || byId('donation').disabled ||
      !preview?.ready || preview !== currentPreview) return;
  setPending(true);
  status('donateWaiting');
  let stage = 'PREPARATION_FAILED';
  try {
    const {bytes, selectionHash} = await local(() => engine.file({
      ...opt, mode:'donate', hashSelection:cfg.hashSelection
    }));
    stage = bytes.length + 16 > cfg.maxDonationBytes ? 'DONATION_TOO_LARGE' : 'ENCRYPTION_FAILED';
    const envelope = await encrypt(bytes,cfg.publicKey,cfg.maxDonationBytes);
    if (selectionHash) envelope.selectionHash = selectionHash;
    stage = 'TRANSFER_FAILED';
    parent.postMessage(envelope,location.origin);
    // A missing acknowledgement alone cannot tell us whether the server saved the file.
    confirmationTimer = setTimeout(() => {
      if (!pending) return;
      status('donateUnknown',true);
      byId('status').append(donationSummary(opt));
    },cfg.donationTimeout);
  } catch {
    setPending(false);
    failure(stage,'donateError');
  }
}

const charts = {
  message1:['messages','bar'], tokensbwah1:['tokens','cumsum'], tokensbwah2:['time','heatmap'],
  replytime1:['reply','replytime'], replytime2:['reply','reactiontime']
};
for (const kind of ['links','smilies','emoji']) {
  charts[kind+'1'] = [kind,'cumsum'];
  charts[kind+'2'] = [kind,'heatmap'];
  charts[kind+'4'] = [kind,'splitbar'];
}

function setupPlots(panel) {
  panel.querySelectorAll('.shiny-plot-output').forEach(el => el.parentElement.classList.add('shiny-plot-output-parent'));
  const group = panel.querySelector('.btn-group-container-sw');
  group.removeAttribute('data-toggle');
  group.removeAttribute('aria-labelledby');
  group.setAttribute('aria-label',t(50));
  group.replaceChildren();
  for (const p of info.people) {
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'sender-tile';
    button.value = String(p.id);
    button.textContent = p.name;
    button.setAttribute('aria-pressed','true');
    button.onclick = () => {
      button.setAttribute('aria-pressed',String(button.getAttribute('aria-pressed') !== 'true'));
      refresh();
    };
    group.append(button);
  }
  const dates = $(panel).find('.input-daterange input');
  dates.each(function(i) {
    $(this).datepicker({language:cfg.language,format:'dd-mm-yyyy',weekStart:1,startView:2,autoclose:true})
      .datepicker('setUTCDate',new Date(info.dates[i]+'T00:00:00Z'));
  });
  const slider = $(panel).find('.js-range-slider');
  slider.ionRangeSlider();
  let generation = 0, timer;
  function refresh() {
    const version = ++generation;
    clearTimeout(timer);
    timer = setTimeout(async () => {
      const people = Array.from(group.querySelectorAll('[aria-pressed="true"]'),el=>Number(el.value));
      const [start,end] = dates.toArray().map(el =>
        $(el).datepicker('getUTCDate')?.toISOString().slice(0,10));
      const minimum = Number(slider.val() || 1);
      const outputs = panel.querySelectorAll('.shiny-plot-output');
      for (const el of outputs) {
        const previous = el.querySelector('img');
        if (previous) URL.revokeObjectURL(previous.src);
        el.replaceChildren();
        el.parentElement.querySelector('.loading-spinner').hidden = false;
      }
      for (const el of outputs) {
        if (version !== generation) return;
        try {
          const [kind,style] = charts[el.id];
          if (!people.length || !start || !end || start > end) throw Error();
          const mobile = matchMedia('(max-width: 767px)').matches;
          const bytes = await local(() => engine.file({kind,style,people,minimum,start,end,mobile},true));
          if (version !== generation) return;
          if (bytes[0] !== 137) throw Error();
          const image = new Image();
          image.alt = kind + ' · ' + style;
          image.src = URL.createObjectURL(new Blob([bytes],{type:'image/png'}));
          el.replaceChildren(image);
        } catch {
          if (version === generation) el.textContent = t('plotError');
        } finally {
          if (version === generation) el.parentElement.querySelector('.loading-spinner').hidden = true;
        }
      }
    },250);
  }
  dates.on('change changeDate',refresh);
  slider.on('change',refresh);
  refresh();
}

function results() {
  status();
  byId('receipt').hidden = !cfg.save;
  show('results');
  function activate() {
    const panel = document.querySelector('#results .tab-pane.active');
    if (!panel.dataset.initialized) {
      panel.dataset.initialized = 'true';
      setupPlots(panel);
    }
  }
  $('#results a[data-toggle=tab]').on('shown.bs.tab',activate);
  activate();
}

window.addEventListener('message', event => {
  if (event.origin !== location.origin || event.source !== parent || parent === window) return;
  if (!cfg && event.data?.config) {
    cfg = event.data.config;
    document.documentElement.lang = cfg.language;
    // Only the trusted R template goes through HTML parsing. All chat values use text nodes.
    document.querySelector('main').innerHTML = cfg.markup;
    byId('submit').hidden = byId('person_submit').hidden = true;
    document.querySelectorAll('form').forEach(form => form.onsubmit = e => e.preventDefault());
    byId('file').onchange = event => {
      const file = event.target.files[0];
      byId('filename').value = file?.name || '';
      byId('submit').hidden = !file;
    };
    byId('submit').onclick = parse;
    setupReview();
    if (!crypto.subtle || !window.Worker || !window.WebAssembly) {
      byId('file').disabled = true;
      failure('RUNTIME_FAILED','secure');
    }
  } else if (pending && typeof event.data?.saved === 'boolean') {
    clearTimeout(confirmationTimer);
    setPending(false);
    if (event.data.saved) results();
    else status('donateError',true);
  }
});

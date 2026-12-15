const encoder = new TextEncoder();
const imports = ['stringi','qdapRegex','tokenizers','data.table','ggplot2','ggwordcloud',
  'dplyr','ragg','checkmate','visNetwork','lubridate','htmlwidgets','htmltools','jsonlite'];

async function asset(url) {
  const response = await fetch(url);
  if (!response.ok) throw Error('Missing local runtime asset');
  return new Uint8Array(await response.arrayBuffer());
}

export class Engine {
  async init(config) {
    const {WebR, ChannelType} = await import('./vendor/webr/webr.js');
    const r = this.r = new WebR({
      baseUrl: new URL('vendor/webr/', location.href).href,
      repoUrl: new URL('vendor/repo/', location.href).href,
      channelType: ChannelType.PostMessage
    });
    await r.init();
    await r.installPackages(imports);
    await r.FS.writeFile('/tmp/WhatsR.tar', await asset('vendor/WhatsR.tar'));
    await r.FS.writeFile('/tmp/analysis.R', await asset('analysis.R.txt?v=selection'));
    await this.options(config);
    await r.evalRVoid(`
      untar("/tmp/WhatsR.tar", exdir="/tmp", tar="internal")
      unlink("/tmp/WhatsR.tar")
      .libPaths(c("/tmp/library", .libPaths()))
      source("/tmp/analysis.R", encoding="UTF-8")
    `);
  }
  // User strings are data. Never interpolate them into R expressions.
  options(value) {
    return this.r.FS.writeFile('/tmp/options.json', encoder.encode(JSON.stringify(value)));
  }
  async parse(file, tz) {
    const zip = /\.zip$/i.test(file.name);
    await this.options({zip, tz});
    await this.r.FS.writeFile(zip ? '/tmp/input.zip' : '/tmp/input.txt',
      new Uint8Array(await file.arrayBuffer()));
    await this.r.evalRVoid('chat <- parse_local(); invisible(gc())');
    return JSON.parse(await this.r.evalRString('summary_local()'));
  }
  async preview(selection) {
    await this.options(selection);
    return JSON.parse(await this.r.evalRString('preview()'));
  }
  async file(options, plot = false) {
    await this.options(options);
    const path = plot ? '/tmp/chart.png' : '/tmp/export.rds';
    try {
      await this.r.evalRVoid(plot ? 'plot_local()' : 'export_local()');
      const bytes = await this.r.FS.readFile(path);
      if (options.mode !== 'donate') return bytes;
      if (!options.hashSelection) return {bytes};
      const selected = await this.r.FS.readFile('/tmp/selection.rds');
      const digest = await crypto.subtle.digest('SHA-512', selected);
      const selectionHash = Array.from(new Uint8Array(digest), b => b.toString(16).padStart(2, '0')).join('');
      return {bytes, selectionHash};
    } finally {
      await this.r.evalRVoid('unlink(c("/tmp/chart.png", "/tmp/export.rds", "/tmp/selection.rds")); invisible(gc())');
    }
  }
}

function base64(bytes) {
  let binary = '';
  for (let i = 0; i < bytes.length; i += 32768) {
    binary += String.fromCharCode(...bytes.subarray(i, i + 32768));
  }
  return btoa(binary);
}

export async function encrypt(bytes, spki, maxDonationBytes) {
  if (bytes.length + 16 > maxDonationBytes) throw Error('Donation too large');
  // Match R openssl 3.0 encrypt_envelope(cipher = "gcm"), including its OAEP digest.
  const publicKey = await crypto.subtle.importKey('spki',
    Uint8Array.from(atob(spki), c => c.charCodeAt(0)),
    {name: 'RSA-OAEP', hash: 'SHA-1'}, false, ['wrapKey']);
  if (publicKey.algorithm.modulusLength !== 3072) throw Error('Expected RSA-3072');
  const key = await crypto.subtle.generateKey({name:'AES-GCM', length:256}, true, ['encrypt']);
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const data = await crypto.subtle.encrypt({name:'AES-GCM', iv}, key, bytes);
  const session = await crypto.subtle.wrapKey('raw', key, publicKey, 'RSA-OAEP');
  return {iv:base64(iv), session:base64(new Uint8Array(session)), data:base64(new Uint8Array(data))};
}

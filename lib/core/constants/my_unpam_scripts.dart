import 'dart:convert';

class MyUnpamScripts {
  static const String tokenChannel = 'PortalTokenChannel';
  static const String statusChannel = 'SsoStatusChannel';
  static const String credsChannel = 'UnpamLoginCredsChannel';

  /// Menghapus token kedaluwarsa di localStorage My UNPAM sebelum handoff `/api/loginsso`
  /// agar SPA tidak membaca ulang JWT lama yang sudah mati.
  static const String clearExpiredMyUnpamStorageJs = r'''
(function() {
  try {
    var keys = ['access_token', 'access', 'token', 'jwt', 'auth'];
    for (var i = 0; i < keys.length; i++) {
      localStorage.removeItem(keys[i]);
      sessionStorage.removeItem(keys[i]);
    }
  } catch (e) {}
})();
''';

  /// Memasang observer non-intrusif pada form login Satu UNPAM untuk menangkap NIM & Password
  /// tepat saat tombol submit ditekan pengguna (disimpan sementara di RAM guna tawaran Biometric Vault).
  static const String loginCredentialObserver = r'''
(function() {
  if (window.__unpamCredObserverAttached) return;
  window.__unpamCredObserverAttached = true;

  function capture() {
    try {
      if (!window.UnpamLoginCredsChannel) return;
      var passEl = document.querySelector('input[type="password"], input[name="password"]');
      if (!passEl || !passEl.value) return;
      var scope = passEl.closest('form') || document;
      var userEl = scope.querySelector(
        'input[name="username"], input#username, input[name="nim"], input#nim, input[autocomplete="username"], input[type="text"], input[type="number"]'
      );
      if (!userEl || !userEl.value) return;
      var nim = String(userEl.value).trim();
      var pass = String(passEl.value);
      if (nim.length >= 6 && pass.length >= 3) {
        window.UnpamLoginCredsChannel.postMessage(JSON.stringify({ nim: nim, password: pass }));
      }
    } catch (e) {}
  }

  document.addEventListener('submit', capture, true);
  document.addEventListener('click', function(e) {
    var t = e.target && e.target.closest ? e.target.closest('button, input[type="submit"], [role="button"]') : null;
    if (t) capture();
  }, true);
})();
''';

  /// Ekspresi JS terpadu untuk mengekstrak JWT Satu UNPAM / My UNPAM dari localStorage/sessionStorage
  static const String extractStoredJwtJs = r'''
(function() {
  var jwtRegex = /eyJ[\w-]+\.[\w-]+\.[\w-]+/;
  function extractFromRaw(val) {
    if (!val || typeof val !== 'string') return '';
    var cleaned = val.trim().replace(/^__q_strn\|/, '').replace(/^Bearer\s+/i, '');
    var directMatch = cleaned.match(jwtRegex);
    if (directMatch && directMatch[0].length > 20) return directMatch[0];
    if (cleaned.indexOf('{') !== -1 || cleaned.indexOf('[') !== -1) {
      try {
        var parsed = JSON.parse(cleaned);
        if (Array.isArray(parsed) && parsed.length > 0 && parsed[0]) {
          var first = parsed[0];
          var cand = first.token || first.access_token || first.jwt || '';
          if (typeof cand === 'string' && cand.length > 20) return cand.replace(/^Bearer\s+/i, '').trim();
        } else if (parsed && typeof parsed === 'object') {
          var objCand = parsed.token || parsed.access_token || parsed.jwt || '';
          if (typeof objCand === 'string' && objCand.length > 20) return objCand.replace(/^Bearer\s+/i, '').trim();
        }
      } catch (e) {}
    }
    return '';
  }
  try {
    var priorityKeys = ['access_token', 'access', 'token', 'jwt', 'satu_token', 'auth'];
    for (var i = 0; i < priorityKeys.length; i++) {
      var found = extractFromRaw(localStorage.getItem(priorityKeys[i])) ||
                  extractFromRaw(sessionStorage.getItem(priorityKeys[i]));
      if (found) return found;
    }
    for (var j = 0; j < localStorage.length; j++) {
      var k = localStorage.key(j);
      var f1 = extractFromRaw(localStorage.getItem(k));
      if (f1) return f1;
    }
    for (var m = 0; m < sessionStorage.length; m++) {
      var sk = sessionStorage.key(m);
      var f2 = extractFromRaw(sessionStorage.getItem(sk));
      if (f2) return f2;
    }
  } catch (e) {}
  return '';
})()
''';

  static const String tokenSniffer = r'''
(function() {
  if (window.__portalTokenSniffer) {
    window.__portalTokenSniffer();
    return;
  }

  var lastReported = '';
  function report(token) {
    if (!token) return;
    token = token.toString().trim().replace(/^__q_strn\|/, '').replace(/^Bearer\s+/i, '').replace(/["']/g, '');
    if (token.length <= 20 || token === lastReported || !window.PortalTokenChannel) return;
    lastReported = token;
    window.PortalTokenChannel.postMessage(JSON.stringify({ host: location.hostname, token: token }));
  }

  var jwtPattern = /eyJ[\w-]+\.[\w-]+\.[\w-]+/;

  function inspect(val) {
    if (!val || typeof val !== 'string') return;
    var match = val.match(jwtPattern);
    if (match && match[0].length > 20) {
      report(match[0]);
      return;
    }
    if ((val.indexOf('{') !== -1 || val.indexOf('[') !== -1) &&
        (val.indexOf('token') !== -1 || val.indexOf('jwt') !== -1)) {
      try {
        var obj = JSON.parse(val);
        if (Array.isArray(obj) && obj.length > 0 && obj[0]) {
          report(obj[0].token || obj[0].access_token || obj[0].jwt);
        } else if (obj && (obj.token || obj.access_token || obj.jwt)) {
          report(obj.token || obj.access_token || obj.jwt);
        }
      } catch (e) {}
    }
  }

  function scan() {
    try {
      inspect(localStorage.getItem('access_token'));
      inspect(localStorage.getItem('access'));
      inspect(localStorage.getItem('token'));
      for (var i = 0; i < localStorage.length; i++) inspect(localStorage.getItem(localStorage.key(i)));
      for (var j = 0; j < sessionStorage.length; j++) inspect(sessionStorage.getItem(sessionStorage.key(j)));
    } catch (e) {}
  }

  window.__portalTokenSniffer = scan;

  try {
    var setItem = Storage.prototype.setItem;
    Storage.prototype.setItem = function(k, v) {
      setItem.apply(this, arguments);
      if (typeof v === 'string') inspect(v);
    };
  } catch (e) {}

  try {
    var setHeader = XMLHttpRequest.prototype.setRequestHeader;
    XMLHttpRequest.prototype.setRequestHeader = function(header, value) {
      if (header && header.toLowerCase() === 'authorization') inspect(String(value));
      return setHeader.apply(this, arguments);
    };
  } catch (e) {}

  try {
    var origFetch = window.fetch;
    window.fetch = function(input, init) {
      try {
        var h = (init && init.headers) || (input && typeof input === 'object' ? input.headers : null);
        var auth = null;
        if (h && typeof h.get === 'function') auth = h.get('Authorization');
        else if (Array.isArray(h)) h.forEach(function(p) { if (p[0] && p[0].toLowerCase() === 'authorization') auth = p[1]; });
        else if (h) auth = h['Authorization'] || h['authorization'];
        if (auth) inspect(String(auth));
      } catch (e) {}
      return origFetch.apply(this, arguments).then(function(response) {
        try {
          var clone = response.clone();
          clone.text().then(function(bodyText) {
            if (!bodyText) return;
            if (bodyText.indexOf('sso2.') !== -1 && window.SsoStatusChannel) {
              try {
                var parsedOtp = JSON.parse(bodyText);
                if (parsedOtp && typeof parsedOtp.token === 'string' && parsedOtp.token.indexOf('sso2.') === 0) {
                  window.SsoStatusChannel.postMessage('sso_verified:' + parsedOtp.token);
                }
              } catch (e) {}
            }
            if (bodyText.indexOf('eyJ') !== -1 || bodyText.indexOf('"token"') !== -1) {
              inspect(bodyText);
            }
          }).catch(function() {});
        } catch (e) {}
        return response;
      });
    };
  } catch (e) {}

  scan();
  setInterval(scan, 1200);
})();
''';

  static const String pageState = r'''
(function() {
  var url = location.href.toLowerCase();
  var title = (document.title || '').toLowerCase();
  var hasPassword = !!document.querySelector('input[type="password"]');
  var isOtp = url.indexOf('otp') !== -1 || !!document.querySelector('input[name*="otp" i]');
  var isCloudflare = url.indexOf('challenges.cloudflare.com') !== -1 ||
      title.indexOf('just a moment') !== -1 ||
      title.indexOf('attention required') !== -1 ||
      !!document.querySelector('#challenge-form, #cf-challenge-running');
  return JSON.stringify({
    host: location.hostname,
    path: location.pathname,
    isLogin: hasPassword || isOtp || url.indexOf('/login') !== -1,
    isOtp: isOtp,
    isDomainConfirm: url.indexOf('domain-confirm') !== -1,
    isCloudflare: isCloudflare,
    ready: document.readyState === 'complete'
  });
})();
''';

  static String get satuUnpamNavigator =>
      satuUnpamNavigatorForTarget(target: 'myunpam');

  /// Navigator otomatis pada `satu.unpam.ac.id`:
  /// - Mengubah `window.open(..., '_blank')` menjadi navigasi frame yang sama agar tidak dibuang WebView.
  /// - Otomatis menekan tombol "Lanjutkan" pada halaman `/domain-confirm` dalam <300ms.
  /// - Opsional mengklik kartu aplikasi `myunpam` atau `mentari` bila berada di dashboard Satu UNPAM.
  static String satuUnpamNavigatorForTarget({String target = 'myunpam'}) => '''
(function(targetApp) {
  window.__satuTargetApp = targetApp;
  try {
    window.open = function(u) {
      if (u && typeof u === 'string') {
        window.location.assign(u);
      }
      return window;
    };
  } catch (e) {}

  if (window.__satuNavigatorAttached) return;
  window.__satuNavigatorAttached = true;

  function status(s) {
    try {
      if (window.SsoStatusChannel) window.SsoStatusChannel.postMessage(s);
    } catch (e) {}
  }

  function stripBlankTargets() {
    document.querySelectorAll('a[target="_blank"]').forEach(function(a) {
      a.removeAttribute('target');
    });
  }

  function confirmRedirect() {
    var path = (location.pathname || '').toLowerCase();
    var body = ((document.body && (document.body.innerText || document.body.textContent)) || '').toLowerCase();
    var onConfirmPage = path.indexOf('domain-confirm') !== -1 ||
        body.indexOf('konfirmasi redirect') !== -1 ||
        body.indexOf('lanjutkan ke') !== -1 ||
        body.indexOf('apakah anda ingin melanjutkan') !== -1 ||
        body.indexOf('konfirmasi akses') !== -1;
    if (!onConfirmPage) return false;
    if (document.querySelector('input[type="password"]')) return false;

    var candidates = Array.from(
      document.querySelectorAll('a, button, input[type="button"], input[type="submit"], [role="button"]')
    );
    var btn = candidates.find(function(b) {
      if (b.disabled) return false;
      var t = (b.innerText || b.value || b.textContent || '').trim().toLowerCase();
      var href = (b.getAttribute('href') || '').toLowerCase();
      if (t.indexOf('batal') !== -1 || t.indexOf('kembali') !== -1 || t.indexOf('keluar') !== -1 || t.indexOf('cancel') !== -1) {
        return false;
      }
      return t.indexOf('lanjutkan') !== -1 ||
          t === 'lanjut' ||
          t === 'ya' ||
          t === 'proceed' ||
          t === 'continue' ||
          href.indexOf('my.unpam.ac.id') !== -1 ||
          href.indexOf('mentari.unpam.ac.id') !== -1;
    });
    if (!btn) return false;
    status('clicked_proceed');
    btn.click();
    return true;
  }

  function openTargetPortal() {
    var currentTarget = window.__satuTargetApp || 'myunpam';
    if (currentTarget === 'confirm_only') return false;
    var url = location.href.toLowerCase();
    if (url.indexOf('login') !== -1 || url.indexOf('otp') !== -1 || url.indexOf('domain-confirm') !== -1) {
      return false;
    }
    if (document.querySelector('input[type="password"]')) return false;

    stripBlankTargets();
    var wantMentari = currentTarget === 'mentari';
    var domainKey = wantMentari ? 'mentari.unpam.ac.id' : 'my.unpam.ac.id';
    var nodes = document.querySelectorAll('a, button, [role="button"], div[onclick], div.cursor-pointer');
    for (var i = 0; i < nodes.length; i++) {
      var el = nodes[i];
      var href = (el.getAttribute('href') || '').toLowerCase();
      var onclick = (el.getAttribute('onclick') || '').toLowerCase();
      var text = (el.innerText || el.textContent || '').trim().toLowerCase();
      var matched = href.indexOf(domainKey) !== -1 ||
          onclick.indexOf(domainKey) !== -1 ||
          (wantMentari
            ? (text === 'mentari' || text.indexOf('mentari\n') === 0 || text.indexOf('manajemen terpadu pembelajaran') !== -1)
            : (text === 'my unpam' || text === 'myunpam' || text.indexOf('my unpam\n') === 0 || text.indexOf('sistem informasi akademik mahasiswa') !== -1));
      if (matched) {
        status(wantMentari ? 'clicked_mentari' : 'clicked_myunpam');
        el.click();
        return true;
      }
    }
    return false;
  }

  stripBlankTargets();
  confirmRedirect();
  setInterval(confirmRedirect, 350);
  setTimeout(openTargetPortal, 700);
  setInterval(openTargetPortal, 2000);
})(${jsonEncode(target)});
''';

  static String fillLogin(String nim, String password, {bool autoSubmit = true}) => '''
(function(nim, pass, shouldSubmit) {
  if (!nim) return;
  if (window.__satuFillTimer) {
    clearInterval(window.__satuFillTimer);
    window.__satuFillTimer = null;
  }

  function setValue(input, val) {
    if (!input || val === undefined || val === null) return;
    try { input.focus(); } catch (e) {}
    var proto = Object.getPrototypeOf(input);
    var desc = (proto && Object.getOwnPropertyDescriptor(proto, 'value')) ||
        Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value');
    var prev = input.value;
    if (desc && desc.set) {
      desc.set.call(input, val);
    } else {
      input.value = val;
    }
    if (input._valueTracker) {
      try { input._valueTracker.setValue(prev === val ? '' : prev); } catch (e) {}
    }
    ['input', 'change', 'blur'].forEach(function(type) {
      input.dispatchEvent(new Event(type, { bubbles: true, composed: true }));
    });
    try {
      var rk = Object.keys(input).find(function(k) {
        return k.indexOf('__reactProps\$') === 0 || k.indexOf('__reactEventHandlers\$') === 0;
      });
      if (rk && input[rk] && typeof input[rk].onChange === 'function') {
        input[rk].onChange({ target: input, currentTarget: input });
      }
    } catch (e) {}
  }

  function findUser(passInput) {
    var direct = document.querySelector(
      'input[name="username"], input#username, input[id\$=":r2:"], input[aria-label*="Username" i], input[aria-label*="NIM" i], input[name="nim"], input#nim, input[autocomplete="username"], input[name="identity"], input[placeholder*="NIM" i], input[placeholder*="Username" i]'
    );
    if (direct) return direct;
    var scope = (passInput && passInput.closest('form')) || document;
    return Array.from(scope.querySelectorAll('input[type="text"], input[type="email"], input[type="number"], input:not([type])'))
      .find(function(el) {
        return !/search|csrf|token|captcha|turnstile/i.test((el.name || '') + (el.id || '') + (el.className || ''));
      });
  }

  function findPass() {
    return document.querySelector(
      'input[type="password"], input[name="password"], input#password, input[id\$=":r3:"], input[aria-label*="Password" i], input[aria-label*="Kata Sandi" i]'
    );
  }

  function findSubmit(passInput) {
    var scope = (passInput && passInput.closest('form')) || document;
    var btn = scope.querySelector('button[type="submit"], input[type="submit"]');
    if (btn) return btn;
    return Array.from(document.querySelectorAll('button, input[type="button"], [role="button"]')).find(function(b) {
      var t = (b.innerText || b.textContent || b.value || '').trim().toLowerCase();
      return t === 'masuk' || t === 'login' || t === 'log in' || t === 'sign in' || t.indexOf('masuk') !== -1 || t.indexOf('login') !== -1;
    });
  }

  var attempts = 0;
  window.__satuFillTimer = setInterval(function() {
    attempts++;
    if (attempts > 45) {
      clearInterval(window.__satuFillTimer);
      window.__satuFillTimer = null;
      return;
    }

    var passInput = findPass();
    var userInput = findUser(passInput);
    if (!passInput || !userInput) return;

    if (userInput.value !== nim) setValue(userInput, nim);
    if (pass && passInput.value !== pass) setValue(passInput, pass);

    if (!shouldSubmit || !pass || window.__satuAutoSubmitted) {
      clearInterval(window.__satuFillTimer);
      window.__satuFillTimer = null;
      return;
    }

    var turnstile = document.querySelector('input[name="cf-turnstile-response"]');
    var hasWidget = !!(turnstile || document.querySelector('.cf-turnstile, iframe[src*="challenges.cloudflare.com"]'));
    var solved = turnstile && turnstile.value && turnstile.value.length > 10;
    if ((hasWidget && !solved) && attempts < 35) return;
    if (hasWidget && !solved) return;

    var btn = findSubmit(passInput);
    if (!btn || btn.disabled) return;

    clearInterval(window.__satuFillTimer);
    window.__satuFillTimer = null;
    window.__satuAutoSubmitted = true;
    window.__unpamAutoSubmitted = true;
    if (window.SsoStatusChannel) window.SsoStatusChannel.postMessage('auto_submitted');
    btn.click();
    var form = passInput.closest('form');
    if (form && typeof form.requestSubmit === 'function') {
      try { form.requestSubmit(); } catch (e) {}
    }
  }, 350);
})(${jsonEncode(nim)}, ${jsonEncode(password)}, ${autoSubmit ? 'true' : 'false'});
''';
}

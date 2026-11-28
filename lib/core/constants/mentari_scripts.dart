import 'dart:convert';

class MentariScripts {
  static const String tokenChannel = 'MentariTokenChannel';
  static const String fetchChannel = 'MentariFetchChannel';
  static const String statusChannel = 'MentariStatusChannel';

  /// Ekspresi JS terpadu untuk mengekstrak JWT Mentari LMS dari:
  /// 1. `localStorage.getItem('access')` -> JSON array `[{"token":"eyJ..."}]` atau objek `{"token":"eyJ..."}`
  /// 2. `localStorage.getItem('mentari_auth_token')`, `access_token`, `token`, `jwt`
  /// 3. Seluruh key di `localStorage` dan `sessionStorage` yang mengandung pola JWT `eyJ...`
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
    var priorityKeys = ['access', 'mentari_auth_token', 'access_token', 'token', 'jwt', 'user', 'auth'];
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
  if (window.__mentariTokenSniffer) {
    window.__mentariTokenSniffer();
    return;
  }

  var lastReported = '';
  function report(token) {
    if (!token) return;
    token = token.toString().trim().replace(/^__q_strn\|/, '').replace(/^Bearer\s+/i, '').replace(/["']/g, '');
    if (token.length <= 20 || token === lastReported || !window.MentariTokenChannel) return;
    lastReported = token;
    try {
      window.MentariTokenChannel.postMessage(JSON.stringify({
        host: location.hostname,
        token: token,
        url: location.href
      }));
    } catch (e) {}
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

  function scanStorage() {
    try {
      inspect(localStorage.getItem('access'));
      inspect(localStorage.getItem('mentari_auth_token'));
      inspect(localStorage.getItem('access_token'));
      inspect(localStorage.getItem('token'));
      inspect(localStorage.getItem('jwt'));
      inspect(localStorage.getItem('user'));
      for (var i = 0; i < localStorage.length; i++) {
        var k = localStorage.key(i);
        inspect(localStorage.getItem(k));
      }
      for (var j = 0; j < sessionStorage.length; j++) {
        var sk = sessionStorage.key(j);
        inspect(sessionStorage.getItem(sk));
      }
    } catch (e) {}
  }

  window.__mentariTokenSniffer = scanStorage;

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
            if (bodyText && (bodyText.indexOf('eyJ') !== -1 || bodyText.indexOf('"token"') !== -1)) {
              inspect(bodyText);
            }
          }).catch(function() {});
        } catch (e) {}
        return response;
      });
    };
  } catch (e) {}

  scanStorage();
  setInterval(scanStorage, 1200);
})();
''';

  static String fillLogin(String nim, String password, {bool autoSubmit = true}) => '''
(function(nim, pass, shouldSubmit) {
  if (!nim) return;
  if (window.__mentariFillTimer) {
    clearInterval(window.__mentariFillTimer);
    window.__mentariFillTimer = null;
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
    var submitBtn = scope.querySelector('button[type="submit"], input[type="submit"]');
    if (submitBtn) return submitBtn;
    var buttons = Array.from(document.querySelectorAll('button, input[type="submit"], input[type="button"], [role="button"]'));
    return buttons.find(function(b) {
      var t = (b.innerText || b.textContent || b.value || '').trim().toLowerCase();
      return t === 'masuk' || t === 'login' || t === 'sign in' || t === 'log in' || t.indexOf('masuk') !== -1 || t.indexOf('login') !== -1;
    });
  }

  var attempts = 0;
  window.__mentariFillTimer = setInterval(function() {
    attempts++;
    if (attempts > 45) {
      clearInterval(window.__mentariFillTimer);
      window.__mentariFillTimer = null;
      return;
    }

    var passInput = findPass();
    var userInput = findUser(passInput);
    if (!passInput || !userInput) return;

    if (userInput.value !== nim) setValue(userInput, nim);
    if (pass && passInput.value !== pass) setValue(passInput, pass);

    if (!shouldSubmit || !pass || window.__mentariAutoSubmitted) {
      clearInterval(window.__mentariFillTimer);
      window.__mentariFillTimer = null;
      return;
    }

    var turnstile = document.querySelector('input[name="cf-turnstile-response"]');
    var hasWidget = !!(turnstile || document.querySelector('.cf-turnstile, iframe[src*="challenges.cloudflare.com"]'));
    var solved = turnstile && turnstile.value && turnstile.value.length > 10;
    if (hasWidget && !solved && attempts < 35) return;
    if (hasWidget && !solved) return;

    var btn = findSubmit(passInput);
    if (!btn || btn.disabled) return;

    clearInterval(window.__mentariFillTimer);
    window.__mentariFillTimer = null;
    window.__mentariAutoSubmitted = true;
    if (window.MentariStatusChannel) window.MentariStatusChannel.postMessage('auto_submitted');
    btn.click();
    var form = passInput.closest('form');
    if (form && typeof form.requestSubmit === 'function') {
      try { form.requestSubmit(); } catch (e) {}
    }
  }, 350);
})(${jsonEncode(nim)}, ${jsonEncode(password)}, ${autoSubmit ? 'true' : 'false'});
''';

  static const String scrapeCoursesFromDom = r'''
(function() {
  try {
    var courses = [];
    var seen = {};

    // 1. Ekstrak dari link berformat /u-courses/{kode_course}
    var links = document.querySelectorAll('a[href*="/u-courses/"]');
    links.forEach(function(a) {
      var href = a.getAttribute('href') || '';
      var parts = href.split('/u-courses/');
      if (parts.length > 1) {
        var code = parts[1].split('?')[0].split('#')[0].replace(/\/$/, '');
        var title = (a.innerText || a.textContent || '').trim();
        if (code && !seen[code]) {
          seen[code] = true;
          courses.push({
            kode_course: code,
            coursename: title || code,
            idnumber: code
          });
        }
      }
    });

    // 2. Ekstrak dari Mui Card & Course Card containers
    if (courses.length === 0) {
      var cards = document.querySelectorAll('.MuiPaper-root, .dashboard-card, div[class*="MuiCard"]');
      cards.forEach(function(card) {
        var link = card.querySelector('a[href*="/u-courses/"]') || card.querySelector('a');
        if (!link) return;
        var href = link.getAttribute('href') || '';
        var match = href.match(/\/u-courses\/([^\/?#]+)/);
        if (match) {
          var code = match[1];
          if (seen[code]) return;
          seen[code] = true;
          var titleEl = card.querySelector('h5, h6, .MuiTypography-h6, .MuiTypography-subtitle1, .MuiTypography-root');
          var title = titleEl ? titleEl.innerText.trim() : code;
          courses.push({
            kode_course: code,
            coursename: title,
            idnumber: code
          });
        }
      });
    }

    return JSON.stringify(courses);
  } catch (e) {
    return JSON.stringify([]);
  }
})();
''';
}

/**
 * mailcheck engine — the single source of truth for all rules
 * メール真偽判定エンジン — すべての判定ルールはここだけ
 *
 * Runs in Google Apps Script (Gmail add-on), JavaScriptCore (Mac Mail extension) and Node.js (tests).
 * Apps Script（Gmail アドオン）、JavaScriptCore（Mac メール拡張）、Node.js（テスト）で動きます。
 */
var MailCheck = (function () {
  'use strict';

  var OFFICIAL = 'OFFICIAL', UNKNOWN = 'UNKNOWN', CAUTION = 'CAUTION', DANGER = 'DANGER';

  // ------------------------------------------------------------ ドメイン / domains
  // 2段の公開サフィックス（co.jp など）。完全な Public Suffix List ではなく主なものだけ
  // Multi-label public suffixes: the common subset, not the full Public Suffix List.
  var MULTI_SUFFIXES = {};
  ('co.jp ne.jp or.jp ac.jp go.jp ad.jp ed.jp gr.jp lg.jp ' +
   'co.uk org.uk ac.uk gov.uk me.uk ltd.uk plc.uk net.uk ' +
   'com.au net.au org.au edu.au gov.au co.nz org.nz ' +
   'co.kr or.kr ne.kr go.kr ac.kr com.cn net.cn org.cn gov.cn edu.cn ' +
   'com.tw org.tw edu.tw com.hk org.hk co.th ac.th go.th in.th or.th ' +
   'com.sg edu.sg com.my co.id co.in net.in org.in com.br com.mx com.ar com.tr co.za ' +
   'co.hu org.hu')
    .split(' ').forEach(function (s) { MULTI_SUFFIXES[s] = true; });

  function isIp(host) {
    return /^\d{1,3}(\.\d{1,3}){3}$/.test(host) || host.indexOf(':') >= 0;
  }

  function splitDomain(host) {
    host = (host || '').replace(/^\.+|\.+$/g, '').toLowerCase();
    if (!host || isIp(host)) return { domain: '', suffix: '', registrable: host };
    var labels = host.split('.');
    if (labels.length < 2) return { domain: '', suffix: host, registrable: host };
    var last2 = labels.slice(-2).join('.');
    var n = MULTI_SUFFIXES[last2] ? 2 : 1;
    if (labels.length <= n) return { domain: '', suffix: host, registrable: host };
    return {
      domain: labels[labels.length - n - 1],
      suffix: labels.slice(-n).join('.'),
      registrable: labels.slice(-n - 1).join('.')
    };
  }

  /** mail.rakuten.co.jp -> rakuten.co.jp */
  function registrable(host) { return splitDomain(host).registrable; }
  /** mail.rakuten.co.jp -> rakuten */
  function domainLabel(host) { return splitDomain(host).domain; }

  // ---- Punycode (RFC 3492) 復号 / decoder: xn--pple-43d -> аpple
  function punyDecode(input) {
    var base = 36, tMin = 1, tMax = 26, skew = 38, damp = 700, n = 128, bias = 72, i = 0;
    var output = [], basic = input.lastIndexOf('-');
    if (basic < 0) basic = 0;
    for (var j = 0; j < basic; j++) output.push(input.charCodeAt(j));
    function adapt(delta, numPoints, first) {
      var k = 0;
      delta = first ? Math.floor(delta / damp) : delta >> 1;
      delta += Math.floor(delta / numPoints);
      for (; delta > ((base - tMin) * tMax) >> 1; k += base) delta = Math.floor(delta / (base - tMin));
      return Math.floor(k + (base - tMin + 1) * delta / (delta + skew));
    }
    function digit(cp) {
      if (cp - 48 < 10) return cp - 22;
      if (cp - 65 < 26) return cp - 65;
      if (cp - 97 < 26) return cp - 97;
      return base;
    }
    for (var idx = basic > 0 ? basic + 1 : 0; idx < input.length;) {
      var oldi = i, w = 1;
      for (var k = base; ; k += base) {
        if (idx >= input.length) throw new Error('bad punycode');
        var d = digit(input.charCodeAt(idx++));
        if (d >= base) throw new Error('bad punycode');
        i += d * w;
        var t = k <= bias ? tMin : (k >= bias + tMax ? tMax : k - bias);
        if (d < t) break;
        w *= base - t;
      }
      var len = output.length + 1;
      bias = adapt(i - oldi, len, oldi === 0);
      n += Math.floor(i / len);
      i %= len;
      output.splice(i++, 0, n);
    }
    return String.fromCodePoint.apply(null, output);
  }

  /** xn--... を人間が読める形に / decode Punycode labels */
  function toUnicode(host) {
    return (host || '').split('.').map(function (l) {
      if (l.toLowerCase().indexOf('xn--') !== 0) return l;
      try { return punyDecode(l.slice(4)); } catch (e) { return l; }
    }).join('.');
  }

  // 見た目が似ている文字を同じ文字に寄せる / fold look-alike characters
  var CONFUSABLE_CHR = {
    '0': 'o', '1': 'l', '3': 'e', '5': 's', '7': 't', '@': 'a',
    'а': 'a', 'е': 'e', 'о': 'o', 'р': 'p', 'с': 'c', 'х': 'x', 'і': 'i', 'ı': 'i', 'ӏ': 'l'
  };
  var CONFUSABLE_SEQ = [['rn', 'm'], ['vv', 'w'], ['cl', 'd']];

  function skeleton(label) {
    var s = Array.from(toUnicode(label).toLowerCase()).map(function (c) {
      return CONFUSABLE_CHR.hasOwnProperty(c) ? CONFUSABLE_CHR[c] : c;
    }).join('');
    CONFUSABLE_SEQ.forEach(function (p) { s = s.split(p[0]).join(p[1]); });
    return s.replace(/[^a-z0-9]/g, '');
  }

  /** 編集距離（隣どうしの入れ替えも1回）/ edit distance, adjacent swaps count as 1 */
  function levenshtein(a, b) {
    var d = [], i, j;
    for (i = 0; i <= a.length; i++) { d.push(new Array(b.length + 1).fill(0)); d[i][0] = i; }
    for (j = 0; j <= b.length; j++) d[0][j] = j;
    for (i = 1; i <= a.length; i++) {
      for (j = 1; j <= b.length; j++) {
        var cost = a[i - 1] !== b[j - 1] ? 1 : 0;
        d[i][j] = Math.min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost);
        if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) {
          d[i][j] = Math.min(d[i][j], d[i - 2][j - 2] + 1);
        }
      }
    }
    return d[a.length][b.length];
  }

  function Brands(cfg) {
    this.brands = cfg.official_brands;
    this.domainToBrand = {};
    var self = this;
    Object.keys(this.brands).forEach(function (name) {
      self.brands[name].domains.forEach(function (d) { self.domainToBrand[d.toLowerCase()] = name; });
    });
  }
  Brands.prototype.brandOfDomain = function (host) {
    return this.domainToBrand[registrable(host)] || null;
  };
  /** 公式ではないのに公式ドメインに似ていればブランド名 / brand name if it imitates one */
  Brands.prototype.lookalike = function (host) {
    if (!host || this.brandOfDomain(host)) return null;
    var sk = skeleton(domainLabel(host));
    if (!sk) return null;
    var offs = Object.keys(this.domainToBrand);
    for (var i = 0; i < offs.length; i++) {
      var off = skeleton(domainLabel(offs[i])), brand = this.domainToBrand[offs[i]];
      if (off.length < 4) continue;
      if (sk === off) return brand;                       // amaz0n -> amazon
      if (sk.indexOf(off) >= 0) return brand;             // amazon-security-jp
      var limit = off.length <= 7 ? 1 : 2;                // moodle ≠ google
      if (sk.length >= 5 && levenshtein(sk, off) <= limit) return brand;
    }
    return null;
  };
  Brands.prototype.brandInText = function (text) {
    var tl = (text || '').toLowerCase(), names = Object.keys(this.brands);
    for (var i = 0; i < names.length; i++) {
      var kws = this.brands[names[i]].keywords;
      for (var j = 0; j < kws.length; j++) if (tl.indexOf(kws[j].toLowerCase()) >= 0) return names[i];
    }
    return null;
  };

  // ------------------------------------------------------------ 認証ヘッダー / auth headers
  function norm(v) { return String(v).split(/\s+/).join(' ').trim(); }

  function authservId(value) {
    var first = value.split(';')[0].trim();
    if (!first) return '';
    var token = first.split(' ')[0];
    if (token.indexOf('=') >= 0) return '';   // Microsoft 365 style: no id
    return token.toLowerCase();
  }

  function parseOne(value) {
    var res = { spf: null, dkim: [], dmarc: null, header_from: null, compauth: null }, m;
    if ((m = /\bspf=(\w+)/.exec(value))) res.spf = m[1].toLowerCase();
    var re = /\bdkim=(\w+)[^;]*?header\.(?:d|i)=@?([\w.\-]+)/g;
    while ((m = re.exec(value))) res.dkim.push([m[1].toLowerCase(), m[2].toLowerCase()]);
    if ((m = /\bdmarc=(\w+)/.exec(value))) res.dmarc = m[1].toLowerCase();
    if ((m = /header\.from=([\w.\-]+)/.exec(value))) res.header_from = m[1].toLowerCase();
    if ((m = /\bcompauth=(\w+)/.exec(value))) res.compauth = m[1].toLowerCase();
    return res;
  }

  /**
   * 自分のメールサービスが付けた一番上の認証結果だけを読む（下に仕込まれた偽物は無視）
   * Only trust the topmost results stamped by your own mail service.
   */
  function trustedAuthResults(authHeaders, src) {
    var heads = (authHeaders || []).map(norm);
    var ids = (src.authserv_ids || []).map(function (s) { return s.toLowerCase(); });
    if (src.mode === 'microsoft') {
      if (heads.length && (authservId(heads[0]) === '' || ids.indexOf(authservId(heads[0])) >= 0)) {
        return parseOne(heads[0]);
      }
      return null;
    }
    if (src.mode === 'single') {
      for (var i = 0; i < heads.length; i++) if (ids.indexOf(authservId(heads[i])) >= 0) return parseOne(heads[i]);
      return null;
    }
    if (src.mode === 'multi') {
      // iCloud: 自分の結果は block_end_id（spf.icloud.com）で終わる。それより下は送信者が書いたもの
      // iCloud's own block always ends with block_end_id (spf.icloud.com); anything below it came from the sender
      var endId = (src.block_end_id || '').toLowerCase();
      if (endId) {
        var cut = -1;
        for (var e = 0; e < heads.length && cut < 0; e++) if (authservId(heads[e]) === endId) cut = e;
        if (cut < 0) return null;   // 終わりが分からない＝本物と偽物を区別できない / can't tell real from fake
        heads = heads.slice(0, cut + 1);
      }
      var merged = { spf: null, dkim: [], dmarc: null, header_from: null, compauth: null }, found = false;
      heads.forEach(function (h) {
        if (ids.indexOf(authservId(h)) < 0) return;
        found = true;
        var p = parseOne(h);
        ['spf', 'dmarc', 'header_from', 'compauth'].forEach(function (k) {
          if (merged[k] === null && p[k] !== null) merged[k] = p[k];
        });
        merged.dkim = merged.dkim.concat(p.dkim);   // 署名が複数あることも / there can be several signatures
      });
      return found ? merged : null;
    }
    return null;
  }

  /**
   * ヘッダーから受信サービスを推定（一番上の認証結果だけを見る）
   * Guess which service received the mail from the TOPMOST Authentication-Results only.
   * (Only the top one counts, because an attacker can embed e.g. a fake "mx.google.com" header
   *  lower down and make us trust it.)
   * @return 'gmail' | 'outlook' | 'icloud' | null
   */
  function detectProvider(authHeaders, cfg) {
    var heads = (authHeaders || []).map(norm).filter(function (h) { return h; });
    if (!heads.length) return null;
    var top = authservId(heads[0]), names = Object.keys(cfg.auth_sources);
    for (var i = 0; i < names.length; i++) {
      var ids = (cfg.auth_sources[names[i]].authserv_ids || []).map(function (x) { return x.toLowerCase(); });
      if (ids.indexOf(top) >= 0) return names[i];
    }
    return top === '' ? 'outlook' : null;   // Microsoft 365 writes no id
  }

  // ------------------------------------------------------------ 中継アドレス / relay addresses
  // 実在する TLD（2文字の国別 TLD はすべて可）/ real TLDs (any 2-letter country code is accepted)
  var GENERIC_TLDS = {};
  ('com net org info biz edu gov mil int arpa name pro mobi asia tel travel jobs museum aero coop cat ' +
   'io ai app dev page shop store online site website xyz top club tech blog cloud email news life live ' +
   'world today global link click space fun icu vip work art design media network digital services ' +
   'solutions systems support center agency company business finance bank money pay tokyo nagoya osaka ' +
   'yokohama amazon apple google microsoft rakuten')
    .split(' ').forEach(function (s) { GENERIC_TLDS[s] = true; });

  function isRealTld(label) {
    return GENERIC_TLDS.hasOwnProperty(label) || /^[a-z]{2}$/.test(label);
  }

  /**
   * Apple「メールを非公開」の中継アドレスから本当の差出人を取り出す
   * Apple "Hide My Email" relay -> original sender
   *   noreply_at_booking_com_xb9hxhth6y_7dbf...@privaterelay.appleid.com -> noreply@booking.com
   * 「_」を「.」に戻し、実在する TLD で終わる一番長いところで切る / cut at the longest prefix ending in a real TLD
   */
  function relayOriginal(address) {
    var local = String(address || '').split('@')[0];
    var at = local.lastIndexOf('_at_');
    if (at <= 0) return null;
    var head = local.slice(0, at), labels = local.slice(at + 4).toLowerCase().split('_'), best = null;
    for (var n = 2; n <= labels.length; n++) {
      var cand = labels.slice(0, n).join('.'), sp = splitDomain(cand);
      var last = labels[n - 1];
      if (sp.domain && sp.suffix && isRealTld(last) && /^[a-z0-9\-]+$/.test(sp.domain)) best = cand;
    }
    return best ? head.toLowerCase() + '@' + best : null;
  }

  // ------------------------------------------------------------ 本文・アドレス / body & address
  /** "Name" <a@b.com> -> {name, address, domain} */
  function parseAddress(s) {
    s = (s || '').trim();
    var m = /^(.*?)\s*<([^>]+)>\s*$/.exec(s), name = '', addr = s;
    if (m) { name = m[1].trim().replace(/^"(.*)"$/, '$1').replace(/\\"/g, '"'); addr = m[2].trim(); }
    var at = addr.lastIndexOf('@');
    return { name: name, address: addr, domain: at >= 0 ? addr.slice(at + 1).toLowerCase() : '' };
  }

  /**
   * 文字コード → 文字。範囲外（&#99999999; など）はブラウザと同じく「�」にする。例外で判定が止まらないように
   * Code point -> character. Out of range (e.g. &#99999999;) becomes "�" like in browsers — String.fromCodePoint
   * would throw, and a throw would stop the whole check (an attacker could hide a scam that way).
   */
  function charFromCode(n) {
    return isFinite(n) && n >= 0 && n <= 0x10FFFF ? String.fromCodePoint(n) : '�';
  }

  function decodeEntities(s) {
    return s.replace(/&nbsp;/gi, ' ').replace(/&lt;/gi, '<').replace(/&gt;/gi, '>')
      .replace(/&quot;/gi, '"').replace(/&#39;|&apos;/gi, "'")
      .replace(/&#(\d+);/g, function (_, d) { return charFromCode(+d); })
      .replace(/&#x([0-9a-f]+);/gi, function (_, h) { return charFromCode(parseInt(h, 16)); })
      .replace(/&amp;/gi, '&');
  }

  function htmlToText(html) {
    return decodeEntities((html || '')
      .replace(/<(script|style)[^>]*>[\s\S]*?<\/\1>/gi, ' ')
      .replace(/<[^>]+>/g, ' '));
  }

  /**
   * URL の終わりになる文字：空白・引用符・かっこ・全角の句読点など（“https://…” や「https://…」の閉じ記号を含めない）
   * Characters that end a URL in text: whitespace, quotes, brackets and full-width punctuation, so the closing mark of
   * “https://…” or 「https://…」 is not taken as part of the address.
   */
  var URL_END = '\\s<>"\')' +
    '\\u201C\\u201D\\u2018\\u2019\\u00AB\\u00BB\\u2039\\u203A' +           // “ ” ‘ ’ « » ‹ ›
    '\\u300C\\u300D\\u300E\\u300F\\u3010\\u3011\\u3008\\u3009\\u300A\\u300B' + // 「 」 『 』 【 】 〈 〉 《 》
    '\\uFF08\\uFF09\\uFF1C\\uFF1E\\uFF3B\\uFF3D\\u3001\\u3002\\uFF0C\\uFF0E\\uFF01\\uFF1F\\u3000'; // （ ） ＜ ＞ ［ ］ 、 。 ， ． ！ ？ 全角空白
  var URL_RE = new RegExp('https?:\\/\\/[^' + URL_END + ']+', 'gi');
  var URL_ONE = new RegExp('https?:\\/\\/[^' + URL_END + ']+', 'i');
  // ドメイン名に使えない文字で止める / a host ends at any character that can't be in a domain name
  var HOST_RE = new RegExp('^[a-z][a-z0-9+.\\-]*:\\/\\/(?:[^\\/?#@]*@)?(\\[[^\\]]+\\]|[^\\/?#:,;!' + URL_END + ']+)', 'i');

  /** [表示テキスト, 実際のリンク先] / [visible text, real target] */
  /**
   * 誰でもページを置ける公開ストレージか（* は1ラベル分）/ public storage where anyone can host a page? (* = one label)
   *   storage.googleapis.com, s3.*.amazonaws.com, blob.core.windows.net, …  — Data.js public_hosts
   */
  function publicHost(host, cfg) {
    var list = cfg.public_hosts || [];
    for (var i = 0; i < list.length; i++) {
      var re = new RegExp('(^|\\.)' + list[i].replace(/\./g, '\\.').replace(/\*/g, '[a-z0-9-]+') + '$');
      if (re.test(host)) return list[i];
    }
    return null;
  }

  /** リンク先がファイル（PDF・画像など）ではなく Web ページか / does the URL open a web page rather than a file? */
  function isWebPage(url) {
    var m = /^[a-z][a-z0-9+.\-]*:\/\/[^\/?#]*([^?#]*)/i.exec(url || '');
    var last = ((m && m[1]) || '/').replace(/\/+$/, '').split('/').pop();
    var dot = last.lastIndexOf('.');
    if (dot < 0) return true;                                   // no file type -> page
    return /^(s?html?|php|aspx?|jsp)$/i.test(last.slice(dot + 1));
  }

  function extractLinks(text, html) {
    var links = [], m;
    var re = /<a\b([^>]*)>([\s\S]*?)<\/a>/gi;
    while ((m = re.exec(html || ''))) {
      var h = /\bhref\s*=\s*("([^"]*)"|'([^']*)'|([^\s>]+))/i.exec(m[1]);
      if (!h) continue;
      var href = decodeEntities(h[2] !== undefined ? h[2] : (h[3] !== undefined ? h[3] : h[4])).trim();
      links.push([norm(htmlToText(m[2])), href]);
    }
    ((text || '').match(URL_RE) || []).forEach(function (u) { links.push([u, u]); });
    return links;
  }

  function hostOf(url) {
    var m = HOST_RE.exec(url || '');
    return m ? m[1].replace(/^\[|\]$/g, '').toLowerCase() : '';
  }

  /** クリック計測サービスか / known click-tracking service? */
  function findTracker(host, cfg) {
    var t = cfg.click_trackers || {}, keys = Object.keys(t);
    for (var i = 0; i < keys.length; i++) {
      if (host === keys[i] || host.slice(-(keys[i].length + 1)) === '.' + keys[i]) return t[keys[i]];
    }
    return null;
  }

  /**
   * 計測リンクの中の本当のリンク先 / real destination inside a tracking link
   *   aws  : .../L0/https:%2F%2Fexample.com%2Fpage/1/...
   *   query: ...?url=https%3A%2F%2Fexample.com&data=...
   */
  function decodeTracker(href, spec) {
    try {
      var m = /^[a-z][a-z0-9+.\-]*:\/\/[^\/?#]*([^?#]*)(?:\?([^#]*))?/i.exec(href || '');
      if (!m) return null;
      var path = m[1] || '', query = m[2] || '', dest = null;
      if (spec.type === 'aws') {
        var a = /\/L0\/([^\/]+)/.exec(path);
        dest = a ? decodeURIComponent(a[1]) : null;
      } else if (spec.type === 'query') {
        var want = spec.param || 'url';
        query.split('&').some(function (kv) {
          var i = kv.indexOf('='), k = decodeURIComponent((i < 0 ? kv : kv.slice(0, i)).replace(/\+/g, ' '));
          if (k === want && i >= 0) { dest = decodeURIComponent(kv.slice(i + 1).replace(/\+/g, ' ')); return true; }
          return false;
        });
      }
      return dest && /^https?:\/\//i.test(dest) ? dest : null;
    } catch (e) {
      return null;
    }
  }

  // ------------------------------------------------------------ 判定本体 / scoring
  /**
   * @param {Object} mail {authResults: string[], from, replyTo, subject, text, html}
   * @param {Object} cfg  MAILCHECK_CONFIG
   * @param {string} provider 'gmail' | 'outlook' | 'icloud' | 'auto' (or omitted: detect from the headers;
   *        if the receiving service is unknown, no Authentication-Results header is trusted)
   */
  function check(mail, cfg, provider) {
    var brands = new Brands(cfg);
    if (!provider || provider === 'auto') provider = detectProvider(mail.authResults, cfg);
    var r = { verdict: UNKNOWN, score: 0, reasons: [], subject: mail.subject || '', provider: provider };
    function add(points, key, params) { r.score += points; r.reasons.push({ points: points, key: key, params: params || {} }); }

    var from = parseAddress(mail.from);
    r.fromDisplay = from.name; r.fromAddress = from.address;
    var fromDomain = from.domain, fromBrand = brands.brandOfDomain(fromDomain);
    // 中継（Apple「メールを非公開」など）なら、ブランド・なりすまし判定は本当の差出人で行う
    // for relayed mail (Apple Hide My Email) run brand / look-alike checks on the real sender
    var senderDomain = fromDomain;
    var relays = (cfg.relay_domains || []).map(function (d) { return d.toLowerCase(); });
    if (relays.indexOf(fromDomain) >= 0) {
      var orig = relayOriginal(from.address);
      senderDomain = orig ? orig.slice(orig.lastIndexOf('@') + 1) : '';
      if (orig) add(0, 'r.relay', { original: orig });
    }
    var senderBrand = brands.brandOfDomain(senderDomain);

    // 1) 送信ドメイン認証 / sender authentication
    var auth = provider && cfg.auth_sources[provider] ? trustedAuthResults(mail.authResults, cfg.auth_sources[provider]) : null;
    var dmarcPassAligned = false;
    if (auth === null) {
      add(15, 'r.no_auth');
    } else {
      var dmarc = auth.dmarc, hf = auth.header_from || fromDomain;
      var aligned = registrable(hf) === registrable(fromDomain);
      if (dmarc === 'pass' && aligned) {
        dmarcPassAligned = true;
      } else if (dmarc === 'fail') {
        if (fromBrand) add(70, 'r.dmarc_fail_brand', { brand: fromBrand });
        else add(45, 'r.dmarc_fail');
      } else {
        add(10, 'r.dmarc_unknown', { value: dmarc || 'none' });
        var dkimOk = auth.dkim.some(function (x) { return x[0] === 'pass' && registrable(x[1]) === registrable(fromDomain); });
        if ((auth.spf === 'fail' || auth.spf === 'softfail') && !dkimOk) add(15, 'r.spf_fail_no_dkim');
      }
      if (auth.compauth === 'fail' && dmarc !== 'fail') add(25, 'r.compauth_fail');
    }

    // 2) 差出人ドメインのなりすまし / look-alike sender domain
    var la = brands.lookalike(senderDomain);
    if (la) add(60, 'r.lookalike_from', { domain: toUnicode(senderDomain), brand: la });
    if (senderDomain.indexOf('xn--') >= 0) add(20, 'r.punycode_from', { domain: toUnicode(senderDomain) });

    // 3) 表示名だけブランドを名乗る / brand only in the display name
    var nameBrand = brands.brandInText(from.name);
    if (nameBrand && senderBrand !== nameBrand && !la) {
      add(60, 'r.display_name', { name: from.name, domain: senderDomain || fromDomain, brand: nameBrand });
    }

    // 4) Reply-To が別ドメイン / Reply-To elsewhere
    var reply = parseAddress(mail.replyTo || '');
    if (reply.domain && [registrable(fromDomain), registrable(senderDomain)].indexOf(registrable(reply.domain)) < 0) {
      add(10, 'r.reply_to', { domain: reply.domain });
    }

    // 5) リンク / links
    var flaggedMismatch = false, flaggedIp = false, flaggedPuny = false, flaggedTracker = false, flaggedPublic = false;
    var dangerousLink = false, seen = {};
    extractLinks(mail.text, mail.html).forEach(function (pair) {
      var shown = pair[0], h = hostOf(pair[1]);
      if (!h) return;
      // 計測サービス経由なら、読めるときは本当のリンク先で判定 / judge the real destination when readable
      var hiddenTracker = null, spec = findTracker(h, cfg), realUrl = pair[1];
      if (spec) {
        var dest = decodeTracker(pair[1], spec);
        if (dest && hostOf(dest)) { h = hostOf(dest); realUrl = dest; }
        else hiddenTracker = h;
      }
      // 公開ストレージ上の Web ページ（偽ログイン画面によく使われる）。本物の Google / Amazon のドメインなので「なりすまし」ではない
      // A web page on public storage (often a fake login page). The domain really is Google's / Amazon's: not a look-alike.
      // Not counted for verified official senders, nor for files (PDF, images …).
      var pub = publicHost(h, cfg);
      if (pub && !flaggedPublic && !(dmarcPassAligned && fromBrand) && isWebPage(realUrl)) {
        add(50, 'r.link_public_host', { host: h });
        flaggedPublic = dangerousLink = true;
      }
      var laLink = pub ? null : brands.lookalike(h);
      if (laLink && !seen[registrable(h)]) {
        seen[registrable(h)] = true;
        add(50, 'r.link_lookalike', { domain: toUnicode(h), brand: laLink });
        dangerousLink = true;
      }
      if (isIp(h) && !flaggedIp) { add(30, 'r.link_ip', { host: h }); flaggedIp = dangerousLink = true; }
      if (h.indexOf('xn--') >= 0 && !flaggedPuny) { add(20, 'r.link_punycode', { domain: toUnicode(h) }); flaggedPuny = true; }
      var su = (shown || '').match(URL_ONE);
      var sd = /^(?:www\.)?[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)+\/?$/.exec(shown || '');
      var shownUrl = su ? su[0] : (sd ? sd[0] : null);
      // 本文にそのまま書かれた URL は「表示」と「リンク先」が同じもの。計測リンクを復号して比べると誤検知になる
      // A URL written out in plain text IS the link (Gmail creates such text from HTML): nothing to compare.
      // Comparing it with the decoded tracker destination made genuine mail look deceptive.
      var rawUrl = pair[0] === pair[1];
      if (shownUrl && !flaggedMismatch && !rawUrl) {
        var shownHost = hostOf(/^https?:/i.test(shownUrl) ? shownUrl : 'http://' + shownUrl);
        if (shownHost && registrable(shownHost) !== registrable(h)) {
          var claimsBrand = brands.brandOfDomain(shownHost) || brands.lookalike(shownHost);
          var ownTracking = dmarcPassAligned && registrable(h) === registrable(senderDomain);
          if (claimsBrand || !(ownTracking || hiddenTracker)) {
            add(35, 'r.link_mismatch', { shown: shownHost, real: h });
            flaggedMismatch = dangerousLink = true;
          } else if (hiddenTracker && !flaggedTracker) {
            // 行き先の分からない計測サービス: 少しだけ減点 / hidden destination: small penalty
            add(10, 'r.link_tracker', { shown: shownHost, tracker: hiddenTracker });
            flaggedTracker = true;
          }
        }
      }
    });

    // 6) 焦らせる文言（日英とも）/ urgency wording (both languages)
    var hay = ((mail.subject || '') + ' ' + (mail.text || '') + ' ' + htmlToText(mail.html)).toLowerCase();
    var hits = [];
    Object.keys(cfg.urgent_keywords).forEach(function (lang) {
      cfg.urgent_keywords[lang].forEach(function (k) { if (hay.indexOf(k.toLowerCase()) >= 0) hits.push(k); });
    });
    if (hits.length) add(Math.min(5 * hits.length, 15), 'r.urgent', { words: hits.slice(0, 4).join(', ') });

    // 最終判定 / final verdict
    var th = cfg.thresholds;
    if (dmarcPassAligned && fromBrand && !dangerousLink) {
      r.verdict = OFFICIAL;
      r.reasons.unshift({ points: 0, key: 'r.official', params: { brand: fromBrand, domain: registrable(fromDomain) } });
    } else if (r.score >= th.danger) {
      r.verdict = DANGER;
    } else if (r.score >= th.caution) {
      r.verdict = CAUTION;
    }
    return r;
  }

  /** 表示テキスト / UI text */
  function t(messages, key, lang, params) {
    var e = messages[key];
    if (!e) return key;
    var s = e[lang] || e.ja;
    Object.keys(params || {}).forEach(function (k) { s = s.split('{' + k + '}').join(String(params[k])); });
    return s;
  }

  return {
    OFFICIAL: OFFICIAL, UNKNOWN: UNKNOWN, CAUTION: CAUTION, DANGER: DANGER,
    check: check, t: t, detectProvider: detectProvider,
    // テスト用 / for tests
    _registrable: registrable, _toUnicode: toUnicode, _parseAddress: parseAddress,
    _relayOriginal: relayOriginal
  };
})();

if (typeof module !== 'undefined') module.exports = MailCheck;

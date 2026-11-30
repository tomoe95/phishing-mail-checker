// アドオンの画面処理を、Gmail と CardService の模擬版で動かす / run Code.js against fake Gmail + CardService
//   node addon/test/ui.test.js
const assert = require('assert');
const fs = require('fs');
const path = require('path');
const vm = require('vm');

const ROOT = path.join(__dirname, '..');
const SAMPLES = path.join(ROOT, '..', 'samples');
const fixtures = require('./fixtures.json');

// ---- 模擬 CardService: 呼ばれた内容を記録するだけ / records what the add-on builds
function builder(kind) {
  const obj = { kind, calls: [] };
  return new Proxy(obj, {
    get(target, prop) {
      if (prop in target) return target[prop];
      if (prop === 'build') return () => target;
      return (...args) => { target.calls.push([prop, ...args]); return new Proxy(target, this); };
    }
  });
}
const CardService = new Proxy({ DisplayStyle: { PEEK: 'PEEK' } }, {
  get(t, prop) { return prop in t ? t[prop] : () => builder(prop); }
});

function texts(card) {   // カードの中の文字をすべて集める / collect every text in the card
  const out = [];
  (function walk(o) {
    if (!o || typeof o !== 'object') return;
    for (const c of o.calls || []) for (const a of c.slice(1)) {
      if (typeof a === 'string') out.push(a); else walk(a);
    }
  })(card);
  return out.join('\n');
}

function run(file, fixtureName, locale, me = 'me@gmail.com') {
  const raw = fs.readFileSync(path.join(SAMPLES, file), 'latin1');
  const fx = fixtures.find(f => f.name === fixtureName).mail;
  const msg = {
    getRawContent: () => raw, getHeader: () => '',
    getFrom: () => fx.from, getReplyTo: () => fx.replyTo || fx.from,
    getSubject: () => fx.subject, getPlainBody: () => fx.text, getBody: () => fx.html
  };
  const ctx = { CardService, GmailApp: { setCurrentMessageAccessToken() {}, getMessageById: () => msg },
    Session: { getActiveUser: () => ({ getEmail: () => me }) } };
  vm.createContext(ctx);
  for (const f of ['Engine.js', 'Data.js', 'Code.js']) vm.runInContext(fs.readFileSync(path.join(ROOT, f), 'utf8'), ctx);
  return ctx.onGmailMessageOpen({ gmail: { accessToken: 't', messageId: 'm' }, commonEventObject: { userLocale: locale } });
}

let card = run('02_gmail_amazon_lookalike.eml', '02_gmail_amazon_lookalike.eml', 'ja');
let s = texts(card);
assert(s.includes('🔴 偽物の可能性が高い'), s);
assert(s.includes('amaz0n-co-jp.com'), s);
assert(card.calls.some(c => c[0] === 'setDisplayStyle' && c[1] === 'PEEK'), 'danger should peek');
console.log('ok  ja / DANGER card with peek');

card = run('01_gmail_amazon_real.eml', '01_gmail_amazon_real.eml', 'en-US');
s = texts(card);
assert(s.includes('✅ Verified official'), s);
assert(!card.calls.some(c => c[0] === 'setDisplayStyle'), 'official should not peek');
console.log('ok  en / OFFICIAL card, no peek');

card = run('03_gmail_rakuten_spoof.eml', '03_gmail_rakuten_spoof.eml', 'en');
s = texts(card);
assert(s.includes('spoofing'), 'topmost real header (dmarc=fail) must win over the fake one: ' + s);
console.log('ok  fake Authentication-Results below the real one is ignored');

card = run('06_gmail_cafe_newsletter.eml', '06_gmail_cafe_newsletter.eml', 'ja');
s = texts(card);
assert(s.includes('⚪ 通常') && s.includes('怪しい点は見つかりませんでした'), s);
console.log('ok  ja / normal mail');
card = run('02_gmail_amazon_lookalike.eml', '02_gmail_amazon_lookalike.eml', 'en', 'support@amaz0n-co-jp.com');
s = texts(card);
assert(s.includes('Sent by you') && !s.includes('Likely fake'), s);
console.log('ok  own sent copy is not scored');
console.log('\nUI tests passed');

// 判定エンジンが期待どおりの結果を出すか確認 / check the engine against the expected results (fixtures.json)
//   node addon/test/parity.test.js
const assert = require('assert');
const MailCheck = require('../Engine.js');
const { MAILCHECK_CONFIG, MAILCHECK_MESSAGES } = require('../Data.js');
const cases = require('./fixtures.json');

let failed = 0;
for (const c of cases) {
  const r = MailCheck.check(c.mail, MAILCHECK_CONFIG, c.provider);
  const got = { verdict: r.verdict, score: r.score, reasons: r.reasons.map(x => `${x.key}:${x.points}`).sort() };
  try {
    assert.deepStrictEqual(got, c.expected);
    console.log(`ok   ${r.verdict.padEnd(8)} ${String(r.score).padStart(3)}  ${c.name}`);
  } catch (e) {
    failed++;
    console.log(`FAIL ${c.name}\n  expected ${JSON.stringify(c.expected)}\n  got      ${JSON.stringify(got)}`);
  }
  // 理由の文言が日英とも組み立てられるか / every reason renders in both languages
  for (const x of r.reasons) for (const lang of ['ja', 'en']) {
    const s = MailCheck.t(MAILCHECK_MESSAGES, x.key, lang, x.params);
    assert(s && !s.includes('{'), `untranslated ${x.key} ${lang}: ${s}`);
  }
}
// 小さな部品のテスト / unit checks
assert.strictEqual(MailCheck._toUnicode('xn--pple-43d.com'), 'аpple.com');
assert.strictEqual(MailCheck._registrable('order.my.rakuten.co.jp'), 'rakuten.co.jp');
assert.deepStrictEqual(MailCheck._parseAddress('"Apple サポート" <noreply@x.net>'),
  { name: 'Apple サポート', address: 'noreply@x.net', domain: 'x.net' });
assert.strictEqual(MailCheck._relayOriginal('noreply_at_booking_com_xb9hxhth6y_7dbf9e1c@privaterelay.appleid.com'), 'noreply@booking.com');
assert.strictEqual(MailCheck._relayOriginal('a_at_mail_rakuten_co_jp_k2m8q1z7wd_0a1b@privaterelay.appleid.com'), 'a@mail.rakuten.co.jp');
assert.strictEqual(MailCheck._relayOriginal('plain@privaterelay.appleid.com'), null);
assert.strictEqual(MailCheck.detectProvider(['mx.google.com; dmarc=pass'], MAILCHECK_CONFIG), 'gmail');
assert.strictEqual(MailCheck.detectProvider(['mx.microsoft.com 1; spf=pass'], MAILCHECK_CONFIG), 'outlook');
assert.strictEqual(MailCheck.detectProvider(['spf=pass (sender IP is 1.2.3.4)'], MAILCHECK_CONFIG), 'outlook');
assert.strictEqual(MailCheck.detectProvider(['spf.icloud.com; spf=pass', 'mx.google.com; dmarc=pass'], MAILCHECK_CONFIG), 'icloud');
assert.strictEqual(MailCheck.detectProvider(['mx.other.net; spf=pass', 'mx.google.com; dmarc=pass'], MAILCHECK_CONFIG), null);
assert.strictEqual(MailCheck.detectProvider([], MAILCHECK_CONFIG), null);
// URL の後ろの引用符・かっこ・句読点はドメインに含めない / quotes, brackets, punctuation after a URL are not part of the domain
for (const c of cases.filter(c => c.name === 'x_quoted_lookalike_still_caught')) {
  const r = MailCheck.check(c.mail, MAILCHECK_CONFIG, c.provider);
  assert.deepStrictEqual(r.reasons.map(x => x.params.domain), ['amaz0n-co-jp.example']);
}
console.log(failed ? `\n${failed} FAILED of ${cases.length}` : `\nall ${cases.length} cases match the expected results`);
process.exit(failed ? 1 : 0);

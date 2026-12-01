/**
 * Checker-chan — Gmail add-on UI
 * メールを開くと、右側（スマホではメールの下）のパネルに判定結果を表示します。
 * When an email is opened, shows the verdict in the side panel (below the email on mobile).
 */
var APP_NAME = 'Checker-chan';   // 製品名 / product name (also in appsscript.json addOns.common.name)
var VERDICT_COLOR = { DANGER: '#d93025', CAUTION: '#b06000', OFFICIAL: '#137333', UNKNOWN: '#5f6368' };
var VERDICT_ICON = { DANGER: '🔴', CAUTION: '🟡', OFFICIAL: '✅', UNKNOWN: '⚪' };

/** 表示言語: Gmail の言語設定が日本語なら ja、それ以外は en / UI language from Gmail's locale */
function langOf_(e) {
  var loc = (e && e.commonEventObject && e.commonEventObject.userLocale) || 'en';
  return String(loc).toLowerCase().indexOf('ja') === 0 ? 'ja' : 'en';
}

function T_(key, lang, params) {
  return MailCheck.t(MAILCHECK_MESSAGES, key, lang, params);
}

function esc_(s) {
  return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}

/** ホーム画面（メールを開いていないとき）/ homepage when no email is open */
function onHomepage(e) {
  var lang = langOf_(e);
  return CardService.newCardBuilder()
    .setHeader(CardService.newCardHeader().setTitle(APP_NAME))
    .addSection(CardService.newCardSection()
      .addWidget(CardService.newTextParagraph().setText(esc_(T_('addon.home', lang)))))
    .build();
}

/** メールを開いたときに呼ばれる / called when the user opens an email */
function onGmailMessageOpen(e) {
  var lang = langOf_(e);
  try {
    // 開いているメールだけを一時的に読める権限を有効にする / temporary access to the open email only
    GmailApp.setCurrentMessageAccessToken(e.gmail.accessToken);
    var msg = GmailApp.getMessageById(e.gmail.messageId);
    if (isSentByMe_(msg)) return buildSelfCard_(lang);
    var mail = {
      authResults: authResultsOf_(msg),
      from: msg.getFrom(),
      replyTo: msg.getReplyTo(),
      subject: msg.getSubject(),
      text: msg.getPlainBody(),
      html: msg.getBody()
    };
    var r = MailCheck.check(mail, MAILCHECK_CONFIG, 'gmail');
    return buildResultCard_(r, lang);
  } catch (err) {
    return CardService.newCardBuilder()
      .setHeader(CardService.newCardHeader().setTitle(APP_NAME))
      .addSection(CardService.newCardSection()
        .addWidget(CardService.newTextParagraph().setText(esc_(T_('addon.error', lang, { error: err.message || err })))))
      .build();
  }
}

/**
 * Authentication-Results ヘッダーを上から順にすべて取り出す（一番上が Gmail 自身のもの）
 * All Authentication-Results headers, top first (the topmost one is Gmail's own).
 */
function authResultsOf_(msg) {
  try {
    var raw = msg.getRawContent();
    var head = raw.split(/\r?\n\r?\n/)[0].replace(/\r?\n[ \t]+/g, ' ');   // 折り返しを戻す / unfold
    return head.split(/\r?\n/)
      .filter(function (line) { return /^authentication-results\s*:/i.test(line); })
      .map(function (line) { return line.replace(/^[^:]+:\s*/, ''); });
  } catch (err) {
    // 生データが読めない場合の予備 / fallback if the raw message can't be read
    var v = msg.getHeader('Authentication-Results');
    return v ? [v] : [];
  }
}

/**
 * 自分が送ったメール（送信済みのコピー）か / is this the user's own sent copy?
 * 送信済みのコピーには受信時の Authentication-Results が付かないので、判定すると誤って減点される
 * Sent copies never went through delivery, so they have no Authentication-Results.
 */
function isSentByMe_(msg) {
  try {
    var me = (Session.getActiveUser().getEmail() || '').toLowerCase();
    var from = MailCheck._parseAddress(msg.getFrom()).address.toLowerCase();
    return !!me && from === me;
  } catch (err) {
    // 権限がまだ許可されていない場合は、通常どおり判定する
    // permission not granted yet: skip this check and judge the email normally
    return false;
  }
}

function buildSelfCard_(lang) {
  return CardService.newCardBuilder()
    .setHeader(CardService.newCardHeader().setTitle(T_('addon.self_title', lang)))
    .addSection(CardService.newCardSection()
      .addWidget(CardService.newTextParagraph().setText(esc_(T_('addon.self_body', lang)))))
    .build();
}

function buildResultCard_(r, lang) {
  var color = VERDICT_COLOR[r.verdict];
  var title = VERDICT_ICON[r.verdict] + ' ' + T_('verdict.' + r.verdict, lang);
  var header = CardService.newCardHeader()
    .setTitle(title)
    .setSubtitle(T_('addon.score', lang, { score: r.score }));

  var summary = CardService.newCardSection()
    .addWidget(CardService.newTextParagraph().setText(
      '<font color="' + color + '"><b>' + esc_(title) + '</b></font><br>' +
      esc_(T_('addon.advice.' + r.verdict, lang))));

  var why = CardService.newCardSection().setHeader(esc_(T_('addon.why', lang)));
  if (!r.reasons.length) {
    why.addWidget(CardService.newTextParagraph().setText(esc_(T_('addon.no_reasons', lang))));
  }
  r.reasons.forEach(function (x) {
    var mark = x.points ? '<font color="' + color + '"><b>+' + x.points + '</b></font> ' : '✓ ';
    why.addWidget(CardService.newTextParagraph().setText(mark + esc_(T_(x.key, lang, x.params))));
  });

  var card = CardService.newCardBuilder().setHeader(header).addSection(summary).addSection(why);
  if (r.verdict === MailCheck.DANGER || r.verdict === MailCheck.CAUTION) {
    // パネルを開いていなくても、画面の下に小さな警告を出す / show a small "peek" warning
    card.setDisplayStyle(CardService.DisplayStyle.PEEK).setPeekCardHeader(header);
  }
  return card.build();
}

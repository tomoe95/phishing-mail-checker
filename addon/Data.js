/**
 * 判定の設定と表示テキスト（日英）。このファイルを直接編集します。
 * Rule settings and UI text (ja + en). Edit this file directly; add a fixture case for every rule change.
 */
var MAILCHECK_CONFIG = {
  "auth_sources": {
    "gmail": {
      "mode": "single",
      "authserv_ids": [
        "mx.google.com"
      ]
    },
    "outlook": {
      "mode": "microsoft",
      "authserv_ids": [
        "mx.microsoft.com"
      ]
    },
    "icloud": {
      "mode": "multi",
      "authserv_ids": [
        "bimi.icloud.com",
        "arc.icloud.com",
        "dmarc.icloud.com",
        "dkim-verifier.icloud.com",
        "spf.icloud.com"
      ],
      "block_end_id": "spf.icloud.com"
    }
  },
  "official_brands": {
    "Amazon": {
      "domains": [
        "amazon.co.jp",
        "amazon.com"
      ],
      "keywords": [
        "amazon",
        "アマゾン"
      ]
    },
    "Rakuten": {
      "domains": [
        "rakuten.co.jp",
        "rakuten.com",
        "rakuten.net",
        "rakuten-card.co.jp"
      ],
      "keywords": [
        "楽天",
        "rakuten"
      ]
    },
    "Apple": {
      "domains": [
        "apple.com"
      ],
      "keywords": [
        "apple",
        "アップル",
        "icloud"
      ]
    },
    "Google": {
      "domains": [
        "google.com"
      ],
      "keywords": [
        "google",
        "グーグル"
      ]
    },
    "Microsoft": {
      "domains": [
        "microsoft.com",
        "microsoftonline.com"
      ],
      "keywords": [
        "microsoft",
        "マイクロソフト",
        "outlook"
      ]
    }
  },
  "urgent_keywords": {
    "ja": [
      "アカウントが停止",
      "アカウントを停止",
      "利用を制限",
      "24時間以内",
      "48時間以内",
      "本人確認",
      "至急",
      "ロックされ",
      "支払い方法を更新",
      "お支払い情報の更新",
      "異常なログイン",
      "不正なログイン",
      "返金のお知らせ",
      "セキュリティ警告",
      "情報漏洩",
      "情報漏えい",
      "パスワードを再設定"
    ],
    "en": [
      "account suspended",
      "account has been suspended",
      "has been locked",
      "verify your account",
      "verify your identity",
      "confirm your identity",
      "within 24 hours",
      "within 48 hours",
      "unusual sign-in",
      "unusual activity",
      "update your payment",
      "payment information",
      "urgent",
      "security alert",
      "reset your password",
      "refund",
      "data breach"
    ]
  },
  "thresholds": {
    "danger": 60,
    "caution": 25
  },
  "click_trackers": {
    "awstrack.me": {
      "type": "aws"
    },
    "safelinks.protection.outlook.com": {
      "type": "query",
      "param": "url"
    },
    "sendgrid.net": {
      "type": "opaque"
    },
    "list-manage.com": {
      "type": "opaque"
    },
    "hubspotlinks.com": {
      "type": "opaque"
    },
    "mandrillapp.com": {
      "type": "opaque"
    },
    "sparkpostmail.com": {
      "type": "opaque"
    },
    "rs6.net": {
      "type": "opaque"
    },
    "cn-0001.jp": {
      "type": "opaque"
    },
    "mpse.jp": {
      "type": "opaque"
    }
  },
  "public_hosts": [
    "storage.googleapis.com",
    "storage.cloud.google.com",
    "firebasestorage.googleapis.com",
    "s3.amazonaws.com",
    "s3.*.amazonaws.com",
    "s3-*.amazonaws.com",
    "blob.core.windows.net",
    "web.core.windows.net",
    "r2.dev",
    "ipfs.io",
    "dweb.link"
  ],
  "relay_domains": [
    "privaterelay.appleid.com"
  ]
};

var MAILCHECK_MESSAGES = {
  "verdict.OFFICIAL": {
    "ja": "公式確認済み",
    "en": "Verified official"
  },
  "verdict.UNKNOWN": {
    "ja": "通常",
    "en": "Normal"
  },
  "verdict.CAUTION": {
    "ja": "要注意",
    "en": "Caution"
  },
  "verdict.DANGER": {
    "ja": "偽物の可能性が高い",
    "en": "Likely fake"
  },
  "label.DANGER": {
    "ja": "偽物の可能性",
    "en": "Likely fake"
  },
  "label.CAUTION": {
    "ja": "要注意",
    "en": "Caution"
  },
  "label.OFFICIAL": {
    "ja": "公式確認済み",
    "en": "Verified"
  },
  "folder.DANGER": {
    "ja": "偽物の可能性",
    "en": "Likely fake"
  },
  "r.official": {
    "ja": "DMARC合格かつ {brand} の公式ドメイン（{domain}）から送信",
    "en": "Passed DMARC and sent from {brand}'s official domain ({domain})"
  },
  "r.no_auth": {
    "ja": "信頼できる受信サーバーの認証結果（Authentication-Results）がない",
    "en": "No Authentication-Results header from your trusted mail server"
  },
  "r.dmarc_fail_brand": {
    "ja": "DMARC失敗：{brand}の公式ドメインを名乗っているが送信元が認証されない（なりすまし）",
    "en": "DMARC failed: claims to be from {brand}'s official domain but the sender is not authenticated (spoofing)"
  },
  "r.dmarc_fail": {
    "ja": "DMARC失敗：送信元ドメインの認証に失敗",
    "en": "DMARC failed: the sender domain could not be authenticated"
  },
  "r.dmarc_unknown": {
    "ja": "DMARCの結果が確認できない（{value}）",
    "en": "No usable DMARC result ({value})"
  },
  "r.spf_fail_no_dkim": {
    "ja": "SPF失敗かつ差出人ドメインのDKIM署名なし",
    "en": "SPF failed and no DKIM signature from the sender domain"
  },
  "r.compauth_fail": {
    "ja": "Microsoftの総合判定（compauth）も失敗",
    "en": "Microsoft composite authentication (compauth) also failed"
  },
  "r.lookalike_from": {
    "ja": "差出人ドメイン {domain} は {brand} の公式ドメインに似せた偽物の可能性",
    "en": "Sender domain {domain} looks like an imitation of {brand}'s official domain"
  },
  "r.punycode_from": {
    "ja": "差出人ドメインに国際化ドメイン（Punycode）を使用: {domain}",
    "en": "Sender domain uses an internationalised (Punycode) name: {domain}"
  },
  "r.display_name": {
    "ja": "表示名は「{name}」だが、アドレスのドメイン {domain} は{brand}の公式ではない",
    "en": "Display name says \"{name}\" but the address domain {domain} is not {brand}'s official domain"
  },
  "r.reply_to": {
    "ja": "返信先（Reply-To）が別ドメイン: {domain}",
    "en": "Reply-To points to a different domain: {domain}"
  },
  "r.link_lookalike": {
    "ja": "リンク先 {domain} は {brand} の公式ドメインに似せた偽物の可能性",
    "en": "Link goes to {domain}, which looks like an imitation of {brand}'s official domain"
  },
  "r.link_ip": {
    "ja": "リンク先がドメインではなくIPアドレス: {host}",
    "en": "Link points to a raw IP address instead of a domain: {host}"
  },
  "r.link_punycode": {
    "ja": "リンク先に国際化ドメイン（Punycode）: {domain}",
    "en": "Link uses an internationalised (Punycode) domain: {domain}"
  },
  "r.link_mismatch": {
    "ja": "表示されているURL（{shown}）と実際のリンク先（{real}）が違う",
    "en": "The URL shown ({shown}) differs from where the link really goes ({real})"
  },
  "r.relay": {
    "ja": "Apple の中継アドレス経由。本当の差出人: {original}",
    "en": "Sent through Apple's relay address. Real sender: {original}"
  },
  "r.link_public_host": {
    "ja": "リンク先が {host}（誰でもページを置ける公開ストレージ。偽のログイン画面によく使われる）",
    "en": "Link opens a page on {host}, public storage where anyone can host pages (often used for fake login pages)"
  },
  "r.link_tracker": {
    "ja": "リンクが計測サービス（{tracker}）経由で、本当の行き先が見えない（表示: {shown}）",
    "en": "Link goes through a tracking service ({tracker}), so the real destination is hidden (shown: {shown})"
  },
  "r.urgent": {
    "ja": "メール内の焦らせる文言: {words}",
    "en": "Pressure / urgency wording found in the email: {words}"
  },
  "html.title": {
    "ja": "Checker-chan 受信トレイ",
    "en": "Checker-chan inbox"
  },
  "html.hint": {
    "ja": "行をクリックすると判定理由",
    "en": "click a row to see why"
  },
  "badge.DANGER": {
    "ja": "偽物の可能性",
    "en": "Likely fake"
  },
  "badge.CAUTION": {
    "ja": "要注意",
    "en": "Caution"
  },
  "badge.OFFICIAL": {
    "ja": "公式",
    "en": "Official"
  },
  "cli.skip_user_flag": {
    "ja": "（自分で付けたフラグがあるので色は変えません）",
    "en": "(already flagged by you — colour left unchanged)"
  },
  "addon.score": {
    "ja": "スコア {score}",
    "en": "Score {score}"
  },
  "addon.why": {
    "ja": "判定の理由",
    "en": "Why"
  },
  "addon.no_reasons": {
    "ja": "怪しい点は見つかりませんでした",
    "en": "No warning signs found"
  },
  "addon.advice.DANGER": {
    "ja": "リンクや添付ファイルを開かず、返信もしないでください。迷惑メールに移動して削除するのがおすすめです。",
    "en": "Don't open links or attachments and don't reply. Move it to spam and delete it."
  },
  "addon.advice.CAUTION": {
    "ja": "送信元を確かめられません。リンクを開く前に、公式サイトやアプリから直接確認してください。",
    "en": "The sender can't be verified. Before clicking anything, check through the official website or app."
  },
  "addon.advice.OFFICIAL": {
    "ja": "認証に合格した公式ドメインから送られています。",
    "en": "Sent from a verified official domain."
  },
  "addon.advice.UNKNOWN": {
    "ja": "怪しい点は見つかりませんでした（内容が安全だと保証するものではありません）。",
    "en": "No warning signs found (this doesn't guarantee the content is safe)."
  },
  "addon.home": {
    "ja": "メールを開くと、このパネルで本物かどうかを判定します。",
    "en": "Open an email and Checker-chan will check here whether it's genuine."
  },
  "addon.self_title": {
    "ja": "✉️ あなたが送ったメール",
    "en": "✉️ Sent by you"
  },
  "addon.self_body": {
    "ja": "自分の送信済みメールには受信時の認証結果がないため、判定しません。",
    "en": "Your own sent emails have no delivery authentication results, so they aren't checked."
  },
  "addon.error": {
    "ja": "このメールを判定できませんでした: {error}",
    "en": "Couldn't check this email: {error}"
  },
  "cli.done": {
    "ja": "{n}件を判定しました（{marked}件にマーク）",
    "en": "Checked {n} message(s), marked {marked}"
  }
};

if (typeof module !== 'undefined') module.exports = { MAILCHECK_CONFIG: MAILCHECK_CONFIG, MAILCHECK_MESSAGES: MAILCHECK_MESSAGES };

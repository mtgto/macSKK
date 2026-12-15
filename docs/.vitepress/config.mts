import { createHash } from "node:crypto";
import { defineConfig } from "vitepress";

// VitePressがページに直接埋め込むスクリプトのid。
// これらだけをハッシュで許可し、ほかのインラインスクリプト (アクセス解析のスニペットなど) は実行させない。
const allowedInlineScriptIds = ["check-dark-mode", "check-mac-os"];

const contentSecurityPolicy = (html: string, page: string): string => {
  const hashes = allowedInlineScriptIds.map((id) => {
    const match = html.match(new RegExp(`<script id="${id}">([\\s\\S]*?)</script>`));
    if (!match) {
      throw new Error(`${page}: インラインスクリプト ${id} が見つからないのでCSPを作れません`);
    }
    return `'sha256-${createHash("sha256").update(match[1]).digest("base64")}'`;
  });
  return [
    "default-src 'self'",
    `script-src 'self' ${hashes.join(" ")}`,
    // コードブロックなどでstyle属性が使われている
    "style-src 'self' 'unsafe-inline'",
    // アイコンはCSSの中にdata: URLのSVGとして埋め込まれている
    "img-src 'self' data:",
  ].join("; ");
};

export default defineConfig({
  lang: "ja-JP",
  title: "macSKK",
  description: "macOS用SKK日本語入力システム",
  base: "/macSKK/",

  head: [
    ["link", { rel: "icon", type: "image/png", href: "/macSKK/favicon.png" }],
  ],

  // CSPのmetaタグはそれより後に出てくる要素にしか効かないので、headの先頭 (charsetの直後) に置く
  transformHtml(html, id) {
    const charset = '<meta charset="utf-8">';
    if (!html.includes(charset)) {
      throw new Error(`${id}: CSPを入れる位置が見つかりません`);
    }
    const csp = `<meta http-equiv="Content-Security-Policy" content="${contentSecurityPolicy(html, id)}">`;
    return html.replace(charset, `${charset}\n    ${csp}`);
  },

  themeConfig: {
    logo: "/icon.png",
    search: { provider: "local" },
    outline: { level: "deep" },

    nav: [
      { text: "ガイド", link: "/guide/install" },
      { text: "設定", link: "/config/" },
      { text: "機能", link: "/features/word-registration" },
      { text: "FAQ", link: "/faq" },
    ],

    sidebar: [
      {
        text: "ガイド",
        items: [
          { text: "インストール", link: "/guide/install" },
          { text: "使い方", link: "/guide/usage" },
          { text: "アンインストール", link: "/guide/uninstall" },
        ],
      },
      {
        text: "設定",
        items: [
          { text: "設定の概要", link: "/config/" },
          { text: "一般", link: "/config/general" },
          { text: "辞書", link: "/config/dictionary" },
          { text: "変換候補パネル", link: "/config/candidate-window" },
          { text: "日付変換", link: "/config/date-conversion" },
          { text: "補完", link: "/config/completion" },
          { text: "キーバインド", link: "/config/keybinding" },
          { text: "ローマ字かな変換ルール", link: "/config/kana-rule" },
          { text: "ソフトウェアアップデート", link: "/config/software-update" },
          { text: "iCloud", link: "/config/icloud" },
          { text: "直接入力", link: "/config/direct-mode" },
          { text: "互換性の設定", link: "/config/workaround" },
          { text: "ログ", link: "/config/log" },
        ],
      },
      {
        text: "機能",
        items: [
          { text: "入力メニュー", link: "/features/input-menu" },
          { text: "単語登録", link: "/features/word-registration" },
          { text: "数値変換", link: "/features/numeric" },
          { text: "確定アンドゥと再変換", link: "/features/reconvert" },
          { text: "プライベートモード", link: "/features/private-mode" },
          { text: "バージョン自動チェック", link: "/features/version-check" },
        ],
      },
      {
        text: "FAQ",
        link: "/faq",
      },
    ],

    socialLinks: [{ icon: "github", link: "https://github.com/mtgto/macSKK" }],

    editLink: {
      pattern: "https://github.com/mtgto/macSKK/edit/main/docs/:path",
      text: "このページを編集",
    },

    footer: {
      message:
        'Released under the <a href="https://github.com/mtgto/macSKK/blob/main/LICENSE">GPLv3 License</a>.',
      copyright: 'Copyright © <a href="https://github.com/mtgto">mtgto</a>',
    },
  },
});

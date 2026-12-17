.pragma library

// An answer is untrusted text (APP_DESIGN.md 3.1), and Qt's markdown (md4c,
// GitHub dialect) passes raw HTML to its HTML importer and loads every image,
// remote ones over the network. A zero-width space after each "<", "]" and
// "\", and after the "&" of an entity, leaves no HTML tag, <autolink>, entity,
// backslash escape, link or image (inline or by reference) and no reference
// definition; one after "@", inside a "www." that does not follow "//", and
// after the ":" of "://", no e-mail, www or URL autolink. So no text is a
// link: Qt colours links from the application's palette, which no view sets.
// Bidi controls show as U+FFFD, so none reorders how an address is drawn.
function escape(text) {
  return text.replace(/[<\]\\@]|&(?=#?\w+;)|:(?=\/\/)/g, "$&\u200B").replace(/(^|[^\/])(www)\./gi, "$1$2\u200B.")
    .replace(/[\u061C\u200E\u200F\u202A-\u202E\u2066-\u2069]/g, "\uFFFD")
}

// The http(s) or ftp address that the character at `pos` of the reader's text
// is part of, without the spaces escape() put in it and any closing
// punctuation; "" for none. U+FDD0 and U+FDD1 are Qt's table cell marks.
function urlAt(text, pos) {
  var re = /(?:https?|ftp):\u200B?\/\/[^\s<>"'`()\[\]{}\uFFFD\uFDD0\uFDD1]+/g, m
  while ((m = re.exec(text)) !== null)
    if (pos >= m.index && pos < m.index + m[0].length) return m[0].replace(/\u200B/g, "").replace(/[.,;:!?]+$/, "")
  return ""
}

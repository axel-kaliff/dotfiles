.pragma library

// An answer is untrusted text (APP_DESIGN.md 3.1), and Qt's markdown (md4c,
// GitHub dialect) passes raw HTML to its HTML importer and loads every image,
// remote ones over the network. A zero-width space after each "<", "]" and
// "\", and after the "&" of an entity, leaves no HTML tag, <autolink>, entity,
// backslash escape, link or image (inline or by reference) and no reference
// definition; one after "@", and inside a "www." that does not follow "//", no
// e-mail or www autolink, whose link would carry a scheme it does not show.
// What is left are the bare http(s) and ftp URLs, links whose target is their
// text. Bidi controls show as U+FFFD, so none reorders how a link is drawn.
function escape(text) {
  return text.replace(/[<\]\\@]|&(?=#?\w+;)/g, "$&​").replace(/(^|[^\/])(www)\./gi, "$1$2​.")
    .replace(/[\u061C\u200E\u200F\u202A-\u202E\u2066-\u2069]/g, "\uFFFD")
}

// A link's target as shown: without the spaces escape() put in it.
function shown(href) {
  return href.replace(/​/g, "")
}

import QtQuick
import Quickshell
import qs.Commons
import "Markdown.js" as Markdown

// An answer in a reader (Sessions.qml), read-only and untrusted: plain text,
// or with `markdown` (the window's) its markdown rendered inert (Markdown.js),
// R (toggleRaw) showing it as written.
TextEdit {
  id: root

  property Tones ink
  // The answer as written.
  property string answer
  property bool markdown: false
  property bool raw: false
  // R: the reader's text is empty while its format switches, as Qt parses the
  // text it holds in the new format at once: an answer as written, parsed as
  // markdown, would load its images.
  property bool switching: false
  function toggleRaw() { switching = true; raw = !raw; switching = false }

  readOnly: true
  selectByMouse: true
  textFormat: markdown && !raw ? TextEdit.MarkdownText : TextEdit.PlainText
  wrapMode: TextEdit.Wrap
  text: switching ? "" : markdown && !raw ? Markdown.escape(answer) : answer
  color: ink.text
  selectionColor: ink.alpha(ink.gold, 0.35)
  font.family: ink.mono
  font.pixelSize: Style.font.body
  // In the window, a click on an address copies it as shown; nothing opens or fetches it.
  TapHandler {
    enabled: root.markdown && !root.raw
    onTapped: function (point) {
      var p = root.positionAt(point.position.x, point.position.y)
      if (point.position.x < root.positionToRectangle(p).x) p--
      var url = Markdown.urlAt(root.getText(0, root.length), p)
      if (url !== "") Quickshell.clipboardText = url
    }
  }
}

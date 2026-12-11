import QtQuick
import qs.Commons

// The web queue page's bonfire palette and type, used by this panel in place
// of the shell theme. P052 (URW's Palatino) stands in for the page's Cinzel
// and EB Garamond, neither of which is installed. `eva` swaps in the second
// look, a black console in PT Sans Narrow lit in amber, blue, violet, cyan,
// mint, yellow and vermilion, under the same names.
QtObject {
  property bool eva: false

  readonly property color bg: eva ? "#060405" : "#0b0a08"
  readonly property color surface: eva ? "#0b0607" : "#15130f"
  readonly property color raised: eva ? "#12090a" : "#1e1a14"
  readonly property color border: eva ? "#5a69c4" : "#4a3c26"
  readonly property color text: eva ? "#f4e8dc" : "#ede0d4"
  readonly property color muted: eva ? "#9a918a" : "#a99f8b"
  readonly property color ash: eva ? "#7d7671" : "#8a8478"
  readonly property color gold: eva ? "#f08724" : "#c9a55a"
  readonly property color brightGold: eva ? "#5ee39b" : "#f0d9a0"
  readonly property color ember: eva ? "#4c96ff" : "#ff8c2e"
  readonly property color soapstone: eva ? "#ffd23f" : "#f2a33a"
  readonly property color blood: eva ? "#e31c18" : "#9b1b14"
  readonly property color bloodLight: eva ? "#ff4438" : "#d1352b"
  readonly property color fog: eva ? "#b78cff" : "#ddf2e4"
  readonly property color smoulder: "#2b1608"
  // Roles the eva look gives their own hue; Dark Souls keeps the token it used.
  readonly property color ok: eva ? "#5ee39b" : gold
  readonly property color live: eva ? "#35d6e0" : ember
  readonly property color focus: eva ? "#f4e8dc" : gold
  readonly property color local: eva ? "#8f9cf5" : muted

  readonly property string serif: eva ? "PT Sans Narrow" : "P052"
  readonly property string mono: Style.font.family
  readonly property real radius: eva ? 0 : 2

  function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

  // A card's edge colour: question gold, command ember, gate fog, robot blood.
  function kind(card) {
    if (!card) return gold
    if (card.risk === "robot") return bloodLight
    return card.kind === "question" ? gold : card.kind === "gate" ? fog : ember
  }
}

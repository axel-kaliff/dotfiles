import QtQuick
import qs.Commons

// The web queue page's bonfire palette and type, used by this panel in place
// of the shell theme. P052 (URW's Palatino) stands in for the page's Cinzel
// and EB Garamond, neither of which is installed. `eva` swaps in the second
// look, an amber-on-black console in PT Sans Narrow, under the same names.
QtObject {
  property bool eva: false

  readonly property color bg: eva ? "#060405" : "#0b0a08"
  readonly property color surface: eva ? "#0b0607" : "#15130f"
  readonly property color raised: eva ? "#12090a" : "#1e1a14"
  readonly property color border: eva ? "#7b4615" : "#4a3c26"
  readonly property color text: eva ? "#f4e8dc" : "#ede0d4"
  readonly property color muted: eva ? "#9a918a" : "#a99f8b"
  readonly property color ash: eva ? "#7d7671" : "#8a8478"
  readonly property color gold: eva ? "#f08724" : "#c9a55a"
  readonly property color brightGold: eva ? "#5ee39b" : "#f0d9a0"
  readonly property color ember: eva ? "#4c96ff" : "#ff8c2e"
  readonly property color soapstone: eva ? "#f08724" : "#f2a33a"
  readonly property color blood: eva ? "#e31c18" : "#9b1b14"
  readonly property color bloodLight: eva ? "#e31c18" : "#d1352b"
  readonly property color fog: eva ? "#f4e8dc" : "#ddf2e4"
  readonly property color smoulder: "#2b1608"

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

import QtQuick
import qs.Commons

// The web queue page's bonfire palette and type, used by this panel in place
// of the shell theme. P052 (URW's Palatino) stands in for the page's Cinzel
// and EB Garamond, neither of which is installed.
QtObject {
  readonly property color bg: "#0b0a08"
  readonly property color surface: "#15130f"
  readonly property color raised: "#1e1a14"
  readonly property color border: "#4a3c26"
  readonly property color text: "#ede0d4"
  readonly property color muted: "#a99f8b"
  readonly property color ash: "#8a8478"
  readonly property color gold: "#c9a55a"
  readonly property color brightGold: "#f0d9a0"
  readonly property color ember: "#ff8c2e"
  readonly property color soapstone: "#f2a33a"
  readonly property color blood: "#9b1b14"
  readonly property color bloodLight: "#d1352b"
  readonly property color fog: "#ddf2e4"
  readonly property color smoulder: "#2b1608"

  readonly property string serif: "P052"
  readonly property string mono: Style.font.family

  function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

  // A card's edge colour: question gold, command ember, gate fog, robot blood.
  function kind(card) {
    if (!card) return gold
    if (card.risk === "robot") return bloodLight
    return card.kind === "question" ? gold : card.kind === "gate" ? fog : ember
  }
}

import QtQuick
import qs.Commons

// A Japanese gloss beside a label, shown in the eva look only.
Text {
  property Tones ink
  visible: ink.eva
  font.family: "Noto Serif CJK JP"
  font.pixelSize: Style.font.caption
  font.weight: Font.Bold
}

import QtQuick

// What the user is looking at in one view, and what may act on it: the selected
// entry, the version of it that was shown and since when, whether it changed
// since, the marked option, the first d of d d, and the locks on the keys.
// Store.qml owns the cards; each view has its own guard.
QtObject {
  id: root

  // Whether the view is on screen.
  required property bool opened
  // The card shown changed on the server.
  signal revised()

  readonly property var cards: Store.cards
  // The view's open cards, then runs, and its selected card (null for a run or none).
  required property var entries
  required property var card

  property string selectedId: ""
  property int lastIndex: 0
  // Whether the selection is an open card, so a card that becomes a run hands it on.
  property bool atCard: true

  property int chosen: -1
  property string chosenText: ""
  property bool armed: false
  // The card a send just settled, for the next reselect only, which tells the
  // user's own send from a poll by it.
  property string ownSettled: ""

  // The card as it was last shown: a accepts only that version, and only from
  // 400 ms after it appeared, so a stray or repeated key cannot accept the card
  // that slides in after a send.
  property string shownId: ""
  property string shownSha: ""
  property double shownAt: 0
  property bool changed: false
  // Set while an act came too early, so the status line says why nothing was
  // sent; it goes when the 400 ms are over.
  property bool early: false
  // The keys a reply field lost to a selection change (a poll swapped its card
  // out): the rest of the sentence being typed must not act as panel keys, so
  // the panel takes none but Esc until Esc, a row click or closing the panel
  // clears this. A field elsewhere that gives the keys back on such a change
  // sets it too.
  property bool lost: false
  // Set when a text field gives the keys back for its send (handBack): until
  // about 1 s after that send settles, a printable key at the panel is the rest
  // of the sentence, and locks the keys (lost) instead of acting.
  property bool typedOff: false
  // Set by a press of a and cleared by its real release, so a held key accepts once.
  property bool aHeld: false
  // The same for Return on the key catcher; the reply field reads isAutoRepeat.
  property bool enterHeld: false
  // The same for t, so a held t switches the look once.
  property bool tHeld: false
  // The same for r on the asks tab, so a held r never counts as the second r of r r.
  property bool rHeld: false
  // The same for n, so a held n gives the ask field the keys once and types no n in it.
  property bool nHeld: false
  // The same as tHeld for ?, so a held ? toggles the legend once; until a key
  // comes up, no other character key but h/j/k/l, and no Return, acts either.
  property bool legendHeld: false
  // Set when the legend or a held ? swallows a key: its repeats are swallowed
  // too, until a fresh press.
  property bool swallowed: false
  // Whether the last release was a repeat's: Qt sends one before each repeated
  // press, and the key catcher's signals do not tell a repeat from a press.
  property bool repeating: false

  function show() {
    var c = entries[indexOfId(selectedId)]
    shownId = selectedId
    shownSha = c ? c.sha256 || "" : ""
    shownAt = Date.now()
    changed = false
  }

  // Whether the card shown is still in its first 400 ms; if so, says so until they end.
  function tooEarly() {
    var wait = shownAt + 400 - Date.now()
    if (wait <= 0) return false
    early = true
    earlyTimer.interval = wait
    earlyTimer.restart()
    return true
  }

  // Both queues number their cards alike (u1, u2...), so an entry is known by
  // its host and id: the key that selection, rows and seen state use.
  function keyOf(e) { return e.host + "/" + e.id }

  function indexOfId(id) {
    for (var i = 0; i < entries.length; i++) if (keyOf(entries[i]) === id) return i
    return -1
  }

  function reselect() {
    var was = selectedId
    var i = indexOfId(selectedId)
    // A card that settled, or just became a run, hands the selection to the open
    // card in its place; with none left, nothing is selected and the bonfire shows.
    if (atCard && i >= cards.length) i = -1
    if (i < 0 && cards.length > 0) i = selectedId === "" ? 0 : Math.min(lastIndex, cards.length - 1)
    if (i >= 0) lastIndex = i
    atCard = i >= 0 && i < cards.length
    selectedId = i >= 0 ? keyOf(entries[i]) : ""
    // The card that took the place of the one shown, or came into an empty list,
    // not by a key of the user's, is a changed card: a, Enter, d d and a click
    // send nothing to it until the user selects it (j/k, a click) or reopens the
    // panel. After the user's own send settled the card shown (ownSettled), only
    // as waitsAfterOwnSend says.
    var own = was !== "" && was === ownSettled
    ownSettled = ""
    if (selectedId !== "" && selectedId !== was && (!own || waitsAfterOwnSend(entries[i]))) changed = true
  }

  // The card that comes next after the user's own accept, reject or answer waits
  // to be selected again only when it moves the robot; any other waits out the
  // 400 ms guard alone. A default for the user to confirm.
  function waitsAfterOwnSend(next) { return next.risk === "robot" }

  // A user's selection (j/k, a click); the entry already selected is shown anew,
  // and the keys are the panel's again.
  function select(i) {
    if (i >= 0 && i < entries.length) { lastIndex = i; atCard = i < cards.length; if (keyOf(entries[i]) === selectedId) show(); selectedId = keyOf(entries[i]); lost = false; typedOff = false }
  }

  onSelectedIdChanged: {
    show()
    chosen = -1
    armed = false
  }

  // A card that changed on the server while shown must be shown again (selected
  // again, or the panel reopened) before a accepts it.
  onCardChanged: {
    if (opened && card && keyOf(card) === shownId && (card.sha256 || "") !== shownSha && !changed) {
      changed = true
      revised()
    }
    if (chosen >= 0 && (!card || card.options[chosen] !== chosenText)) chosen = -1
  }

  readonly property Timer armTimer: Timer { interval: 2000; onTriggered: root.armed = false }
  readonly property Timer earlyTimer: Timer { onTriggered: root.early = false }
  // Ends typedOff 1 s after the reply or ask field's Return, or after the send
  // it started settles (onPosted and onAskSettled restart it). An ask in flight
  // while one is unsure is its retry, which no Return started.
  readonly property Timer typedTimer: Timer { interval: 1000; onTriggered: if (!Store.queues.some(function (q) { return q.sending !== "" || (q.asking !== "" && Store.askUnsure === null) })) root.typedOff = false }
}

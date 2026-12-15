import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import qs.Commons
import qs.Ui

// The open cards of the hq queues on r2d2 and on this machine (pneuma), as
// one list, oldest first, answered from the keyboard.
// One key, a, settles the selected card: a question sends its marked option,
// or with none marked and no answer written its recommended one, as Send answer
// and Enter do; a command, gate or robot command runs, as its Accept button
// does. r or a digit marks an option; marking alone sends nothing.
// Under the cards, RUNS lists the commands running and those ended in the
// last 24 h, with their output; a run takes no keys but j/k, w and Esc.
// Store.qml owns the data (Queue.qml), BarWidget.qml the button to anchor against.
// The look is the web page's bonfire (Tones.qml): embers rise from a warm glow
// behind the cards while the panel is open. t switches to the second look, eva:
// flat black lit in many hues, a hex field in place of the bonfire.
Panel {
  id: root
  moduleName: "pneuma.queue"
  manageIpc: false

  property var anchorItem: null
  // r2d2's queue and pneuma's (Queue.qml), shared with the other monitors' panels.
  readonly property var queues: Store.queues
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  readonly property var cards: Store.cards
  readonly property var runs: Store.runs
  // Open cards, then runs: one list for the view and for j/k.
  readonly property var entries: cards.concat(runs)

  Tones { id: tones; eva: root.hostWidget ? root.hostWidget.eva : false }

  // ------------------------------------------------------------ selection

  property string selectedId: ""
  property int lastIndex: 0
  // Whether the selection is an open card, so a card that becomes a run hands it on.
  property bool atCard: true
  readonly property int sel: indexOfId(selectedId)
  readonly property var entry: sel >= 0 ? entries[sel] : null
  // Told apart by their own fields, not by index, which can lag a poll by a binding.
  readonly property var card: entry !== null && entry.result === undefined ? entry : null
  readonly property var run: entry !== null && entry.result !== undefined ? entry : null
  readonly property bool isQuestion: card !== null && card.kind === "question"
  readonly property bool isRobot: card !== null && card.risk === "robot"
  // A command card's dry-run receipt from queue.sh, {at, none}; null when the card has none.
  readonly property var dry: card !== null && card.dry ? card.dry : null
  // Only a recorded pass counts: until hq sends one, a robot card's plate says NO DRY RUN.
  // A pass has none null, and a real time in strict ISO 8601 form at most 5
  // minutes ahead of this clock.
  readonly property bool dryPassed: dry !== null && dry.none === null && isoTime(dry.at) <= Date.now() + 300000
  // The selected entry's own queue, r2d2's while nothing is selected: it
  // sends, goes stale and opens its web page apart from the other.
  readonly property var queue: queues.filter(function (q) { return q.host === (root.entry ? root.entry.host : "r2d2") })[0] || null
  readonly property bool live: queue !== null && !queue.stale && queue.sending === ""
  readonly property bool pending: queue !== null && queue.sending !== ""
  // Every queue has answered once, fresh or stale.
  readonly property bool heard: queues.length > 0 && queues.every(function (q) { return q.stale || q.loaded })
  readonly property var staleQueues: Store.staleQueues
  // The queues the header has words for: not reached, or never heard from yet.
  readonly property var linkQueues: queues.filter(function (q) { return q.stale || q.lastGoodAt === 0 })

  readonly property bool emptyState: entries.length === 0 && heard
  readonly property bool anyRunning: runs.some(function (r) { return r.status === "approved" })

  // The tab shown: 0 the cards, 1 the sessions (Sessions.qml), 2 the asks
  // (Asks.qml). h/l switch it.
  property int tab: 0
  // Sessions that need the user, on both hosts: the tab's count and the bar's tooltip.
  readonly property int needYou: sessionsView.needYou
  // The queue whose web page w opens: on the sessions tab the selected session's host, on the asks tab pneuma.
  readonly property var webQueue: tab === 1 && sessionsView.session
    ? queues.filter(function (q) { return q.host === sessionsView.session.host })[0] : tab === 2 ? asksView.queue : queue

  property int chosen: -1
  property string chosenText: ""
  property bool armed: false
  property string error: ""
  property string note: ""
  property var drafts: ({})
  // This panel's posts by card: true while in flight, "refused" until the card
  // is sent again or found settled. The other monitors' panels hear the same
  // outcomes, and act on none that is not theirs.
  property var sent: ({})
  property double now: Date.now()
  // The card a send just settled, so its row burns away rather than fades.
  property string burnId: ""
  // The same card for the next reselect only, which tells the user's own send
  // from a poll by it.
  property string ownSettled: ""

  // The card as it was last shown: a accepts only that version, and only from
  // 400 ms after it appeared, so a stray or repeated key cannot accept the card
  // that slides in after a send.
  property string shownId: ""
  property string shownSha: ""
  property double shownAt: 0
  property bool changed: false
  // The keys a reply field lost to a selection change (a poll swapped its card
  // out): the rest of the sentence being typed must not act as panel keys, so
  // the panel takes none but Esc until Esc, a row click or closing the panel
  // clears this. A field elsewhere that gives the keys back on such a change
  // sets it too.
  property bool lost: false
  // The lock's notice, for the tab whose field lost the keys.
  property string lostNote: ""
  onLostChanged: if (lost) lostNote = tab === 1 ? "The session changed." : (tab === 2 ? "The ask" : "The card") + " changed. Read it again."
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
  // The key legend (KeyLegend.qml) over the body, toggled by ?: while it shows,
  // the panel takes no key but ? and Esc, which put it away.
  property bool legend: false
  // The same as tHeld for ?, so a held ? toggles the legend once; until a key
  // comes up, no other character key but h/j/k/l, and no Return, acts either.
  property bool legendHeld: false
  // Set when the legend or a held ? swallows a key: its repeats are swallowed
  // too, until a fresh press.
  property bool swallowed: false
  // Whether the last release was a repeat's: Qt sends one before each repeated
  // press, and the key catcher's signals do not tell a repeat from a press.
  property bool repeating: false

  // Failed runs the user has selected, which lose their dot.
  property var viewed: ({})
  // Ended runs announced while the panel was closed, for the next open.
  property var unheralded: []
  // The opacity of a running row's mark, stepped by a slow timer.
  property real pulse: 1

  function show() {
    var c = entries[indexOfId(selectedId)]
    shownId = selectedId
    shownSha = c ? c.sha256 || "" : ""
    shownAt = Date.now()
    changed = false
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

  function move(step) { select(sel < 0 ? 0 : Math.max(0, Math.min(entries.length - 1, sel + step))) }

  // The list draws from `rows`, kept in step with `entries` by id, so a new card
  // rises in, an accepted one moves down into RUNS, and a settled one leaves
  // through the view's transitions.
  ListModel { id: rows }

  function syncRows() {
    var keys = entries.map(keyOf)
    for (var i = rows.count - 1; i >= 0; i--) if (keys.indexOf(rows.get(i).key) < 0) rows.remove(i)
    for (var j = 0; j < entries.length; j++) {
      var c = entries[j]
      // The live queue sends created: null for gates; a ListModel cannot hold null.
      var row = { key: keys[j], host: c.host, cid: c.id, title: c.title, kind: c.kind, risk: c.risk, created: c.created || "", origin: c.origin || "",
                  section: j < cards.length ? "" : "runs", status: j < cards.length ? "" : c.status,
                  since: c.result ? c.result.at : c.approved || "",
                  rc: c.result && c.result.rc !== null ? String(c.result.rc) : "" }
      var at = -1
      for (var k = j; k < rows.count; k++) if (rows.get(k).key === row.key) { at = k; break }
      if (at < 0) rows.insert(j, row)
      else { if (at !== j) rows.move(at, j, 1); rows.set(j, row) }
    }
  }

  // A poll or a send sets cards and runs one after the other: sync once for both.
  function resync() { syncRows(); reselect(); markViewed() }
  onEntriesChanged: Qt.callLater(resync)
  Component.onCompleted: resync()
  Component.onDestruction: if (opened) Store.viewsOpen -= 1
  onSelectedIdChanged: {
    // Whatever moved the selection while the reply field had the keys (a poll,
    // a click), the field, hidden or on another card, must not keep them, and
    // the panel takes none until the lock is lifted (lost).
    if (replyField.focus) { keyCatcher.forceActiveFocus(); lost = true }
    show()
    markViewed()
    chosen = -1
    armed = false
    error = ""
    replyField.text = drafts[selectedId] || ""
    list.positionViewAtIndex(Math.max(0, indexOfId(selectedId)), ListView.Contain)
    // Each card shows from its top, the robot plate in view.
    flick.contentY = 0
  }
  onOpenedChanged: {
    Store.viewsOpen += opened ? 1 : -1
    // The rate changes only with the first panel to open; each opens on a fresh list.
    if (opened) queues.forEach(function (q) { q.refresh() })
    // Closing the panel lifts the keys' lock.
    lost = false
    typedOff = false
    if (opened) {
      // An open card brings the panel up on the queue tab, else on the tab used last.
      if (cards.length > 0) tab = 0
      if (cards.length === 0) selectedId = ""
      show()
      sessionsView.changed = false
      asksView.changed = false
      asksView.show()
      announce(unheralded.filter(function (r) { return Date.now() - root.stamp(r.result.at) < 60000 }))
      unheralded = []
    } else { armed = false; aHeld = false; tHeld = false; rHeld = false; nHeld = false; enterHeld = false; legend = false; legendHeld = false; swallowed = false; sessionsView.cutArmed = ""; sessionsView.closeReader(); asksView.closeReader(); focusKeys() }
  }
  // A switch gives the keys back to the panel, so a hidden field cannot keep
  // them; back on the queue tab the card waits 400 ms again, and a changed
  // card stays changed; on the asks tab the selected ask waits 400 ms for r r.
  onTabChanged: {
    keyCatcher.forceActiveFocus()
    if (tab === 0) shownAt = Date.now()
    if (tab === 2) asksView.show()
  }
  // The legend hid the card: put away, it waits 400 ms again, as after a switch.
  onLegendChanged: if (!legend) { shownAt = Date.now(); asksView.show() }

  function markViewed() {
    var e = entries[indexOfId(selectedId)]
    if (!e || e.status !== "failed" || viewed[keyOf(e)]) return
    var next = Object.assign({}, viewed)
    next[keyOf(e)] = true
    viewed = next
  }

  function announce(ended) {
    if (ended.length === 0) return
    herald.show(ended.map(function (r) {
      return r.status === "done" ? "Done " + r.id + " on " + r.host : "Failed " + r.id + " on " + r.host + "  ·  " + root.rcText(r.result.rc)
    }).join("     "), ended.some(function (r) { return r.status === "failed" }) ? tones.bloodLight : tones.brightGold)
  }

  // A card that changed on the server while shown must be shown again (selected
  // again, or the panel reopened) before a accepts it.
  onCardChanged: {
    if (opened && card && keyOf(card) === shownId && (card.sha256 || "") !== shownSha && !changed) {
      changed = true
      say("The card changed. Read it again.")
    }
    if (chosen >= 0 && (!card || card.options[chosen] !== chosenText)) chosen = -1
  }

  function say(text) { note = text; noteTimer.restart() }

  Timer { id: noteTimer; interval: 6000; onTriggered: root.note = "" }
  Timer { id: armTimer; interval: 2000; onTriggered: root.armed = false }
  // The reply field gives the keys back before its answer goes, by Return or
  // by Send answer, so the card that comes next is no swap under it; the
  // ask field does the same, and the message field gives them back once its
  // message is posted.
  function handBack() { typedOff = true; typedTimer.restart(); keyCatcher.forceActiveFocus() }
  // The keys to the panel, from a field that must not keep them.
  function focusKeys() { keyCatcher.forceActiveFocus() }
  // Ends typedOff 1 s after the reply or ask field's Return, or after the send
  // it started settles (onPosted and onAskPosted restart it).
  Timer { id: typedTimer; interval: 1000; onTriggered: if (!root.queues.some(function (q) { return q.sending !== "" || q.asking !== "" })) root.typedOff = false }
  // Each second while a queue is unreachable, for the countdown to its next try.
  Timer { interval: root.staleQueues.length > 0 ? 1000 : 30000; running: root.opened; repeat: true; onTriggered: root.now = Date.now() }
  // A selected running command counts its seconds.
  Timer {
    interval: 1000; repeat: true; triggeredOnStart: true
    running: root.opened && root.run !== null && root.run.status === "approved"
    onTriggered: root.now = Date.now()
  }
  // Running rows pulse like a pending button, stepped rather than at the display rate.
  Timer {
    interval: 100; repeat: true
    running: root.opened && root.anyRunning
    onTriggered: root.pulse = 0.45 + 0.2 * (1 + Math.cos(Date.now() / 1100 * Math.PI))
  }

  // A server timestamp (2026-12-10T21:00:05.123456+01:00) in ms.
  function stamp(t) { return Store.stamp(t) }

  // A time in strict ISO 8601 form (2026-12-11T13:05:42Z,
  // 2026-12-10T21:00:05.123456+01:00) in ms; NaN for anything else, an
  // impossible date or hour included, whose fields do not read back the same.
  function isoTime(t) {
    var m = typeof t === "string" && /^(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)(\.\d+)?(Z|([+-])(\d\d):(\d\d))$/.exec(t)
    var ms = m ? stamp(t) : NaN
    if (isNaN(ms)) return NaN
    var offset = m[3] === "Z" ? 0 : (m[4] === "-" ? -1 : 1) * (Number(m[5]) * 60 + Number(m[6])) * 60000
    return new Date(ms + offset).toISOString().slice(0, 19) === m[1] ? ms : NaN
  }

  function clock(t) { return Qt.formatTime(new Date(stamp(t)), "HH:mm") }

  // A time in ms as HH:mm, with its date (12-10 14:05) when it is not from today,
  // and its year (2025-12-10 14:05) when not from this year.
  function dayClock(ms) {
    var day = new Date(ms).toDateString() === new Date(now).toDateString()
    var year = new Date(ms).getFullYear() === new Date(now).getFullYear()
    return (day ? "" : Qt.formatDate(new Date(ms), year ? "MM-dd" : "yyyy-MM-dd") + " ") + Qt.formatTime(new Date(ms), "HH:mm")
  }

  function rcText(rc) { return rc === null ? "did not start" : "rc " + rc }

  function runCaption(status, rc, since) {
    if (status === "approved") return ["running " + age(since)]
    return [status === "failed" && rc === "" ? "did not start" : "rc " + rc, age(since)]
  }

  function runStatus(r) {
    if (r.status === "approved") {
      var s = Math.max(0, Math.floor((now - stamp(r.approved)) / 1000))
      var took = s < 60 ? s + "s" : s < 3600 ? Math.floor(s / 60) + "m " + s % 60 + "s" : Math.floor(s / 3600) + "h " + Math.floor(s % 3600 / 60) + "m"
      return "Running since " + clock(r.approved) + "  ·  " + took
    }
    if (r.result.rc === null) return "FAILED  ·  did not start"
    return r.status.toUpperCase() + "  ·  rc " + r.result.rc + "  ·  " + clock(r.result.at)
  }

  function age(created) {
    if (!created) return ""
    var minutes = Math.max(0, Math.floor((now - stamp(created)) / 60000))
    return minutes < 60 ? minutes + "m" : minutes < 1440 ? Math.floor(minutes / 60) + "h" : Math.floor(minutes / 1440) + "d"
  }

  // A host's link in words: CONNECTING until it is first heard from, then, while
  // it cannot be reached, when it last was and the seconds to the next try.
  function linkPhrase(q) {
    if (q.stale && q.reason === "dashboard too old") return q.host.toUpperCase() + " DASHBOARD TOO OLD"
    var wait = Math.ceil((q.nextTryAt - now) / 1000)
    return q.host.toUpperCase() + (q.lastGoodAt === 0 ? " CONNECTING" : " LAST SEEN " + dayClock(q.lastGoodAt))
      + (!q.stale ? "" : wait > 0 ? " · RETRYING IN " + wait + " S" : " · RETRYING NOW")
  }

  // --------------------------------------------------------------- actions

  function choose(i) {
    if (!isQuestion || !live || i < 0 || i >= card.options.length) return
    chosen = i
    chosenText = card.options[i]
    error = ""
    var item = optionRepeater.itemAt(i)
    if (item) {
      var y = item.mapToItem(column, 0, 0).y
      if (y < flick.contentY) flick.contentY = y
      else if (y + item.height > flick.contentY + flick.height) flick.contentY = y + item.height - flick.height
    }
  }

  function chooseRecommended() {
    if (!isQuestion) return
    var r = queue.recIndex(card)
    if (r < 0) say("No recommended option")
    else choose(r)
  }

  // The option a question's send carries: the marked one, else, with no answer
  // written, the recommended one; -1 for none.
  readonly property int sendIndex: !isQuestion ? -1 : chosen >= 0 ? chosen : replyField.text === "" ? queue.recIndex(card) : -1

  function sendAnswer() {
    var text = replyField.text
    if (sendIndex < 0 && text === "") {
      error = "choose an option or write an answer"
      shake.restart()
      return
    }
    error = ""
    if (replyField.focus) handBack()
    queue.doing = "answer"
    sent[keyOf(card)] = true
    queue.send("answer", card.id, JSON.stringify({ option: sendIndex >= 0 ? card.options[sendIndex] : "", text: text }), "")
  }

  function reject() {
    if (!card || !live) return
    if (isQuestion) { say("Questions are answered, not rejected"); return }
    // accept()'s guards: the card shown 400 ms, and not changed since.
    if (Date.now() - shownAt < 400) return
    if (changed) { say("The card changed. Read it again."); return }
    if (!armed) { armed = true; armTimer.restart(); return }
    armed = false
    queue.doing = "reject"
    sent[keyOf(card)] = true
    queue.send("reject", card.id, "", "")
  }

  function accept() {
    if (!card) return
    // The status line already says why sending is off.
    if (queue.stale) { error = ""; shake.restart(); return }
    if (!live || Date.now() - shownAt < 400) return
    if (changed) { say("The card changed. Read it again."); return }
    if (isQuestion) { sendAnswer(); return }
    error = ""
    queue.doing = "accept"
    queue.runRisk = card.risk
    sent[keyOf(card)] = true
    queue.send("run", card.id, "", shownSha)
  }

  function openLink(link) {
    if (/^https:\/\//.test(link)) Quickshell.execDetached(["xdg-open", link])
  }

  Instantiator {
    model: root.queues
    delegate: Connections {
      required property var modelData
      target: modelData
      function onPosted(ok, id, route, message) {
        if (root.typedOff) typedTimer.restart()
        var host = modelData.host
        var key = root.keyOf({ host: host, id: id })
        if (root.sent[key] !== true) return
        delete root.sent[key]
        if (!ok) {
          root.sent[key] = "refused"
          root.error = (message.indexOf(modelData.host) < 0 ? modelData.host + " " : "") + id + ": " + message
          shake.restart()
          return
        }
        root.error = ""
        root.burnId = key
        root.ownSettled = key
        herald.show(route === "answer" ? "Answer sent to " + host : route === "run" ? "Running " + id + " on " + host + "  ·  " + modelData.runRisk : "Rejected on " + host)
        if (route === "answer") delete root.drafts[key]
        if (route === "run") root.say("Started " + id + " on " + host + "; its output shows under RUNS when it ends")
        if (route === "reject") root.say("Rejected " + id + " on " + host)
      }
      function onSettledElsewhere(id) {
        var key = root.keyOf({ host: modelData.host, id: id })
        if (root.sent[key] !== "refused") return
        delete root.sent[key]
        root.say(id + " was already settled elsewhere on " + modelData.host)
      }
      // A try that starts or is scheduled restarts the countdown from now.
      function onNextTryAtChanged() { root.now = Date.now() }
      function onAnswerFetched(key, ok, reply) { sessionsView.fetched(modelData.host, key, ok, reply) }
      function onMessagePosted(id, ok, message) { sessionsView.posted(id, ok, message) }
      function onAskPosted(again, ok, unsure, message) {
        if (root.typedOff) typedTimer.restart()
        if (!asksView.posting) return
        if (ok) herald.show(again !== "" ? "Asked " + again + " again on pneuma" : "Ask sent to pneuma")
        asksView.posted(again, ok, unsure, message)
      }
      function onAskFetched(id, ok, reply) { asksView.fetched(id, ok, reply) }
      function onRunsEnded(ended) {
        if (root.opened) root.announce(ended)
        else root.unheralded = root.unheralded.concat(ended)
      }
    }
  }

  // ----------------------------------------------------------------- view

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    padding: 0
    borderSpec: Border.flat(tones.border, 1)
    contentWidth: panel.fittedContentWidth(Style.space(760), 0.9 * panel.screenW)
    contentHeight: panel.fittedContentHeight(Style.space(520), 0.7 * panel.screenH)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: replyField.activeFocus || sessionsView.fieldFocus || asksView.fieldFocus || root.lost
      Keys.onReleased: function (event) {
        // Only d straight after d rejects: any other key, or a held d repeating, disarms.
        if (event.text !== "d" || event.isAutoRepeat) root.armed = false
        // The same for i, which arms an interrupt on the sessions tab.
        if (event.text !== "i" || event.isAutoRepeat) sessionsView.cutArmed = ""
        // Only r straight after r asks again: any other key disarms.
        if (event.text !== "r") asksView.armed = ""
        if (event.text === "a" && !event.isAutoRepeat) root.aHeld = false
        if (event.text === "t" && !event.isAutoRepeat) root.tHeld = false
        if (event.text === "r" && !event.isAutoRepeat) root.rHeld = false
        if (event.text === "n" && !event.isAutoRepeat) root.nHeld = false
        // Any real release but Shift's ends a held ?: its Shift can come up first, and then the key's release reads as / or +.
        if (!event.isAutoRepeat && event.key !== Qt.Key_Shift) root.legendHeld = false
        root.repeating = event.isAutoRepeat
        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !event.isAutoRepeat) root.enterHeld = false
      }
      // Esc first puts the key legend away, then closes the tab's reader; with
      // no card open it first puts a selected run away for the bonfire.
      onCloseRequested: {
        if (root.legend) root.legend = false
        else if (root.tab === 1 && sessionsView.reading !== null) sessionsView.closeReader()
        else if (root.tab === 2 && asksView.readingId !== "") asksView.closeReader()
        else if (root.tab === 0 && root.cards.length === 0 && root.selectedId !== "") root.selectedId = ""
        else root.close()
      }
      // h/l (Left/Right) switch tabs; j/k move in the tab shown.
      onMoveRequested: function (dx, dy) {
        if (root.typedOff) { root.lost = true; return }
        if (root.legend) return
        if (dx !== 0) root.tab = Math.max(0, Math.min(2, root.tab + dx))
        else if (root.tab === 1) sessionsView.move(dy)
        else if (root.tab === 2) asksView.move(dy)
        else root.move(dy)
      }
      // On the asks tab Return reads, once per press, and not straight after the field's send.
      onReturnRequested: {
        if (root.tab === 1 && root.typedOff) { root.lost = true; return }
        if (root.legend || root.legendHeld || (root.swallowed && root.repeating)) { root.swallowed = true; return }
        root.swallowed = false
        if (root.tab === 1) sessionsView.read()
        else if (root.tab === 2) { if (!root.enterHeld && !root.typedOff) { root.enterHeld = true; asksView.read() } }
        else if (root.isQuestion && !root.enterHeld) { root.enterHeld = true; root.accept() }
      }
      // While the keys are locked, Esc only lifts the lock.
      Keys.onEscapePressed: function (event) {
        if (root.lost) root.lost = false
        else event.accepted = false
      }
      // Space pages a reader down, unless the keys are locked or just given
      // back from a send; elsewhere it is the catcher's.
      Keys.onSpacePressed: function (event) {
        if (root.lost || root.typedOff || root.legend) event.accepted = false
        else if (root.tab === 1 && sessionsView.reading !== null) sessionsView.turn(1)
        else if (root.tab === 2 && asksView.readingId !== "") asksView.turn(1)
        else event.accepted = false
      }
      onTabRequested: if (!root.legend && root.tab === 0 && root.isQuestion && root.live) replyField.forceActiveFocus()
      // x (and Delete) cancels the selected session's queued message, on the sessions tab only.
      onDeleteRequested: { if (root.typedOff) root.lost = true; else if (root.legend || root.legendHeld || (root.swallowed && root.repeating)) root.swallowed = true; else { root.swallowed = false; if (root.tab === 1) sessionsView.cancel() } }
      onTextKey: function (text, modifiers) {
        if (modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
        if (root.typedOff) { root.lost = true; return }
        if (text === "?") { if (!root.legendHeld) { root.legendHeld = true; root.legend = !root.legend }; return }
        if (root.legend || root.legendHeld || (root.swallowed && root.repeating)) { root.swallowed = true; return }
        root.swallowed = false
        // n, on any tab: the asks tab, its field with the keys.
        if (text === "n") { root.nHeld = true; root.tab = 2; asksView.focusField(); return }
        // The queue's keys act on the queue tab only, the readers' on their tabs; w and t on all.
        if (root.tab === 1 && text !== "w" && text !== "t") { sessionsView.key(text); return }
        if (root.tab === 2 && text !== "w" && text !== "t") {
          if (text !== "r") asksView.key(text)
          else if (!root.rHeld) { root.rHeld = true; asksView.reask() }
          return
        }
        if (text === "a") { if (!root.aHeld) { root.aHeld = true; root.accept() } }
        else if (text >= "1" && text <= "9") root.choose(Number(text) - 1)
        else if (text === "r") root.chooseRecommended()
        else if (text === "d") root.reject()
        else if (text === "w") { root.webQueue.web(); root.close() }
        else if (text === "/" && root.isQuestion && root.live) replyField.forceActiveFocus()
        else if (text === "t") { if (!root.tHeld) { root.tHeld = true; root.hostWidget.toggleTheme() } }
      }

      // ---- smoulder: a warm glow from below and embers drifting up, behind everything
      Rectangle {
        id: hearth
        anchors.fill: parent
        radius: Math.max(0, Style.cornerRadius - 1)
        color: tones.bg
        clip: true

        Shape {
          visible: !tones.eva
          anchors.fill: parent
          ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
              centerX: hearth.width / 2; centerY: hearth.height * 1.32
              centerRadius: hearth.height * 0.95
              focalX: centerX; focalY: centerY
              GradientStop { position: 0; color: tones.alpha(tones.ember, 0.22) }
              GradientStop { position: 0.45; color: tones.alpha(tones.smoulder, 0.85) }
              GradientStop { position: 1; color: tones.alpha(tones.smoulder, 0) }
            }
            PathRectangle { width: hearth.width; height: hearth.height }
          }
        }

        Motes {
          visible: !tones.eva
          anchors.fill: parent
          running: root.opened && !tones.eva
          sources: ["assets/mote-orange.svg"]
          count: 60
          box: Qt.rect(width * 0.04, height - 6, width * 0.92, 6)
          rate: 6
          life: 7000
          lifeVariation: 2500
          size: Style.space(4)
          sizeVariation: Style.space(2)
          endSize: Style.space(1.5)
          speed: Style.space(22)
          speedVariation: Style.space(10)
          spread: 10
          drift: Style.space(5)
          peak: 0.6
        }
      }

      // ---- header: the title, the count, and the herald's place
      Item {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: Style.space(42)

        Row {
          anchors.left: parent.left
          anchors.leftMargin: Style.space(16)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(10)

          Diamond { anchors.verticalCenter: parent.verticalCenter; tint: tones.gold; size: Style.space(7) }
          // Three tabs, the shown one in gold: the queue and its open cards, the
          // sessions and those that need the user (! when a host could not list
          // them), the asks and a dot while one has an answer not read.
          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "QUEUE"
            color: root.tab === 0 ? tones.gold : tones.ash
            font.family: tones.serif
            font.pixelSize: Style.font.subtitle
            font.letterSpacing: 4
            TapHandler { onTapped: root.tab = 0 }
          }
          Kanji { visible: tones.eva && root.tab === 0; anchors.verticalCenter: parent.verticalCenter; text: "待ち行列"; color: tones.live }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: tones.eva ? String(root.cards.length).padStart(2, "0") : root.cards.length
            color: root.cards.length > 0 ? tones.soapstone : tones.ash
            font.family: tones.serif
            font.pixelSize: Style.font.subtitle
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            leftPadding: Style.space(12)
            text: "SESSIONS"
            color: root.tab === 1 ? tones.gold : tones.ash
            font.family: tones.serif
            font.pixelSize: Style.font.subtitle
            font.letterSpacing: 4
            TapHandler { onTapped: root.tab = 1 }
          }
          Kanji { visible: tones.eva && root.tab === 1; anchors.verticalCenter: parent.verticalCenter; text: "セッション"; color: tones.live }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: (tones.eva ? String(root.needYou).padStart(2, "0") : root.needYou)
              + (root.queues.some(function (q) { return q.sessionsError !== "" }) ? " !" : "")
            color: root.needYou > 0 ? tones.soapstone : tones.ash
            font.family: tones.serif
            font.pixelSize: Style.font.subtitle
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            leftPadding: Style.space(12)
            text: "ASKS"
            color: root.tab === 2 ? tones.gold : tones.ash
            font.family: tones.serif
            font.pixelSize: Style.font.subtitle
            font.letterSpacing: 4
            TapHandler { onTapped: root.tab = 2 }
          }
          Kanji { visible: tones.eva && root.tab === 2; anchors.verticalCenter: parent.verticalCenter; text: "問い"; color: tones.live }
          Text {
            visible: asksView.anyUnread
            anchors.verticalCenter: parent.verticalCenter
            text: "●"
            color: tones.gold
            font.pixelSize: Style.font.caption - 3
          }
          Text {
            visible: text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.linkQueues.map(function (q) { return "·  " + root.linkPhrase(q) }).join("  ")
            color: tones.bloodLight
            font.family: tones.serif
            font.pixelSize: Style.font.caption
            font.letterSpacing: 2
          }
          // While the keys are locked: in the header, on any tab and over any list.
          Text {
            visible: root.lost
            anchors.verticalCenter: parent.verticalCenter
            leftPadding: Style.space(12)
            text: root.lostNote
            color: tones.bloodLight
            font.family: tones.serif
            font.pixelSize: Style.font.caption
            font.letterSpacing: 2
          }
        }

        // A short gold caption after a send, the web page's herald: it takes
        // no clicks and nothing waits for it.
        Item {
          id: herald
          anchors.centerIn: parent
          width: parent.width * 0.5
          height: parent.height
          opacity: 0
          visible: opacity > 0
          property string text: ""
          property color tint: tones.brightGold
          property real spread: 2

          function show(words, tone = tones.brightGold) { text = words; tint = tone; heraldRun.restart() }

          Rectangle {
            anchors.centerIn: parent
            width: parent.width
            height: parent.height * 0.7
            gradient: Gradient {
              orientation: Gradient.Horizontal
              GradientStop { position: 0; color: "transparent" }
              GradientStop { position: 0.5; color: tones.alpha(herald.tint, 0.14) }
              GradientStop { position: 1; color: "transparent" }
            }
          }
          Text {
            anchors.centerIn: parent
            text: herald.text
            textFormat: Text.PlainText
            color: herald.tint
            font.family: tones.serif
            font.pixelSize: Style.font.title
            font.letterSpacing: herald.spread
            font.capitalization: Font.AllUppercase
          }

          ParallelAnimation {
            id: heraldRun
            NumberAnimation { target: herald; property: "spread"; from: 2; to: 7; duration: 1500; easing.type: Easing.OutCubic }
            SequentialAnimation {
              NumberAnimation { target: herald; property: "opacity"; from: 0; to: 1; duration: 200 }
              PauseAnimation { duration: 850 }
              NumberAnimation { target: herald; property: "opacity"; to: 0; duration: 450 }
            }
          }
        }

        Rectangle {
          anchors.bottom: parent.bottom
          width: parent.width
          height: 1
          gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.5; color: tones.border }
            GradientStop { position: 1; color: "transparent" }
          }
        }
        // The queue's mix at a glance, eva only: a tick per waiting card, in list
        // order, in its kind's colour.
        Row {
          anchors.bottom: parent.bottom
          anchors.right: parent.right
          anchors.rightMargin: Style.space(16)
          spacing: 2
          Repeater {
            model: tones.eva && root.opened ? root.cards : 0
            Rectangle { required property var modelData; width: 3; height: 3; color: tones.kind(modelData) }
          }
        }
      }

      Item {
        id: body
        anchors.top: header.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        Row {
          visible: root.tab === 0 && !root.emptyState
          anchors.fill: parent
          spacing: 0

          // ---- list
          Item {
            id: listPane
            // Each pane is cached as a texture, so the embers moving behind do not
            // redraw it every frame, and a pulsing row redraws the list alone.
            layer.enabled: true
            width: Math.round(parent.width * 0.31)
            height: parent.height

            Column {
              x: Style.space(12)
              y: Style.space(12)
              spacing: Style.space(6)
              Repeater {
                model: !root.heard && root.entries.length === 0 ? 3 : 0
                Rectangle {
                  width: listPane.width - Style.space(20)
                  height: Style.space(50)
                  radius: tones.radius
                  color: tones.alpha(tones.surface, 0.8)
                  border.width: 1
                  border.color: tones.alpha(tones.border, 0.35)
                }
              }
            }

            ListView {
              id: list
              anchors.fill: parent
              anchors.margins: Style.space(10)
              anchors.leftMargin: Style.space(12)
              clip: true
              model: rows
              spacing: Style.space(6)
              boundsBehavior: Flickable.StopAtBounds
              QQC.ScrollBar.vertical: Scroll { ink: tones }

              section.property: "section"
              section.delegate: Item {
                required property string section
                width: list.width - Style.space(10)
                height: section === "" ? 0 : Style.space(34)
                Text {
                  visible: parent.section !== ""
                  anchors.left: parent.left
                  anchors.bottom: parent.bottom
                  anchors.bottomMargin: Style.space(8)
                  text: "RUNS"
                  color: tones.ash
                  font.family: tones.serif
                  font.pixelSize: Style.font.caption
                  font.letterSpacing: 4
                  Kanji { anchors.left: parent.right; anchors.leftMargin: Style.space(4); anchors.baseline: parent.baseline; text: "実行"; color: tones.ash }
                }
              }

              add: Transition {
                NumberAnimation { property: "rise"; from: 0; to: 1; duration: 360; easing.type: Easing.OutCubic }
                NumberAnimation { property: "shown"; from: 0; to: 1; duration: 360 }
              }
              // A settled card burns on top while its neighbours wait, then they close the gap.
              remove: Transition {
                PropertyAction { property: "z"; value: 1 }
                NumberAnimation { property: "burn"; from: 0; to: 1; duration: 460; easing.type: Easing.InQuad }
              }
              displaced: Transition {
                SequentialAnimation {
                  PauseAnimation { duration: 200 }
                  NumberAnimation { property: "y"; duration: 300; easing.type: Easing.OutCubic }
                }
                NumberAnimation { properties: "rise,shown"; to: 1; duration: 360 }
              }
              move: Transition {
                NumberAnimation { property: "y"; duration: 300; easing.type: Easing.OutCubic }
                NumberAnimation { properties: "rise,shown"; to: 1; duration: 360 }
              }

              delegate: Item {
                id: row
                required property string key
                required property string host
                required property string cid
                required property string title
                required property string kind
                required property string risk
                required property string created
                required property string origin
                required property string section
                required property string status
                required property string since
                required property string rc
                readonly property bool selected: key === root.selectedId
                readonly property bool isRun: section !== ""
                readonly property color edge: status === "approved" ? tones.live
                  : status === "done" ? tones.alpha(tones.ok, 0.45)
                  : status === "failed" ? tones.bloodLight
                  : tones.kind({ kind: kind, risk: risk })
                readonly property real mark: status === "approved" ? root.pulse : 1
                property real rise: 1
                property real shown: 1
                property real burn: 0

                width: list.width - Style.space(10)
                height: Style.space(50)
                // A row of a host that cannot be reached is its last-seen state: dimmed.
                opacity: shown * (1 - burn) * (root.staleQueues.some(function (q) { return q.host === row.host }) ? 0.6 : 1)
                transform: [
                  Translate { y: (1 - row.rise) * Style.space(12) },
                  Scale { origin.y: row.height / 2; yScale: 1 - 0.75 * row.burn }
                ]

                RectangularShadow {
                  anchors.fill: plate
                  visible: row.selected
                  radius: tones.radius
                  blur: Style.space(12)
                  color: tones.alpha(tones.focus, 0.32)
                }

                Rectangle {
                  id: plate
                  anchors.fill: parent
                  radius: tones.radius
                  color: row.selected || rowHover.hovered ? tones.raised : tones.surface
                  border.width: 1
                  border.color: row.selected ? tones.focus : tones.alpha(tones.border, 0.6)

                  Rectangle {
                    x: 1; y: 1
                    width: tones.eva ? 6 : 3
                    height: parent.height - 2
                    color: row.edge
                    opacity: row.mark
                  }

                  // A failed run the user has not selected yet.
                  Text {
                    id: dot
                    visible: row.status === "failed" && !row.selected && !root.viewed[row.key]
                    anchors.right: parent.right
                    anchors.rightMargin: Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    text: "●"
                    color: tones.bloodLight
                    font.pixelSize: Style.font.caption
                  }

                  Column {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Style.space(13)
                    anchors.rightMargin: dot.visible ? Style.space(22) : Style.space(8)
                    spacing: Style.space(3)

                    Text {
                      width: parent.width
                      text: row.title
                      textFormat: Text.PlainText
                      elide: Text.ElideRight
                      color: row.selected ? tones.text : row.isRun ? tones.muted : tones.alpha(tones.text, 0.88)
                      font.family: tones.serif
                      font.pixelSize: Style.font.title
                    }
                    Row {
                      width: parent.width
                      spacing: Style.space(6)
                      Diamond {
                        visible: row.status !== "done"
                        anchors.verticalCenter: parent.verticalCenter
                        tint: row.edge
                        size: Style.space(5)
                        opacity: row.mark
                      }
                      Text {
                        visible: row.status === "done"
                        anchors.verticalCenter: parent.verticalCenter
                        text: "✓"
                        color: tones.alpha(tones.ok, 0.7)
                        font.pixelSize: Style.font.caption
                      }
                      Pill {
                        id: hostPill
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.host
                        tint: row.host === "pneuma" ? tones.local : tones.muted
                        ink: tones
                      }
                      Text {
                        width: parent.width - Style.space(17) - hostPill.width
                        anchors.verticalCenter: parent.verticalCenter
                        text: [row.cid].concat(row.isRun ? root.runCaption(row.status, row.rc, row.since)
                          : [root.age(row.created), row.origin]).filter(Boolean).join("  ·  ")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: tones.ash
                        font.family: tones.mono
                        font.pixelSize: Style.font.caption
                      }
                    }
                  }

                  // The ember flash of a card that a send just settled.
                  Rectangle {
                    anchors.fill: parent
                    radius: tones.radius
                    visible: row.key === root.burnId && row.burn > 0
                    opacity: row.burn < 0.3 ? row.burn / 0.3 : (1 - row.burn) / 0.7
                    gradient: Gradient {
                      orientation: Gradient.Horizontal
                      GradientStop { position: 0; color: tones.soapstone }
                      GradientStop { position: 0.45; color: tones.alpha(tones.ember, 0.8) }
                      GradientStop { position: 1; color: tones.alpha(tones.blood, 0.2) }
                    }
                  }
                }

                HoverHandler { id: rowHover }
                TapHandler { onTapped: root.select(root.indexOfId(row.key)) }
              }
            }
          }

          Rectangle {
            width: 1
            height: parent.height
            gradient: Gradient {
              GradientStop { position: 0; color: tones.alpha(tones.border, 0.2) }
              GradientStop { position: 0.5; color: tones.border }
              GradientStop { position: 1; color: tones.alpha(tones.border, 0.2) }
            }
          }

          // ---- detail
          Item {
            id: detail
            layer.enabled: true
            width: parent.width - listPane.width - 1
            height: parent.height

            Flickable {
              id: flick
              visible: root.entry !== null
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.bottom: footer.top
              anchors.leftMargin: Style.space(18)
              anchors.topMargin: Style.space(14)
              anchors.bottomMargin: Style.space(8)
              clip: true
              contentHeight: column.implicitHeight
              boundsBehavior: Flickable.StopAtBounds
              QQC.ScrollBar.vertical: Scroll { ink: tones }

              Column {
                id: column
                width: flick.width - Style.space(18)
                spacing: Style.space(10)

                Row {
                  spacing: Style.space(8)
                  Diamond { anchors.verticalCenter: parent.verticalCenter; tint: tones.kind(root.entry); size: Style.space(6) }
                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.entry ? root.entry.id : ""
                    textFormat: Text.PlainText
                    color: tones.ash
                    font.family: tones.mono
                    font.pixelSize: Style.font.caption
                  }
                  Pill {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.entry ? root.entry.host : ""
                    tint: root.entry && root.entry.host === "pneuma" ? tones.local : tones.muted
                    ink: tones
                  }
                  Pill {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.entry ? (root.entry.risk || root.entry.kind) : ""
                    tint: tones.kind(root.entry)
                    ink: tones
                  }
                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.entry ? [root.age(root.entry.created), root.entry.origin].filter(Boolean).join("  ·  ") : ""
                    textFormat: Text.PlainText
                    color: tones.ash
                    font.family: tones.mono
                    font.pixelSize: Style.font.caption
                  }
                }

                // At most 3 lines, so the robot plate under it is always in view
                // without scrolling.
                Text {
                  width: parent.width
                  text: root.entry ? root.entry.title : ""
                  textFormat: Text.PlainText
                  wrapMode: Text.Wrap
                  maximumLineCount: 3
                  elide: Text.ElideRight
                  color: tones.text
                  font.family: tones.serif
                  font.pixelSize: Style.font.heading + 3
                }

                Rectangle {
                  visible: root.isRobot
                  width: parent.width
                  height: robotText.implicitHeight + Style.space(16)
                  radius: tones.radius
                  color: tones.eva ? tones.blood : tones.alpha(tones.blood, 0.22)
                  border.width: 1
                  border.color: tones.eva ? tones.blood : tones.bloodLight
                  // Hazard bands above and below: the only stripes on screen.
                  Image { visible: tones.eva; anchors.bottom: parent.top; width: parent.width; height: 6; source: "assets/eva-stripes.svg"; fillMode: Image.Tile }
                  Image { visible: tones.eva; anchors.top: parent.bottom; width: parent.width; height: 6; source: "assets/eva-stripes.svg"; fillMode: Image.Tile }
                  Row {
                    anchors.centerIn: parent
                    spacing: Style.space(8)
                    Text { visible: tones.eva; text: "WARNING"; color: robotText.color; font: robotText.font }
                    Kanji { anchors.verticalCenter: parent.verticalCenter; text: "警告"; color: robotText.color }
                    Text { visible: tones.eva; text: "·"; color: robotText.color; font: robotText.font }
                    Text {
                      id: robotText
                      text: "ACCEPTING THIS MOVES THE ROBOT"
                      color: tones.eva ? tones.bg : tones.bloodLight
                      font.family: tones.serif
                      font.pixelSize: Style.font.body
                      font.letterSpacing: 2
                    }
                    Text { visible: !root.dryPassed; text: "·"; color: robotText.color; font: robotText.font }
                    Text { visible: !root.dryPassed; text: "NO DRY RUN"; color: robotText.color; font: robotText.font }
                  }
                }

                Pill {
                  visible: text !== ""
                  text: root.dryPassed ? "DRY PASS " + root.dayClock(root.stamp(root.dry.at)) : ""
                  tint: tones.ok
                  ink: tones
                }
                // No dry run: red on a robot card, right under its warning.
                Text {
                  visible: text !== ""
                  width: parent.width
                  text: root.dry && root.dry.none ? "NO DRY RUN: " + root.dry.none : ""
                  textFormat: Text.PlainText
                  wrapMode: Text.Wrap
                  color: root.isRobot ? tones.bloodLight : tones.soapstone
                  font.family: tones.serif
                  font.pixelSize: Style.font.body
                }

                TextEdit {
                  visible: text !== ""
                  width: parent.width
                  readOnly: true
                  selectByMouse: true
                  textFormat: TextEdit.PlainText
                  wrapMode: TextEdit.Wrap
                  text: root.card ? (root.isQuestion ? root.card.body : root.card.why) : ""
                  color: tones.alpha(tones.text, 0.9)
                  selectionColor: tones.alpha(tones.gold, 0.35)
                  font.family: tones.serif
                  font.pixelSize: Style.font.title
                }

                Repeater {
                  model: root.card ? root.card.links : []
                  Text {
                    required property string modelData
                    width: column.width
                    text: modelData
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAnywhere
                    color: /^https:\/\//.test(modelData) ? tones.gold : tones.muted
                    font.family: tones.mono
                    font.pixelSize: Style.font.bodySmall
                    font.underline: /^https:\/\//.test(modelData)
                    TapHandler { onTapped: root.openLink(modelData) }
                  }
                }

                Repeater {
                  id: optionRepeater
                  model: root.isQuestion ? root.card.options : []

                  Rectangle {
                    required property string modelData
                    required property int index
                    readonly property bool picked: index === root.chosen
                    width: column.width
                    height: optionRow.implicitHeight + Style.space(16)
                    radius: tones.radius
                    color: picked || optionHover.hovered ? tones.raised : tones.surface
                    border.width: 1
                    border.color: picked ? tones.alpha(tones.ok, 0.75) : tones.alpha(tones.border, 0.6)

                    Rectangle {
                      anchors.fill: parent
                      anchors.margins: 1
                      visible: parent.picked
                      gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: tones.alpha(tones.ok, 0.24) }
                        GradientStop { position: 0.75; color: tones.alpha(tones.ok, 0) }
                      }
                    }
                    Rectangle {
                      x: 1; y: 1
                      width: tones.eva ? 6 : 3
                      height: parent.height - 2
                      visible: parent.picked
                      color: tones.ok
                    }

                    Row {
                      id: optionRow
                      anchors.left: parent.left
                      anchors.right: parent.right
                      anchors.verticalCenter: parent.verticalCenter
                      anchors.leftMargin: Style.space(14)
                      anchors.rightMargin: Style.space(10)
                      spacing: Style.space(10)

                      Text {
                        id: optionNumber
                        width: Style.space(12)
                        text: index + 1
                        color: parent.parent.picked ? tones.brightGold : tones.muted
                        font.family: tones.serif
                        font.pixelSize: Style.font.title
                      }
                      Text {
                        width: parent.width - optionNumber.width - (tag.visible ? tag.width + parent.spacing : 0) - parent.spacing
                        text: modelData
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        color: tones.text
                        font.family: tones.serif
                        font.pixelSize: Style.font.title
                      }
                      Pill {
                        id: tag
                        visible: index === root.queue.recIndex(root.card)
                        text: "recommended"
                        tint: tones.soapstone
                        ink: tones
                      }
                    }

                    HoverHandler { id: optionHover }
                    TapHandler { onTapped: root.choose(index) }
                  }
                }

                Text {
                  visible: root.entry !== null && !root.isQuestion
                  text: "Runs in"
                  color: tones.ash
                  font.family: tones.serif
                  font.pixelSize: Style.font.caption
                  font.letterSpacing: 2
                  font.capitalization: Font.AllUppercase
                }
                Text {
                  visible: root.entry !== null && !root.isQuestion
                  width: parent.width
                  text: root.entry ? root.entry.cwd : ""
                  textFormat: Text.PlainText
                  wrapMode: Text.WrapAnywhere
                  color: tones.text
                  font.family: tones.mono
                  font.pixelSize: Style.font.body
                }
                Rectangle {
                  visible: root.entry !== null && !root.isQuestion
                  width: parent.width
                  height: Math.min(commandText.implicitHeight + Style.space(16), Style.space(180))
                  radius: tones.radius
                  color: tones.alpha("#000000", 0.45)
                  border.width: 1
                  border.color: tones.alpha(tones.border, 0.8)

                  Flickable {
                    id: commandFlick
                    anchors.fill: parent
                    anchors.margins: Style.space(8)
                    clip: true
                    contentHeight: commandText.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    QQC.ScrollBar.vertical: Scroll { ink: tones }

                    TextEdit {
                      id: commandText
                      width: commandFlick.width - Style.space(10)
                      readOnly: true
                      selectByMouse: true
                      textFormat: TextEdit.PlainText
                      wrapMode: TextEdit.WrapAnywhere
                      text: root.entry ? root.entry.command : ""
                      color: tones.text
                      selectionColor: tones.alpha(tones.gold, 0.35)
                      font.family: tones.mono
                      font.pixelSize: Style.font.body
                    }
                  }
                }
                Text {
                  visible: root.card !== null && !root.isQuestion
                  text: "sha256 " + (root.card ? root.card.sha256.slice(0, 12) : "")
                  color: tones.ash
                  font.family: tones.mono
                  font.pixelSize: Style.font.caption
                }

                // ---- a run: its status, then its output, scrolled to the end
                Text {
                  visible: root.run !== null
                  width: parent.width
                  text: root.run ? root.runStatus(root.run) : ""
                  textFormat: Text.PlainText
                  wrapMode: Text.Wrap
                  color: !root.run ? tones.ash : root.run.status === "approved" ? (tones.eva ? tones.live : tones.soapstone)
                    : root.run.status === "done" ? tones.ok : tones.bloodLight
                  font.family: tones.serif
                  font.pixelSize: Style.font.body
                  font.letterSpacing: 2
                }
                Text {
                  visible: root.run !== null && root.run.result !== null && root.run.result.cut
                  text: "earlier output cut"
                  color: tones.ash
                  font.family: tones.mono
                  font.pixelSize: Style.font.caption
                }
                Rectangle {
                  visible: root.run !== null && root.run.result !== null
                  width: parent.width
                  height: Math.max(Style.space(120), Math.min(outText.implicitHeight + Style.space(16), flick.height - y))
                  radius: tones.radius
                  color: tones.alpha("#000000", 0.45)
                  border.width: 1
                  border.color: tones.alpha(root.run && root.run.status === "failed" ? tones.bloodLight : tones.border, 0.8)

                  Flickable {
                    id: outFlick
                    anchors.fill: parent
                    anchors.margins: Style.space(8)
                    clip: true
                    contentHeight: outText.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    QQC.ScrollBar.vertical: Scroll { ink: tones }
                    function toEnd() { contentY = Math.max(0, contentHeight - height) }
                    onContentHeightChanged: toEnd()

                    TextEdit {
                      id: outText
                      width: outFlick.width - Style.space(10)
                      readOnly: true
                      selectByMouse: true
                      textFormat: TextEdit.PlainText
                      wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                      text: root.run && root.run.result ? root.run.result.output || "(no output)" : ""
                      color: root.run && root.run.result && root.run.result.output ? tones.text : tones.ash
                      selectionColor: tones.alpha(tones.gold, 0.35)
                      font.family: tones.mono
                      font.pixelSize: Style.font.bodySmall
                      onTextChanged: Qt.callLater(outFlick.toEnd)
                    }
                  }
                }
              }
            }

            // ---- footer
            Column {
              id: footer
              visible: root.entry !== null
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.bottom: parent.bottom
              anchors.leftMargin: Style.space(18)
              anchors.rightMargin: Style.space(18)
              anchors.bottomMargin: Style.space(14)
              spacing: Style.space(8)

              TextField {
                id: replyField
                visible: root.isQuestion
                width: parent.width
                enabled: root.live
                placeholderText: "Your answer (optional)"
                font.family: tones.serif
                font.pixelSize: Style.font.title
                color: tones.text
                placeholderTextColor: tones.ash
                selectionColor: tones.alpha(tones.gold, 0.35)
                selectedTextColor: tones.text
                background: Rectangle {
                  radius: tones.radius
                  color: tones.alpha("#000000", 0.4)
                  border.width: 1
                  border.color: replyField.activeFocus ? tones.focus : tones.alpha(tones.border, 0.9)
                }
                onTextChanged: root.drafts[root.selectedId] = text
                // Return sends only from the field shown on a question, never on a
                // command card. It gives the keys back to the panel first, where its
                // release ends enterHeld, so the card that comes next is no swap
                // under the field; a held Return is told by isAutoRepeat.
                Keys.onPressed: function (event) {
                  if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return
                  event.accepted = true
                  if (event.isAutoRepeat || !root.isQuestion || !visible) return
                  root.enterHeld = true
                  root.handBack()
                  root.accept()
                }
                Keys.onEscapePressed: keyCatcher.forceActiveFocus()
              }

              Text {
                id: status
                visible: text !== ""
                width: parent.width
                wrapMode: Text.Wrap
                text: root.error !== "" ? root.error
                  : root.queue && root.queue.stale ? "Can't reach the queue on " + root.queue.host + " (" + root.queue.reason + "); sending is off until it reconnects"
                  : root.note
                textFormat: Text.PlainText
                color: root.error !== "" ? tones.bloodLight : root.queue && root.queue.stale ? tones.soapstone : tones.muted
                font.family: tones.serif
                font.pixelSize: Style.font.body
                transform: Translate { id: shakeShift }

                // A refusal shakes the line it is written on.
                SequentialAnimation {
                  id: shake
                  NumberAnimation { target: shakeShift; property: "x"; to: 5; duration: 50 }
                  NumberAnimation { target: shakeShift; property: "x"; to: -5; duration: 70 }
                  NumberAnimation { target: shakeShift; property: "x"; to: 5; duration: 70 }
                  NumberAnimation { target: shakeShift; property: "x"; to: -5; duration: 60 }
                  NumberAnimation { target: shakeShift; property: "x"; to: 0; duration: 50 }
                }
              }

              Row {
                spacing: Style.space(8)
                EmberButton {
                  visible: root.card !== null && !root.isQuestion
                  enabled: root.live || root.pending
                  pending: root.pending && root.queue.doing === "accept"
                  text: pending ? "Sending..." : root.isRobot ? "Accept (moves the robot)" : "Accept"
                  tone: tones.kind(root.card)
                  strong: true
                  ink: tones
                  onClicked: root.accept()
                }
                EmberButton {
                  visible: root.isQuestion
                  enabled: root.live || root.pending
                  pending: root.pending && root.queue.doing === "answer"
                  text: pending ? "Sending..." : root.sendIndex >= 0 ? "Send answer (" + (root.sendIndex + 1) + ")" : "Send answer"
                  tone: tones.gold
                  strong: true
                  ink: tones
                  onClicked: root.accept()
                }
                EmberButton {
                  visible: root.card !== null && !root.isQuestion
                  enabled: root.live || root.pending
                  pending: root.pending && root.queue.doing === "reject"
                  text: pending ? "Sending..." : root.armed ? "Click again to reject" : "Reject"
                  tone: tones.bloodLight
                  strong: root.armed
                  ink: tones
                  onClicked: root.reject()
                }
                EmberButton {
                  text: "Web"
                  tone: tones.muted
                  ink: tones
                  onClicked: { root.queue.web(); root.close() }
                }
              }

              Text {
                width: parent.width
                wrapMode: Text.Wrap
                text: root.run !== null ? "w web  ·  j/k move  ·  Esc " + (root.cards.length === 0 ? "back" : "close") + "  ·  ? keys"
                  : root.isQuestion ? "a or Enter send  ·  1-9 or r mark  ·  / write  ·  w web  ·  Esc close  ·  ? keys"
                  : root.isRobot ? "a accept (moves the robot, runs on " + root.card.host + ")  ·  d d reject  ·  w web  ·  Esc close  ·  ? keys"
                  : root.card ? "a accept (runs it now on " + root.card.host + ")  ·  d d reject  ·  w web  ·  Esc close  ·  ? keys" : ""
                color: tones.ash
                font.family: tones.mono
                font.pixelSize: Style.font.caption
              }
            }
          }
        }

        // ---- no card open, or unreachable: the bonfire, lit while the queue rests;
        // over the whole body, or beside the runs while none is selected
        Column {
          id: rest
          visible: root.tab === 0 && root.entry === null && root.cards.length === 0 && root.heard
          x: root.emptyState ? (parent.width - width) / 2 : detail.x + (detail.width - width) / 2
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(12)

          Bonfire {
            visible: !tones.eva
            anchors.horizontalCenter: parent.horizontalCenter
            implicitHeight: Math.min(Style.space(380), body.height - Style.space(110))
            lit: root.staleQueues.length === 0
            running: root.opened && rest.visible && !tones.eva
          }
          HexField {
            visible: tones.eva
            anchors.horizontalCenter: parent.horizontalCenter
            implicitHeight: Math.min(Style.space(380), body.height - Style.space(110))
            lit: root.staleQueues.length === 0
            running: root.opened && rest.visible && tones.eva
          }
          Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Style.space(10)
            Text {
              text: root.staleQueues.length > 0 ? "CAN'T REACH THE QUEUE" : tones.eva ? "STANDBY" : "NOTHING TO DECIDE"
              color: root.staleQueues.length > 0 ? tones.bloodLight : tones.ok
              font.family: tones.serif
              font.pixelSize: Style.font.heading + 2
              font.letterSpacing: 6
            }
            Kanji { visible: tones.eva && root.staleQueues.length === 0; anchors.verticalCenter: parent.verticalCenter; text: "待機"; color: tones.ok }
          }
          Text {
            visible: root.staleQueues.length > 0
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.staleQueues.map(function (q) { return root.linkPhrase(q) }).join("     ")
            color: tones.bloodLight
            font.family: tones.serif
            font.pixelSize: Style.font.caption
            font.letterSpacing: 2
          }
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.staleQueues.map(function (q) { return q.host + ": " + q.reason + "  ·  " }).join("") + (root.runs.length > 0 ? "j/k runs  ·  " : "") + "w web page  ·  t theme  ·  Esc close  ·  ? keys"
            textFormat: Text.PlainText
            color: tones.ash
            font.family: tones.mono
            font.pixelSize: Style.font.caption
          }
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "n writes an ask for pneuma: a task or a question"
            color: tones.muted
            font.family: tones.serif
            font.pixelSize: Style.font.body
          }
        }

        Sessions {
          id: sessionsView
          visible: root.tab === 1
          anchors.fill: parent
          panel: root
          ink: tones
        }

        Asks {
          id: asksView
          visible: root.tab === 2
          anchors.fill: parent
          panel: root
          ink: tones
        }

        KeyLegend {
          visible: root.legend
          anchors.fill: parent
          tab: root.tab
          ink: tones
        }
      }
    }
  }

  // A Japanese gloss beside a label, shown in the eva look only.
  component Kanji: Text {
    visible: tones.eva
    font.family: "Noto Serif CJK JP"
    font.pixelSize: Style.font.caption
    font.weight: Font.Bold
  }

  // A small rotated square, the page's marker before an id.
  component Diamond: Rectangle {
    property real size: 6
    property color tint: "#c9a55a"
    width: size
    height: size
    rotation: tones.eva ? 0 : 45
    color: tint
    antialiasing: true
  }
}

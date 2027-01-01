pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../panels/clock" as Clock
import "LockModel.js" as LockModel

Item {
  id: root

  property string backgroundPath: ""
  property string videoPosterPath: ""
  property int backgroundVersion: 0
  property string backgroundVersionPrefix: "v"
  property size wallpaperDecodeSize: Qt.size(0, 0)
  property bool fingerprintConfigured: false
  property bool fingerprintUnavailable: false
  // The reader has a finger and is matching it.
  property bool fingerprintScanning: false
  // The reader has just rejected a finger.
  property bool fingerprintRejected: false
  // Goes up by one with each rejected finger.
  property int fingerprintRejectCount: 0
  // Face Unlock is set up, and what FaceLook has to say.
  property bool faceConfigured: false
  property string faceMode: "waiting"
  property string faceMessage: ""
  property bool faceWrong: false
  property bool authenticatingPassword: false
  property string failureMessage: ""
  property int failedAttempts: 0
  property bool inputEnabled: true
  property bool loadBackground: true
  property string passwordText: ""
  property bool syncingPasswordText: false
  property bool viewReady: false

  // The `lock` section of shell.json, through LockModel.settings().
  property var settings: LockModel.settings(null)
  property string timeFormat: "HH:mm"
  // Everything stands on the screen being used; the others show the time.
  property bool main: true
  // The displays are on, so somebody may be looking.
  property bool awake: true
  // How much of the lock covers the desktop, 1 being all of it, and how far
  // its own parts have come in where the desktop can't be seen beneath it.
  property real cover: 1
  property real partsShown: 1
  // Whether the lock holds and what isn't needed to unlock may be loaded.
  property bool extrasWanted: false
  property var media: null
  property var keyboard: null
  // Caps Lock as the last letter told it, sooner than asking for it.
  property var typedCaps: null
  readonly property bool capsLock: typedCaps !== null ? typedCaps : !!keyboard && keyboard.capsLock
  property bool hintShown: false
  // What Tab has reached: "" is the password, "hint" the line under it, and
  // the rest are LockExtras'. Letters go to the password wherever it is.
  property string spot: ""
  readonly property var extras: extrasLoader.item
  readonly property var spots: (settings.hint !== "" ? ["hint"] : []).concat(extras ? extras.spots : [])
  onSpotsChanged: if (spot !== "" && spots.indexOf(spot) === -1) spot = ""

  readonly property string placeholderText: Commons.I18n.t("lock.enterPassword")
  readonly property int fieldWidth: 400
  readonly property int fieldHeight: 60

  // The picture, the name and the password stand together as one thing, a
  // little below the middle, and the time keeps to itself above them.
  readonly property real pictureSize: Math.round(Math.max(56, Math.min(190, height * 0.175, width * 0.28)))
  readonly property real gap: Math.round(Math.max(12, Math.min(24, height * 0.022)))
  readonly property real personHeight: userLoader.item ? (userLoader.item as Item).height + gap * 1.25 : 0
  readonly property real groupTop: height * (settings.picture ? 0.57 : 0.6) - (personHeight + fieldHeight) / 2
  readonly property int outlineThickness: 2
  readonly property int fieldFontSize: Math.round(Style.font.heading * 1.125)
  readonly property int passwordDotFontSize: Math.round(Style.font.heading * 1.33)
  readonly property int passwordDotLetterSpacing: Math.round(Style.font.heading * 0.19)
  // Space to keep clear on each side of the field for the fingerprint icon
  // (icon width plus a gap) so the centered dots never run under it.
  readonly property real fingerprintReserve: fingerprintConfigured ? Math.round(fingerprintIcon.implicitWidth + 12) : 0
  readonly property real faceReserve: faceConfigured ? Math.round(faceSymbol.width + 14) : 0
  readonly property real capsReserve: capsLock ? Math.round(capsIcon.implicitWidth + 12) : 0
  // Shrink the dots to fit once the password outgrows the field, so every
  // keystroke stays visible — otherwise long passwords clip with no feedback.
  readonly property real passwordDotScale: dotMetrics.advanceWidth > 0
    ? Math.min(1, (passwordInput.width - 4) / dotMetrics.advanceWidth)
    : 1
  readonly property bool showPasswordCursor: inputEnabled && !authenticatingPassword && failureMessage.length === 0
  // Either way of unlocking is being checked: the field says so in place of
  // its prompt, so a touch of the reader reads as taken, like a typed password.
  readonly property bool checking: authenticatingPassword || fingerprintScanning
  readonly property bool errorState: failureMessage.length > 0
  readonly property var inputBorderSpec: errorState
    ? Border.surfaceSpec("lock", "border-error", Commons.Color.lock.borderError, root.outlineThickness, "border-alpha")
    : Border.surfaceSpec("lock", "border-active", Commons.Color.lock.borderActive, root.outlineThickness, "border-alpha")

  // A video wallpaper shows its still poster: nothing plays behind the lock.
  readonly property bool video: Util.isVideoPath(root.backgroundPath)

  // With nobody using it the lock screen settles: the time grows, and the
  // password and the buttons make room for the picture alone. Anything at all
  // brings them back, and a key does so while it is typed. Every screen
  // settles together, so each hears of the others through `uses`.
  property int uses: 0
  onUsesChanged: stir()
  property bool settled: false
  readonly property bool quiet: settings.rest && partsShown === 1 && awake && !checking && !errorState
    && !fingerprintRejected && passwordText === "" && faceMode !== "looking" && !faceWrong
    && !hintShown && spot === "" && (!extras || (extras.openList === "" && !extras.sleepComing))
  readonly property bool resting: settled && quiet
  property real rest: resting ? 1 : 0
  Behavior on rest { NumberAnimation { duration: Style.duration(root.resting ? 290 : 260); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeInOut } }
  // The password leaves before the picture arrives in its place, and comes
  // back after the picture has left.
  readonly property real working: Math.max(0, 1 - rest * 5)
  function between(used, rested) { return used + (rested - used) * rest }

  function stir() {
    settled = false
    if (quiet) settleTimer.restart()
  }

  Timer {
    id: settleTimer
    interval: LockModel.SETTLE_MS
    running: root.quiet && !root.settled
    onTriggered: root.settled = true
  }

  // Things that move under a still pointer tell of it as if it had moved.
  property point pointer: Qt.point(-1, -1)
  function pointed(area, mouse) {
    var at = area.mapToItem(root, mouse.x, mouse.y)
    if (Math.abs(at.x - pointer.x) < 1 && Math.abs(at.y - pointer.y) < 1) return
    pointer = at
    used()
  }

  signal submitPassword(string password)
  signal passwordTextEdited(string password)
  signal clearFailureRequested()
  signal faceRequested()
  signal wakeRequested()
  // Somebody is at this screen.
  signal attended()

  function used() {
    stir()
    wakeRequested()
    attended()
    // A clock that slept through the last minutes catches up on the first touch.
    if (Date.now() - clock.date.getTime() > clock.step) clock.resync()
  }

  // The key was pressed, so what the letters told before no longer holds.
  function askCaps() {
    typedCaps = null
    if (keyboard) keyboard.refresh()
  }

  // Goes up when the time jumped.
  property int clockJumps: 0
  onClockJumpsChanged: if (awake) clock.resync()

  // The keys for everything but the password. True when it was one of them.
  function handleKey(event) {
    if (extras && extras.sleepComing) {
      // The Enter that asked for sleep can still be held down.
      if (event.isAutoRepeat) return true
      extras.stopWaiting()
      if (event.key === Qt.Key_Escape || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) return true
    }
    var list = extras ? extras.openList : ""
    var plain = !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
    if (event.key === Qt.Key_Escape && (list !== "" || spot !== "")) {
      if (list !== "") extras.close()
      else spot = ""
      return true
    }
    if (plain && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
      if (extras) extras.close()
      spot = LockModel.nextSpot(spots, spot, event.key === Qt.Key_Backtab || (event.modifiers & Qt.ShiftModifier) ? -1 : 1)
      return true
    }
    if (plain && list !== "" && (event.key === Qt.Key_Up || event.key === Qt.Key_Down)) {
      extras.moveRow(event.key === Qt.Key_Down ? 1 : -1)
      return true
    }
    if (spot === "" && list === "") return false
    if (plain && spot !== "" && list === "" && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) {
      spot = LockModel.nextSpot(spots, spot, event.key === Qt.Key_Right ? 1 : -1)
      return true
    }
    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      // A list opened with the mouse and left alone doesn't hold Enter up.
      if (spot === "" && (!extras || extras.row === -1)) return false
      if (spot === "hint") hintShown = !hintShown
      else if (extras) extras.activate()
      return true
    }
    // Anything else is the password's again.
    if (event.text !== "") leaveSpot()
    return false
  }

  function leaveSpot() {
    spot = ""
    if (!extras) return
    extras.close()
    extras.stopWaiting()
  }

  function forcePasswordFocus() {
    passwordInput.forceActiveFocus()
  }

  function clearPassword() {
    passwordTextEdited("")
  }

  // Waking a DPMS-blanked display can stall the compositor for seconds while
  // the monitor modesets, so the wake key's release arrives late and client-side
  // key repeat floods the field with that character. A held key has no business
  // typing a password; only holding Backspace/Delete to clear stays useful.
  function dropsAutoRepeat(key) {
    return key !== Qt.Key_Backspace && key !== Qt.Key_Delete
  }

  function syncPasswordText() {
    if (passwordInput.text === passwordText) return
    syncingPasswordText = true
    passwordInput.text = passwordText
    syncingPasswordText = false
  }

  // The field loses focus while a password is checked (it is disabled then),
  // and forcing focus onto it would not stick until the check ends.
  function restorePasswordFocus() {
    if (inputEnabled && passwordInput.enabled && !passwordInput.activeFocus) forcePasswordFocus()
  }

  onPasswordTextChanged: syncPasswordText()
  onInputEnabledChanged: {
    if (inputEnabled) Qt.callLater(forcePasswordFocus)
    hintShown = false
    typedCaps = null
    leaveSpot()
  }
  // What was asked for when somebody was here isn't left up for the next one.
  onAwakeChanged: {
    if (awake) {
      clock.resync()
    } else {
      clock.stop()
      hintShown = false
      leaveSpot()
    }
  }
  Connections {
    target: root.keyboard
    function onCapsLockChanged() { root.typedCaps = null }
  }

  // A VT switch, which the NVIDIA driver forces around every suspend, takes the
  // keyboard away and Qt drops the field's focus with it. Nothing gives it back
  // when the keyboard returns, so typing went nowhere until the field was clicked.
  Window.onActiveFocusItemChanged: Qt.callLater(restorePasswordFocus)
  Component.onCompleted: {
    viewReady = true
    syncPasswordText()
    if (inputEnabled) Qt.callLater(forcePasswordFocus)
  }

  // Measures the masked password at full size; passwordDotScale compares this
  // against the field width to decide how far the dots must shrink to fit.
  TextMetrics {
    id: dotMetrics
    font.family: Style.font.family
    font.pixelSize: root.passwordDotFontSize
    font.letterSpacing: root.passwordDotLetterSpacing
    text: "●".repeat(passwordInput.text.length)
  }

  Clock.WallClock { id: clock }

  Rectangle {
    objectName: "lockCover"
    anchors.fill: parent
    color: Commons.Color.background
    opacity: root.cover
    // One picture while it fades, or what lies beneath each part shows through.
    layer.enabled: root.cover > 0 && root.cover < 1

    BackgroundMedia {
      id: wallpaper
      objectName: "lockWallpaper"
      anchors.fill: parent
      path: root.loadBackground ? (root.video ? root.videoPosterPath : root.backgroundPath) : ""
      version: root.backgroundVersion
      versionPrefix: root.backgroundVersionPrefix
      // Decode only once sized, at the lock's own size: an unsized first
      // request decoded the file at its native resolution, then again once
      // sized. That size is what the lock service keeps decoded ahead of the
      // lock, so the first frame has the wallpaper.
      cached: true
      constrainDecode: true
      decodeSize: root.wallpaperDecodeSize.width > 0 && root.wallpaperDecodeSize.height > 0
        ? root.wallpaperDecodeSize
        : Qt.size(width, height)
    }

    MultiEffect {
      anchors.fill: wallpaper
      source: wallpaper
      autoPaddingEnabled: false
      blurEnabled: root.loadBackground && wallpaper.ready
      blur: root.settings.blur
      blurMax: 128
      blurMultiplier: 1.25
      contrast: -0.08
    }

    Rectangle {
      anchors.fill: parent
      color: Commons.Color.background
      opacity: root.settings.dim
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      onClicked: { root.used(); root.leaveSpot(); root.forcePasswordFocus() }
      onPositionChanged: function(mouse) { root.pointed(this, mouse) }
      onEntered: root.attended()
    }

    // Drawn once at its largest and scaled from there, so it grows smoothly.
    Text {
      id: timeText
      objectName: "lockTime"
      textFormat: Text.PlainText
      readonly property real used: Math.min(340, Math.max(40, Math.min(root.height * 0.232, root.width * 1.05 / Math.max(5, text.length))))
      readonly property real drawn: scale * height
      anchors.horizontalCenter: parent.horizontalCenter
      transformOrigin: Item.Top
      // Out of the way while somebody unlocks, and what is looked at after.
      scale: root.between(0.4, 1)
      y: root.height * root.between(0.17, 0.26) - (drawn + dateText.drawn) / 2
      opacity: root.partsShown
      text: clock.date.toLocaleTimeString(Qt.locale(I18n.formatLocale), root.settings.timeFormat || root.timeFormat)
      color: Commons.Color.lock.text
      font.family: Style.font.family
      font.pixelSize: Math.round(used)
      font.weight: Font.DemiBold
      renderType: Text.QtRendering
    }

    Text {
      id: dateText
      objectName: "lockDate"
      textFormat: Text.PlainText
      readonly property real drawn: scale * height
      anchors.horizontalCenter: parent.horizontalCenter
      transformOrigin: Item.Top
      scale: root.between(0.85, 1)
      // The digits leave room below them for letters they don't have.
      y: timeText.y + timeText.drawn * root.between(0.92, 0.89)
      opacity: root.partsShown
      text: clock.date.toLocaleDateString(Qt.locale(I18n.formatLocale), root.settings.dateFormat || LockModel.dateFormat(Qt.locale().dateFormat(Locale.LongFormat)))
      color: Commons.Color.lock.text
      font.family: Style.font.family
      font.pixelSize: Math.round(Math.max(Style.font.heading * 1.3, Math.min(root.height * 0.024, root.width * 0.03)))
      renderType: Text.QtRendering
    }

    // Loaded apart, so a fault in it leaves the password field alone.
    Loader {
      id: userLoader
      objectName: "lockUser"
      active: root.settings.picture && root.loadBackground
      asynchronous: true
      source: "LockUser.qml"
      anchors.horizontalCenter: parent.horizontalCenter
      // Alone, it stands small and low, and leaves the screen to the time.
      y: root.between(root.groupTop, root.height * 0.84 - root.pictureSize / 2)
      transform: Scale {
        origin.x: userLoader.width / 2
        origin.y: root.pictureSize / 2
        xScale: root.between(1, 0.56)
        yScale: xScale
      }
      opacity: status === Loader.Ready ? root.partsShown * inputField.place : 0
      Binding { target: userLoader.item; property: "shape"; value: root.settings.pictureShape; when: userLoader.item !== null }
      Binding { target: userLoader.item; property: "gap"; value: root.gap; when: userLoader.item !== null }
      Binding { target: userLoader.item; property: "nameSize"; value: Math.round(Math.max(Style.font.heading * 1.3, Math.min(30, root.height * 0.027))); when: userLoader.item !== null }
      Binding { target: userLoader.item; property: "named"; value: root.working; when: userLoader.item !== null }
      Binding { target: userLoader.item; property: "size"; value: root.pictureSize; when: userLoader.item !== null }
    }

    BorderSurface {
      id: inputField
      width: root.fieldWidth * (0.7 + 0.3 * root.working)
      height: root.fieldHeight
      anchors.horizontalCenter: parent.horizontalCenter
      y: Math.round(root.groupTop + root.personHeight)
      color: Commons.Color.lock.background
      borderSpec: root.inputBorderSpec
      radius: Style.cornerRadius
      clip: true

      // Seen on the screen being used. It keeps the keyboard on the others, so
      // typing there works and brings it over.
      opacity: root.partsShown * place * root.working
      property real place: root.main ? 1 : 0
      Behavior on place { NumberAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic } }

      TextInput {
        id: passwordInput
        anchors.fill: parent
        anchors.topMargin: inputField.borderTop
        // Reserve the fingerprint icon's width on both sides so the centered
        // dots stay symmetric and never slide under the icon as they grow.
        anchors.rightMargin: inputField.borderRight + 18 + root.fingerprintReserve + root.faceReserve + root.capsReserve
        anchors.bottomMargin: inputField.borderBottom
        anchors.leftMargin: inputField.borderLeft + 18 + root.fingerprintReserve + root.faceReserve + root.capsReserve
        verticalAlignment: TextInput.AlignVCenter
        horizontalAlignment: TextInput.AlignHCenter
        activeFocusOnPress: true
        clip: true
        enabled: root.inputEnabled && !root.authenticatingPassword
        readOnly: root.authenticatingPassword
        echoMode: TextInput.Password
        passwordCharacter: "\u25CF"
        passwordMaskDelay: 0
        color: Commons.Color.lock.text
        selectionColor: Commons.Color.lock.selection
        selectedTextColor: Commons.Color.lock.text
        font.family: Style.font.family
        font.pixelSize: text.length > 0 ? Math.max(1, Math.floor(root.passwordDotFontSize * root.passwordDotScale)) : root.fieldFontSize
        font.letterSpacing: text.length > 0 ? root.passwordDotLetterSpacing * root.passwordDotScale : 0
        cursorVisible: activeFocus && root.showPasswordCursor && text.length > 0
        cursorDelegate: Rectangle {
          width: 2
          color: Commons.Color.lock.text
          visible: passwordInput.cursorVisible
        }

        onTextChanged: {
          if (!root.syncingPasswordText) root.passwordTextEdited(text)
          if (text.length > 0) {
            root.wakeRequested()
          }
          if (text.length > 0 && root.failureMessage.length > 0) root.clearFailureRequested()
        }

        onAccepted: {
          var submitted = root.passwordText
          root.passwordTextEdited("")
          if (submitted.length > 0) root.submitPassword(submitted)
          else if (root.faceConfigured) root.faceRequested()
        }

        Keys.onPressed: function(event) {
          root.used()
          if (event.key === Qt.Key_CapsLock) root.askCaps()
          var caps = LockModel.capsFromKey(event.text, event.modifiers & Qt.ShiftModifier)
          if (caps !== null) root.typedCaps = caps
          if (event.isAutoRepeat && root.dropsAutoRepeat(event.key)) {
            event.accepted = true
            return
          }
          if (root.handleKey(event)) {
            event.accepted = true
            return
          }
          if (event.key === Qt.Key_Escape || (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_U)) {
            root.passwordTextEdited("")
            event.accepted = true
          }
        }
        // Caps Lock goes off only as its key comes up.
        Keys.onReleased: function(event) {
          if (event.key === Qt.Key_CapsLock && !event.isAutoRepeat) root.askCaps()
        }
      }

      Text {
        objectName: "passwordPlaceholder"
        textFormat: Text.PlainText
        anchors.fill: passwordInput
        text: busyDots.text
        visible: passwordInput.text.length === 0
        color: root.checking ? Commons.Color.lock.text : (root.failureMessage.length > 0 || root.faceWrong ? Commons.Color.lock.textError : Commons.Color.lock.placeholder)
        font.family: Style.font.family
        font.pixelSize: root.fieldFontSize
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight

        BusyDots {
          id: busyDots
          message: root.checking ? Commons.I18n.t("lock.checking") : (root.failureMessage.length > 0 ? (root.capsLock ? Commons.I18n.t("lock.wrongCapsLock") : root.failureMessage) : (root.faceMessage || root.placeholderText))
        }
      }

      Text {
        id: capsIcon
        objectName: "capsLockIndicator"
        textFormat: Text.PlainText
        anchors.right: parent.right
        anchors.rightMargin: inputField.borderRight + 18 + root.fingerprintReserve + root.faceReserve
        anchors.verticalCenter: parent.verticalCenter
        opacity: root.capsLock ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        text: "󰘲"
        color: Commons.Color.lock.text
        font.family: Style.font.family
        font.pixelSize: Math.round(root.fieldFontSize * 1.1)
      }

      // Face Unlock's eyes, left of the fingerprint. Whenever the camera looks
      // they do, so nobody is looked at without seeing it.
      FaceSymbol {
        id: faceSymbol
        objectName: "faceSymbol"
        anchors.right: parent.right
        anchors.rightMargin: inputField.borderRight + 18 + root.fingerprintReserve
        anchors.verticalCenter: parent.verticalCenter
        height: Math.round(root.fieldFontSize * 1.25)
        visible: root.faceConfigured
        mode: root.faceMode
        ink: mode === "no" ? Commons.Color.lock.textError : Commons.Color.lock.text
        opacity: mode === "waiting" || mode === "asleep" ? 0.55 : 1
        Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }

        MouseArea {
          anchors.fill: parent
          anchors.margins: -10
          enabled: root.main && root.inputEnabled
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            root.used()
            root.leaveSpot()
            root.forcePasswordFocus()
            root.faceRequested()
          }
        }
      }

      // Fingerprint hint pinned inside the field's right edge when a sensor is
      // enrolled, so the user knows they can touch to unlock instead of typing.
      // Matches hyprlock, which draws its fingerprint icon in the same spot.
      // A reader the shell cannot reach crosses out rather than disappears, so
      // it stops inviting touches that can never unlock.
      Text {
        id: fingerprintIcon
        objectName: "fingerprintIndicator"
        textFormat: Text.PlainText
        anchors.right: parent.right
        anchors.rightMargin: inputField.borderRight + 18
        anchors.verticalCenter: parent.verticalCenter
        visible: root.fingerprintConfigured
        text: root.fingerprintUnavailable ? "󰺱" : "󰈷"
        // Red for a reader the shell can't reach, and for a moment after a
        // finger it rejected; bright while it matches one.
        color: root.fingerprintUnavailable || root.fingerprintRejected ? Commons.Color.lock.textError : (root.fingerprintScanning ? Commons.Color.lock.text : Commons.Color.lock.placeholder)
        font.family: Style.font.family
        font.pixelSize: Math.round(root.fieldFontSize * 1.1)
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter

        // While the reader matches, the icon breathes: the finger was taken
        // and the verdict is on its way. The icon's brighter color carries that
        // on its own where animations are off. A rejection's red moment holds
        // the breath, so the red is seen even when the finger stays on the
        // reader and is matched again at once; the breath resumes after it.
        SequentialAnimation {
          objectName: "fingerprintPulse"
          running: fingerprintIcon.visible && !root.fingerprintUnavailable && root.fingerprintScanning && !root.fingerprintRejected && !Style.reduceMotion
          loops: Animation.Infinite
          NumberAnimation { target: fingerprintIcon; property: "opacity"; to: 0.3; duration: Style.duration(420); easing.type: Easing.InOutQuad }
          NumberAnimation { target: fingerprintIcon; property: "opacity"; to: 1.0; duration: Style.duration(420); easing.type: Easing.InOutQuad }
          // A rejection stops the breath and starts the dip from wherever the
          // breath left the icon; drawing it whole first would flash it.
          onStopped: if (!root.fingerprintRejected) fingerprintIcon.opacity = 1
        }

        // A rejected finger dips the icon once, in red: every wrong finger
        // is seen, not only the lockout. The red alone carries it where
        // animations are off.
        SequentialAnimation {
          id: fingerprintRejectDip
          objectName: "fingerprintRejectDip"
          NumberAnimation { target: fingerprintIcon; property: "opacity"; to: 0.3; duration: Style.duration(120); easing.type: Easing.OutCubic }
          NumberAnimation { target: fingerprintIcon; property: "opacity"; to: 1.0; duration: Style.duration(240); easing.type: Easing.OutCubic }
          onStopped: fingerprintIcon.opacity = 1
        }

        Connections {
          target: root
          function onFingerprintRejectedChanged() {
            if (!root.fingerprintRejected && !fingerprintRejectDip.running) fingerprintIcon.opacity = 1
          }
          function onFingerprintRejectCountChanged() {
            if (!root.viewReady) return
            if (root.fingerprintRejectCount > 0 && root.fingerprintRejected && fingerprintIcon.visible && !root.fingerprintUnavailable && !Style.reduceMotion) {
              fingerprintRejectDip.restart()
            } else {
              fingerprintRejectDip.stop()
              fingerprintIcon.opacity = 1
            }
          }
        }
      }
    }

    // "Forgot password?" becomes one's own hint, in the same place.
    Item {
      id: hintLine
      objectName: "lockHint"
      anchors.top: inputField.bottom
      anchors.topMargin: 14
      anchors.horizontalCenter: inputField.horizontalCenter
      width: Math.min(parent.width - 80, Math.max(hintAsk.implicitWidth, hintText.implicitWidth) + 24)
      height: hintAsk.implicitHeight + 12
      visible: root.settings.hint !== ""
      opacity: inputField.opacity
      property real turned: root.hintShown ? 1 : 0
      Behavior on turned { NumberAnimation { duration: Style.duration(240); easing.type: Easing.InOutQuad } }

      Text {
        id: hintAsk
        textFormat: Text.PlainText
        anchors.centerIn: parent
        opacity: Math.max(0, 1 - hintLine.turned * 2)
        text: Commons.I18n.t("lock.forgotPassword")
        color: hintPress.containsMouse || root.spot === "hint" ? Commons.Color.lock.text : Commons.Color.lock.placeholder
        font.family: Style.font.family
        font.pixelSize: Style.font.title
        font.underline: root.spot === "hint"
      }

      Text {
        id: hintText
        objectName: "lockHintText"
        textFormat: Text.PlainText
        anchors.centerIn: parent
        width: Math.min(implicitWidth, parent.parent.width - 80)
        elide: Text.ElideRight
        opacity: Math.max(0, hintLine.turned * 2 - 1)
        text: Commons.I18n.t("lock.hint").arg(root.settings.hint)
        color: Commons.Color.lock.text
        font.family: Style.font.family
        font.pixelSize: Style.font.title
        font.underline: root.spot === "hint"
      }

      MouseArea {
        id: hintPress
        anchors.fill: parent
        enabled: root.main && root.inputEnabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPositionChanged: function(mouse) { root.pointed(hintPress, mouse) }
        onClicked: {
          root.used()
          root.leaveSpot()
          root.hintShown = !root.hintShown
          root.forcePasswordFocus()
        }
      }
    }

    Loader {
      id: extrasLoader
      objectName: "lockExtras"
      anchors.fill: parent
      active: root.extrasWanted && inputField.place > 0
      asynchronous: true
      source: "LockExtras.qml"
      opacity: status === Loader.Ready ? root.partsShown * inputField.place : 0
      Behavior on opacity { NumberAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic } }
      Binding { target: extrasLoader.item; property: "settings"; value: root.settings; when: extrasLoader.item !== null }
      Binding { target: extrasLoader.item; property: "media"; value: root.media; when: extrasLoader.item !== null }
      Binding { target: extrasLoader.item; property: "keyboard"; value: root.keyboard; when: extrasLoader.item !== null }
      Binding { target: extrasLoader.item; property: "rest"; value: root.rest; when: extrasLoader.item !== null }
      Binding { target: extrasLoader.item; property: "spot"; value: root.spot; when: extrasLoader.item !== null }
      Connections {
        target: extrasLoader.item
        function onUsed() {
          root.used()
          root.forcePasswordFocus()
        }
      }
    }

    // The crossed-out icon has no meaning to a user who has never seen it — it
    // is not intuitive that it signals a broken reader — so the words carry the
    // explanation and the icon only reinforces it.
    Text {
      objectName: "fingerprintUnavailableNotice"
      textFormat: Text.PlainText
      anchors.top: inputField.bottom
      anchors.topMargin: hintLine.visible ? 52 : 18
      opacity: inputField.opacity
      anchors.horizontalCenter: inputField.horizontalCenter
      visible: root.fingerprintConfigured && root.fingerprintUnavailable
      text: Commons.I18n.t("lock.fingerprintUnavailable")
      color: Commons.Color.lock.textError
      font.family: Style.font.family
      font.pixelSize: Style.font.heading
      font.italic: true
      horizontalAlignment: Text.AlignHCenter
    }

    // Over everything while it is settled: the first touch only brings the
    // rest back, and can't press what isn't seen.
    MouseArea {
      objectName: "lockSettled"
      anchors.fill: parent
      visible: root.resting
      hoverEnabled: true
      // Set once it is there: a pointer that lies still only then takes it.
      onVisibleChanged: Qt.callLater(function() { cursorShape = visible ? Qt.BlankCursor : Qt.ArrowCursor })
      onPressed: root.used()
      onPositionChanged: function(mouse) { root.pointed(this, mouse) }
    }
  }
}

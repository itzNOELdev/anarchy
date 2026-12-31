import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd

// The login screen. greetd runs it as the greeter user under Hyprland
// (default/splash/greeter) on the boot splash's own window: the logo and the
// password field, for whoever signed in last, or the user greetd's
// configuration names (reynard-system-login writes it). Where several people
// have an account, theirs come up to choose from (default/splash/people).
// greetd checks the password through PAM and starts that user's session, or
// takes them back to the one they left open (default/splash/resume).
ShellRoot {
  id: root

  property var people: []
  property int current: 0
  readonly property var person: people[current] ?? null
  readonly property string user: person?.user ?? Quickshell.env("REYNARD_GREETER_USER") ?? ""
  // Opened over somebody's desktop, which Escape goes back to.
  readonly property bool switching: !!Quickshell.env("REYNARD_GREETER_SWITCH")

  Process {
    running: true
    command: [Quickshell.shellDir + "/../people"]
    stdout: StdioCollector {
      onStreamFinished: {
        let found = []
        try { found = JSON.parse(text) } catch (error) { console.warn("people:", error) }
        // Without the one the password is for already, it stays theirs alone.
        const here = found.findIndex(person => person.user === root.user)
        if (here < 0) return
        root.current = here
        root.people = found
      }
    }
  }

  function choose(index) {
    if (phase !== "password" || index === current || !people[index]) return
    password.clear()
    password.failed = false
    message = ""
    faceMode = "waiting"
    current = index
  }

  FileView {
    id: last
    path: Quickshell.env("REYNARD_GREETER_LAST") ?? ""
    preload: false
    printErrors: false
    blockWrites: true
  }

  // default/splash/login-session, which autologin starts too.
  readonly property var session: ["/usr/share/reynard/default/splash/login-session"]

  // password: the field. looking: the same, while the camera looks. progress:
  // while greetd checks the password and starts the session.
  property string phase: "password"
  readonly property Password password: Password {
    editable: root.phase === "password"
  }
  property real progress: 0
  property string pending: ""

  // The layouts default/splash/greeter exported, which Hyprland switches
  // between on a click or Shift+Tab (Splash.qml).
  readonly property Layouts layouts: Layouts {
    layout: Quickshell.env("REYNARD_SPLASH_XKBLAYOUT") ?? ""
    variant: Quickshell.env("REYNARD_SPLASH_XKBVARIANT") ?? ""
    onIndexChanged: {
      switchLayout.command = ["hyprctl", "switchxkblayout", "all", String(index)]
      switchLayout.running = true
    }
  }

  // switchxkblayout is a hyprctl command rather than a dispatcher. A click
  // while one runs has the latest start once it ends, so they land in order.
  Process {
    id: switchLayout
  }

  // The chosen person's, each fading from the one before's.
  readonly property QtObject colors: QtObject {
    property color background: theme.colors.background
    property color foreground: theme.colors.foreground
    property color accent: theme.colors.accent
    property color error: theme.colors.error

    Behavior on background { enabled: root.people.length > 1; ColorAnimation { duration: 260; easing.type: Easing.OutCubic } }
    Behavior on foreground { enabled: root.people.length > 1; ColorAnimation { duration: 260; easing.type: Easing.OutCubic } }
    Behavior on accent { enabled: root.people.length > 1; ColorAnimation { duration: 260; easing.type: Easing.OutCubic } }
    Behavior on error { enabled: root.people.length > 1; ColorAnimation { duration: 260; easing.type: Easing.OutCubic } }
  }

  // Why the last thing asked for from the power button didn't happen, as when
  // someone else is still logged in.
  property string message: ""

  function power(action) {
    if (powerProc.running) return
    message = ""
    powerProc.command = ["systemctl", action, "--no-wall"]
    powerProc.running = true
  }

  Process {
    id: powerProc
    onExited: code => {
      if (code !== 0) root.message = "The system refused. Enter your password and try from the desktop."
    }
  }

  // Face Unlock, once somebody let their face log them in: that puts its line
  // in the login screen's file. An empty password has it look, and the line's
  // own words say how that went.
  property bool face: false
  property string faceMode: "waiting"

  FileView {
    path: "/etc/pam.d/reynard-login"
    printErrors: false
    onLoaded: root.face = /^[^#\n]*pam_mask\.so/m.test(text())
  }

  // There is no console to fall back to here, as there is at boot.
  function dismiss() {
    if (switching && password.text === "") return Qt.quit()
    password.clear()
  }

  function submit() {
    if (phase !== "password") return
    message = ""
    pending = password.take()
    if (face && pending === "") {
      phase = "looking"
      faceMode = "looking"
    } else {
      phase = "progress"
      fakeProgress.restart()
    }
    Greetd.createSession(user)
  }

  // Hyprland hides its pointer (greeter.lua) until it has moved with the field
  // up (Splash.qml); then it shows until it rests 3 seconds or a key is typed.
  function showPointer() {
    pointerOn.running = true
  }

  Process {
    id: pointerOn
    command: ["hyprctl", "eval", "hl.config({ cursor = { invisible = false } })"]
  }

  function lookedInVain() {
    phase = "password"
    faceMode = "no"
    faceRest.restart()
  }

  Timer {
    id: faceRest
    interval: 4000
    onTriggered: {
      if (root.faceMode !== "no") return
      root.faceMode = "waiting"
      root.message = ""
    }
  }

  function refuse() {
    if (phase === "looking") return lookedInVain()
    pending = ""
    password.failed = true
    phase = "password"
    fakeProgress.stop()
    progress = 0
  }

  Connections {
    target: Greetd

    function onAuthMessage(message, error, responseRequired, echoResponse) {
      if (root.phase === "looking") {
        if (!responseRequired) {
          root.message = message.replace(/\.$/, "")
        } else if (message.indexOf("look at the camera") !== -1) {
          Greetd.respond("")
        } else {
          // It didn't let them in, and this is the password's turn.
          Greetd.cancelSession()
          root.lookedInVain()
        }
        return
      }
      if (!responseRequired) return
      // PAM asks for the password once. Anything it asks after that (a new
      // password for an expired one, say) has no answer here.
      if (root.pending === "") {
        Greetd.cancelSession()
        root.refuse()
        return
      }
      Greetd.respond(root.pending)
      root.pending = ""
    }

    function onReadyToLaunch() {
      if (root.phase === "looking") root.faceMode = "open"
      last.setText(root.user + "\n")
      const open = root.person?.session
      Greetd.launch(open ? [Quickshell.shellDir + "/../resume", open] : root.session, [], true)
    }

    function onAuthFailure(message) {
      root.refuse()
    }

    function onError(error) {
      console.warn("greetd:", error)
      root.refuse()
    }
  }

  SplashColors {
    id: theme
    path: "/var/lib/reynard/login/colors"
    over: root.person?.colors ?? ""
  }

  NumberAnimation {
    id: fakeProgress
    target: root
    property: "progress"
    from: 0
    to: 0.7
    duration: 15000
    easing.type: Easing.OutQuad
  }

  Variants {
    model: Quickshell.screens

    Splash {
      required property var modelData
      screen: modelData
      shell: root
    }
  }
}

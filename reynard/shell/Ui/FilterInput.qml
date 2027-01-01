pragma ComponentBehavior: Bound
import QtQuick

// The search line of a keyboard-driven panel. It is a TextInput because Qt
// hands input-method text (fcitx5 composing Japanese, Chinese or Korean) only
// to text-input items; a Text fed by Keys.onPressed never receives it.
TextInput {
  id: root

  // Sees every key first; whatever it leaves unaccepted is typed here.
  property Item keyHandler: null
  // An ordinary text box: a caret that shows and moves. Without it the input
  // is append-only.
  property bool editable: false

  focus: true
  clip: true
  Keys.priority: Keys.BeforeItem
  Keys.forwardTo: keyHandler ? [keyHandler] : []
  // Alt and Super chords are shortcuts, never text.
  Keys.onPressed: function(event) {
    if (event.modifiers & (Qt.AltModifier | Qt.MetaModifier)) event.accepted = true
  }

  // Append-only: the panel owns Left and Right, so the caret stays hidden at
  // the end. An empty delegate holds it hidden; cursorVisible returns on focus.
  cursorDelegate: Item {
    Rectangle {
      visible: root.editable && root.cursorVisible
      width: 1
      height: parent.height
      color: root.color
    }
  }
  onCursorPositionChanged: if (!editable && cursorPosition !== length) cursorPosition = length
  onSelectedTextChanged: if (!editable && selectedText) deselect()
}

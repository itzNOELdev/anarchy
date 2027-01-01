pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui

// An app's icon as the dock shows it.
MatchedIcon {
  id: icon
  required property var library
  property string name: ""
  property string desktopId: ""
  width: Style.space(30)
  height: width
  side: Math.ceil(width * 2)
  source: library ? library.iconSource(name || desktopId) : ""
  matched: !!library && library.iconMatched(source, desktopId)
  matcher: library ? library.iconMatcher : null
  mipmap: true
}

import QtQuick

// A gradient over one edge of a horizontal strip, from the background colour
// at the edge to transparent, to show there's more to scroll to that way.
Rectangle {
    id: fade

    property color fadeColor: "black"
    property bool rightEdge: false

    readonly property color clear: Qt.rgba(fadeColor.r, fadeColor.g, fadeColor.b, 0)

    width: 32

    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: fade.rightEdge ? fade.clear : fade.fadeColor }
        GradientStop { position: 1; color: fade.rightEdge ? fade.fadeColor : fade.clear }
    }
}

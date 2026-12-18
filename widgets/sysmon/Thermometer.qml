import QtQuick

// A glass thermometer as tall as the system monitor's meters (18 px): a 4 px
// tube on an 8 px bulb, both outlined by a 1 px grey edge, with a 2 px
// column of liquid inside that rises from a full bulb. `value` is 0–1. Built
// from stacked rectangles (glass, then the empty inside, then the liquid) so
// the edge runs into the bulb without a visible join. Not animated:
// animations redraw the whole bar (see docs/architecture.md).
Item {
    id: thermometer

    property real value
    property color fillColor

    readonly property color glassColor: "#777777"
    readonly property color emptyColor: "#222222"

    implicitWidth: 8
    implicitHeight: 18

    // Glass: the tube and the bulb as one grey shape.
    Rectangle {
        x: 2
        y: 0
        width: 4
        height: 14
        radius: 2
        color: thermometer.glassColor
    }

    Rectangle {
        x: 0
        y: 10
        width: 8
        height: 8
        radius: 4
        color: thermometer.glassColor
    }

    // The empty inside of the tube, down into the bulb.
    Rectangle {
        x: 3
        y: 1
        width: 2
        height: 13
        radius: 1
        color: thermometer.emptyColor

        // The column, from where it leaves the bulb up to the reading.
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 2 + (parent.height - 2) * Math.max(0, Math.min(1, thermometer.value))
            radius: 1
            color: thermometer.fillColor
        }
    }

    // The liquid in the bulb, always full.
    Rectangle {
        x: 1
        y: 11
        width: 6
        height: 6
        radius: 3
        color: thermometer.fillColor
    }
}

import QtQuick
import QtQuick.Controls
import "../../services"

// A slider with two looks (see Style):
// - tablet: a thick fill-style bar; the whole bar is the touch target, so it
//   can be tapped or dragged anywhere without aiming for a small handle. The
//   icon and label sit inside it.
// - desktop: a slim track with a round knob that grows under the pointer;
//   the label sits to the right of the track and the icon isn't drawn (the
//   button beside the slider already shows it).
Slider {
    id: slider

    property string icon: ""
    property string label: ""
    // A value to mark on the track with a thin line (such as 100% on a volume
    // slider that goes past it); NaN for none.
    property real marker: NaN
    // The widest label it will show, so the slim track leaves room for it
    // without changing width as the value does.
    property string widestLabel: "100%"

    readonly property bool slim: Style.compact
    readonly property bool active: pressed || (slim && hovered)

    // Room for the widest label to the right of the slim track.
    TextMetrics {
        id: labelMetrics

        text: slider.widestLabel
        font.pixelSize: 12
    }

    implicitHeight: Style.sliderHeight
    live: true
    hoverEnabled: Style.hover
    rightPadding: slim && label !== "" ? Math.ceil(labelMetrics.advanceWidth) + 10 : 0

    background: Item {
        x: slider.leftPadding
        y: slider.topPadding
        width: slider.availableWidth
        height: slider.availableHeight

        // ---- Tablet: thick fill ----

        Rectangle {
            visible: !slider.slim
            anchors.fill: parent
            radius: height / 2
            color: "#404040"

            Rectangle {
                // Never narrower than the track is tall, so the rounded end stays round.
                width: Math.max(height, slider.visualPosition * parent.width)
                height: parent.height
                radius: height / 2
                color: slider.pressed ? Style.accentPressed : Style.accent
            }

            Rectangle {
                visible: !isNaN(slider.marker)
                x: (slider.marker - slider.from) / (slider.to - slider.from) * parent.width - width / 2
                y: parent.height * 0.25
                width: 2
                height: parent.height * 0.5
                radius: 1
                color: "#202020"
                opacity: 0.6
            }
        }

        // ---- Desktop: slim track ----

        Rectangle {
            id: track

            visible: slider.slim
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 4
            radius: 2
            color: "#3a3a3a"

            Rectangle {
                width: slider.visualPosition * parent.width
                height: parent.height
                radius: parent.radius
                color: slider.active ? Style.accentPressed : Style.accent
            }

            // A tick that stands out of the track.
            Rectangle {
                visible: !isNaN(slider.marker)
                x: (slider.marker - slider.from) / (slider.to - slider.from) * parent.width - width / 2
                anchors.verticalCenter: parent.verticalCenter
                width: 2
                height: 10
                radius: 1
                color: "#777777"
            }
        }
    }

    handle: Rectangle {
        visible: slider.slim

        readonly property int size: slider.active ? 14 : 12

        x: slider.leftPadding + slider.visualPosition * slider.availableWidth - width / 2
        y: slider.topPadding + (slider.availableHeight - height) / 2
        width: size
        height: size
        radius: size / 2
        color: "white"
        border.width: slider.active ? 3 : 0
        border.color: Style.accent

        Behavior on width {
            NumberAnimation { duration: 90 }
        }
        Behavior on height {
            NumberAnimation { duration: 90 }
        }
    }

    Text {
        textFormat: Text.PlainText
        visible: !slider.slim
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter

        text: slider.icon
        color: "#202020"
        font.pixelSize: 18
    }

    Text {
        textFormat: Text.PlainText
        anchors.right: parent.right
        anchors.rightMargin: slider.slim ? 0 : 16
        anchors.verticalCenter: parent.verticalCenter

        text: slider.label
        color: slider.slim ? "#cccccc" : "white"
        font.pixelSize: slider.slim ? 12 : 13
    }
}

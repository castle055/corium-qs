pragma Singleton
import QtQuick
import Quickshell

// Sizes and interaction styling for the bar's popups, per machine. The
// tablet is touch-first: everything is finger-sized and reacts to presses.
// The desktop is used with a mouse, so the same controls are compact and
// slimmer, and highlight on hover.
//
// Tablet values are the original ones: on the tablet s(n) and w(n) return n,
// so its layout doesn't change.
Singleton {
    id: root

    // Compact, mouse-driven layout (the desktop).
    readonly property bool compact: Host.desktop

    // ---- Scaling ad-hoc sizes ----

    // Control geometry: heights, button and icon sizes, paddings, radii, and
    // glyph icons. Text sizes stay as they are, they're already small.
    readonly property real controlScale: compact ? 0.72 : 1
    function s(n: real): int {
        return compact ? Math.round(n * controlScale) : n
    }

    // Content widths (popups, fixed columns), which shrink less than controls
    // because the text in them doesn't.
    readonly property real widthScale: compact ? 0.85 : 1
    function w(n: real): int {
        return compact ? Math.round(n * widthScale) : n
    }

    // Large text and glyphs (16 px and up: headings, big numbers, icons in
    // text): shrunk a little, so they keep standing out from body text.
    function f(n: real): int {
        return compact ? Math.round(n * 0.83) : n
    }

    // ---- Common sizes ----

    // Buttons, chips, text fields, the tab bar.
    readonly property int controlHeight: compact ? 30 : 44
    // A tappable list row (a device, a network).
    readonly property int rowHeight: compact ? 34 : 48
    // FillSlider.
    readonly property int sliderHeight: compact ? 22 : 42
    // Round icon buttons.
    readonly property int iconButtonSize: compact ? 28 : 44
    // Buttons, rows and fields.
    readonly property int radius: compact ? 7 : 10
    // Cards, tiles and the tab bar.
    readonly property int largeRadius: compact ? 10 : 14
    // The popup's own corners (OrganicPopUp).
    readonly property int popupRadius: compact ? 18 : 28
    // Between a popup's edge and its content.
    readonly property int popupPadding: compact ? 12 : 16
    // Between a popup's sections.
    readonly property int sectionSpacing: compact ? 10 : 14
    // Glyph icons in buttons and rows.
    readonly property int iconSize: compact ? 15 : 18

    // ---- Interaction ----

    // Hover highlights and a pointing-hand cursor need a mouse; on a
    // touchscreen a tap would leave the hover state stuck on.
    readonly property bool hover: compact
    readonly property int cursor: compact ? Qt.PointingHandCursor : Qt.ArrowCursor

    // ---- Colours ----

    readonly property color accent: "#80bfff"
    readonly property color accentPressed: "#99ccff"
    // Under the pointer: a step lighter than the usual control backgrounds.
    readonly property color hoverColor: "#262626"
    // Hovered or pressed on something already #303030–#404040.
    readonly property color hoverLight: "#3a3a3a"
}

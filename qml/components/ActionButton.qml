import QtQuick
import QtQuick.Controls.Basic

Button {
    id: control
    property bool primary: false
    property bool danger: false
    property string helpText: ""
    property string disabledHelp: ""
    Accessible.description: !enabled && disabledHelp ? disabledHelp:helpText
    HelpAnchor {target:control;description:control.helpText;unavailable:control.disabledHelp}
    implicitHeight: 38
    implicitWidth: Math.max(76, contentItem.implicitWidth + 30)
    hoverEnabled: true
    Keys.onReturnPressed:function(event){if(!event.isAutoRepeat)click()}
    Keys.onEnterPressed:function(event){if(!event.isAutoRepeat)click()}
    font.pixelSize: 13
    leftPadding: 15
    rightPadding: 15
    opacity: enabled ? 1 : 0.4
    contentItem: Text {
        text: control.text
        font: control.font
        color: control.primary ? (Theme.dark ? "#092a28" : "#ffffff") : (control.danger ? Theme.red : Theme.text)
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }
    background: Rectangle {
        radius: 9
        color: control.primary ? (control.hovered ? Qt.lighter(Theme.accent, 1.12) : Theme.accent)
                               : (control.hovered ? Theme.line : Theme.raised)
        border.width: control.visualFocus ? 2 : 1
        border.color: control.visualFocus ? (control.primary ? Theme.text : Theme.accent) : control.primary ? "transparent" : Theme.line
        scale: control.down ? 0.98 : 1
        Behavior on color { ColorAnimation { duration: 120 } }
    }
}

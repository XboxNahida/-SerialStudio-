import QtQuick
import SerialStudio.Help 1.0

Rectangle {
    id: root
    objectName:"workbenchHelpBubble"
    required property Window host
    property Item popupLayer
    property bool blocked:false
    readonly property alias router: controller
    readonly property alias description: label.text
    readonly property real gap:8
    readonly property real margin:8
    readonly property rect anchor: controller.anchor
    width:Math.min(300,Math.max(1,host.width-2*margin),measure.implicitWidth+20)
    height:label.implicitHeight+14
    x:Math.max(margin,Math.min(host.width-width-margin,anchor.x))
    y:Math.max(margin,Math.min(host.height-height-margin,
        anchor.y+anchor.height+gap+height<=host.height-margin ? anchor.y+anchor.height+gap : anchor.y-gap-height))
    z:10000
    visible:controller.text.length>0 && !blocked
    radius:7;color:Theme.panel;border.color:Theme.line
    Accessible.role:Accessible.ToolTip
    Accessible.name:label.text
    HelpRouter {id:controller;host:root.host;popupLayer:root.popupLayer;surface:root;blocked:root.blocked}
    Text {id:measure;visible:false;text:label.text;textFormat:Text.PlainText;font:label.font}
    Text {
        id:label
        x:10;y:7;width:parent.width-20
        text:controller.text;textFormat:Text.PlainText;wrapMode:Text.Wrap;color:Theme.text;font.pixelSize:12
    }
}

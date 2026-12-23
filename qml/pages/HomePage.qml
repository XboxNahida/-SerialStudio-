import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../components" as C

Item {
    id: root
    objectName: "homePage"
    property string serialTarget: ""
    property string serialStatus: ""
    property string terminalTarget: ""
    property string terminalStatus: ""
    property string fileTarget: ""
    property string fileStatus: ""
    property string recentTarget: ""
    property string recentStatus: ""
    signal taskRequested(string task)

    ColumnLayout {
        anchors.fill: parent; anchors.margins: 14; spacing: 12
        ColumnLayout {
            spacing: 4; Layout.bottomMargin: 5
            Text { text: "这次要做什么？"; color: C.Theme.text; font.pixelSize: 26; font.weight: Font.DemiBold }
            Text { text: "选择一个工作区，或接着上次的进度。"; color: C.Theme.muted; font.pixelSize: 13 }
        }
        GridLayout {
            Layout.fillWidth: true; Layout.fillHeight: true
            columns: 2; uniformCellWidths: true; uniformCellHeights: true
            rowSpacing: 12; columnSpacing: 14
            Repeater {
                model: [
                    {task:"serial", title:"串口调试", icon:"∿"},
                    {task:"terminal", title:"打开终端", icon:">_"},
                    {task:"files", title:"浏览文件", icon:"▱"},
                    {task:"recent", title:"继续上次调试", icon:"◷"}
                ]
                delegate: Button {
                    id: card
                    required property int index
                    required property var modelData
                    readonly property string target: [root.serialTarget,root.terminalTarget,root.fileTarget,root.recentTarget || "还没有最近任务"][index]
                    readonly property string status: [root.serialStatus,root.terminalStatus,root.fileStatus,root.recentStatus || "实际使用工作区后，任务会显示在这里。"][index]
                    readonly property color tint: [C.Theme.accent,C.Theme.blue,C.Theme.orange,C.Theme.dark ? "#bba7ec" : "#765daf"][index]
                    objectName: "home-" + modelData.task
                    text: modelData.title
                    enabled: modelData.task !== "recent" || root.recentTarget !== ""
                    Layout.fillWidth: true; Layout.fillHeight: true; Layout.minimumWidth: 0
                    hoverEnabled: true; focusPolicy: Qt.StrongFocus; padding: 16
                    readonly property string hint: [
                        "选择串口和波特率，手动连接后收发数据。",
                        "选择本机、SSH、ADB 或串口 Shell，打开一个终端会话。",
                        "浏览本机与设备目录，可预览支持有限读取的文件。",
                        "回到上次使用的工具和配置。重启后不会自动连接设备。"][index]
                    readonly property string unavailable: enabled?"":"完成一次调试后，这里会显示最近任务。"
                    Accessible.description: unavailable || hint
                    C.HelpAnchor {target:card;description:card.hint;unavailable:card.unavailable}
                    onClicked: root.taskRequested(modelData.task)
                    Keys.onReturnPressed:function(event){if(!event.isAutoRepeat)click()}
                    Keys.onEnterPressed:function(event){if(!event.isAutoRepeat)click()}
                    background: Rectangle {
                        radius: 12
                        color: Qt.tint(C.Theme.panel, Qt.alpha(card.tint, C.Theme.dark ? 0.09 : 0.045))
                        border.width: card.visualFocus ? 2 : 1
                        border.color: card.hovered || card.visualFocus ? card.tint : Qt.tint(C.Theme.line, Qt.alpha(card.tint, 0.22))
                    }
                    contentItem: Item {
                        Rectangle {
                            width: 34; height: 34; radius: 9
                            color: Qt.tint(C.Theme.panel, Qt.alpha(card.tint, 0.18))
                            Text { anchors.centerIn: parent; text: card.modelData.icon; color: card.tint; font.pixelSize: 20; font.family: "Consolas" }
                        }
                        Text { anchors.right: parent.right; text: card.enabled ? "→" : ""; color: card.tint; font.pixelSize: 20 }
                        Text { y: 43; text: card.text; color: C.Theme.text; font.pixelSize: 21; font.weight: Font.DemiBold }
                        Text {
                            anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.bottomMargin: 14
                            text: card.modelData.icon; color: card.tint; opacity: 0.12
                            font.pixelSize: 58; font.family: "Consolas"
                        }
                        ColumnLayout {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; spacing: 4
                            Text { Layout.fillWidth: true; text: card.target; textFormat: Text.PlainText; elide: Text.ElideRight; color: C.Theme.text; font.pixelSize: 13 }
                            Text { Layout.fillWidth: true; text: card.status; textFormat: Text.PlainText; elide: Text.ElideRight; color: C.Theme.muted; font.pixelSize: 12 }
                        }
                    }
                }
            }
        }
    }
}

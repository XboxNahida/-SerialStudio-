import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Drawer {
    id: root
    objectName: "navigationDrawer"
    required property var hostWindow
    signal taskRequested(string task)
    width: Math.min(350, hostWindow.width-32)
    height: hostWindow.height
    edge: Qt.RightEdge
    interactive: false
    focus: true
    background: Rectangle { color: Theme.sidebar; border.color: Theme.line }
    ColumnLayout {
        anchors.fill: parent; anchors.margins: 18; spacing: 6
        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "全部工具"; color: Theme.text; font.pixelSize: 19; font.weight: Font.DemiBold }
            ActionButton { text: "关闭"; implicitHeight: 30; onClicked: root.close() }
        }
        Text { text: "按任务打开辅助工具。"; color: Theme.muted; font.pixelSize: 12; Layout.bottomMargin: 8 }
        Repeater {
            model: [{label:"网络"}, {task:"network",label:"TCP / UDP 收发",icon:"↔",hint:"连接或等待 TCP 对端，或通过 UDP 收发数据报。"},
                    {task:"http",label:"HTTP 请求",icon:"◎",hint:"向指定 URL 手动发出请求，查看状态、耗时和响应。"},
                    {task:"mqtt",label:"MQTT 消息",icon:"∿",hint:"连接消息服务器，按主题订阅或发布。"},
                    {label:"数据"}, {task:"sample",label:"打开本地样本",icon:"{}",hint:"用本地文件试解字段，在线会话继续运行。"},
                    {label:"开发板"}, {task:"peripherals",label:"板载外设",icon:"⌘",hint:"通过已配置的桥接或板端工具手动操作 I²C、SPI 和 USB。"}]
            delegate: Loader {
                id: entry
                required property var modelData
                Layout.fillWidth: true
                sourceComponent: modelData.task ? action : heading
                Component {
                    id: heading
                    Text { text: entry.modelData.label; color: Theme.muted; font.pixelSize: 12; topPadding: 8 }
                }
                Component {
                    id: action
                    ActionButton {
                        objectName: "tool-" + entry.modelData.task
                        text: entry.modelData.label; implicitHeight: 34
                        helpText:entry.modelData.hint
                        contentItem: Text {
                            text: entry.modelData.icon + "   " + entry.modelData.label + "   →"
                            color: Theme.text; verticalAlignment: Text.AlignVCenter; font.pixelSize: 13
                        }
                        onClicked: { root.close(); root.taskRequested(entry.modelData.task) }
                    }
                }
            }
        }
        Item { Layout.fillHeight: true }
        Text { text: "SerialStudio  /  " + root.hostWindow.appVersion; color: Theme.muted; font.pixelSize: 11 }
    }
}

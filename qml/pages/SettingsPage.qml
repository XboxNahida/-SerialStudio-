import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Dialogs
import "../components" as C

Item {
    id: root
    objectName: "settingsPage"
    required property var backend
    property var updater: null
    property var catalog: null
    property var catalogUpdater: null
    property string appVersion: ""
    property var settings: null
    property var systemProxy: null
    property var toolManager: null
    property string expandedTool: ""
    property string selectedTool: ""
    property var pendingTool: ({})
    property string focusedTool: ""
    property bool canReturn: false
    signal returnRequested()
    property bool detailed: false
    property bool restoreOnStartup: false
    property string recentCaption: ""
    property string recentTime: ""
    property int consoleFontSize: 14
    property int section: 0
    readonly property alias sectionScroll: contentScroll
    signal startupPreferenceRequested(bool value)
    signal consoleFontSizeRequested(int value)
    signal densityToggleRequested()
    signal themeToggleRequested()
    function selectSection(index) {section=index;contentScroll.contentItem.contentY=0}
    function showNavigation(){selectSection(0)}
    function showUpdates(){selectSection(3)}
    function showTools(componentId) {
        selectSection(2)
        focusedTool=componentId || ""
        if(toolManager)toolManager.refresh()
        Qt.callLater(function(){
            let target=toolsPanel.y
            for(let i=0;i<toolRows.count;i++) {
                const row=toolRows.itemAt(i)
                if(row && row.modelData.id===root.focusedTool){target+=toolColumn.y+row.y;break}
            }
            if(root.section===2)contentScroll.contentItem.contentY=Math.max(0,Math.min(target,contentScroll.contentItem.contentHeight-contentScroll.availableHeight))
        })
    }
    FileDialog {
        id: toolPicker; title: "选择工具可执行文件"; nameFilters: ["可执行程序 (*.exe)"]
        onAccepted: if(root.toolManager)root.toolManager.setPath(root.selectedTool,selectedFile.toString())
    }
    Dialog {
        id: toolConfirm; title: "下载工具 · " + (root.pendingTool.name || "")
        anchors.centerIn: Overlay.overlay
        width: Math.min(480,root.width-32); modal: true
        standardButtons: Dialog.Ok | Dialog.Cancel
        contentItem: Text {
            wrapMode: Text.Wrap; color: C.Theme.text
            text: (root.pendingTool.version || "") + "\n下载约 " + ((root.pendingTool.bytes || 0)/1048576).toFixed(1) + " MiB；解压需额外空间。\n" + (root.pendingTool.license || "") + "\n来源：" + (root.pendingTool.url || "") + "\n确认后按系统代理下载并校验，不安装系统驱动。"
        }
        onAccepted: if(root.toolManager)root.toolManager.install(root.pendingTool.id)
    }
    ColumnLayout {
        anchors.fill: parent; anchors.margins: 12; spacing: 12
        RowLayout {
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true; spacing: 3
                Text {text:"设置与偏好";color:C.Theme.text;font.pixelSize:24;font.weight:Font.DemiBold}
                Text {text:"选择启动方式、外观与工具管理。";color:C.Theme.muted;font.pixelSize:12}
            }
            C.ActionButton {objectName:"returnFromTools";visible:root.canReturn;text:"返回刚才页面";onClicked:root.returnRequested()}
        }
        RowLayout {
            Layout.fillWidth: true; Layout.fillHeight: true; spacing: 12
            C.Panel {
                Layout.preferredWidth: 164; Layout.fillHeight: true
                ColumnLayout {
                    anchors.fill:parent;anchors.margins:8;spacing:5
                    Repeater {
                        model:["启动与导航","外观与显示","工具链","更新与指令库","代理与数据"]
                        C.ActionButton {
                            required property int index
                            required property string modelData
                            objectName:"settingsSection"+index
                            Layout.fillWidth:true;implicitHeight:36;text:modelData
                            primary:root.section===index;onClicked:root.selectSection(index)
                        }
                    }
                    Item {Layout.fillHeight:true}
                }
            }
            ScrollView {
                id:contentScroll;Layout.fillWidth:true;Layout.fillHeight:true;clip:true;contentWidth:availableWidth
    ColumnLayout {
        width: contentScroll.availableWidth; spacing: 12
        C.Panel {
            visible:root.section===0;Layout.fillWidth:true;implicitHeight:navigationColumn.implicitHeight+36
            ColumnLayout {
                id:navigationColumn;anchors {left:parent.left;right:parent.right;top:parent.top;margins:18} spacing:12
                Text {text:"启动与导航";color:C.Theme.text;font.pixelSize:18;font.weight:Font.DemiBold}
                Rectangle {Layout.fillWidth:true;height:1;color:C.Theme.line}
                RowLayout {
                    Layout.fillWidth:true
                    Label {Layout.fillWidth:true;text:"启动时打开上次调试";color:C.Theme.text;font.pixelSize:15}
                    Switch {
                        id:restoreSwitch;objectName:"restoreOnStartup";checked:root.restoreOnStartup;Accessible.name:"启动时打开上次调试"
                        Accessible.description:"下次打开上次的工作页并恢复配置，设备保持断开。"
                        C.HelpAnchor {target:restoreSwitch;description:restoreSwitch.Accessible.description}
                        onToggled:root.startupPreferenceRequested(checked)
                    }
                }
                Text {Layout.fillWidth:true;wrapMode:Text.Wrap;text:"关闭时显示四卡首页，由你选择这次要做什么。";color:C.Theme.muted}
                Rectangle {Layout.fillWidth:true;height:1;color:C.Theme.line}
                Text {text:"上次使用";color:C.Theme.muted;font.pixelSize:12}
                Text {Layout.fillWidth:true;elide:Text.ElideRight;textFormat:Text.PlainText;text:root.recentCaption || "还没有最近任务";color:C.Theme.text;font.pixelSize:15}
                Text {visible:!!text;text:root.recentTime;color:C.Theme.muted;font.pixelSize:12}
                Rectangle {
                    Layout.fillWidth:true;implicitHeight:restoreNote.implicitHeight+20;radius:8;color:C.Theme.accentFill
                    Text {id:restoreNote;anchors.fill:parent;anchors.margins:10;wrapMode:Text.Wrap;color:C.Theme.text;text:"恢复工作页和已保存的草稿。启动后设备保持断开，不会自动发送或传输。"}
                }
            }
        }
        C.UpdateSettings {visible:root.section===3;objectName:"updateSettingsPanel";Layout.fillWidth:true;updater:root.updater;catalog:root.catalog;catalogUpdater:root.catalogUpdater;appVersion:root.appVersion}
        C.Panel {
            id:toolsPanel;objectName:"toolsSettingsPanel"
            visible:root.section===2;Layout.fillWidth: true; implicitHeight: toolColumn.implicitHeight+32
            ColumnLayout {
                id: toolColumn
                anchors {left:parent.left;right:parent.right;top:parent.top;margins:16}
                spacing: 10
                RowLayout {
                    Layout.fillWidth:true
                    Text {Layout.fillWidth:true;text:"工具链";color:C.Theme.text;font.pixelSize:18}
                    C.ActionButton {text:"刷新";onClicked:if(root.toolManager)root.toolManager.refresh()}
                }
                Text {Layout.fillWidth:true;wrapMode:Text.Wrap;color:C.Theme.muted;text:root.toolManager?root.toolManager.status:"工具管理未启用"}
                Text {Layout.fillWidth:true;wrapMode:Text.Wrap;color:C.Theme.subtle;font.pixelSize:11;text:"自选路径 → 受管工具 → 系统 PATH；不修改系统环境。目录："+(root.toolManager?root.toolManager.directory:"")}
                ProgressBar {Layout.fillWidth:true;visible:root.toolManager && root.toolManager.busy;value:root.toolManager?root.toolManager.progress:0}
                C.ActionButton {text:"取消下载/解压";visible:root.toolManager && root.toolManager.busy;onClicked:root.toolManager.cancel()}
                Repeater {
                    id:toolRows
                    model:root.toolManager?root.toolManager.components:[]
                    delegate: ColumnLayout {
                        id: toolRow
                        required property var modelData
                        Layout.fillWidth:true;spacing:6
                        Text {visible:root.focusedTool===toolRow.modelData.id;Layout.fillWidth:true;wrapMode:Text.Wrap;color:C.Theme.accent;text:"▼ 当前需要的组件 · "+toolRow.modelData.name}
                        RowLayout {
                            Layout.fillWidth:true
                            Text {Layout.fillWidth:true;wrapMode:Text.Wrap;color:C.Theme.text;text:toolRow.modelData.name+" · "+(toolRow.modelData.available?"可用":"未找到")+(toolRow.modelData.version?"\n提供版本："+toolRow.modelData.version:"")}
                            C.ActionButton {objectName:"toolPaths-"+toolRow.modelData.id;text:root.expandedTool===toolRow.modelData.id?"收起路径":"高级路径";onClicked:root.expandedTool=root.expandedTool===toolRow.modelData.id?"":toolRow.modelData.id}
                            C.ActionButton {text:toolRow.modelData.installed?"已部署":toolRow.modelData.required?"下载补齐":"下载";visible:!!toolRow.modelData.url;enabled:root.toolManager && !root.toolManager.busy && !toolRow.modelData.installed;onClicked:{root.pendingTool=toolRow.modelData;toolConfirm.open()}}
                            C.ActionButton {objectName:"toolOfficialButton";text:"官方说明";onClicked:root.toolManager.openOfficial(toolRow.modelData.id)}
                        }
                        Repeater {
                            model:toolRow.modelData.paths
                            delegate: ColumnLayout {
                                required property var modelData
                                Layout.fillWidth:true;visible:root.expandedTool===toolRow.modelData.id
                                Text {Layout.fillWidth:true;wrapMode:Text.Wrap;color:C.Theme.subtle;font.pixelSize:11;text:modelData.name+"："+(modelData.resolved || "不可用，请选择路径或安装工具")}
                                RowLayout {
                                    Layout.fillWidth:true
                                    C.InputBox {Layout.fillWidth:true;implicitWidth:100;text:modelData.custom;placeholderText:"留空自动查找";onEditingFinished:root.toolManager.setPath(modelData.name,text)}
                                    C.ActionButton {text:"选择";enabled:!root.toolManager.busy;onClicked:{root.selectedTool=modelData.name;toolPicker.open()}}
                                    C.ActionButton {text:"自动";enabled:!root.toolManager.busy;onClicked:root.toolManager.setPath(modelData.name,"")}
                                }
                            }
                        }
                        Rectangle {Layout.fillWidth:true;height:1;color:C.Theme.line}
                    }
                }
            }
        }
        C.Panel {
            visible:root.section===4;Layout.fillWidth: true; implicitHeight: proxyColumn.implicitHeight+32
            ColumnLayout {
                id: proxyColumn
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
                Text { text: "网络 · 自动跟随系统"; color: C.Theme.text; font.pixelSize: 18 }
                Text { Layout.fillWidth: true; wrapMode: Text.Wrap; color: C.Theme.muted; text: root.systemProxy ? root.systemProxy.status : "代理服务未启用" }
                Text { Layout.fillWidth: true; wrapMode: Text.Wrap; color: C.Theme.subtle; font.pixelSize: 12; text: "更新、工具下载、HTTP 和 MQTT 使用系统代理规则；失败时不擅自改为直连。SSH/SFTP、网络 ADB 使用系统路由和各自连接设置，不自动使用 HTTP 代理。USB ADB 为本机连接。代理变更对新请求/重连生效。" }
                C.ActionButton { text: "刷新代理状态"; onClicked: if(root.systemProxy) root.systemProxy.refresh() }
            }
        }
        C.Panel {
            visible:root.section===1;Layout.fillWidth:true;implicitHeight:appearanceColumn.implicitHeight+36
            ColumnLayout {
                id:appearanceColumn;anchors {left:parent.left;right:parent.right;top:parent.top;margins:18} spacing:12
                Text {text:"外观与显示";color:C.Theme.text;font.pixelSize:18;font.weight:Font.DemiBold}
                RowLayout {
                    Layout.fillWidth:true
                    Text {Layout.fillWidth:true;text:"主题";color:C.Theme.text}
                    C.ActionButton {objectName:"themeButton";text:C.Theme.dark?"切换浅色主题":"切换深色主题";helpText:"立即切换工作台和内置终端的深浅外观。";onClicked:root.themeToggleRequested()}
                }
                RowLayout {
                    Layout.fillWidth:true
                    Text {Layout.fillWidth:true;text:"界面密度";color:C.Theme.text}
                    C.ActionButton {objectName:"displayStyleButton";text:root.detailed?"详细显示":"简约显示";onClicked:root.densityToggleRequested()}
                }
                RowLayout {
                    Layout.fillWidth:true
                    Text {Layout.fillWidth:true;text:"终端与收发正文大小";color:C.Theme.text}
                    SpinBox {objectName:"consoleFontSize";from:12;to:24;value:root.consoleFontSize;onValueModified:root.consoleFontSizeRequested(value)}
                }
                Rectangle {
                    Layout.fillWidth:true;implicitHeight:62;radius:8;color:C.Theme.consoleBg;border.color:C.Theme.line
                    Text {anchors.left:parent.left;anchors.leftMargin:12;anchors.verticalCenter:parent.verticalCenter;text:"终端预览  /  SerialStudio\n$ pwd";color:C.Theme.text;font.family:"Consolas";font.pixelSize:root.consoleFontSize}
                }
            }
        }
        C.Panel {
            visible:root.section===4;Layout.fillWidth: true; implicitHeight: retentionColumn.implicitHeight+32
            ColumnLayout {
                id:retentionColumn;anchors {left:parent.left;right:parent.right;top:parent.top;margins:16} spacing:10
                Text { text: "数据与配置"; color: C.Theme.text; font.pixelSize: 18; font.weight: Font.DemiBold }
                Text {
                    Layout.fillWidth: true; wrapMode: Text.Wrap; lineHeight: 1.8
                    text: "收发记录保留 1000 条，有效报文保留 500 条，单条字节显示最多 4096 字节。导出仅包含仍保留的记录。\n配置目录："+(root.settings?root.settings.directory:"未启用")
                    color: C.Theme.muted; font.pixelSize: 12
                }
            }
        }
    }
            }
        }
    }
}

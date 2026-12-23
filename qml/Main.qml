import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Dialogs
import "components" as C
import "pages" as Pages

ApplicationWindow {
    id: root
    required property var backend
    property var serialAccess: null
    property var networkBackend: backend
    property var board: null
    property var transfer: null
    property var files: null
    property var offlineSample: null
    property var updater: null
    property var catalog: null
    property var catalogUpdater: null
    readonly property bool hasUpdates: !!((updater && updater.updateAvailable) || (catalogUpdater && catalogUpdater.updateAvailable))
    property var settings: null
    property var quickCommands: null
    property var discovery: null
    property var web: null
    property var mqtt: null
    property var systemProxy: null
    property var toolManager: null
    property int toolsReturnPage: -1
    property int startupPage: -1
    property bool restoreOnStartup: false
    property int consoleFontSize: 14
    property var recentTask: null
    property string recentSession: ""
    readonly property var taskPages: ({serial:0, terminal:4, files:5, network:3, http:7, mqtt:7, sample:9, peripherals:4, transfer:5})
    readonly property var taskTitles: ({serial:"串口调试", terminal:"打开终端", files:"浏览文件", network:"TCP / UDP 收发",
        http:"HTTP 请求", mqtt:"MQTT 消息", sample:"本地样本", peripherals:"板载外设", transfer:"单文件传输"})
    readonly property string pageTitle: pageIndex===4 ? (boardPage.interactive?"终端":"板载外设") :
        pageIndex===7 ? (internetPage.selectedTab===1?"MQTT 消息":"HTTP 请求") :
        (["串口调试","协议解析","设置","网络调试","终端","文件","","","首页","本地样本"][pageIndex] || "首页")
    readonly property string recentCaption: recentTask ? taskTitles[recentTask.task]+"  /  "+recentTask.target : ""
    readonly property string recentTime: recentTask ? Qt.formatDateTime(new Date(recentTask.time), "yyyy-MM-dd HH:mm") : ""
    function openSettings() {
        if(pageIndex!==2)toolsReturnPage=pageIndex
        pageIndex=2
        settingsPage.showNavigation()
    }
    function returnFromSettings() {
        pageIndex=toolsReturnPage>=0 ? toolsReturnPage : 8
        toolsReturnPage=-1
    }
    function setStartupPreference(value) {
        if(!settings || settings.setValue("navigation/restoreOnStartup",value))restoreOnStartup=value
    }
    function validRecent(value) {
        if(!(value && value.version===1 && Object.prototype.hasOwnProperty.call(taskPages,value.task) &&
            typeof value.target==="string" && value.target.length>0 && value.target.length<=512 &&
            Number.isFinite(value.time) && value.time>0 && value.time<=8640000000000000 &&
            value.selection && typeof value.selection==="object"))return false
        const selected=value.selection
        if(value.task==="serial")return typeof selected.port==="string" && selected.port.length>0 &&
            typeof selected.baud==="string" && /^[0-9]{1,10}$/.test(selected.baud) && Number(selected.baud)>0 && Number(selected.baud)<=2147483647
        if(value.task==="terminal")return Number.isInteger(selected.system) && selected.system>=0 && selected.system<=3 &&
            ["local","ssh","adb","serial"].indexOf(selected.transport)>=0
        if(value.task==="network")return Number.isInteger(selected.mode) && selected.mode>=0 && selected.mode<=2 &&
            typeof selected.host==="string" && typeof selected.port==="string"
        if(value.task==="files")return Number.isInteger(selected.transport) && selected.transport>=0 && selected.transport<=4
        return true
    }
    function rememberTask(task, target, sessionId, selection) {
        const entry={version:1, task:task, target:String(target).trim().slice(0,512), time:Date.now(), selection:selection || {}}
        if(!validRecent(entry))return
        recentTask=entry
        recentSession=sessionId || ""
        if(settings)settings.setValue("navigation/recentTask",entry)
    }
    function resumeTask() {
        if(!validRecent(recentTask)){pageIndex=8;return}
        openTask(recentTask.task,recentTask)
    }
    function openTask(task, record) {
        if(task==="recent"){resumeTask();return}
        if(!Object.prototype.hasOwnProperty.call(taskPages,task))return
        if(task==="terminal")boardPage.showTerminal()
        if(task==="peripherals")boardPage.showPeripherals()
        if(task==="files" || task==="transfer")transferPage.showTask(task==="transfer")
        if(task==="http" || task==="mqtt")internetPage.showTab(task==="mqtt"?1:0)
        pageIndex=taskPages[task]
        if(record) {
            if(task==="serial")serialPage.restoreTask(record.selection)
            if(task==="network")networkPage.restoreTask(record.selection)
            if(task==="terminal")boardPage.restoreTerminalTask(record.selection,recentSession)
            if(task==="peripherals")boardPage.restorePeripheralsTask(record.selection)
            if(task==="files")transferPage.restoreTask(record.selection)
        }
        if(task==="sample" && !record) {
            sampleReturnPage=8
            Qt.callLater(function(){if(root.pageIndex===9)samplePage.chooseFile()})
        }
    }
    function showToolSettings(componentId) {
        if(pageIndex!==2)toolsReturnPage=pageIndex
        pageIndex=2
        settingsPage.showTools(componentId)
    }
    property bool detailed: false
    property string appVersion: ""
    property int parserSource: 0
    property int parserReturnPage: 0
    property bool parserLinked: false
    property int sampleReturnPage: 8
    function openParser(source) {
        parserReturnPage=pageIndex
        parserSource=source
        parserLinked=true
        pageIndex=1
        const model=(source===1?networkBackend:backend).terminal
        protocolPage.enter(model && typeof model.selectedPacket==="function"?model.selectedPacket():({}))
    }
    readonly property var activeBackend: pageIndex === 3 || (pageIndex === 1 && parserSource === 1) ? networkBackend : backend
    property int pageIndex: 8
    onPageIndexChanged: {
        if(workbenchHelp)workbenchHelp.dismiss()
        if(pageIndex===6 || pageIndex<0 || pageIndex>9)pageIndex=8
    }
    readonly property alias workbenchHelp: hints.router
    C.HelpOverlay {
        id:hints;host:root;parent:Overlay.overlay;popupLayer:Overlay.overlay
        blocked:root.pageIndex===0 && !!serialPage.portNotice
    }
    property bool lightMode: false
    C.PersistentForm {
        settings:root.settings;scope:"window"
        onRestored: if(root.settings && Number(root.settings.value("window/page",0))===6)root.settings.setValue("window/page",0)
        fields:[{key:"parserSource",object:root,property:"parserSource"},
            {key:"lightMode",object:root,property:"lightMode"},{key:"detailed",object:root,property:"detailed"}]
    }
    C.PersistentForm {
        settings:root.settings;scope:"windowV110"
        fields:[{key:"width",object:root,property:"width"},{key:"height",object:root,property:"height"}]
        onRestored: {
            root.width=Math.max(root.minimumWidth,Math.min(root.width,Screen.desktopAvailableWidth-40))
            root.height=Math.max(root.minimumHeight,Math.min(root.height,Screen.desktopAvailableHeight-60))
        }
    }
    visible: true
    width: 860
    height: 570
    minimumWidth: 760
    minimumHeight: 500
    title: "串口工作台 · Serial Studio " + appVersion
    color: C.Theme.background
    font.family: "Microsoft YaHei UI"
    font.pixelSize: 13
    palette.window: C.Theme.panel
    palette.windowText: C.Theme.text
    palette.text: C.Theme.text
    palette.base: C.Theme.consoleBg
    palette.highlight: C.Theme.accent
    palette.highlightedText: C.Theme.background
    function formatBytes(value) {
        return value >= 1000000 ? (value/1000000).toFixed(2) + " M" : value >= 1000 ? (value/1000).toFixed(1) + " K" : String(value)
    }
    Component.onCompleted: {
        C.Theme.dark=lightMode ? false : backend.preferences.dark !== false
        if(settings) {
            restoreOnStartup=settings.value("navigation/restoreOnStartup",false)===true
            const size=Number(settings.value("window/consoleFontSize",14))
            if(Number.isInteger(size) && size>=12 && size<=24)consoleFontSize=size
            const saved=settings.value("navigation/recentTask",null)
            if(validRecent(saved))recentTask=saved
        }
        if(startupPage>=0)pageIndex=startupPage
        else if(restoreOnStartup && recentTask)startupResume.start()
    }
    Timer {
        id:startupResume;interval:16;repeat:true
        onTriggered: {
            if(root.pageIndex!==8){stop();return}
            if(!serialPage.configReady || !networkPage.configReady || !boardPage.configReady ||
                    !transferPage.configReady || !internetPage.configReady)return
            stop();root.resumeTask()
        }
    }
    onLightModeChanged: C.Theme.dark = !lightMode
    C.UpdateNotice {updater:root.updater;catalogUpdater:root.catalogUpdater;onOpenUpdates:{root.openSettings();settingsPage.showUpdates()}}
    FileDialog {
        id: saveDialog; title: "保存当前终端记录"; fileMode: FileDialog.SaveFile
        nameFilters: ["JSON 行日志 (*.jsonl)", "所有文件 (*)"]
        defaultSuffix: "jsonl"
        onAccepted: root.activeBackend.saveLog(selectedFile)
    }
    Connections {
        target: root.backend
        function onNotify(message) { toastLabel.text = message; toastTimer.restart() }
    }
    Connections {
        target: root.networkBackend === root.backend ? null : root.networkBackend
        function onNotify(message) { toastLabel.text = message; toastTimer.restart() }
    }
    C.ToolsDrawer {id:navigation;hostWindow:root;onTaskRequested:function(task){root.openTask(task)}}
        ColumnLayout {
            anchors.fill:parent;anchors.margins:10;spacing:8
            RowLayout {
                Layout.fillWidth: true; Layout.preferredHeight: 34;spacing:8
                C.ActionButton {
                    objectName:"homeButton";text:"∿  SerialStudio";implicitHeight:32
                    Accessible.name:"返回首页";helpText:"回到工作台首页，正在运行的会话保持打开。";onClicked:root.pageIndex=8
                }
                Text {text:"/   "+root.pageTitle;color:C.Theme.muted;font.pixelSize:13}
                Item {Layout.fillWidth:true}
                Rectangle {
                    objectName:"newSerialPortNotice";visible:opacity>0;width:Math.min(260,newPortsLabel.implicitWidth+18);height:25;radius:8
                    opacity:root.pageIndex===0 && serialPage.portNotice ? 1 : 0
                    color:C.Theme.panel;border.color:C.Theme.orange
                    Behavior on opacity {NumberAnimation {duration:150}}
                    Text {id:newPortsLabel;anchors.fill:parent;anchors.leftMargin:8;anchors.rightMargin:8;verticalAlignment:Text.AlignVCenter
                          elide:Text.ElideRight;color:C.Theme.orange;font.pixelSize:11;text:serialPage.portNotice}
                }
                C.ActionButton {
                    objectName:"navigationButton";text:"全部工具";implicitHeight:32
                    helpText:"打开网络收发、离线样本和板载外设。"
                    onClicked:navigation.open()
                }
                C.ActionButton {
                    objectName:"settingsButton";text:"设置";implicitHeight:32
                    helpText:"调整启动、外观、工具链、更新和代理；可返回刚才的工作页。"
                    onClicked:root.openSettings()
                    Rectangle {objectName:"appUpdateDot";visible:root.updater && root.updater.updateAvailable;width:6;height:6;radius:3;color:C.Theme.red;anchors.right:parent.right;anchors.top:parent.top}
                    Rectangle {objectName:"catalogUpdateDot";visible:root.catalogUpdater && root.catalogUpdater.updateAvailable;width:6;height:6;radius:3;color:C.Theme.orange;anchors.right:parent.right;anchors.rightMargin:8;anchors.top:parent.top}
                }
                C.SelectBox {
                    visible: root.pageIndex === 1 && !root.parserLinked; objectName: "parserSource"; implicitWidth: 130
                    model: ["串口来源", "网络来源"]; currentIndex: root.parserSource
                    onActivated: root.parserSource = currentIndex
                }
                C.ActionButton {visible:root.pageIndex===1;text:"返回收发";implicitHeight:32;onClicked:{root.pageIndex=root.parserReturnPage;root.parserLinked=false}}
                C.ActionButton {visible:root.pageIndex===9 && root.sampleReturnPage!==8;text:root.sampleReturnPage===5?"返回文件":"返回解析";implicitHeight:32;onClicked:root.pageIndex=root.sampleReturnPage}
            }
            Rectangle {
                visible: root.detailed && root.pageIndex === 0 && root.height >= 880
                Layout.fillWidth: true; Layout.preferredHeight: 100; radius: 14
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: C.Theme.dark ? "#173a3d" : "#dbf3ed" }
                    GradientStop { position: 1; color: C.Theme.dark ? "#19283c" : "#e8eefb" }
                }
                border.color: C.Theme.dark ? "#294747" : "#cce6df"
                RowLayout {
                    anchors.fill: parent; anchors.margins: 21; spacing: 20
                    ColumnLayout {
                        spacing: 7
                        Text { text: "从 51 到 RK3588，自由连接。"; color: C.Theme.text; font.pixelSize: 20; font.weight: Font.DemiBold }
                        Text { text: "自定义波特率  /  HEX 与文本  /  可扩展协议解析"; color: C.Theme.muted; font.pixelSize: 11 }
                    }
                    Item { Layout.fillWidth: true }
                    Text { text: "01 03\nC5 CD"; color: C.Theme.dark ? "#3e6f78" : "#a2c6c4"; font.family: "Consolas"; font.pixelSize: 23; font.letterSpacing: 4; lineHeight: 1.3; Layout.rightMargin: 6 }
                }
            }
            RowLayout {
                visible: root.detailed && root.height>=650 && (root.pageIndex === 0 || root.pageIndex === 3 || (root.pageIndex===1 && !protocolPage.showData))
                Layout.fillWidth: true; spacing: 12
                C.Metric { Layout.fillWidth: true; caption: "接收数据"; value: root.formatBytes(root.activeBackend.rxBytes); unit: "B" }
                C.Metric { Layout.fillWidth: true; caption: "发送数据"; value: root.formatBytes(root.activeBackend.txBytes); unit: "B"; tint: C.Theme.blue }
                C.Metric { Layout.fillWidth: true; caption: "接收速率"; value: root.formatBytes(root.activeBackend.rxRate); unit: "B/s"; tint: C.Theme.orange }
                C.Metric { Layout.fillWidth: true; caption: "解析 / 错误"; value: root.activeBackend.frameCount + " / " + root.activeBackend.errorCount; unit: "帧 / 次"; tint: C.Theme.red }
            }
            StackLayout {
                Layout.fillWidth: true; Layout.fillHeight: true; currentIndex: root.pageIndex
                Pages.TerminalPage {
                    id:serialPage;backend:root.backend;settings:root.settings;quickCommands:root.quickCommands;discovery:root.discovery
                    detailed:root.detailed;compactRows:true;consoleFontSize:root.consoleFontSize;serialAccess:root.serialAccess;onSaveRequested:saveDialog.open()
                    onParserRequested:root.openParser(0)
                    onTaskUsed:function(target,sessionId,selection){root.rememberTask("serial",target,sessionId,selection)}
                }
                Pages.ProtocolPage {
                    id:protocolPage;backend:root.parserSource===1?root.networkBackend:root.backend
                    settings:root.settings;detailed:root.detailed;scope:root.parserSource===1?"network":"serial";sourceLinked:root.parserLinked
                    sourceName:(root.parserSource===1?"网络来源":"串口来源")+" · "+(backend.portName || "未连接")
                    onOfflineRequested:{root.sampleReturnPage=1;root.pageIndex=9;samplePage.chooseFile()}
                }
                Pages.SettingsPage {
                    id:settingsPage;backend:root.backend;updater:root.updater;catalog:root.catalog;catalogUpdater:root.catalogUpdater
                    settings:root.settings;systemProxy:root.systemProxy;toolManager:root.toolManager;canReturn:root.toolsReturnPage>=0
                    detailed:root.detailed;appVersion:root.appVersion;restoreOnStartup:root.restoreOnStartup
                    recentCaption:root.recentCaption;recentTime:root.recentTime;consoleFontSize:root.consoleFontSize
                    onStartupPreferenceRequested:function(value){root.setStartupPreference(value)}
                    onConsoleFontSizeRequested:function(value){if(!root.settings || root.settings.setValue("window/consoleFontSize",value))root.consoleFontSize=value}
                    onReturnRequested:root.returnFromSettings()
                    onDensityToggleRequested:root.detailed=!root.detailed
                    onThemeToggleRequested:{root.lightMode=C.Theme.dark;C.Theme.dark=!root.lightMode;root.backend.savePreference("dark",C.Theme.dark)}
                }
                Pages.TerminalPage {
                    id:networkPage;backend:root.networkBackend;settings:root.settings;quickCommands:root.quickCommands;discovery:root.discovery
                    detailed:root.detailed;networkMode:true;consoleFontSize:root.consoleFontSize;onSaveRequested:saveDialog.open()
                    onParserRequested:root.openParser(1)
                    onTaskUsed:function(target,sessionId,selection){root.rememberTask("network",target,sessionId,selection)}
                }
                Pages.BoardPage {
                    id:boardPage;controller:root.board;discovery:root.discovery;settings:root.settings;quickCommands:root.quickCommands;detailed:root.detailed
                    serialBackend:root.backend;networkBackend:root.networkBackend;toolManager:root.toolManager;consoleFontSize:root.consoleFontSize
                    onToolSettingsRequested:function(componentId){root.showToolSettings(componentId)}
                    onSerialReturnRequested:root.pageIndex=0
                    onConsoleZoomRequested:function(value){if(!root.settings || root.settings.setValue("window/consoleFontSize",value))root.consoleFontSize=value}
                    onTerminalUsed:function(target,sessionId,selection){root.rememberTask("terminal",target,sessionId,selection)}
                    onPeripheralsUsed:function(target,selection){root.rememberTask("peripherals",target,"",selection)}
                }
                Pages.TransferPage {
                    id:transferPage;controller:root.transfer;files:root.files;settings:root.settings;detailed:root.detailed;toolManager:root.toolManager
                    onToolSettingsRequested:function(componentId){root.showToolSettings(componentId)}
                    onTaskUsed:function(task,target,selection){root.rememberTask(task,target,"",selection)}
                    onSampleRequested:function(bytes,name,truncated){
                        if(root.offlineSample && root.offlineSample.openSample(bytes,name,truncated)) {
                            root.sampleReturnPage=5;root.pageIndex=9;samplePage.showSample()
                        }
                    }
                }
                Item {}
                Pages.InternetPage {
                    id:internetPage;web:root.web;mqtt:root.mqtt;settings:root.settings;quickCommands:root.quickCommands;detailed:root.detailed
                    onTaskUsed:function(task,target,selection){root.rememberTask(task,target,"",selection)}
                }
                Pages.HomePage {
                    serialTarget:serialPage.boardAlias ? serialPage.boardAlias+" · "+serialPage.selectedPort : serialPage.selectedPort || "未选择串口"
                    serialStatus:serialPage.baudText+" bps · "+serialPage.serialState
                    terminalTarget:boardPage.terminalTarget;terminalStatus:boardPage.terminalTaskStatus
                    fileTarget:transferPage.browserTarget;fileStatus:transferPage.browserStatus
                    recentTarget:root.recentCaption;recentStatus:root.recentTime
                    onTaskRequested:function(task){root.openTask(task)}
                }
                Pages.DataPanel {
                    id:samplePage;objectName:"offlineSamplePage";workspace:root.offlineSample;settings:root.settings;scope:"offline";offline:true
                    onSampleOpened:function(target){root.rememberTask("sample",target,"",{})}
                }
            }
            RowLayout {
                Layout.fillWidth: true; Layout.preferredHeight: 14
                Text {
                    text: root.settings && root.settings.error ? root.settings.error : root.pageIndex===8 ? "工作台首页" :
                          (root.pageIndex===0 || root.pageIndex===3 || root.pageIndex===1) ? root.activeBackend.lastError || root.activeBackend.status : ""
                    color: C.Theme.muted; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true
                }
                Text { visible:root.pageIndex===8;text:"启动行为可在设置中更改"; color:C.Theme.muted; font.pixelSize:11 }
                Text {
                    objectName:"serialPayloadPreview";visible:root.pageIndex===0 && !!serialPage.txSummary
                    Layout.maximumWidth:Math.floor(root.width*0.64);elide:Text.ElideRight
                    text:serialPage.txPreview.ok?"待发 "+serialPage.txSummary:serialPage.txSummary
                    color:serialPage.txPreview.error?C.Theme.orange:C.Theme.muted;font.pixelSize:11
                }
                C.ActionButton { visible:root.pageIndex===0 || root.pageIndex===3 || root.pageIndex===1;text:"重置统计";implicitHeight:24;implicitWidth:68;font.pixelSize:10;onClicked:root.activeBackend.resetStats() }
            }
        }
    Rectangle {
        visible: toastTimer.running
        anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 42
        width: Math.min(root.width-80, toastLabel.implicitWidth+36); height: toastLabel.implicitHeight+24
        radius: 10; color: C.Theme.raised; border.color: C.Theme.accent
        Text { id: toastLabel; anchors.centerIn: parent; width: Math.min(implicitWidth, root.width-120); wrapMode: Text.Wrap; color: C.Theme.text; font.pixelSize: 12 }
        Timer { id: toastTimer; interval: 3500 }
    }
}

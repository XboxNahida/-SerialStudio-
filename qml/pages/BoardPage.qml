import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Dialogs
import SerialStudio.Terminal 1.0
import "../components" as C

Item {
    id: root
    objectName:"boardPage"
    required property var controller
    required property var serialBackend
    required property var networkBackend
    property var settings: null
    property var quickCommands: null
    property var discovery: null
    property var toolManager: null
    signal toolSettingsRequested(string componentId)
    signal serialReturnRequested()
    signal consoleZoomRequested(int value)
    property bool detailed: false
    property bool advanced: false
    property int consoleFontSize: 14
    property string pendingAdbSerial: ""
    property string selectedPort: ""
    readonly property bool interactive: bus.currentIndex===3
    property int lastPeripheral: 0
    function showTerminal() {bus.currentIndex=3}
    function showPeripherals() {if(interactive)bus.currentIndex=lastPeripheral}
    readonly property bool configReady: !settings || boardForm.ready
    property bool terminalModeChosen: false
    property bool choosingTerminalMode: false
    property bool pickingNewTerminal: false
    property bool terminalSearching: false
    property string pasteSession: ""
    property string pasteError: ""
    property bool handoffAttempt: false
    property var pasteOwner: null
    property string pasteOriginal: ""
    property string pasteInitial: ""
    readonly property bool terminalPicker: interactive && (pickingNewTerminal || (!terminal?.active && !terminal?.canReopen && (!terminalModeChosen || choosingTerminalMode)))
    readonly property string terminalTarget: terminal && terminal.targetTitle ? terminal.targetTitle :
        terminal && terminal.active && terminal.connectionSummary ? terminal.connectionSummary.split(" · 系统路由")[0] :
        terminalTransport==="serial" ? selectedPort || "未选择端口" : terminalTransport==="adb" ? pendingAdbSerial || "未选择 ADB 设备" :
        terminalTransport==="ssh" ? sshHost.text ? sshUser.text+"@"+sshHost.text : "未设置 SSH 主机" : terminalMode.currentText
    readonly property string terminalTaskStatus: (terminalTransport==="ssh"?"SSH":terminalTransport==="adb"?"ADB":terminalTransport==="serial"?"串口 Shell":"本机终端") +
        (terminal && terminal.active ? " · 会话运行中" : " · 未打开")
    readonly property bool terminalOffline: sessionEditable && (
        terminalTransport==="serial" && !!selectedPort && !serialBackend.ports.some(port=>port.name===selectedPort) ||
        terminalTransport==="adb" && !!pendingAdbSerial && !!adb && adb.ready && !adb.scanning &&
        !adb.devices.some(device=>device.serial===pendingAdbSerial && device.state==="device"))
    signal terminalUsed(string target, string sessionId, var selection)
    signal peripheralsUsed(string target, var selection)
    function rememberTerminal() {
        if(!terminal?.active)return
        terminalUsed(terminalTarget,terminal.sessionId || "",terminal.targetSelection || {system:terminalMode.currentIndex,transport:terminalTransport,
            presentation:presentation.currentIndex, host:sshHost.text,user:sshUser.text,sshPort:sshPort.text,
            serial:pendingAdbSerial,port:selectedPort,baud:terminalBaud.text})
    }
    function restoreTerminalTask(selection, sessionId) {
        showTerminal()
        if(sessionId && controller && typeof controller.selectTerminalSession==="function" && controller.selectTerminalSession(sessionId))return
        if(!selection || !Number.isInteger(selection.system) || selection.system<0 || selection.system>3 ||
                ["local","ssh","adb","serial"].indexOf(selection.transport)<0)return
        terminalModeChosen=true;choosingTerminalMode=false
        if(terminal && (terminal.active || terminal.canReopen)) {
            if(!controller || typeof controller.newTerminal!=="function")return
            controller.newTerminal()
        }
        terminalMode.currentIndex=selection.system
        const index=connectionOptions.findIndex(option=>option.value===selection.transport)
        if(index>=0)terminalConnection.currentIndex=index
        if(selection.transport!=="serial" && (selection.presentation===0 || selection.presentation===1))presentation.currentIndex=selection.presentation
        if(selection.transport==="ssh") {
            if(typeof selection.host==="string")sshHost.text=selection.host
            if(typeof selection.user==="string")sshUser.text=selection.user
            if(typeof selection.sshPort==="string")sshPort.text=selection.sshPort
        }
        if(selection.transport==="adb" && typeof selection.serial==="string")selectAdbSerial(selection.serial,true)
        if(selection.transport==="serial") {
            if(typeof selection.port==="string")selectedPort=selection.port
            if(typeof selection.baud==="string")terminalBaud.text=selection.baud
        }
    }
    function restorePeripheralsTask(selection) {
        if(!selection || (controller && controller.busy))return
        if(Number.isInteger(selection.bus) && selection.bus>=0 && selection.bus<3)bus.currentIndex=selection.bus
        if(Number.isInteger(selection.source) && selection.source>=0 && selection.source<3)source.currentIndex=selection.source
    }
    Connections {target:bus;function onCurrentIndexChanged(){if(bus.currentIndex>=0 && bus.currentIndex<3)root.lastPeripheral=bus.currentIndex}}
    readonly property var connectionOptions: terminalMode.currentIndex===0 ? [{label:"网络 · SSH",value:"ssh"},{label:"USB / 网络 · ADB",value:"adb"},{label:"有线 · 串口",value:"serial"}] : terminalMode.currentIndex===3 ? [{label:"USB / 网络 · ADB",value:"adb"},{label:"网络 · SSH",value:"ssh"},{label:"有线 · 串口",value:"serial"}] : [{label:"本机终端",value:"local"},{label:"网络 · SSH",value:"ssh"},{label:"有线 · 串口",value:"serial"}]
    readonly property string terminalTransport: connectionOptions[terminalConnection.currentIndex] ? connectionOptions[terminalConnection.currentIndex].value : ""
    readonly property bool showSshConfig: interactive ? terminalTransport==="ssh" && sessionEditable : source.currentIndex===2
    readonly property bool sessionEditable: !interactive || !root.terminal || !root.terminal.active && !root.terminal.canReopen && !root.controller?.serialHandoffPending
    readonly property bool ownSerialPort: terminalTransport==="serial" && !!selectedPort && serialBackend.connected &&
        serialBackend.portName.toUpperCase()===selectedPort.toUpperCase()
    readonly property var previousTerminalTarget: terminal?.targetSelection || ({})
    readonly property bool reopenNeedsHandoff: terminal?.canReopen===true && previousTerminalTarget.transport==="serial" &&
        !!previousTerminalTarget.port && serialBackend.connected && serialBackend.portName.toUpperCase()===previousTerminalTarget.port.toUpperCase()
    readonly property bool externalTerminal: !!terminal && terminal.active && terminal.embedded===false
    readonly property bool terminalHasScreen: canInteract || !!terminal && !!terminal.canReopen && terminal.embedded===true
    function chooseTerminalMode(kind) {
        if(pickingNewTerminal && controller){pickingNewTerminal=false;controller.newTerminal()}
        terminalMode.currentIndex=kind==="local" ? 1 : kind==="adb" ? 3 : 0
        terminalConnection.currentIndex=connectionOptions.findIndex(option=>option.value===kind)
        terminalModeChosen=true;choosingTerminalMode=false
        if(settings)settings.setValue("board/terminalChoice",kind)
    }
    function selectAdbSerial(serial,save) {
        pendingAdbSerial=serial || ""
        if(root.adb)root.adb.selectedSerial=pendingAdbSerial
        if(save && root.settings)root.settings.setValue("board/adbSerial",pendingAdbSerial)
    }
    function restoreAdbSelection() {
        if(root.adb)root.adb.executablePath=adbPath.text
        const serial=root.settings ? root.settings.value("board/adbSerial","") : pendingAdbSerial
        selectAdbSerial(serial,false)
    }
    function utf8Hex(value) {
        return encodeURIComponent(value).replace(/%([0-9A-F]{2})|([^%])/g,function(match,hex,ascii) {
            return (hex || ascii.charCodeAt(0).toString(16).padStart(2,"0")).toUpperCase()+" "
        }).trim()
    }
    function fillBusQuick(entry,panel) {
        try {
            let value
            if(entry.hex) {
                const compact=String(entry.text || "").replace(/\s/g,"")
                if(compact.length%2 || !/^[0-9a-fA-F]*$/.test(compact))throw new Error("HEX 内容必须为完整字节")
                value=(compact.match(/../g)||[]).join(" ").toUpperCase()
            } else value=utf8Hex(entry.text || "")
            const newline=utf8Hex(entry.newline || "")
            tx.text=[value,newline].filter(function(part){return part.length>0}).join(" ")
            panel.localError=""
        } catch(error) {panel.localError="无法填入："+error.message}
    }
    function useDevice(device) {
        bus.currentIndex=3
        terminalModeChosen=true;choosingTerminalMode=false
        if(device.type==="adb"){
            const config=device.config || device
            terminalMode.currentIndex=3
            terminalConnection.currentIndex=0
            if(config.adb){adbPath.text=config.adb;if(root.adb)root.adb.executablePath=config.adb}
            selectAdbSerial(config.serial || device.address,true)
        }
        else {const config=device.config||device;terminalMode.currentIndex=0;terminalConnection.currentIndex=0;sshHost.text=config.host||device.address;if(config.port)sshPort.text=String(config.port)}
    }
    C.PersistentForm {
        id: boardForm
        settings: root.settings; scope: "board"
        onRestored: {
            if(bus.currentIndex<0 || bus.currentIndex>=3)bus.currentIndex=3
            root.terminalModeChosen=!!root.settings && (root.settings.value("board/terminalChoice",null)!==null ||
                root.settings.value("board/terminal",null)!==null)
            root.restoreAdbSelection()
            root.restoreTerminal()
        }
        fields:[{key:"source",object:source,property:"currentIndex"},{key:"bus",object:bus,property:"currentIndex"},
            {key:"i2c",object:i2cBus,property:"text"},{key:"address",object:address,property:"text"},
            {key:"spi",object:spiDevice,property:"text"},{key:"spiMode",object:spiMode,property:"currentIndex"},
            {key:"speed",object:speed,property:"text"},{key:"usbOp",object:usbOp,property:"currentIndex"},
            {key:"vid",object:vid,property:"text"},{key:"pid",object:pid,property:"text"},
            {key:"interface",object:usbInterface,property:"text"},{key:"endpoint",object:endpoint,property:"text"},
            {key:"usbBus",object:usbBus,property:"text"},{key:"usbAddress",object:usbAddress,property:"text"},
            {key:"tx",object:tx,property:"text"},{key:"read",object:readCount,property:"text"},
            {key:"terminal",object:terminalMode,property:"currentIndex"},{key:"presentation",object:presentation,property:"currentIndex"},
            {key:"connection",object:terminalConnection,property:"currentIndex"},
            {key:"serialPort",object:root,property:"selectedPort"},{key:"baud",object:terminalBaud,property:"text"},
            {key:"dataBits",object:terminalBits,property:"currentIndex"},{key:"parity",object:terminalParity,property:"currentIndex"},
            {key:"stopBits",object:terminalStop,property:"currentIndex"},{key:"flow",object:terminalFlow,property:"currentIndex"},
            {key:"host",object:sshHost,property:"text"},{key:"user",object:sshUser,property:"text"},
            {key:"port",object:sshPort,property:"text"},{key:"identityPath",object:sshKey,property:"text"},
            {key:"adbPath",object:adbPath,property:"text"},{key:"advanced",object:root,property:"advanced"}]
    }
    readonly property var terminal: controller ? controller.terminal : null
    function restoreTerminal() {
        if(terminal && terminal.mode>=0) {
            terminalMode.currentIndex=terminal.mode
            presentation.currentIndex=terminal.embedded?0:1
            const protocol=terminal.transport || (terminal.mode===0?"ssh":terminal.mode===3?"adb":"local")
            for(let i=0;i<connectionOptions.length;i++)if(connectionOptions[i].value===protocol)terminalConnection.currentIndex=i
        }
    }
    function clearTerminalTransient() {
        terminalSearching=false;pasteError="";terminalView.clearSearch()
        if(pasteDialog.visible)pasteDialog.close()
    }
    onTerminalChanged: {restoreTerminal();clearTerminalTransient()}
    onInteractiveChanged: if(interactive)restoreTerminal()
    onTerminalTransportChanged: if(terminalTransport==="serial")presentation.currentIndex=0
    readonly property bool canInteract: terminal && terminal.active && terminal.embedded===true
    Connections {
        target:root.terminal;ignoreUnknownSignals:true
        function onChanged(){
            if(pasteDialog.visible && (!root.canInteract || root.terminal.sessionId!==root.pasteSession))pasteDialog.close()
        }
    }
    function focusTerminal() {
        if(root.visible && root.interactive && root.terminalHasScreen && !root.terminalSearching && !boardDrawer.visible && !pasteDialog.visible)
            terminalView.forceActiveFocus()
    }
    function startTerminalSearch() {
        if(!terminalHasScreen)return
        terminalSearching=true
        terminalView.findText(terminalSearchInput.text)
        terminalSearchInput.forceActiveFocus()
        terminalSearchInput.selectAll()
    }
    function stopTerminalSearch() {
        terminalSearching=false;terminalView.clearSearch();terminalView.backToLive()
        Qt.callLater(focusTerminal)
    }
    onCanInteractChanged: if(canInteract)Qt.callLater(focusTerminal)
    onVisibleChanged: if(visible && canInteract)Qt.callLater(focusTerminal)
    readonly property var adb: terminal ? terminal.adb : null
    onAdbChanged: if(root.adb && pendingAdbSerial)root.adb.selectedSerial=pendingAdbSerial
    Connections {
        target: root.adb; ignoreUnknownSignals: true
        function onChanged() {
            if(boardForm.ready && !boardForm.restoring && root.adb.ready && !root.adb.scanning && root.adb.selectedSerial!==pendingAdbSerial)
                root.selectAdbSerial(root.adb.selectedSerial,true)
        }
    }
    Binding { target: root.adb; property: "enabled"; value: root.visible && root.interactive && root.terminalTransport==="adb"; when: root.adb!==null }
    Timer {interval:3000;repeat:true;running:root.visible && root.interactive && root.terminalTransport==="serial";onTriggered:root.serialBackend.refreshPorts()}
    FileDialog {
        id: adbDialog; title: "选择 Android platform-tools 中的 adb.exe"; nameFilters: ["ADB 工具 (adb.exe)"]
        onAccepted: if(root.adb) { root.adb.executablePath=selectedFile.toString(); adbPath.text=root.adb.executablePath }
    }
    function sshConfig() { return {host:sshHost.text, user:sshUser.text, port:Number(sshPort.text), key:sshKey.text,presentation:presentation.currentIndex===0?"qt":"computer"} }
    function openTerminal() {
        if(!root.controller)return
        if(interactive && terminalPicker)return
        handoffAttempt=false
        if(interactive && ownSerialPort){showSerialHandoff(selectedPort,terminalMode.currentIndex);return}
        if(!interactive || (terminalMode.currentIndex===0 && terminalTransport==="ssh")){
            if(root.controller.openTerminal(sshConfig()) && interactive && terminal)rememberTerminal()
            return
        }
        if(!terminal)return
        let config={transport:terminalTransport,presentation:presentation.currentIndex===0?"qt":"computer"}
        if(terminalTransport==="ssh")config=Object.assign(sshConfig(),config)
        if(terminalTransport==="adb"){
            if(!root.adb || !root.adb.ready || root.adb.scanning)return
            config.adb=root.adb.resolvedPath;config.serial=root.adb.selectedSerial
        }
        if(terminalTransport==="serial")Object.assign(config,{port:selectedPort,baud:Number(terminalBaud.text),dataBits:8-terminalBits.currentIndex,
            parity:[0,2,3,4,5][terminalParity.currentIndex],stopBits:[1,2,3][terminalStop.currentIndex],flow:terminalFlow.currentIndex,presentation:"qt"})
        if(terminal.open(terminalMode.currentIndex,config))rememberTerminal()
    }
    function showSerialHandoff(port,mode) {
        handoffDialog.session=serialBackend.sessionId || "";handoffDialog.port=port;handoffDialog.mode=mode;handoffDialog.open()
    }
    Connections {
        target:root.controller;ignoreUnknownSignals:true
        function onHandoffChanged(){if(root.handoffAttempt && !root.controller.serialHandoffPending && root.terminal?.active)root.rememberTerminal()}
    }
    function fillSystemOverview() {
        if(root.terminal && root.terminal.active)root.terminal.fill([
            "uname -a; cat /etc/os-release; id; ip -br addr",
            "Get-ComputerInfo; Get-NetIPConfiguration",
            "ver & systeminfo & ipconfig",
            "getprop ro.product.model; uname -a; id; ip addr"][terminalMode.currentIndex])
    }
    readonly property int commandSystem: root.previousTerminalTarget.system ?? terminalMode.currentIndex
    CommandAssistant { id: assistant; controller: root.terminal; repository: root.quickCommands; selectedMode:root.commandSystem;targetLabel:root.terminalTarget }
    TerminalCommandsPanel {
        id:commandsPanel;controller:root.terminal;repository:root.quickCommands;selectedMode:root.commandSystem;targetLabel:root.terminalTarget
        onFullLibraryRequested:assistant.showFor(root.commandSystem)
        onClosed:Qt.callLater(root.focusTerminal)
    }
    Dialog {
        id:closeTerminalDialog;title:"删除终端标签？";modal:true;anchors.centerIn:Overlay.overlay;width:Math.min(460,root.width-32)
        standardButtons:Dialog.Ok | Dialog.Cancel
        property var target: null
        onAboutToShow:target=root.terminal
        onAccepted:if(root.terminal===target && !target.active)root.controller.closeTerminal(root.controller.terminalIndex)
        contentItem:Text {wrapMode:Text.Wrap;color:C.Theme.text;text:"该标签的保留输出将被移除。"}
    }
    Dialog {
        id:handoffDialog;objectName:"terminalSerialHandoff";title:"串口正在收发工作台使用"
        modal:true;anchors.centerIn:Overlay.overlay;width:Math.min(500,root.width-32)
        property string session
        property string port
        property int mode
        contentItem:ColumnLayout {
            Text {Layout.fillWidth:true;wrapMode:Text.Wrap;color:C.Theme.text;text:handoffDialog.port+" 将先断开串口收发和定时发送，再用原通信参数打开串口 Shell。原记录保留；交接间隙的数据无法恢复。"}
            RowLayout {
                Item {Layout.fillWidth:true}
                C.ActionButton {text:"取消";onClicked:handoffDialog.close()}
                C.ActionButton {text:"返回原会话";onClicked:{handoffDialog.close();root.serialReturnRequested()}}
                C.ActionButton {
                    objectName:"confirmSerialHandoff";text:"交接并打开";primary:true
                    enabled:!!handoffDialog.session && root.serialBackend.sessionId===handoffDialog.session
                    onClicked:{root.handoffAttempt=true;root.controller.handoffSerial(handoffDialog.port,handoffDialog.session,handoffDialog.mode);handoffDialog.close()}
                }
            }
        }
    }
    Dialog {
        id:pasteDialog;objectName:"terminalPasteDialog";title:"粘贴前检查"
        modal:true;anchors.centerIn:Overlay.overlay;width:Math.min(570,root.width-32)
        onClosed:{terminalView.cancelPaste();root.pasteOriginal="";root.pasteInitial="";pasteEdit.text="";Qt.callLater(root.focusTerminal)}
        contentItem:ColumnLayout {
            spacing:8
            Text {Layout.fillWidth:true;wrapMode:Text.Wrap;color:C.Theme.text;text:"目标："+root.terminalTarget+" · "+pasteEdit.text.replace(/\r\n|\r/g,"\n").replace(/\n$/,"").split("\n").length+" 行 · "+(/[\r\n]$/.test(pasteEdit.text)?"含末尾换行":"无末尾换行")}
            ScrollView {
                Layout.fillWidth:true;Layout.preferredHeight:130;contentWidth:availableWidth;clip:true
                TextArea {id:pasteEdit;objectName:"terminalPasteText";textFormat:TextEdit.PlainText;selectByMouse:true;wrapMode:TextEdit.WrapAnywhere;color:C.Theme.text;font.family:"Consolas";background:Rectangle {color:C.Theme.consoleBg;border.color:C.Theme.line;radius:7}}
            }
            Text {Layout.fillWidth:true;wrapMode:Text.Wrap;color:C.Theme.orange;text:"粘贴含换行的文本可能立即执行前面的行。请先核对内容。"}
            RowLayout {
                Layout.fillWidth:true
                CheckBox {id:stripPaste;objectName:"terminalStripPaste";text:"去掉末尾换行";palette.windowText:C.Theme.text}
                Item {Layout.fillWidth:true}
                C.ActionButton {text:"取消";onClicked:pasteDialog.close()}
                C.ActionButton {
                    objectName:"terminalConfirmPaste";primary:true;text:stripPaste.checked?"去掉末尾换行后粘贴":"按原文粘贴"
                    enabled:!!pasteEdit.text && root.canInteract && root.terminal===root.pasteOwner && root.terminal.sessionId===root.pasteSession
                    onClicked:{
                        terminalView.confirmPaste(pasteEdit.text===root.pasteInitial?root.pasteOriginal:pasteEdit.text,stripPaste.checked)
                        pasteDialog.close()
                    }
                }
            }
        }
    }
    function request() {
        if (bus.currentIndex === 0)
            return {bus:"i2c", op:"transfer", device:Number(i2cBus.text), address:parseInt(address.text,16), tx:tx.text, read:Number(readCount.text)}
        if (bus.currentIndex === 1)
            return {bus:"spi", op:"transfer", device:spiDevice.text, mode:spiMode.currentIndex, speed:Number(speed.text), tx:tx.text, read:0}
        if (bus.currentIndex === 2) {
            if (usbOp.currentIndex === 0) return {bus:"usb",op:"list"}
            return {bus:"usb", op:usbOp.currentIndex === 1 ? "read" : "write", vid:parseInt(vid.text,16), pid:parseInt(pid.text,16),
                    interface:Number(usbInterface.text), endpoint:parseInt(endpoint.text,16), tx:tx.text, read:Number(readCount.text), timeout:1000,
                    usb_bus:Number(usbBus.text), usb_address:Number(usbAddress.text)}
        }
        return {bus:"system",op:"info"}
    }
    Drawer {
        id:boardDrawer;objectName:"boardDrawer";parent:root
        width:Math.min(390,root.width-32);height:root.height;edge:Qt.LeftEdge
        background:Rectangle {color:C.Theme.panel;border.color:C.Theme.line}
        ScrollView {
        objectName:"boardDrawerScroll";anchors.fill:parent;contentWidth:availableWidth;clip:true
        ColumnLayout {
        width:parent.width;spacing:8
        C.Panel {
            Layout.fillWidth:true;implicitHeight:boardConfigColumn.implicitHeight+24
            Item {
                anchors.fill: parent; anchors.margins: 12
                ColumnLayout {
                    id:boardConfigColumn
                    width: parent.width; spacing: 9
                    RowLayout {
                        Text { text: "连接与板端配置"; color: C.Theme.text; font.pixelSize: 16; font.weight: Font.DemiBold }
                        Item {Layout.fillWidth:true}
                        C.ActionButton {text:"完成";implicitHeight:28;onClicked:boardDrawer.close()}
                    }
                    Text { text: "功能"; color: C.Theme.muted; font.pixelSize: 12 }
                    C.SelectBox { id: bus; objectName: "boardBus"; Layout.fillWidth: true; currentIndex: 3; model: ["I²C / IIC", "SPI", "USB", "系统交互终端"]; enabled: !root.controller || !root.controller.busy }
                    Text { visible: !root.interactive; text: "板端操作通过"; color: C.Theme.muted; font.pixelSize: 12 }
                    C.SelectBox { id: source; objectName: "boardSource"; visible: !root.interactive; Layout.fillWidth: true; currentIndex: 2; model: ["当前串口桥接", "当前网络桥接", "SSH · Linux 终端"]; enabled: !root.controller || !root.controller.busy }
                    Text {
                        visible: !root.interactive
                        Layout.fillWidth: true; wrapMode: Text.Wrap; color: C.Theme.subtle; font.pixelSize: 10
                        text: source.currentIndex === 0 ? root.serialBackend.status : source.currentIndex === 1 ? root.networkBackend.status : "板端需 Python 3；APP 操作使用 SSH 密钥认证"
                    }
                    Text { visible: root.interactive; Layout.fillWidth: true; wrapMode: Text.Wrap; text: "选择目标系统与连接方式。网线、Wi-Fi 和 USB 网卡均可通过 SSH 连接。"; color: C.Theme.muted; font.pixelSize: 11 }
                    ColumnLayout {
                        visible: bus.currentIndex === 0; Layout.fillWidth: true; spacing: 7
                        Text { text: "I²C 总线编号 / 7 位地址 HEX"; color: C.Theme.muted; font.pixelSize: 11 }
                        RowLayout {
                            C.InputBox { id: i2cBus; text: "1"; Layout.fillWidth: true; implicitWidth: 70; validator: IntValidator { bottom: 0; top: 255 } }
                            C.InputBox { id: address; text: "50"; Layout.fillWidth: true; implicitWidth: 70; validator: RegularExpressionValidator { regularExpression: /[0-7]?[0-9a-fA-F]/ } }
                        }
                        Text { text: "先写后读在同一次 I²C 事务中完成"; color: C.Theme.subtle; font.pixelSize: 10 }
                    }
                    ColumnLayout {
                        visible: bus.currentIndex === 1; Layout.fillWidth: true; spacing: 7
                        Text { text: "SPI 设备 / 模式 / 频率 Hz"; color: C.Theme.muted; font.pixelSize: 11 }
                        C.InputBox { id: spiDevice; text: "/dev/spidev0.0"; Layout.fillWidth: true }
                        RowLayout {
                            C.SelectBox { id: spiMode; model: ["Mode 0","Mode 1","Mode 2","Mode 3"]; implicitWidth: 95 }
                            C.InputBox { id: speed; text: "1000000"; Layout.fillWidth: true; implicitWidth: 100; validator: IntValidator { bottom: 1; top: 100000000 } }
                        }
                        Text { Layout.fillWidth: true; wrapMode: Text.Wrap; text: "8 位全双工，收发等长；读取可发送 FF 产生时钟。"; color: C.Theme.subtle; font.pixelSize: 10 }
                    }
                    ColumnLayout {
                        visible: bus.currentIndex === 2; Layout.fillWidth: true; spacing: 7
                        C.SelectBox { id: usbOp; objectName: "usbOperation"; Layout.fillWidth: true; model: ["枚举板端 USB", "读取 IN 端点", "写入 OUT 端点"] }
                        GridLayout {
                            visible: usbOp.currentIndex > 0; Layout.fillWidth: true; columns: 2
                            Text { text: "VID / HEX"; color: C.Theme.muted; font.pixelSize: 11 }
                            Text { text: "PID / HEX"; color: C.Theme.muted; font.pixelSize: 11 }
                            C.InputBox { id: vid; text: "1234"; Layout.fillWidth: true; implicitWidth: 80 }
                            C.InputBox { id: pid; text: "5678"; Layout.fillWidth: true; implicitWidth: 80 }
                            Text { text: "接口编号"; color: C.Theme.muted; font.pixelSize: 11 }
                            Text { text: "端点 / HEX"; color: C.Theme.muted; font.pixelSize: 11 }
                            C.InputBox { id: usbInterface; text: "0"; Layout.fillWidth: true; implicitWidth: 80 }
                            C.InputBox { id: endpoint; text: usbOp.currentIndex === 1 ? "81" : "01"; Layout.fillWidth: true; implicitWidth: 80 }
                            Text { text: "总线（0 不限）"; color: C.Theme.muted; font.pixelSize: 11 }
                            Text { text: "地址（0 不限）"; color: C.Theme.muted; font.pixelSize: 11 }
                            C.InputBox { id: usbBus; text: "0"; Layout.fillWidth: true; implicitWidth: 80 }
                            C.InputBox { id: usbAddress; text: "0"; Layout.fillWidth: true; implicitWidth: 80 }
                        }
                        Text { Layout.fillWidth: true; wrapMode: Text.Wrap; text: "枚举使用 sysfs；端点读写需 PyUSB/libusb 和设备权限，不自动解绑驱动。"; color: C.Theme.subtle; font.pixelSize: 10 }
                    }
                    Text { visible: bus.currentIndex < 2 || (bus.currentIndex === 2 && usbOp.currentIndex === 2); text: "写入 / MOSI 数据 · HEX"; color: C.Theme.muted; font.pixelSize: 11 }
                    C.InputBox { id: tx; objectName: "boardTx"; visible: bus.currentIndex < 2 || (bus.currentIndex === 2 && usbOp.currentIndex === 2); text: "00"; Layout.fillWidth: true; placeholderText: "可留空，只读取 I²C" }
                    C.QuickSendPanel { id:busQuick; objectName:"boardBusQuick"; Layout.fillWidth: true; visible: bus.currentIndex<3; repository:root.quickCommands; scope:["board-i2c","board-spi","board-usb"][Math.max(0,Math.min(bus.currentIndex,2))]; expanded:false; onChosen:function(text){root.fillBusQuick(selectedEntry,busQuick)} }
                    Text { visible: bus.currentIndex === 0 || (bus.currentIndex === 2 && usbOp.currentIndex === 1); text: "读取字节数 · 0–4096"; color: C.Theme.muted; font.pixelSize: 11 }
                    C.InputBox { id: readCount; visible: bus.currentIndex === 0 || (bus.currentIndex === 2 && usbOp.currentIndex === 1); text: "1"; Layout.fillWidth: true; validator: IntValidator { bottom: 0; top: 4096 } }
                }
            }
        }
            C.Panel {
                visible: root.interactive || root.showSshConfig
                Layout.fillWidth: true; implicitHeight:terminalConfigColumn.implicitHeight+24
                Item {
                    objectName:"boardTerminalConfig"
                    anchors.fill: parent; anchors.margins: 12
                ColumnLayout {
                    id:terminalConfigColumn
                    width: parent.width; spacing: 9
                    RowLayout {
                        Text { text: root.interactive ? "终端连接" : "SSH 板端操作连接"; color: C.Theme.text; font.pixelSize: 16; font.weight: Font.DemiBold }
                        Item { Layout.fillWidth: true }
                    }
                    RowLayout {
                        visible: root.interactive
                        C.SelectBox { id: terminalMode; objectName: "terminalMode"; enabled:root.sessionEditable; Layout.fillWidth: true; model: ["Linux","Windows · PowerShell","Windows · CMD","Android"]; onCurrentIndexChanged: if(root.sessionEditable)terminalConnection.currentIndex=0 }
                    }
                    C.SelectBox {id:terminalConnection;objectName:"terminalConnection";visible:root.interactive;Layout.fillWidth:true;model:root.connectionOptions;textRole:"label";enabled:root.sessionEditable}
                    RowLayout {
                        C.SelectBox { id:presentation; objectName:"terminalPresentation"; visible:root.interactive && root.advanced && root.terminalTransport!=="serial"; Layout.fillWidth:true; model:["Qt 内置交互终端","电脑终端窗口"]; enabled:root.sessionEditable }
                        C.ActionButton { objectName:"boardAdvancedButton";text:root.advanced?"收起高级":"高级"; implicitHeight:30; onClicked:root.advanced=!root.advanced }
                    }
                    Text { visible:root.interactive && !root.sessionEditable; Layout.fillWidth:true; text:"当前会话已连接。更改连接请先关闭会话，或点击主界面“新建终端”。"; wrapMode:Text.Wrap; color:C.Theme.accent; font.pixelSize:11 }
                    Text { objectName:"terminalConnectionSummary"; visible:root.interactive && !root.sessionEditable; Layout.fillWidth:true; text:"当前会话："+(root.terminal && root.terminal.connectionSummary || ""); wrapMode:Text.Wrap; textFormat:Text.PlainText; color:C.Theme.text; font.pixelSize:12 }
                    C.NetworkTargets {
                        visible:root.showSshConfig;Layout.fillWidth:true
                        enabled:root.sessionEditable
                        discovery:root.discovery;settings:root.settings;advanced:root.advanced;protocol:"ssh"
                        host:sshHost.text;port:Number(sshPort.text)
                        onTargetChosen:function(device){const config=device.config || device;sshHost.text=config.host || device.address;if(config.port)sshPort.text=String(config.port)}
                    }
                    RowLayout {
                        visible: root.showSshConfig; enabled:root.sessionEditable
                        C.InputBox { id: sshHost; objectName: "sshHost"; placeholderText: "板端 IP / 主机名"; Layout.fillWidth: true; implicitWidth: 160 }
                        C.InputBox { id: sshUser; text: "root"; placeholderText: "用户名"; Layout.preferredWidth: 105 }
                        C.InputBox { id: sshPort; visible:root.advanced; text: "22"; Layout.preferredWidth: 65; validator: IntValidator { bottom: 1; top: 65535 } }
                    }
                    C.InputBox { id: sshKey; enabled:root.sessionEditable; visible: root.advanced && root.showSshConfig; placeholderText: "SSH 私钥路径（可选；也可用默认密钥 / ssh-agent）"; Layout.fillWidth: true }
                    ColumnLayout {
                        visible:root.interactive && root.terminalTransport==="serial" && root.sessionEditable
                        Layout.fillWidth:true
                        RowLayout {
                            C.SelectBox {
                                objectName:"terminalSerialPort";Layout.fillWidth:true;model:root.serialBackend.ports;textRole:"label"
                                currentIndex:{for(let i=0;i<count;i++)if(model[i].name===root.selectedPort)return i;return -1}
                                displayText:currentIndex>=0?currentText:(root.selectedPort || "选择调试串口")
                                popup.onAboutToShow:root.serialBackend.refreshPorts()
                                onActivated:function(index){root.selectedPort=model[index].name}
                            }
                            C.ActionButton {text:"刷新";onClicked:root.serialBackend.refreshPorts()}
                        }
                        C.InputBox {id:terminalBaud;objectName:"terminalSerialBaud";Layout.fillWidth:true;text:"115200";placeholderText:"波特率";validator:IntValidator {bottom:1;top:2147483647}}
                        GridLayout {
                            visible:root.advanced;columns:2;Layout.fillWidth:true
                            C.SelectBox {id:terminalBits;Layout.fillWidth:true;model:["8 数据位","7 数据位","6 数据位","5 数据位"]}
                            C.SelectBox {id:terminalParity;Layout.fillWidth:true;model:["无校验","偶校验","奇校验","空校验","标记校验"]}
                            C.SelectBox {id:terminalStop;Layout.fillWidth:true;model:["1 停止位","2 停止位","1.5 停止位"]}
                            C.SelectBox {id:terminalFlow;Layout.fillWidth:true;model:["无流控","硬件流控","软件流控"]}
                        }
                        Text {Layout.fillWidth:true;wrapMode:Text.Wrap;color:C.Theme.subtle;font.pixelSize:10;text:"使用 Qt 交互终端，Enter 发送 CR。请先释放串口工作台占用的端口；设备须提供 Shell。"}
                    }
                    RowLayout {
                        visible: root.interactive && root.terminalTransport==="adb" && root.advanced && root.sessionEditable
                        C.InputBox {
                            id: adbPath; objectName: "adbPath"; Layout.fillWidth: true; implicitWidth: 160
                            text: root.adb ? root.adb.executablePath : ""; placeholderText: "ADB 工具路径（留空自动查找 SDK / PATH）"
                            onEditingFinished: if(root.adb)root.adb.executablePath=text
                        }
                        C.ActionButton { text: "选择工具"; implicitWidth: 90; onClicked: adbDialog.open() }
                    }
                    RowLayout {
                        visible: root.interactive && root.terminalTransport==="adb" && root.sessionEditable; Layout.fillWidth: true
                        C.SelectBox {
                            id: adbDevices; objectName: "adbDevices"; Layout.fillWidth: true; implicitWidth: 220
                            model: root.adb ? root.adb.devices : []; textRole: "label"
                            currentIndex: { for(let i=0;i<count;i++)if(model[i].serial===root.adb.selectedSerial)return i;return -1 }
                            displayText: currentIndex>=0 ? currentText : (count>0 ? "请选择 Android 设备" : "等待 USB / ADB 设备")
                            popup.onAboutToShow: if(root.adb && !root.adb.scanning)root.adb.refresh()
                            onActivated: function(index){root.selectAdbSerial(model[index].serial,true)}
                        }
                        C.ActionButton { objectName: "adbRefreshButton"; text: root.adb && root.adb.scanning ? "检测中…" : "刷新设备"; implicitWidth: 90; enabled: root.adb && !root.adb.scanning; onClicked: root.adb.refresh() }
                    }
                    Text { objectName: "adbStatus"; visible: root.interactive && root.terminalTransport==="adb" && root.sessionEditable; Layout.fillWidth: true; wrapMode: Text.Wrap; text: root.adb ? root.adb.status : "ADB 检测未加载"; color: root.adb && root.adb.ready ? C.Theme.accent : C.Theme.muted; font.pixelSize: 11 }
                    C.AdbNetwork {visible:root.interactive && root.terminalTransport==="adb" && root.sessionEditable;Layout.fillWidth:true;adb:root.adb;settings:root.settings;scope:"board/adbNetwork";editable:root.sessionEditable}
                    Text {
                        id:adbPathLabel;visible:root.interactive && root.terminalTransport==="adb" && root.sessionEditable && text.length>0
                        Layout.fillWidth:true;text:root.adb ? root.adb.resolvedPath : "";elide:Text.ElideMiddle;color:C.Theme.subtle;font.pixelSize:10
                        C.HelpAnchor {target:adbPathLabel;description:adbPathLabel.truncated?adbPathLabel.text:""}
                    }
                    Text { Layout.fillWidth: true; wrapMode: Text.Wrap; text: root.terminalTransport==="ssh" ? "SSH 支持网线、Wi-Fi、USB 网络；目标需开启 SSH 服务。可交互认证，首次登录请核对指纹；总线操作另外需要密钥。" : root.terminalTransport==="adb" ? "每 3 秒检测 USB / 网络 ADB；保留所选设备，断线不切换到其他板。Android 需调试授权，Linux 需开放 adbd；无线调试先配对再连接。" : root.terminalTransport==="serial" ? "串口仅传输交互字节，系统选择决定指令库；波特率及格式须与设备一致。" : "在 Windows 本机运行所选 Shell；指令库分别匹配 PowerShell / CMD 语法。"; color: C.Theme.subtle; font.pixelSize: 10; lineHeight: 1.3 }
                    Flow {
                        visible: root.interactive && (root.advanced || root.detailed); Layout.fillWidth: true; spacing: 5
                        Repeater {
                            model: [{label:"回车",key:"enter"},{label:"Ctrl+C",key:"ctrlC"},{label:"Ctrl+D",key:"ctrlD"},{label:"Tab",key:"tab"},{label:"Esc",key:"escape"},{label:"↑",key:"up"},{label:"↓",key:"down"},{label:"←",key:"left"},{label:"→",key:"right"},{label:"退格",key:"backspace"}]
                            C.ActionButton {
                                required property var modelData
                                objectName: "terminalKey_"+modelData.key
                                text: modelData.label; implicitWidth: modelData.label.length>2?65:45; implicitHeight: 29; leftPadding: 8; rightPadding: 8
                                enabled: root.terminal && root.terminal.active && !root.terminal.inputBusy && root.terminal.mode===terminalMode.currentIndex
                                onClicked: root.terminal.sendKey(modelData.key)
                            }
                        }
                    }
                    Text { Layout.fillWidth: true; wrapMode: Text.Wrap; text: root.terminal ? root.terminal.status : "终端未加载"; color: C.Theme.muted; font.pixelSize: 10 }
                }
                }
            }
        }
        }
    }
    ColumnLayout {
        anchors.fill:parent;spacing:6;visible:!root.terminalPicker
        C.ToolHint {
            objectName:"terminalToolHint";Layout.fillWidth:true;manager:root.toolManager
            tools:root.interactive?(root.terminalTransport==="ssh"?["ssh"]:root.terminalTransport==="adb"?["adb"]:[]):source.currentIndex===2?["ssh"]:[]
            paths:({adb:root.adb && root.adb.resolvedPath?root.adb.resolvedPath:adbPath.text})
            onSettingsRequested:function(componentId){root.toolSettingsRequested(componentId)}
        }
        RowLayout {
            Layout.fillWidth:true;spacing:5
            C.ActionButton {objectName:"boardDrawerButton";text:root.interactive?"高级":"配置";implicitHeight:30;onClicked:{if(root.interactive)root.advanced=true;boardDrawer.open()}}
            C.ActionButton {objectName:"boardExecuteButton";visible:!root.interactive;implicitHeight:30;primary:true;text:root.controller && root.controller.busy?"等待响应…":"执行板端操作";enabled:!root.interactive && root.controller!==null && !root.controller.busy;onClicked:{
                if(root.controller.execute(source.currentIndex,root.sshConfig(),root.request()))root.peripheralsUsed(bus.currentText+" · "+source.currentText,{bus:bus.currentIndex,source:source.currentIndex})
            }}
            C.ActionButton {text:"停止等待";visible:root.controller!==null && root.controller.busy;implicitHeight:30;onClicked:root.controller.cancel()}
            C.ActionButton {
                objectName:"sshTerminalButton";implicitHeight:30
                helpText:root.terminal?.canReopen?"用原配置开启新会话。上次输入不会重发。":"按当前选择打开终端；不会自动发送命令。"
                visible:root.interactive ? !root.terminal?.active : root.showSshConfig
                text:root.terminal?.canReopen ? "用原配置重新打开" : root.terminalTransport==="serial" && root.ownSerialPort ? "端口已占用…" : "打开终端"
                primary:!root.terminal || !root.terminal.active;danger:root.terminal && root.terminal.active
                enabled:root.controller !== null && !root.controller.busy && !root.controller.serialHandoffPending &&
                    (root.terminal?.canReopen || !root.interactive || (!root.terminalOffline &&
                    (root.terminalTransport==="adb" ? !!root.adb && root.adb.ready && !root.adb.scanning :
                     root.terminalTransport==="ssh" ? !!sshHost.text.trim() && !!sshUser.text.trim() :
                     root.terminalTransport==="serial" ? !!root.selectedPort && terminalBaud.acceptableInput : true)))
                onClicked:{
                    if(root.reopenNeedsHandoff)root.showSerialHandoff(root.previousTerminalTarget.port,root.previousTerminalTarget.system)
                    else if(root.terminal?.canReopen){root.handoffAttempt=false;if(root.controller.reopenTerminal())root.rememberTerminal()}
                    else root.openTerminal()
                }
            }
            C.ActionButton {objectName:"newTerminalButton";visible:root.interactive;text:"＋ 新建终端";implicitHeight:30;enabled:!root.controller?.serialHandoffPending;onClicked:root.pickingNewTerminal=true}
            Item {Layout.fillWidth:true}
            C.ActionButton {objectName:"commandAssistantButton";visible:root.interactive;text:"常用指令";implicitHeight:30;onClicked:commandsPanel.open()}
            C.ActionButton {objectName:"terminalSearchButton";visible:root.interactive && root.terminalHasScreen;text:"查找";implicitHeight:30;helpText:"只在本会话已保留的输出中查找，不把搜索词发给设备。";onClicked:root.startTerminalSearch()}
            C.ActionButton {
                objectName:"interruptTerminal";visible:root.interactive && root.canInteract;text:"中断 Ctrl+C";implicitHeight:30
                helpText:"向当前会话发送 Ctrl+C，不关闭终端。是否停止由前台程序决定。"
                onClicked:{root.terminal.sendKey("ctrlC");root.focusTerminal()}
            }
            C.ActionButton {
                objectName:"terminalSessionMore";visible:root.interactive;text:"⋯";implicitWidth:40;implicitHeight:30;Accessible.name:"终端会话操作"
                helpText:"查看当前会话可用的断开、清屏和显示选项。"
                onClicked:terminalMenu.popup()
                Menu {
                    id:terminalMenu
                    MenuItem {objectName:"disconnectTerminal";text:root.externalTerminal?"解除对独立窗口的控制":"断开会话";visible:root.terminal?.active===true;onTriggered:root.terminal.close()}
                    MenuItem {text:"删除此标签及输出";visible:root.terminal?.canReopen===true;onTriggered:closeTerminalDialog.open()}
                    MenuItem {objectName:"clearTerminalButton";text:"清空当前显示";enabled:root.terminalHasScreen;onTriggered:root.terminal.clearDisplay()}
                    MenuItem {text:"复制选区";enabled:root.terminalHasScreen;onTriggered:terminalView.copy()}
                    MenuItem {text:"粘贴";enabled:root.canInteract;onTriggered:terminalView.paste()}
                    MenuItem {text:"填入系统概览指令";enabled:root.terminal?.active===true;onTriggered:root.fillSystemOverview()}
                }
            }
        }
        RowLayout {
            visible:root.interactive && root.sessionEditable;Layout.fillWidth:true
            Text {text:({"local":"本机终端","ssh":"SSH 终端","adb":"ADB Shell","serial":"串口 Shell"})[root.terminalTransport] || "";color:C.Theme.text;font.weight:Font.DemiBold}
            C.ActionButton {text:"切换方式";implicitHeight:30;onClicked:root.choosingTerminalMode=true}
            C.SelectBox {
                visible:root.terminalTransport==="local";implicitWidth:185;model:["PowerShell","CMD"];currentIndex:terminalMode.currentIndex===2?1:0
                onActivated:terminalMode.currentIndex=currentIndex+1
            }
            C.InputBox {visible:root.terminalTransport==="ssh";Layout.preferredWidth:108;placeholderText:"用户名";text:sshUser.text;onTextEdited:sshUser.text=text}
            C.InputBox {visible:root.terminalTransport==="ssh";Layout.fillWidth:true;placeholderText:"主机地址";text:sshHost.text;onTextEdited:sshHost.text=text}
            C.SelectBox {
                visible:root.terminalTransport==="adb";Layout.fillWidth:true
                model:adbDevices.model;textRole:"label";currentIndex:adbDevices.currentIndex
                displayText:currentIndex>=0?currentText:"选择已授权的 ADB 设备"
                popup.onAboutToShow:if(root.adb && !root.adb.scanning)root.adb.refresh()
                onActivated:function(index){root.selectAdbSerial(model[index].serial,true)}
            }
            C.SelectBox {
                visible:root.terminalTransport==="serial";Layout.fillWidth:true;model:root.serialBackend.ports || [];textRole:"label"
                currentIndex:model.findIndex(port=>port.name===root.selectedPort)
                displayText:currentIndex>=0?currentText:root.selectedPort || "选择串口"
                popup.onAboutToShow:root.serialBackend.refreshPorts()
                onActivated:function(index){root.selectedPort=model[index].name}
            }
            C.InputBox {
                visible:root.terminalTransport==="serial";Layout.preferredWidth:100;placeholderText:"波特率";text:terminalBaud.text
                validator:IntValidator {bottom:1;top:2147483647}
                onTextEdited:terminalBaud.text=text
            }
            C.SelectBox {
                visible:root.terminalTransport==="adb" || root.terminalTransport==="serial";implicitWidth:111
                model:root.terminalTransport==="adb"?["Android","Linux"]:["Linux","Android","PowerShell","CMD"]
                currentIndex:(root.terminalTransport==="adb"?[3,0]:[0,3,1,2]).indexOf(terminalMode.currentIndex)
                onActivated:{
                    const kind=root.terminalTransport
                    terminalMode.currentIndex=(kind==="adb"?[3,0]:[0,3,1,2])[currentIndex]
                    terminalConnection.currentIndex=root.connectionOptions.findIndex(option=>option.value===kind)
                }
            }
        }
        Text {visible:root.interactive && root.terminalOffline;Layout.fillWidth:true;elide:Text.ElideRight;color:C.Theme.orange;text:"目标离线 · "+root.terminalTarget+"。重新接入设备或在配置中手动选择。"}
        ScrollView {
            objectName:"terminalTabsScroll";visible:root.interactive && (root.controller?.terminalSessions || []).length>1;Layout.fillWidth:true;Layout.preferredHeight:32
            contentHeight:availableHeight;clip:true
            Row {
                spacing:4
                Repeater {
                    model:root.controller && root.controller.terminalSessions ? root.controller.terminalSessions : []
                    Row {
                        required property var modelData
                        required property int index
                        C.ActionButton {text:modelData.title+(modelData.active?" ●":modelData.closed?" · 只读":"");primary:root.controller.terminalIndex===parent.index;implicitHeight:28;onClicked:{
                            root.choosingTerminalMode=false
                            root.controller.selectTerminal(parent.index)
                            if(root.terminal && root.terminal.active)root.rememberTerminal()
                            Qt.callLater(root.focusTerminal)
                        }}
                    }
                }
            }
        }
            C.Panel {
                visible: !root.interactive
                Layout.fillWidth: true; Layout.fillHeight: true
                ColumnLayout {
                    anchors.fill: parent; anchors.margins: 16; spacing: 10
                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: "请求 / 响应"; color: C.Theme.text; font.pixelSize: 16; font.weight: Font.DemiBold; Layout.fillWidth: true }
                        C.CopyTextButton {objectName:"copyBoardOutput";editor:boardOutput}
                    }
                    Text { Layout.fillWidth: true; wrapMode: Text.Wrap; text: "串口、网络沿用各自的 JSON 行或自定义帧头尾配置。板端应运行匹配的桥接程序；操作仅在点击后发送。"; color: C.Theme.muted; font.pixelSize: 11 }
                    ScrollView {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        TextArea {
                            id: boardOutput; objectName: "boardOutput"
                            text: root.controller ? root.controller.output : "板端控制器未加载"
                            color: root.controller && !root.controller.success ? C.Theme.red : C.Theme.text
                            font.family: "Consolas"; font.pixelSize: 12; readOnly: true; selectByMouse: true; wrapMode: TextEdit.WrapAnywhere
                            background: Rectangle { color: C.Theme.consoleBg; radius: 7; border.color: C.Theme.line }
                        }
                    }
                }
            }
            C.Panel {
                visible: root.interactive; Layout.fillWidth:true; Layout.fillHeight:true
                ColumnLayout {
                    anchors.fill:parent; anchors.margins:10; spacing:6
                    Text {
                        Layout.fillWidth:true;elide:Text.ElideRight;textFormat:Text.PlainText
                        text:root.terminalTarget+(root.terminalHasScreen && !root.canInteract?" · 已退出，输出只读":root.externalTerminal?" · 在独立窗口操作":"")
                        color:C.Theme.text;font.weight:Font.DemiBold
                    }
                    RowLayout {
                        Layout.fillWidth:true;visible:root.terminalSearching
                        C.InputBox {
                            id:terminalSearchInput;objectName:"terminalSearchInput";Layout.fillWidth:true;placeholderText:"查找当前保留输出"
                            onTextChanged:if(root.terminalSearching)terminalView.findText(text)
                            onAccepted:terminalView.findNext(false)
                            Keys.onEscapePressed:root.stopTerminalSearch()
                        }
                        Text {color:C.Theme.muted;text:terminalView.searchMatchCount ? (terminalView.searchMatchIndex+1)+"/"+terminalView.searchMatchCount : "无匹配"}
                        C.ActionButton {text:"上一处";implicitHeight:28;enabled:terminalView.searchMatchCount>0;onClicked:terminalView.findNext(true)}
                        C.ActionButton {text:"下一处";implicitHeight:28;enabled:terminalView.searchMatchCount>0;onClicked:terminalView.findNext(false)}
                        C.ActionButton {text:"回到最新";implicitHeight:28;onClicked:root.stopTerminalSearch()}
                    }
                    TerminalView {
                        id:terminalView;objectName:"embeddedTerminalView";Layout.fillWidth:true;Layout.fillHeight:true
                        visible:root.terminalHasScreen;readOnly:!root.canInteract;lightTheme:!C.Theme.dark
                        screen:root.terminal && root.terminal.screen?root.terminal.screen:null;fontPixelSize:root.consoleFontSize
                        onSearchRequested:root.startTerminalSearch()
                        onFontZoomRequested:function(size){root.consoleZoomRequested(size)}
                        onPasteRejected:function(reason){root.pasteError=reason}
                        onPastePreviewRequested:function(text){
                            root.pasteError=""
                            root.pasteOwner=root.terminal;root.pasteSession=root.terminal.sessionId
                            root.pasteOriginal=text;pasteEdit.text=text;root.pasteInitial=pasteEdit.text;stripPaste.checked=false;pasteDialog.open()
                        }
                    }
                    Item {
                        Layout.fillWidth:true;Layout.fillHeight:true;visible:!root.terminalHasScreen
                        Text {anchors.centerIn:parent;color:C.Theme.muted;text:root.externalTerminal?"请在独立终端窗口操作。":"填好目标后，点“打开终端”。"}
                    }
                    Text {
                        Layout.fillWidth:true;elide:Text.ElideRight;color:C.Theme.muted;font.pixelSize:11;textFormat:Text.PlainText
                        text:root.pasteError || (root.handoffAttempt ? root.controller.serialHandoffMessage :
                            root.terminal?.status || "尚未打开终端")
                    }
                }
            }
    }
    ColumnLayout {
        anchors.fill:parent;anchors.margins:12;visible:root.terminalPicker;spacing:16
        RowLayout {
            Layout.fillWidth:true
            Text {text:"打开哪种终端？";font.pixelSize:27;font.weight:Font.Bold;color:C.Theme.text}
            Item {Layout.fillWidth:true}
            C.ActionButton {visible:root.pickingNewTerminal || root.terminalModeChosen;text:"返回";onClicked:{root.pickingNewTerminal=false;root.choosingTerminalMode=false;Qt.callLater(root.focusTerminal)}}
        }
        Text {text:"选好后只显示这种连接需要的参数。";color:C.Theme.muted}
        GridLayout {
            Layout.fillWidth:true;columns:2;columnSpacing:12;rowSpacing:12
            Repeater {
                model:[{id:"local",title:"本机终端",hint:"在电脑上使用 PowerShell 或 CMD",icon:"▣",color:C.Theme.accent},
                       {id:"ssh",title:"SSH 终端",hint:"用账户和主机地址登录目标",icon:"◎",color:C.Theme.blue},
                       {id:"adb",title:"ADB Shell",hint:"进入已授权的 ADB 设备",icon:"◇",color:C.Theme.orange},
                       {id:"serial",title:"串口 Shell",hint:"通过 UART 与设备 Shell 交互",icon:"›_",color:C.Theme.accent}]
                C.ActionButton {
                    required property var modelData
                    objectName:"terminalChoice-"+modelData.id
                    Layout.fillWidth:true;Layout.preferredWidth:320;implicitHeight:102
                    text:modelData.title;helpText:modelData.hint
                    contentItem:ColumnLayout {
                        Text {text:modelData.icon+"   "+modelData.title;color:modelData.color;font.pixelSize:19;font.weight:Font.DemiBold}
                        Text {text:modelData.hint;color:C.Theme.muted}
                    }
                    onClicked:root.chooseTerminalMode(modelData.id)
                }
            }
        }
        Item {Layout.fillHeight:true}
    }
}

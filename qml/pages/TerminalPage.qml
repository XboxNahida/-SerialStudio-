import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Dialogs
import "../components" as C

Item {
    id: root
    objectName: networkMode ? "networkTerminalPage" : "terminalPage"
    required property var backend
    property bool networkMode: false
    property var settings: null
    property var quickCommands: null
    property var serialAccess: null
    property string authorizationTarget: ""
    readonly property string codexStatus: !serialAccess || !serialAccess.listening ? "Codex · 不可用" :
        serialAccess.authorization===2 ? "Codex · 收发" : serialAccess.authorization===1 ? "Codex · 只读" : "Codex · 关闭"
    property var discovery: null
    property bool detailed: false
    property string selectedPort: ""
    property int consoleFontSize: 14
    property bool timingExpanded: false
    property bool compactRows: false
    readonly property bool compactSerial: compactRows && !networkMode
    readonly property bool workAreaVisible: !networkMode || (networkLoader.item && !networkLoader.item.choosing) || false
    property bool continuousMode: false
    property int receiveEncoding: 0
    property string observedSession: ""
    property var knownPorts: null
    property var newPorts: []
    property var recentPorts: []
    property string marker: ""
    property bool searching: false
    property var searchSnapshot: []
    property var searchHits: []
    property int searchIndex: -1
    property string activeProfileKey: ""
    property string activeProfilePort: ""
    property string boardAlias: ""
    property var pinnedIds: []
    property var availableCommands: []
    property bool restoringProfile: false
    property bool formLoaded: false
    property var stagedArray: ({})
    property string arrayTarget: ""
    readonly property var txPreview: !networkMode && typeof backend.inspectPayload==="function" && sendInput.text.length>0
        ? backend.inspectPayload(sendInput.text,sendMode.currentIndex===0,newline.currentIndex) : ({})
    readonly property string txSummary: txPreview.ok ? (txPreview.size+" 字节 · "+txPreview.hex+(txPreview.size>32?" …":"")) : txPreview.error || ""
    readonly property var pinnedCommands: pinnedIds.map(id=>availableCommands.find(entry=>entry.id===id)).filter(entry=>entry!==undefined)
    readonly property bool rowMode: !searching && (root.detailed || messageSelection.active || ((compactRows || networkMode) && !continuousMode))
    property double clockMs: Date.now()
    readonly property string receiveStatus: !backend.connected ? "" : !(backend.lastReceiveMs>0) ? "等待首条数据" :
        "上次 RX · "+Math.max(0,Math.floor((clockMs-backend.lastReceiveMs)/1000))+" 秒前"
    Timer {interval:1000;repeat:true;running:root.visible && !root.networkMode && root.backend.connected;onTriggered:root.clockMs=Date.now()}
    function updatePorts() {
        if(networkMode)return
        const names=backend.ports.map(port=>port.name)
        if(knownPorts!==null){
            const added=names.filter(name=>knownPorts.indexOf(name)<0)
            if(added.length){
                newPorts=[...new Set(newPorts.filter(name=>names.includes(name)).concat(added))]
                recentPorts=[...new Set(recentPorts.filter(name=>names.includes(name)).concat(added))]
                newPortTimer.restart();recentPortTimer.restart()
            }
        }
        knownPorts=names
        restorePort()
        updateProfile()
    }
    Timer {id:newPortTimer;interval:4000;onTriggered:root.newPorts=[]}
    Timer {id:recentPortTimer;interval:12000;onTriggered:{root.recentPorts=[];root.restorePort()}}
    readonly property string portNotice: newPorts.length ? "⌁ 新串口接入 · "+newPorts.join("、") : ""
    function profileKey() {
        const port=backend.ports.find(value=>value.name===selectedPort)
        if(!port && selectedPort===activeProfilePort)return activeProfileKey
        return selectedPort ? "serialBoards/"+encodeURIComponent(port && port.deviceKey ? port.deviceKey : "port-"+selectedPort) : ""
    }
    function profile() {
        return {alias:boardAlias,pinned:pinnedIds,baud:baudInput.text,bits:bitsBox.currentIndex,stop:stopBox.currentIndex,
            parity:parityBox.currentIndex,flow:flowBox.currentIndex,draft:sendInput.text,sendMode:sendMode.currentIndex,ending:newline.currentIndex}
    }
    function saveProfile() {
        if(formLoaded && settings && activeProfileKey && !restoringProfile)settings.setValue(activeProfileKey,profile())
    }
    function updateProfile() {
        if(networkMode || !settings || !formLoaded)return
        const next=profileKey()
        if(next===activeProfileKey)return
        const previous=activeProfileKey
        saveProfile()
        restoringProfile=true;activeProfileKey=next;activeProfilePort=selectedPort
        const saved=next ? settings.value(next,null) : null
        boardAlias=saved && typeof saved.alias==="string" ? saved.alias : ""
        pinnedIds=saved && Array.isArray(saved.pinned) ? saved.pinned.slice(0,4) : []
        if(saved || previous){
            const values=saved || {}
            baudInput.text=values.baud || "115200"
            bitsBox.currentIndex=values.bits ?? 3;stopBox.currentIndex=values.stop ?? 0
            parityBox.currentIndex=values.parity ?? 0;flowBox.currentIndex=values.flow ?? 0
            sendInput.text=values.draft || "";sendMode.currentIndex=values.sendMode ?? 1;newline.currentIndex=values.ending ?? 0
        }
        restoringProfile=false
    }
    function refreshQuickEntries() {
        availableCommands=quickCommands ? quickCommands.entries("serial").filter(entry=>!entry.builtinId && entry.interaction!=="editor-key") : []
    }
    function fillCommand(entry) {
        sendInput.text=entry.text;sendMode.currentIndex=entry.hex?0:1
        newline.currentIndex=Math.max(0,["","\n","\r\n","\r"].indexOf(entry.newline || ""))
    }
    Connections {target:root.networkMode?null:root.quickCommands;ignoreUnknownSignals:true;function onChanged(){root.refreshQuickEntries()}}
    onQuickCommandsChanged: if(!networkMode)refreshQuickEntries()
    function resetSearch() {
        marker="";searching=false;searchSnapshot=[];searchHits=[];searchIndex=-1
        searchInput.text="";allSearch.checked=false
    }
    function markHere() {
        marker=typeof backend.markEvents==="function" ? backend.markEvents() : backend.terminal.latestId || ""
        allSearch.checked=false
    }
    function startSearch() {
        searchSnapshot=typeof backend.terminal.continuousEntries==="function" ? backend.terminal.continuousEntries(hexView) : []
        searching=true
        runSearch()
        searchInput.forceActiveFocus()
    }
    function runSearch() {
        if(!searching)return
        const range=searchSnapshot.filter(value=>allSearch.checked || !marker || Number(value.id)>Number(marker))
        searchText.text=range.map(value=>value.text).join("\n")
        const query=searchInput.text.toLowerCase(), text=searchText.text.toLowerCase(), hits=[]
        if(query)for(let offset=0;hits.length<10000;){
            const found=text.indexOf(query,offset)
            if(found<0)break
            hits.push(found);offset=found+query.length
        }
        searchHits=hits;searchIndex=-1
        if(hits.length)stepSearch(1)
    }
    function stepSearch(delta) {
        const count=searchHits.length
        if(!count)return
        searchIndex=(searchIndex+delta+count)%count
        searchText.select(searchHits[searchIndex],searchHits[searchIndex]+searchInput.text.length)
        const rect=searchText.positionToRectangle(searchHits[searchIndex])
        searchScroll.contentItem.contentY=Math.max(0,Math.min(rect.y-22,searchScroll.contentItem.contentHeight-searchScroll.availableHeight))
    }
    function endSearch() {
        searching=false;searchSnapshot=[];searchHits=[];searchIndex=-1
        follow=true;Qt.callLater(scrollToEnd)
    }
    function scrollToEnd() {
        if(rowMode)terminalList.positionViewAtEnd()
        else continuousScroll.contentItem.contentY=Math.max(0,continuousScroll.contentItem.contentHeight-continuousScroll.availableHeight)
    }
    readonly property string baudText: baudInput.text
    readonly property bool portOffline: selectedPort!=="" && !backend.connected && !backend.busy && portBox.currentIndex<0
    readonly property string serialState: backend.busy ? (backend.connected?"正在断开":"正在连接") : backend.connected ? "已连接" :
        portOffline ? "目标离线" : selectedPort ? (observedSessionLost?"已断开":"未连接") : "选择串口"
    property bool observedSessionLost: false
    readonly property string frameFormat: bitsBox.currentText + (["N","E","O","S","M"][parityBox.currentIndex] || "N") + stopBox.currentText
    readonly property string advancedSummary: [bitsBox.currentIndex!==3 ? bitsBox.currentText+" 位数据" : "",
        stopBox.currentIndex!==0 ? stopBox.currentText+" 位停止" : "",
        parityBox.currentIndex>0 ? parityBox.currentText.split(" / ")[0] : "",
        flowBox.currentIndex>0 ? flowBox.currentText.split(" / ")[0] : ""].filter(value=>value!=="").join(" · ")
    signal taskUsed(string target, string sessionId, var selection)
    readonly property bool configReady: !settings || (connectionForm.ready && (!networkMode || (networkLoader.item && networkLoader.item.configReady)))
    function restorePort() {
        let index=-1
        for(let i=0;i<backend.ports.length;i++)if(backend.ports[i].name===selectedPort)index=i
        portBox.currentIndex=index
    }
    function refreshSerialPorts() {if(!networkMode && backend && !backend.busy)backend.refreshPorts()}
    onSelectedPortChanged: {restorePort();updateProfile();if(!backend.connected){observedSessionLost=false;resetSearch()}}
    onVisibleChanged: if(visible)refreshSerialPorts()
    Timer {interval:3000;repeat:true;running:root.visible && !root.networkMode;onTriggered:root.refreshSerialPorts()}
    Connections {
        target:root.backend;ignoreUnknownSignals:true
        function onPortsChanged(){root.updatePorts()}
        function onStateChanged(){
            const id=root.backend.sessionId || ""
            if(!root.networkMode && root.observedSession!==id){
                root.observedSessionLost=!!root.observedSession && !id
                root.observedSession=id;root.resetSearch()
            }
        }
    }
    C.PersistentForm {
        id:connectionForm;settings: root.settings; scope: root.networkMode ? "networkTerminal" : "serial"
        fields: [{key:"baud",object:baudInput,property:"text"},{key:"bits",object:bitsBox,property:"currentIndex"},
            {key:"parity",object:parityBox,property:"currentIndex"},{key:"stop",object:stopBox,property:"currentIndex"},
            {key:"flow",object:flowBox,property:"currentIndex"},{key:"draft",object:sendInput,property:"text"},
            {key:"sendMode",object:sendMode,property:"currentIndex"},{key:"newline",object:newline,property:"currentIndex"},
            {key:"interval",object:intervalInput,property:"text"},{key:"hexView",object:root,property:"hexView"},
            {key:"follow",object:root,property:"follow"},
            {key:"portName",object:root,property:"selectedPort"},{key:"rxEncoding",object:encodingInput,property:"currentIndex"}]
        onRestored:{root.restorePort();root.formLoaded=true;root.updateProfile()}
    }
    onSettingsChanged:if(!settings){formLoaded=false;activeProfileKey="";activeProfilePort=""}
    signal saveRequested()
    signal parserRequested()
    function useDevice(device) {
        if(root.networkMode){if(networkLoader.item)networkLoader.item.applyDevice(device.config||device)}
        else {root.backend.refreshPorts();root.selectedPort=device.address;root.restorePort()}
    }
    property bool hexView: false
    property bool follow: true
    property var renderedEntries: []
    property bool renderedHex: false
    function syncReceiveText() {
        const model=root.backend.terminal
        const entries=typeof model.continuousEntries==="function" ? model.continuousEntries(root.hexView) : []
        const next=typeof model.continuousText==="function" ? model.continuousText(root.hexView) : ""
        const previous=continuousText.text
        let removed=0, overlap=-1
        if(renderedHex===root.hexView && entries.length>0){
            for(let i=0;i<renderedEntries.length;i++){
                if(renderedEntries[i].id===entries[0].id){overlap=i;break}
                removed+=renderedEntries[i].text.length+1
            }
        }
        let stable=overlap>=0 && entries.length>=renderedEntries.length-overlap
        if(stable)for(let i=overlap;i<renderedEntries.length;i++){
            if(renderedEntries[i].id!==entries[i-overlap].id || renderedEntries[i].text!==entries[i-overlap].text){stable=false;break}
        }
        if(stable){
            const start=continuousText.selectionStart, end=continuousText.selectionEnd
            const reverse=continuousText.cursorPosition===start
            const retained=previous.slice(removed)
            if(removed>0)continuousText.remove(0,removed)
            continuousText.insert(continuousText.length,next.slice(retained.length))
            if(end>start){
                if(start>=removed)continuousText.select((reverse?end:start)-removed,(reverse?start:end)-removed)
                else continuousText.deselect()
            }
        } else {continuousText.deselect();continuousText.text=next}
        renderedEntries=entries;renderedHex=root.hexView
        if(root.follow && !root.searching && !continuousText.selectedText)Qt.callLater(function(){continuousScroll.contentItem.contentY=Math.max(0,continuousScroll.contentItem.contentHeight-continuousScroll.availableHeight)})
    }
    onHexViewChanged:syncReceiveText()
    Connections {target:root.backend.terminal;function onCountChanged(){root.syncReceiveText()}}
    property var baudRates: ["300","600","1200","2400","4800","9600","14400","19200","38400","57600","115200","230400","460800","921600","1000000","1500000","2000000","3000000","4000000"]
    function connectPort() {
        if (backend.connected) { backend.closePort(); return }
        if(portBox.currentIndex<0)return
        backend.openPort({port: portBox.currentIndex >= 0 ? backend.ports[portBox.currentIndex].name : "",
                          baud: baudInput.text, dataBits: Number(bitsBox.currentText),
                          parity: [0,2,3,4,5][parityBox.currentIndex],
                          stopBits: [1,2,3][stopBox.currentIndex], flow: flowBox.currentIndex})
    }
    function rememberConnection() {
        if(!backend.connected)return
        if(networkMode && networkLoader.item) {
            const config=networkLoader.item.taskSelection
            taskUsed(networkLoader.item.taskTarget,backend.sessionId || "",config)
        } else if(!networkMode && selectedPort) {
            taskUsed(selectedPort+" · "+baudText+" bps",backend.sessionId || "",{port:selectedPort,baud:baudText})
        }
    }
    onSerialStateChanged: if(!networkMode && backend.connected)rememberConnection()
    Connections {
        target:root.networkMode ? root.backend : null
        ignoreUnknownSignals:true
        function onConnectedChanged(){root.rememberConnection()}
        function onStateChanged(){root.rememberNewNetworkSession()}
    }
    property string observedNetworkSession: ""
    function rememberNewNetworkSession() {
        const session=backend.sessionId || ""
        if(session && session!==observedNetworkSession)rememberConnection()
        observedNetworkSession=session
    }
    function restoreTask(selection) {
        if(backend.connected || backend.busy || !selection)return
        if(networkMode){if(networkLoader.item)networkLoader.item.restoreTask(selection);return}
        if(typeof selection.port==="string" && selection.port && typeof selection.baud==="string" && /^[0-9]{1,10}$/.test(selection.baud)) {
            selectedPort=selection.port
            baudInput.text=selection.baud
        }
    }
    Component.onCompleted: {
        syncReceiveText()
        const config = backend.preferences.connection || {}
        if (config.baud) baudInput.text = String(config.baud)
        if (config.dataBits) bitsBox.currentIndex = ["5","6","7","8"].indexOf(String(config.dataBits))
        if (config.parity !== undefined) parityBox.currentIndex = [0,2,3,4,5].indexOf(config.parity)
        if (config.stopBits !== undefined) stopBox.currentIndex = [1,2,3].indexOf(config.stopBits)
        if (config.flow !== undefined) flowBox.currentIndex = config.flow
        if(!selectedPort)selectedPort=config.port || ""
        updatePorts()
        if(!networkMode)refreshQuickEntries()
    }
    Drawer {
        id:connectionDrawer;objectName:"connectionDrawer"
        width:Math.min(330,root.width-32);height:root.height
        edge:Qt.RightEdge;parent:root
        background:Rectangle {color:C.Theme.panel;border.color:C.Theme.line}
        C.Panel {
            visible: !root.networkMode
            anchors.fill:parent
            ScrollView {
                anchors.fill: parent
                anchors.margins: 18
                contentWidth: availableWidth
                clip: true
                ColumnLayout {
                    width: parent.width
                    spacing: 12
                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: "高级串口配置"; color: C.Theme.text; font.pixelSize: 16; font.weight: Font.DemiBold }
                        Item { Layout.fillWidth: true }
                        C.ActionButton {text:"关闭";implicitHeight:28;implicitWidth:54;onClicked:connectionDrawer.close()}
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: C.Theme.line; Layout.topMargin: 3; Layout.bottomMargin: 3 }
                    Text {text:root.selectedPort ? root.selectedPort+" · "+root.baudText+" bps" : "尚未选择串口";color:C.Theme.muted}
                    C.InputBox {
                        objectName:"serialBoardAlias";visible:!!root.activeProfileKey;Layout.fillWidth:true
                        text:root.boardAlias;placeholderText:"板卡别名（可选）";maximumLength:48
                        onTextEdited:{root.boardAlias=text;root.saveProfile()}
                    }
                    Text {text:"帧格式";color:C.Theme.text;font.weight:Font.DemiBold}
                    RowLayout {
                        visible: !root.networkMode
                        Layout.fillWidth: true; spacing: 10
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 7
                            Text { text: "数据位"; color: C.Theme.muted; font.pixelSize: 12 }
                            C.SelectBox { id: bitsBox; Layout.fillWidth: true; implicitWidth: 80; model: ["5","6","7","8"]; currentIndex: 3; enabled: baudInput.enabled;onCurrentIndexChanged:root.saveProfile() }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true; spacing: 7
                            Text { text: "停止位"; color: C.Theme.muted; font.pixelSize: 12 }
                            C.SelectBox { id: stopBox; Layout.fillWidth: true; implicitWidth: 80; model: ["1","2","1.5"]; enabled: baudInput.enabled;onCurrentIndexChanged:root.saveProfile() }
                        }
                    }
                    Text { visible: !root.networkMode; text: "校验方式"; color: C.Theme.muted; font.pixelSize: 12 }
                    C.SelectBox { id: parityBox; visible: !root.networkMode; Layout.fillWidth: true; model: ["无校验 / None","偶校验 / Even","奇校验 / Odd","空校验 / Space","标记 / Mark"];helpText:"设置每个字符的校验位；应与设备端一致。";disabledHelp:"断开串口后可以调整帧格式。"; enabled: baudInput.enabled;onCurrentIndexChanged:root.saveProfile() }
                    Text {text:"流控与控制线";color:C.Theme.text;font.weight:Font.DemiBold}
                    Text { visible: !root.networkMode; text: "流控"; color: C.Theme.muted; font.pixelSize: 12 }
                    C.SelectBox { id: flowBox; visible: !root.networkMode; Layout.fillWidth: true; model: ["无流控","硬件 RTS / CTS","软件 XON / XOFF"];helpText:"按设备要求选择流量控制；硬件流控会接管 RTS。";disabledHelp:"断开串口后可以调整流控。"; enabled: baudInput.enabled;onCurrentIndexChanged:root.saveProfile() }
                    RowLayout {
                        CheckBox { id: dtr; visible: !root.networkMode; text: "DTR"; palette.windowText: C.Theme.muted; enabled: root.backend.connected; onClicked: root.backend.setLines(checked, rts.checked) }
                        CheckBox { id: rts; visible: !root.networkMode; text: "RTS"; palette.windowText: C.Theme.muted; enabled: root.backend.connected && flowBox.currentIndex !== 1; onClicked: root.backend.setLines(dtr.checked, checked) }
                        C.HelpAnchor {target:dtr;description:"切换 DTR 控制线，部分板卡可能因此复位。";unavailable:"先连接当前串口。"}
                        C.HelpAnchor {target:rts;description:"切换 RTS 控制线，部分板卡可能因此复位。";unavailable:root.backend.connected?"硬件流控已接管 RTS。":"先连接当前串口。"}
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: C.Theme.line }
                    Text {
                        Layout.fillWidth: true
                        text: "帧格式与流控在下次连接时生效。已连接时仅可操作控制线。"
                        color: C.Theme.subtle; font.pixelSize: 11; lineHeight: 1.5; wrapMode: Text.Wrap
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "DTR / RTS 可能触发部分开发板复位，请按接线设置。"
                        color: C.Theme.subtle; font.pixelSize: 11; wrapMode: Text.Wrap
                    }
                    Item { Layout.preferredHeight: 4 }
                }
            }
        }
    }
    Dialog {
        id:authorizationDialog;objectName:"serialAuthorizationDialog";title:"Codex 访问权限"
        modal:true;anchors.centerIn:Overlay.overlay;width:Math.min(450,root.width-32)
        onAboutToShow:root.authorizationTarget=root.backend.sessionId || ""
        Connections {
            target:root.backend;ignoreUnknownSignals:true
            function onStateChanged(){if(authorizationDialog.visible && root.backend.sessionId!==root.authorizationTarget)authorizationDialog.close()}
        }
        contentItem:ColumnLayout {
            spacing:9
            Text {Layout.fillWidth:true;wrapMode:Text.Wrap;textFormat:Text.PlainText;color:C.Theme.text;text:"当前串口 · "+(root.boardAlias?root.boardAlias+" / ":"")+root.selectedPort+" · "+root.baudText+" bps"}
            Text {
                Layout.fillWidth:true;wrapMode:Text.Wrap;color:C.Theme.muted
                text:!root.serialAccess || !root.serialAccess.listening ? (root.serialAccess && root.serialAccess.error ? root.serialAccess.error : "当前未启动本机 Codex 接口。") :
                    !root.authorizationTarget ? "请先手动连接串口，再为该会话设置权限。" : "权限只用于当前会话，断开后失效。撤回权限后仍可手动收发；已经排队的请求不会撤回。"
            }
            ButtonGroup {id:accessOptions}
            Repeater {
                model:["关闭 · 只允许在工作台操作","仅读取 · 可读取与等待当前会话记录","允许收发 · 可向当前串口发送文本或 HEX"]
                RadioButton {
                    id:permission
                    required property int index
                    required property string modelData
                    objectName:"serialAuthorization"+index
                    ButtonGroup.group:accessOptions;Layout.fillWidth:true;text:modelData;palette.windowText:C.Theme.text
                    checked:!!root.serialAccess && root.serialAccess.authorization===index
                    enabled:!!root.serialAccess && root.serialAccess.listening && !!root.authorizationTarget && root.backend.writable
                    Accessible.description:["禁止 Codex 访问当前串口。","允许 Codex 读取并等待当前会话记录。","允许 Codex 读取并向当前会话发送数据。断开后需重新授权。"][index]
                    C.HelpAnchor {target:permission;description:permission.Accessible.description;unavailable:"先连接串口，才能为当前会话授权。"}
                    onClicked:root.serialAccess.setAuthorization(root.authorizationTarget,index)
                }
            }
            C.ActionButton {text:"完成";primary:true;Layout.fillWidth:true;onClicked:authorizationDialog.close()}
        }
    }
    Dialog {
        id:arrayDialog;objectName:"serialArrayDialog";title:"从 C 字节数组填入"
        anchors.centerIn:Overlay.overlay;modal:true;width:Math.min(565,root.width-32)
        onAboutToShow:{arrayInput.text="";root.stagedArray={};root.arrayTarget=root.activeProfileKey || root.selectedPort}
        onOpened:arrayInput.forceActiveFocus()
        contentItem:ColumnLayout {
            spacing:9
            Text {Layout.fillWidth:true;wrapMode:Text.Wrap;color:C.Theme.muted;text:"粘贴花括号列表或含声明的字节数组。只解析字面量，先预览，再填入 HEX 草稿。"}
            ScrollView {
                Layout.fillWidth:true;Layout.preferredHeight:94;clip:true
                TextArea {id:arrayInput;objectName:"serialArrayInput";placeholderText:"{0xAA, 0x55, 1, 0}";color:C.Theme.text;wrapMode:TextEdit.WrapAnywhere;selectByMouse:true;onTextChanged:root.stagedArray={}}
            }
            Text {
                visible:!!text;Layout.fillWidth:true;wrapMode:Text.Wrap;color:root.stagedArray.ok?C.Theme.text:C.Theme.red
                text:root.stagedArray.ok ? root.stagedArray.size+" 字节 · 不追加结束符\n"+root.stagedArray.hex.slice(0,287)+(root.stagedArray.size>96?" …":"") : root.stagedArray.error || ""
            }
            RowLayout {
                Layout.fillWidth:true;Item {Layout.fillWidth:true}
                C.ActionButton {text:"取消";onClicked:arrayDialog.close()}
                C.ActionButton {objectName:"previewSerialArray";text:"预览";onClicked:root.stagedArray=root.backend.inspectByteArray(arrayInput.text)}
                C.ActionButton {
                    objectName:"applySerialArray";text:"填入 · 不发送";primary:true;enabled:!!root.stagedArray.ok && (root.activeProfileKey || root.selectedPort)===root.arrayTarget
                    onClicked:{root.fillCommand({text:root.stagedArray.hex,hex:true,newline:""});arrayDialog.close()}
                }
            }
        }
    }
    Dialog {
        id:serialQuickDialog;title:"串口快捷内容";modal:true;anchors.centerIn:Overlay.overlay;width:Math.min(610,root.width-32)
        standardButtons:Dialog.Close
        contentItem:C.QuickSendPanel {
            expanded:true;repository:root.quickCommands;scope:"serial"
            onChosen:{root.fillCommand(selectedEntry);serialQuickDialog.close()}
        }
    }
    Dialog {
        id:pinDialog;objectName:"serialPinDialog";title:"此板卡的固定指令";modal:true;anchors.centerIn:Overlay.overlay;width:Math.min(510,root.width-32)
        standardButtons:Dialog.Close
        contentItem:ColumnLayout {
            Text {
                Layout.fillWidth:true;wrapMode:Text.Wrap;color:C.Theme.muted
                text:(root.boardAlias || root.selectedPort)+" · 从串口快捷内容中固定最多 4 条，点击按钮只填入。"+
                     (root.activeProfileKey.startsWith("serialBoards/port-")?"\n这个设备没有可识别的 USB 序列号，配置按 COM 口保存。更换设备后请核对内容。":"")
            }
            ScrollView {
                id:pinScroll;Layout.fillWidth:true;Layout.preferredHeight:Math.min(220,Math.max(34,pinOptions.implicitHeight));clip:true;contentWidth:availableWidth
                ColumnLayout {
                    id:pinOptions;width:pinScroll.availableWidth
                    Repeater {
                        model:root.availableCommands
                        CheckBox {
                            required property var modelData
                            objectName:"serialPin-"+modelData.id
                            Layout.fillWidth:true;text:modelData.title
                            checked:root.pinnedIds.includes(modelData.id)
                            enabled:checked || root.pinnedIds.length<4
                            onClicked:{
                                const id=modelData.id
                                root.pinnedIds=root.pinnedIds.includes(id)?root.pinnedIds.filter(value=>value!==id):root.pinnedIds.concat([id])
                                root.saveProfile()
                            }
                        }
                    }
                    Text {visible:root.availableCommands.length===0;text:"先在串口快捷内容中新增指令。";color:C.Theme.muted}
                }
            }
        }
    }
        ColumnLayout {
            anchors.fill:parent;spacing:6
            C.Panel {
                visible:!root.networkMode;Layout.fillWidth:true;implicitHeight:44
                RowLayout {
                    anchors.fill:parent;anchors.margins:8;spacing:7
                    C.SelectBox {
                        id:portBox;objectName:root.networkMode?"":"serialPort";Layout.fillWidth:true;Layout.minimumWidth:110;implicitHeight:32
                        model:root.backend.ports.map(port=>({name:port.name,label:port.label+(root.recentPorts.includes(port.name)?" · 刚接入":"")}));textRole:"label"
                        Accessible.name:"串口端口"
                        helpText:"选择这次要连接的串口。切换选项不会自动连接。"
                        disabledHelp:"断开串口后可以重新选择端口。"
                        displayText:currentIndex>=0 ? (root.boardAlias?root.boardAlias+" · "+root.selectedPort:currentText) : root.portOffline ? root.selectedPort+" · 离线" : "选择串口"
                        enabled:!root.backend.connected && !root.backend.busy
                        popup.onAboutToShow:root.refreshSerialPorts()
                        onActivated:function(index){if(index>=0 && index<root.backend.ports.length)root.selectedPort=root.backend.ports[index].name}
                    }
                    C.InputBox {
                        id:baudInput;objectName:root.networkMode?"":"baudInput";text:"115200";implicitWidth:87;implicitHeight:32
                        Accessible.name:"波特率";validator:IntValidator {bottom:1;top:2147483647}
                        helpText:"每秒传输符号数。应与板卡的串口波特率一致。"
                        enabled:!root.backend.connected && !root.backend.busy;font.family:"Consolas"
                        onTextChanged:root.saveProfile()
                    }
                    C.SelectBox {
                        implicitWidth:93;implicitHeight:32;model:root.baudRates;currentIndex:root.baudRates.indexOf(baudInput.text)
                        displayText:currentIndex<0 ? "常用速率" : currentText;Accessible.name:"常用波特率"
                        helpText:"用选中的常用速率填写波特率；仍需手动连接。"
                        enabled:baudInput.enabled;onActivated:baudInput.text=currentText
                    }
                    Text {text:root.frameFormat;color:C.Theme.muted;font.family:"Consolas"}
                    C.ActionButton {
                        objectName:"serialCodexAuthorization";visible:!root.networkMode && !!root.serialAccess
                        text:root.codexStatus;implicitHeight:29;implicitWidth:97;leftPadding:8;rightPadding:8
                        helpText:"查看及修改当前串口会话的 Codex 访问权限；断开后失效。"
                        onClicked:authorizationDialog.open()
                    }
                    C.ActionButton {
                        objectName:root.networkMode?"":"connectionDrawerButton";implicitHeight:32;text:"高级"
                        helpText:(root.advancedSummary?"当前："+root.advancedSummary+"。":"")+"展开帧格式、流控和控制线。";onClicked:connectionDrawer.open()
                    }
                    Text {
                        Layout.fillWidth:true;Layout.preferredWidth:111;Layout.maximumWidth:150;Layout.minimumWidth:0;elide:Text.ElideRight
                        text:root.receiveStatus || root.advancedSummary || root.serialState;color:root.portOffline ? C.Theme.orange : C.Theme.muted;font.pixelSize:11
                    }
                    C.ActionButton {
                        objectName:root.networkMode?"":"connectButton";implicitHeight:32;primary:!root.backend.connected;danger:root.backend.connected
                        text:root.backend.busy ? "处理中…" : root.backend.connected ? "断开串口" : "连接串口"
                        enabled:!root.backend.busy && (root.backend.connected || (portBox.currentIndex>=0 && baudInput.acceptableInput))
                        helpText:root.backend.connected?"断开当前串口，并停止此会话的定时发送。":"按当前端口、波特率和帧格式打开串口。"
                        disabledHelp:root.backend.busy?"正在处理串口连接。":portBox.currentIndex<0?"请选择当前在线的串口。":"请输入有效波特率。"
                        onClicked:root.connectPort()
                    }
                }
            }
            Loader {
                id:networkLoader
                visible:root.networkMode;active:root.networkMode;Layout.fillWidth:true
                Layout.preferredHeight:item ? item.implicitHeight : 0
                sourceComponent:Component {NetworkConfig {backend:root.backend;settings:root.settings;discovery:root.discovery;drawerParent:root}}
            }
            C.Panel {
                objectName:"receivePanel"
                visible:root.workAreaVisible;Layout.fillWidth:true;Layout.fillHeight:true
                ColumnLayout {
                    anchors.fill: parent; anchors.margins: root.compactSerial?7:9; spacing: root.compactSerial?3:5
                    RowLayout {
                        Layout.fillWidth: true;spacing:6
                        Text {
                            text:root.networkMode && networkLoader.item && networkLoader.item.mode===2 ? "数据报记录" : "接收记录"
                            color:C.Theme.text;font.pixelSize:14;font.weight:Font.DemiBold
                        }
                        Item { Layout.fillWidth: true }
                        C.SelectBox {
                            id:encodingInput;objectName:"serialReceiveEncoding";visible:!root.networkMode
                            implicitWidth:80;implicitHeight:28;model:["UTF-8","GBK","HEX"];enabled:!root.searching
                            helpText:"只改变接收内容的显示，不改变发送草稿或实际字节。"
                            disabledHelp:"先返回实时收发，再切换接收显示。"
                            onCurrentIndexChanged:{
                                if(!root.networkMode && typeof root.backend.setReceiveEncoding==="function"){
                                    if(currentIndex>=0 && currentIndex<2)root.backend.setReceiveEncoding(currentIndex)
                                    root.hexView=currentIndex===2
                                }
                            }
                        }
                        C.ActionButton {visible:root.networkMode;text:root.hexView?"HEX":"UTF-8";implicitWidth:66;implicitHeight:28;onClicked:root.hexView=!root.hexView}
                        C.ActionButton {objectName:"serialMark";visible:!root.networkMode;text:root.marker?"已标记":"加标记";implicitWidth:65;leftPadding:8;rightPadding:8;implicitHeight:28;Accessible.name:"从这里开始看";helpText:"在当前位置加标记，从这里查找本次输出；之前的记录会保留。";onClicked:root.markHere()}
                        C.ActionButton {objectName:"serialFind";visible:!root.networkMode;text:root.searching?"回到实时":"查找";implicitWidth:70;leftPadding:8;rightPadding:8;implicitHeight:28;helpText:"在本次保留记录的快照里查找，不向设备发送搜索词。";onClicked:root.searching?root.endSearch():root.startSearch()}
                        C.ActionButton { text:root.follow?"暂停滚动":"回到实时";implicitWidth:78;leftPadding:8;rightPadding:8;implicitHeight:28; enabled:!root.searching;onClicked:{root.follow=!root.follow;if(root.follow)root.scrollToEnd()} }
                        C.ActionButton { text: "保存"; implicitWidth: 52; implicitHeight: 28; helpText:"导出当前仍保留的记录；已轮换的历史不在文件中。";onClicked: root.saveRequested() }
                        C.ActionButton {objectName:root.networkMode?"networkParserButton":"serialParserButton";text:"查看解析";implicitHeight:30;helpText:"查看当前会话的报文；只选中一条时直接带入试解。";onClicked:root.parserRequested()}
                        C.ActionButton {
                            text:"⋯";implicitWidth:32;implicitHeight:28;leftPadding:5;rightPadding:5;Accessible.name:"接收记录更多操作";onClicked:receiveMenu.popup()
                            helpText:"选择记录布局、多选复制或清空显示。"
                            Menu {
                                id:receiveMenu
                                MenuItem {text:root.continuousMode?(root.networkMode?"按列查看":"按时间与方向分列"):"连续文本";visible:root.compactRows || root.networkMode;onTriggered:root.continuousMode=!root.continuousMode}
                                MenuItem {text:"多选复制";visible:root.compactSerial && !messageSelection.active;enabled:messageSelection.available && !root.searching;onTriggered:messageSelection.active=true}
                                MenuItem {text:"保留 "+root.backend.terminal.count+" / 1000 条 · 已轮换 "+root.backend.terminal.dropped;visible:root.compactSerial;enabled:false}
                                MenuItem {text:"清空显示记录";onTriggered:root.backend.clearTerminal()}
                            }
                        }
                    }
                    RowLayout {
                        visible:root.searching;Layout.fillWidth:true;spacing:5
                        C.InputBox {id:searchInput;objectName:"serialSearchText";Layout.fillWidth:true;placeholderText:"查找当前快照";implicitHeight:28;onTextChanged:root.runSearch();onAccepted:root.stepSearch(1);Keys.onEscapePressed:root.endSearch()}
                        CheckBox {id:allSearch;text:"全部记录";checked:false;visible:!!root.marker;palette.windowText:C.Theme.text;onToggled:root.runSearch()}
                        C.ActionButton {objectName:"serialSearchPrevious";text:"上一处";implicitHeight:28;enabled:root.searchHits.length>0;onClicked:root.stepSearch(-1)}
                        C.ActionButton {objectName:"serialSearchNext";text:"下一处";implicitHeight:28;enabled:root.searchHits.length>0;onClicked:root.stepSearch(1)}
                        Text {color:C.Theme.muted;text:root.searchHits.length ? (root.searchIndex+1)+"/"+root.searchHits.length : "无匹配"}
                    }
                    Text {
                        visible:!root.networkMode && root.portOffline;Layout.fillWidth:true
                        text:"目标离线 · 未检测到 "+root.selectedPort+"，可重新插入设备或手动选择其他串口。"
                        elide:Text.ElideRight;color:root.portOffline?C.Theme.orange:C.Theme.muted;font.pixelSize:11
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: C.Theme.line }
                    C.MessageSelectionBar {
                        id: messageSelection; objectName: "terminalMessageSelection"
                        Layout.fillWidth: true; eventModel: root.backend.terminal
                        hex: root.hexView; detailed: root.detailed;visible:!root.searching && (!root.compactSerial || active)
                    }
                    RowLayout {
                        Layout.fillWidth:true;visible:root.rowMode && (root.networkMode || (root.compactSerial && !messageSelection.active))
                        spacing:7
                        Item {Layout.preferredWidth:4}
                        Item {visible:messageSelection.active;Layout.preferredWidth:28}
                        Text {Layout.preferredWidth:root.networkMode?75:68;text:"时间";font.pixelSize:11;color:C.Theme.muted}
                        Text {Layout.preferredWidth:root.networkMode?34:60;text:"方向";font.pixelSize:11;color:C.Theme.muted}
                        Text {
                            visible:root.networkMode;Layout.preferredWidth:150;text:"实际来源";font.pixelSize:11;color:C.Theme.muted
                            id:sourceHeader
                            C.HelpAnchor {target:sourceHeader;description:"这是该条数据的发送地址，可能与设置的发送目标不同。"}
                        }
                        Text {Layout.fillWidth:true;text:"内容";font.pixelSize:11;color:C.Theme.muted}
                    }
                    Item {
                        Layout.fillWidth: true; Layout.fillHeight: true
                        Column {
                            visible: root.backend.terminal.count === 0 && !root.searching
                            anchors.centerIn: parent; spacing: 7
                            Rectangle {
                                visible:parent.parent.height>=145
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 60; height: 60; radius: 18; color: C.Theme.raised
                                Text { anchors.centerIn: parent; text: ">_"; color: C.Theme.accent; font.family: "Consolas"; font.pixelSize: 25 }
                            }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: root.portOffline ? "等待原设备" : "等待设备数据"; color: C.Theme.text; font.pixelSize: 17 }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: root.networkMode ?
                                    (root.backend.connected ? "尚未收到对端数据" : "打开网络开始调试，或加载离线演示") :
                                    root.backend.connected ? "等待设备输出第一条数据" : root.portOffline ? "可重新接入原设备，或手动选择其他串口。" : "选择串口和波特率后，手动连接"; color: C.Theme.muted; font.pixelSize: 12 }
                            C.ActionButton { objectName: root.networkMode?"networkDemoButton":"demoButton";implicitHeight:30;anchors.horizontalCenter: parent.horizontalCenter; text: "加载演示数据"; onClicked: root.backend.demo(); visible: !root.backend.connected && !root.backend.busy }
                        }
                        ListView {
                            id: terminalList; anchors.fill: parent; clip: true; spacing: 0
                            objectName: "terminalMessageList"
                            Keys.onPressed: function(event) { messageSelection.handleCopy(event) }
                            visible: count > 0 && root.rowMode
                            model: root.backend.terminal
                            boundsBehavior: Flickable.StopAtBounds
                            ScrollBar.vertical: ScrollBar {}
                            delegate: Rectangle {
                                id: row
                                required property string stamp
                                required property string kind
                                required property string heading
                                required property string detail
                                required property string hexData
                                required property string textData
                                required property bool valid
                                required property string eventId
                                required property bool eventSelected
                                required property int index
                                required property var model
                                width: terminalList.width; height: entry.implicitHeight+(root.compactRows && !messageSelection.active ? 1 : 4)
                                color: row.eventSelected ? C.Theme.accentFill : row.kind === "DEMO" ? Qt.rgba(C.Theme.orange.r, C.Theme.orange.g, C.Theme.orange.b, 0.05)
                                    : root.compactSerial && index%2 ? Qt.rgba(C.Theme.muted.r,C.Theme.muted.g,C.Theme.muted.b,0.055) : "transparent"
                                radius: 6
                                RowLayout {
                                    id: entry; anchors.left: parent.left; anchors.right: parent.right; anchors.margins: 4; y: root.compactRows && !messageSelection.active ? 0 : 2; spacing: 7
                                    CheckBox {
                                        objectName: "terminalSelect_" + row.eventId
                                        visible: messageSelection.active; checked: row.eventSelected
                                        Layout.alignment: Qt.AlignTop; implicitWidth: 28; implicitHeight: 28
                                        Accessible.name: "选择消息 " + row.stamp + " " + row.kind
                                        onClicked: root.backend.terminal.setEventSelected(row.eventId, checked)
                                    }
                                    Text { visible: root.detailed || root.compactRows || root.networkMode; text: row.stamp; color: C.Theme.muted; font.family: "Consolas"; font.pixelSize: 11; Layout.preferredWidth:75;Layout.alignment: Qt.AlignTop; Layout.topMargin: 2 }
                                    Text { text: row.kind==="TX" && row.heading.startsWith("Codex") ? "TX·Codex" : row.kind; color: row.kind === "TX" ? C.Theme.blue : row.kind === "DEMO" ? C.Theme.orange : C.Theme.accent; font.family: "Consolas"; font.pixelSize: 11; Layout.preferredWidth:root.compactRows?60:34; Layout.alignment: Qt.AlignTop }
                                    ColumnLayout {
                                        visible:root.networkMode;Layout.preferredWidth:150;Layout.maximumWidth:150;Layout.alignment:Qt.AlignTop;spacing:1
                                        Text {
                                            objectName:"networkSource_"+row.eventId;Layout.fillWidth:true
                                            text:row.model.senderEndpoint || "—";font.family:"Consolas";font.pixelSize:11;color:C.Theme.muted
                                            textFormat:Text.PlainText;wrapMode:Text.WrapAnywhere
                                        }
                                        Text {
                                            visible:row.model.networkDatagram===true;Layout.fillWidth:true;wrapMode:Text.Wrap
                                            text:row.model.fromConfiguredTarget ? "配置的发送目标" : "其他来源"
                                            font.pixelSize:10;color:row.model.fromConfiguredTarget ? C.Theme.accent : C.Theme.orange
                                        }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Text { visible: root.detailed || (row.kind!=="RX" && row.kind!=="TX") || !row.valid || row.heading.includes("显示已截断") || (root.networkMode && row.model.networkDatagram===true && row.hexData.length===0); text: row.heading + (row.detail ? " · " + row.detail : ""); color: row.valid ? C.Theme.muted : C.Theme.red; font.pixelSize: 11; Layout.fillWidth: true; wrapMode: Text.Wrap }
                                        TextEdit {
                                            objectName: "terminalMessageText_" + row.eventId
                                            Layout.fillWidth: true
                                            visible: text.length > 0
                                            text: root.hexView ? row.hexData : row.textData
                                            color: C.Theme.text; font.family: "Consolas"; font.pixelSize: root.consoleFontSize
                                            readOnly: true; selectByMouse: true; textFormat: TextEdit.PlainText
                                            wrapMode: TextEdit.WrapAnywhere; selectionColor: C.Theme.accentFill
                                            Keys.onPressed: function(event) { if (selectedText.length === 0) messageSelection.handleCopy(event) }
                                        }
                                    }
                                }
                            }
                            onCountChanged: if (root.follow && !root.searching) Qt.callLater(positionViewAtEnd)
                        }
                        ScrollView {
                            id:continuousScroll;anchors.fill:parent;clip:true
                            visible:root.backend.terminal.count>0 && !root.rowMode && !root.searching
                            contentWidth:availableWidth
                            TextArea {
                                id:continuousText;objectName:"continuousReceiveText"
                                readOnly:true;selectByMouse:true;selectByKeyboard:true
                                textFormat:TextEdit.PlainText;wrapMode:TextEdit.WrapAnywhere
                                color:C.Theme.text;font.family:"Consolas";font.pixelSize:root.consoleFontSize
                                padding:4;selectionColor:C.Theme.accentFill;background:null
                            }
                        }
                        ScrollView {
                            id:searchScroll;anchors.fill:parent;visible:root.searching;clip:true;contentWidth:availableWidth
                            TextArea {
                                id:searchText;objectName:"serialSearchResults";readOnly:true;selectByMouse:true
                                persistentSelection:true;textFormat:TextEdit.PlainText;wrapMode:TextEdit.WrapAnywhere;color:C.Theme.text
                                font.family:"Consolas";font.pixelSize:root.consoleFontSize;background:null
                                Keys.onEscapePressed:root.endSearch()
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true;visible:!root.compactSerial
                        Text { text: "● RX"; color: C.Theme.accent; font.pixelSize: 10 }
                        Text { text: "● TX"; color: C.Theme.blue; font.pixelSize: 10 }
                        Text { text: "● DEMO"; color: C.Theme.orange; font.pixelSize: 10 }
                        Item { Layout.fillWidth: true }
                        Text { text: "保留 " + root.backend.terminal.count + " / 1000 条 · 已轮换 " + root.backend.terminal.dropped; color: C.Theme.subtle; font.pixelSize: 10 }
                    }
                }
            }
            C.Panel {
                visible:root.workAreaVisible;Layout.fillWidth:true;Layout.preferredHeight:root.timingExpanded ? 127 : root.compactSerial ? 86 : 90
                ColumnLayout {
                    anchors.fill: parent; anchors.margins: 8; spacing: 5
                    RowLayout {
                        Text { text: "发送数据"; color: C.Theme.text; font.pixelSize: 13; font.weight: Font.DemiBold }
                        Repeater {
                            model:root.compactSerial?root.pinnedCommands:[]
                            C.ActionButton {
                                id:pinnedButton
                                required property var modelData
                                objectName:"pinned-"+modelData.id;text:modelData.title;Accessible.name:modelData.title
                                implicitWidth:68;implicitHeight:26;leftPadding:5;rightPadding:5;font.pixelSize:11
                                contentItem:Text {text:pinnedButton.text;elide:Text.ElideRight;color:C.Theme.text;font:pinnedButton.font;horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter}
                                onClicked:root.fillCommand(modelData)
                            }
                        }
                        Text {
                            visible:!root.networkMode && !root.compactSerial;Layout.fillWidth:true;Layout.minimumWidth:0;elide:Text.ElideRight
                            text:root.txSummary
                            color:root.txPreview.error?C.Theme.orange:C.Theme.muted;font.pixelSize:11
                        }
                        Item { visible:root.compactSerial;Layout.fillWidth: true }
                        Text {
                            id:networkSendHint;objectName:"networkSendHint";visible:root.networkMode;Layout.fillWidth:true;Layout.minimumWidth:0
                            text:networkLoader.item ? networkLoader.item.sendHint : ""
                            elide:Text.ElideRight;color:C.Theme.muted;font.pixelSize:11
                            C.HelpAnchor {target:networkSendHint;description:networkSendHint.truncated?networkSendHint.text:""}
                        }
                        C.SelectBox { id: sendMode; objectName: root.networkMode ? "networkSendMode" : "sendMode"; model: ["HEX","UTF-8 文本"]; currentIndex: 1; implicitWidth: 106; implicitHeight: 28;helpText:"选择发送草稿按十六进制字节或 UTF-8 文本解释。";onCurrentIndexChanged:root.saveProfile() }
                        C.SelectBox { id: newline; model: ["不追加","LF / \\n","CRLF / \\r\\n","CR / \\r"]; implicitWidth: 116; implicitHeight: 28;helpText:["发送内容后不追加任何字节。","在发送内容末尾追加 0A，共 1 字节。","在发送内容末尾追加 0D 0A，共 2 字节。","在发送内容末尾追加 0D，共 1 字节。"][Math.max(0,currentIndex)];onCurrentIndexChanged:root.saveProfile() }
                        C.ActionButton {visible:!root.compactSerial;text:root.timingExpanded?"收起定时":"定时…";implicitHeight:30;onClicked:root.timingExpanded=!root.timingExpanded}
                        C.ActionButton {
                            id:sendMore;objectName:"serialSendMore";visible:root.compactSerial;text:"更多…";implicitWidth:64;implicitHeight:28
                            helpText:"管理当前板卡的固定指令、C 字节数组和定时发送。"
                            onClicked:sendMenu.open()
                            Menu {
                                id:sendMenu;objectName:"serialSendMenu";x:sendMore.width-width;y:sendMore.height
                                MenuItem {text:"串口快捷内容…";enabled:!!root.quickCommands;onTriggered:serialQuickDialog.open()}
                                MenuItem {objectName:"manageSerialPins";text:"此板卡的固定指令…";enabled:!!root.activeProfileKey && !!root.quickCommands;onTriggered:pinDialog.open()}
                                MenuItem {objectName:"openSerialArray";text:"从 C 字节数组填入…";enabled:typeof root.backend.inspectByteArray==="function";onTriggered:arrayDialog.open()}
                                MenuItem {text:root.timingExpanded?"收起定时设置":"定时发送设置…";onTriggered:root.timingExpanded=!root.timingExpanded}
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth:true;Layout.fillHeight:true
                        ScrollView {
                            Layout.fillWidth: true; Layout.fillHeight: true;clip:true
                            TextArea {
                                id: sendInput; objectName: root.networkMode ? "networkSendInput" : "sendInput"; text: ""
                                placeholderText: "输入要发送的数据…"
                                color: C.Theme.text; placeholderTextColor: C.Theme.subtle
                                font.family: "Consolas"; font.pixelSize: root.consoleFontSize
                                selectByMouse: true; wrapMode: TextEdit.WrapAnywhere
                                background: Rectangle { color: C.Theme.consoleBg; radius: 7; border.color: C.Theme.line }
                                onTextChanged:root.saveProfile()
                            }
                        }
                        C.ActionButton {
                            objectName:root.networkMode?"networkStopPeriodic":"stopPeriodic";visible:root.backend.periodic
                            text:"停止定时 · "+intervalInput.text+" ms";implicitHeight:34;danger:true;onClicked:root.backend.stopPeriodic()
                            helpText:"停止向当前目标定时发送，连接保持打开。"
                        }
                        C.ActionButton { objectName: root.networkMode ? "networkSendButton" : "sendButton"; text: "发送"; primary: true; implicitHeight: 34; enabled: root.backend.writable;helpText:"把当前草稿和设定的结束符发送到当前目标。";disabledHelp:root.networkMode?networkSendHint.text:"请先连接串口。"; onClicked: root.backend.send(sendInput.text, sendMode.currentIndex === 0, newline.currentIndex) }
                    }
                    RowLayout {
                        visible:root.timingExpanded;Layout.fillWidth: true; spacing: 8
                        C.InputBox {
                            id: intervalInput; text: "1000"; implicitWidth: 72; implicitHeight: 32
                            validator: IntValidator { bottom: 10; top: 3600000 }
                            enabled: !root.backend.periodic
                        }
                        Text { text: "ms"; color: C.Theme.subtle; font.pixelSize: 11 }
                        C.ActionButton {
                            text:"开始定时发送";implicitHeight:32
                            helpText:"按当前间隔重复发送已确认的草稿，直到主动停止或连接断开。"
                            disabledHelp:root.backend.periodic?"先停止当前定时发送。":!root.backend.writable?"先连接并确认当前目标。":"请输入 10～3600000 毫秒的间隔。"
                            enabled:root.backend.writable && !root.backend.periodic && intervalInput.acceptableInput
                            onClicked:root.backend.startPeriodic(sendInput.text,sendMode.currentIndex===0,newline.currentIndex,Number(intervalInput.text))
                        }
                        Item { Layout.fillWidth: true }
                    }
                }
            }
            Item {visible:!root.workAreaVisible;Layout.fillHeight:true}
            C.QuickSendPanel {
                id: quickSend;visible:!root.compactSerial && root.workAreaVisible;Layout.fillWidth: true; repository: root.quickCommands;expanded:false
                scope: root.networkMode ? "network" : "serial"
                onChosen: function(text) { root.fillCommand(selectedEntry) }
            }
        }
}

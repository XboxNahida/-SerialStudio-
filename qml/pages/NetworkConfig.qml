pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../components" as C

C.Panel {
    id: root
    required property var backend
    required property Item drawerParent
    property var settings: null
    property var discovery: null
    property bool configReady: false
    property bool applying: false
    property bool choosing: true
    property bool switchPending: false
    property int mode: -1
    property int legacyMode: -1
    property var drafts: [{},{},{}]
    readonly property bool available: !backend.connected && !backend.busy
    readonly property bool closing: backend.networkClosing === true
    readonly property string status: backend.busy || backend.connected ? (backend.status || "") :
        backend.lastError ? backend.lastError : "未连接"
    readonly property var kinds: [
        {name:"连接设备 TCP", info:"作为 TCP 客户端填写目标地址", icon:"↔"},
        {name:"等设备连接 TCP", info:"在本机地址和端口监听 TCP", icon:">_"},
        {name:"收发 UDP", info:"指定接收端口和发送目标", icon:"∿"}
    ]
    readonly property var prefixes: ["network/tcpClient/","network/tcpServer/","network/udp/"]
    readonly property var taskSelection: ({mode:mode,host:hostInput.text,port:portInput.text,bind:bindInput.text,localPort:localInput.text})
    readonly property string taskTarget: mode<0 ? "" : kinds[mode].name+" · "+hostInput.text+":"+
        (mode===1 && backend.networkLocalPort>0 ? backend.networkLocalPort : portInput.text)
    readonly property string connectionText: closing ? "正在关闭…" : backend.busy ? (mode===0 ? "取消连接" : "取消打开") :
        backend.connected ? ["断开连接","停止监听","关闭 UDP"][mode] || "关闭网络" :
        ["连接 TCP","开始监听","打开 UDP"][mode] || ""
    readonly property string sendHint: backend.writable ? "" : closing ? "正在关闭网络，暂时无法发送。" :
        backend.busy ? "网络正在打开，暂时无法发送。" :
        backend.connected && mode===1 ? "等待 TCP 对端接入后才能发送。" :
        "先打开网络，才能发送。"
    color:choosing ? "transparent" : C.Theme.panel
    border.width:choosing ? 0 : 1
    implicitHeight: configContent.implicitHeight+(choosing ? 28 : 16)

    function validMode(value) {
        return Number.isInteger(value) && value>=0 && value<kinds.length
    }
    function restoreSettings() {
        const oldMode=settings ? settings.value("network/mode",-1) : -1
        legacyMode=validMode(oldMode) ? oldMode : settings && settings.value("network/host","") ? 0 : -1
        const savedMode=settings ? settings.value("network/selectedMode",legacyMode) : -1
        if(validMode(savedMode))setMode(savedMode,false)
        else {choosing=true;mode=-1}
        configReady=true
    }
    function field(which, key, fallback) {
        if(drafts[which][key]!==undefined)return drafts[which][key]
        if(!settings)return fallback
        const useLegacy=which===legacyMode || (which===2 && (key==="bind" || key==="localPort"))
        const old=useLegacy ? settings.value("network/"+key,fallback) : fallback
        return String(settings.value(prefixes[which]+key,old))
    }
    function saveField(key,value) {
        if(mode<0 || applying)return
        drafts[mode][key]=value
        if(settings)settings.setValue(prefixes[mode]+key,value)
    }
    function setMode(which, save) {
        if(!available || !validMode(which))return false
        applying=true
        mode=which
        hostInput.text=field(which,"host",which===1 ? "0.0.0.0" : "127.0.0.1")
        portInput.text=field(which,"port","8765")
        bindInput.text=which===2 ? field(which,"bind","0.0.0.0") : "0.0.0.0"
        localInput.text=which===2 ? field(which,"localPort","0") : "0"
        applying=false;choosing=false
        if(save && settings)settings.setValue("network/selectedMode",which)
        return true
    }
    function restoreTask(selection) {
        if(!selection || typeof selection.host!=="string" || typeof selection.port!=="string" || !setMode(selection.mode,true))return
        hostInput.text=selection.host;portInput.text=selection.port
        if(mode===2 && typeof selection.bind==="string")bindInput.text=selection.bind
        if(mode===2 && typeof selection.localPort==="string")localInput.text=selection.localPort
    }
    function applyDevice(device) {
        const config=device.config || device
        if(!setMode(validMode(config.mode) ? config.mode : 0,true))return false
        hostInput.text=config.host || device.address || ""
        if(config.port)portInput.text=String(config.port)
        return true
    }
    function connectNetwork() {
        if(closing || choosing || mode<0)return
        if(!available)backend.closePort()
        else backend.openNetwork({mode:mode,host:hostInput.text,port:Number(portInput.text),
                bind:bindInput.text,localPort:Number(localInput.text)})
    }
    Component.onCompleted: restoreSettings()
    onSettingsChanged: if(configReady){drafts=[{},{},{}];restoreSettings()}
    onVisibleChanged: if(!visible) {
        if(advancedDrawer && advancedDrawer.visible)advancedDrawer.close()
        if(switchDialog && switchDialog.visible)switchDialog.close()
    }
    Connections {
        target:root.backend;ignoreUnknownSignals:true
        function onStateChanged(){
            if(root.switchPending && root.available){
                root.switchPending=false;root.choosing=true
            }
        }
    }
    ColumnLayout {
        id:configContent
        anchors.fill:parent;anchors.margins:root.choosing ? 14 : 8;spacing:5
        RowLayout {
            Layout.fillWidth:true;spacing:7
            Text {
                text:root.choosing || root.mode<0 ? "这次怎么收发数据？" : root.kinds[root.mode].name
                color:C.Theme.text;font.pixelSize:root.choosing ? 26 : 17;font.weight:Font.DemiBold
            }
            Text {
                id:statusLabel;visible:!root.choosing;objectName:"networkStatus"
                Layout.fillWidth:true;Layout.minimumWidth:0
                text:root.status+(root.backend.connected && !root.backend.busy && root.backend.writable ?
                    (root.backend.lastReceiveMs>0 ? " · 已收到数据" : root.mode===2 ? " · 尚未收到数据" : "") : "")
                elide:Text.ElideRight;color:root.backend.lastError ? C.Theme.orange : C.Theme.muted;font.pixelSize:11
                C.HelpAnchor {target:statusLabel;description:statusLabel.truncated || root.mode===2 ?
                    statusLabel.text+(root.mode===2 ? "。本地完成绑定，不代表目标在线。" : ""):""}
            }
            Item {visible:root.choosing;Layout.fillWidth:true}
            C.ActionButton {
                objectName:"networkSwitchMode";visible:!root.choosing || root.mode>=0;implicitHeight:28
                helpText:"更换 TCP 或 UDP 的工作方式；当前活动连接需要先确认关闭。"
                text:root.choosing ? "返回当前配置" : "切换方式"
                enabled:!root.closing
                onClicked:{
                    if(root.choosing || root.available)root.choosing=!root.choosing
                    else switchDialog.open()
                }
            }
            C.ActionButton {
                objectName:"networkDrawerButton";visible:!root.choosing;text:"高级";implicitHeight:28;implicitWidth:62
                helpText:"查看本机绑定和已发现的设备；扫描需要手动启动。"
                onClicked:advancedDrawer.open()
            }
        }
        Text {
            visible:root.choosing;Layout.fillWidth:true;Layout.bottomMargin:12;wrapMode:Text.Wrap
            text:"按用途选择，网线和 Wi-Fi 使用相同的网络工具。";color:C.Theme.muted;font.pixelSize:13
        }
        RowLayout {
            visible:root.choosing;Layout.fillWidth:true;uniformCellSizes:true;spacing:12
            Repeater {
                model:root.kinds
                Button {
                    id:card
                    required property int index
                    required property var modelData
                    readonly property color tint:[C.Theme.accent,C.Theme.blue,C.Theme.dark ? "#bba7ec" : "#765daf"][index]
                    objectName:"networkChoice-"+index;text:modelData.name
                    Layout.fillWidth:true;Layout.minimumWidth:0;implicitHeight:126;padding:13
                    focusPolicy:Qt.StrongFocus;hoverEnabled:true;Accessible.description:modelData.info
                    C.HelpAnchor {target:card;description:card.modelData.info}
                    enabled:root.configReady && root.available
                    onClicked:root.setMode(index,true)
                    Keys.onReturnPressed:function(event){if(!event.isAutoRepeat)click()}
                    Keys.onEnterPressed:function(event){if(!event.isAutoRepeat)click()}
                    background:Rectangle {
                        radius:12;color:C.Theme.panel;border.width:card.visualFocus ? 2 : 1
                        border.color:card.hovered || card.visualFocus ? card.tint : C.Theme.line
                    }
                    contentItem:ColumnLayout {
                        spacing:5
                        RowLayout {
                            Layout.fillWidth:true
                            Rectangle {
                                implicitWidth:32;implicitHeight:32;radius:8;color:Qt.tint(C.Theme.panel,Qt.alpha(card.tint,0.18))
                                Text {anchors.centerIn:parent;text:card.modelData.icon;color:card.tint;font.pixelSize:19;font.family:"Consolas"}
                            }
                            Item {Layout.fillWidth:true}
                            Text {text:"→";color:card.tint;font.pixelSize:19}
                        }
                        Text {Layout.fillWidth:true;text:card.text;elide:Text.ElideRight;color:C.Theme.text;font.pixelSize:17;font.weight:Font.DemiBold}
                        Text {Layout.fillWidth:true;text:card.modelData.info;color:C.Theme.muted;wrapMode:Text.Wrap;font.pixelSize:12}
                        Item {Layout.fillHeight:true}
                    }
                }
            }
        }
        Text {
            visible:root.choosing;Layout.fillWidth:true;Layout.topMargin:10;wrapMode:Text.Wrap
            text:"下次进入会恢复已选方式；连接、监听和发送均由你操作。";color:C.Theme.muted;font.pixelSize:11
        }
        RowLayout {
            visible:!root.choosing;Layout.fillWidth:true;spacing:7
            ColumnLayout {
                visible:root.mode===2;Layout.preferredWidth:120;spacing:2
                Text { text:"本机接收端口";color:C.Theme.muted;font.pixelSize:11 }
                C.InputBox {
                    id:localInput;objectName:root.mode===2 ? "networkLocalPort" : ""
                    Layout.fillWidth:true;implicitHeight:31
                    Accessible.name:"本机接收端口"
                    validator:IntValidator {bottom:0;top:65535}
                    enabled:root.available;onTextChanged:root.saveField("localPort",text)
                    helpText:"指定本机接收数据报的端口；填 0 可自动分配。"
                }
            }
            ColumnLayout {
                Layout.fillWidth:true;Layout.minimumWidth:104;spacing:2
                Text { text:root.mode===1 ? "本机监听 IP" : root.mode===2 ? "发送目标 IP" : "目标主机 / IP";color:C.Theme.muted;font.pixelSize:11 }
                C.InputBox {
                    id:hostInput;objectName:root.mode===1 ? "networkBindAddress" : "networkHost"
                    Layout.fillWidth:true;implicitHeight:31
                    Accessible.name:root.mode===1 ? "本机监听 IP" : root.mode===2 ? "发送目标 IP" : "目标主机或 IP"
                    enabled:root.available;onTextChanged:root.saveField("host",text)
                    helpText:root.mode===1?"0.0.0.0 监听所有 IPv4 网卡。可在高级中选择本机地址。":
                        root.mode===2?"填写目标设备的 IP；接收到的数据报仍会显示各自的实际来源。":"填写设备的主机名或 IP。"
                }
            }
            ColumnLayout {
                Layout.preferredWidth:107;spacing:2
                Text { text:root.mode===1 ? "监听端口" : "目标端口";color:C.Theme.muted;font.pixelSize:11 }
                C.InputBox {
                    id:portInput;objectName:root.mode===1 ? "networkLocalPort" : "networkPort"
                    Layout.fillWidth:true;implicitHeight:31
                    Accessible.name:root.mode===1 ? "监听端口" : "目标端口"
                    validator:IntValidator {bottom:root.mode===1 ? 0 : 1;top:65535}
                    enabled:root.available;onTextChanged:root.saveField("port",text)
                    helpText:root.mode===1?"监听端口为 0 时自动分配。":"填写目标设备正在监听的端口。"
                }
            }
            C.ActionButton {
                objectName:"networkConnectButton";text:root.connectionText;implicitHeight:31;Layout.alignment:Qt.AlignBottom
                primary:root.available;danger:!root.available
                helpText:!root.available?"停止当前连接、监听或绑定。":root.mode===1?
                    "让这台电脑等待设备接入。开始监听不表示设备已经连上。":root.mode===2?
                    "绑定本机接收端口。UDP 绑定完成不代表目标在线。":"与当前地址和端口的设备建立 TCP 连接。"
                disabledHelp:root.closing?"正在关闭网络。":"请检查目标地址和端口。"
                enabled:root.configReady && !root.closing && (!root.available || (hostInput.text.trim().length>0 &&
                    portInput.acceptableInput && (root.mode!==2 || (localInput.acceptableInput && bindInput.text.trim().length>0))))
                onClicked:root.connectNetwork()
            }
        }
    }
    Dialog {
        id:switchDialog;objectName:"networkSwitchDialog";title:"更换网络方式"
        modal:true;anchors.centerIn:Overlay.overlay;width:Math.min(390,root.drawerParent.width-32);standardButtons:Dialog.Ok|Dialog.Cancel
        contentItem:Text {color:C.Theme.text;wrapMode:Text.Wrap;text:"更换方式会关闭当前网络连接或监听。已有收发记录会保留。"}
        onAccepted:{
            if(root.available)root.choosing=true
            else {root.switchPending=true;root.backend.closePort()}
        }
    }
    Drawer {
        id:advancedDrawer;objectName:"networkAdvancedDrawer";parent:root.drawerParent
        edge:Qt.RightEdge;width:Math.min(330,root.drawerParent.width-32);height:root.drawerParent.height
        background:Rectangle {color:C.Theme.panel;border.color:C.Theme.line}
        ScrollView {
            id:advancedScroll;anchors.fill:parent;anchors.margins:16;contentWidth:availableWidth;clip:true
            ColumnLayout {
                width:advancedScroll.availableWidth;spacing:8
                RowLayout {
                    Layout.fillWidth:true
                    Text {Layout.fillWidth:true;text:"高级网络配置";color:C.Theme.text;font.pixelSize:16;font.weight:Font.DemiBold}
                    C.ActionButton {text:"关闭";implicitHeight:28;onClicked:advancedDrawer.close()}
                }
                Text {visible:root.mode===2; text:"UDP 本机绑定 IP";color:C.Theme.muted;font.pixelSize:11}
                C.InputBox {
                    id:bindInput;objectName:"networkUdpBindAddress";visible:root.mode===2;Layout.fillWidth:true;enabled:root.available
                    Accessible.name:"UDP 本机绑定 IP";onTextChanged:root.saveField("bind",text)
                }
                C.SelectBox {
                    visible:root.mode===1 || root.mode===2;Layout.fillWidth:true;enabled:root.available
                    model:root.discovery ? root.discovery.interfaces : [];textRole:"address"
                    displayText:count ? currentText : "未发现可选网卡"
                    Accessible.name:"选择本机绑定网卡"
                    onActivated:function(index){
                        if(!model[index])return
                        if(root.mode===1)hostInput.text=model[index].address
                        else bindInput.text=model[index].address
                    }
                }
                Text {
                    Layout.fillWidth:true;wrapMode:Text.Wrap;color:C.Theme.subtle;font.pixelSize:11
                    text:root.mode===1 ? "一次接入一个对端；对端断开后继续监听。"
                        : root.mode===2 ? "每个 UDP 数据报单独处理。本机绑定不代表目标在线，UDP 不保证送达或顺序。"
                        : "支持 IP 或主机名。连接超时为 10 秒，连接时可以取消。"
                }
                C.NetworkTargets {
                    Layout.fillWidth:true;discovery:root.discovery;settings:root.settings;advanced:true;enabled:root.available
                    host:root.mode===1 ? "" : hostInput.text;port:root.mode===1 ? 0 : Number(portInput.text)
                    onTargetChosen:function(device){if(root.applyDevice(device))advancedDrawer.close()}
                }
            }
        }
    }
}

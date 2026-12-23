import QtQuick
import QtQuick.Controls
import QtTest
import SerialWorkbench 1.0 as App

TestCase {
    id: testCase
    name: "工作台交互"
    when: windowShown
    property var appWindow
    component AnalysisStub: QtObject {
        property bool enabled: false
        property string text: "测试字段数据"
        property string error: ""
        property var samples: [{sample:1,values:{temperature:20}},{sample:2,values:{temperature:25}}]
        property var fields: ["temperature"]
        property url mediaUrl: ""
        property string mediaKind: ""
        property string sampleLabel: ""
        property var samplePacket: ({})
        property bool capturing: false
        property int captured: 0
        property string format: ""
        property string schema: ""
        signal changed()
        function configure(selected,rule) {format=selected;schema=rule;enabled=true;changed();return true}
        function clear() {}
        function openFile(url,format) {return true}
        function beginCapture(url) {capturing=true;changed();return true}
        function finishCapture() {capturing=false;changed();return true}
        function cancelCapture() {capturing=false;changed()}
    }
    component Stub: QtObject {
        property QtObject analysis: AnalysisStub {}
        property var ports: [{name:"TEST",label:"TEST · 测试用设备"}]
        property bool connected: false
        property bool busy: false
        property bool writable: connected && !busy
        property string portName: "TEST"
        property string sessionId: ""
        property string status: "未连接"
        property string lastError: ""
        property int rxBytes: 0
        property int txBytes: 0
        property double rxRate: 0
        property int frameCount: 0
        property int errorCount: 0
        property bool periodic: false
        property int parserMode: 1
        property var preferences: ({dark:true,connection:{}})
        property var lastConfig: ({})
        property string lastSend: ""
        property int demoCount: 0
        property int applyCount: 0
        property int refreshCount: 0
        property int openCount: 0
        property var terminal: ListModel {property int dropped: 0}
        property ListModel frames: ListModel { property int dropped: 0 }
        signal notify(string message)
        signal stateChanged()
        function refreshPorts() {refreshCount++}
        function openPort(config) { openCount++; lastConfig = config; connected = true; return true }
        function openNetwork(config) { lastConfig = config; connected = true; return true }
        function closePort() { connected = false }
        function savePreference(key, value) {}
        function setLines(dtr, rts) {}
        function clearTerminal() { terminal.clear() }
        function clearFrames() { frames.clear() }
        function resetStats() {}
        function demo() { demoCount++ }
        function send(text, hex, newline) { lastSend = text; return true }
        function inspectByteArray(text) {
            return text==="{0xAA, 1}" ? {ok:true,size:2,hex:"AA 01"} : {ok:false,error:"无效字节"}
        }
        function inspectPayload(text,hex,ending) {
            if(text==="board-a" && !hex && ending===2)return {ok:true,size:9,hex:"62 6F 61 72 64 2D 61 0D 0A"}
            if(text==="AA 01" && hex && ending===0)return {ok:true,size:2,hex:"AA 01"}
            return {}
        }
        function configureParser(mode, head, tail) { parserMode = mode; applyCount++; return true }
        function startPeriodic(text, hex, newline, interval) { periodic = true; return true }
        function stopPeriodic() { periodic = false }
    }
    Stub { id: stub }
    Stub { id: networkStub }
    AnalysisStub {id:offlineStub}
    QtObject {
        id: serialAccessStub
        property bool listening: true
        property int authorization: 0
        function setAuthorization(id,mode) {
            if(stub.sessionId!==id || !stub.writable)return false
            authorization=mode
            return true
        }
    }
    QtObject {
        id: serialCommandsStub
        signal changed()
        function entries(kind) {
            return kind==="serial" ? [
                {id:"a",title:"读状态",text:"board-a",hex:false,newline:"\r\n"},
                {id:"b",title:"读状态",text:"AA55",hex:true,newline:""}
            ] : []
        }
    }
    QtObject {
        id: migrationSettings
        property var values: ({})
        property string error: ""
        function value(key,fallback){return values[key]===undefined ? fallback : values[key]}
        function setValue(key,value){const next=Object.assign({},values);next[key]=value;values=next;return true}
        function secret(key){return ""}
        function setSecret(key,value){return true}
    }
    QtObject {
        id: inlineDiscovery
        property var devices: [{type:"network",address:"192.168.8.7:2222",name:"广播板卡",state:"available",config:{host:"192.168.8.7",port:2222}}]
        property var interfaces: []
        property bool scanning: false
        property string status: "广播发现"
        function refresh() {}
        function setSavedDevices(value) {}
        function scanSubnet(cidr,ports) {scanning=true;return true}
        function cancelScan() {scanning=false}
    }
    QtObject {
        id: boardStub
        property QtObject terminal: QtObject {
            property QtObject adb: QtObject {
                property string executablePath: ""
                property string resolvedPath: "C:/Android/platform-tools/adb.exe"
                property var devices: [{serial:"boardA",state:"device",label:"RK3576 · boardA · 已连接"}]
                property string selectedSerial: "boardA"
                property bool ready: true
                property bool enabled: false
                property bool scanning: false
                property string status: "检测到 1 台设备，1 台可连接"
                property int refreshCount: 0
                function refresh(){refreshCount++}
            }
            property bool active: false
            property bool embedded: true
            property bool canReopen: false
            property string sessionId: active ? "stub-terminal-session" : ""
            property bool inputBusy: false
            property int mode: -1
        property int clearCount:0
            property string status: "尚未打开交互终端"
            property string lastFill: ""
            property string lastKey: ""
            property var lastConfig: ({})
            function open(selected,config) {mode=selected;lastConfig=config;active=true;return true}
            function close() {active=false;mode=-1}
        function clearDisplay(){clearCount++}
            function fill(text) {lastFill=text;return true}
            function sendKey(key) {lastKey=key;return true}
            function commands(selected,search,category) {
                if(search && search.indexOf("不存在")>=0)return []
                return [{system:selected===0?"linux":"cmd",category:"系统",title:"测试命令",syntax:"格式",example:selected===0?"pwd":"whoami",description:"测试用说明"}]
            }
        }
        property bool busy: false
        property bool serialHandoffPending: false
        property bool success: true
        property string output: "测试响应"
        property int source: -1
        property var request: ({})
        property var ssh: ({})
        property int terminalCount: 0
        property var terminalSessions: [{title:"终端 1",active:false}]
        property int terminalIndex:0
        function newTerminal(){terminalSessions=terminalSessions.concat([{title:"终端 "+(terminalSessions.length+1),active:false}]);terminalIndex=terminalSessions.length-1}
        function selectTerminal(index){if(index>=0&&index<terminalSessions.length)terminalIndex=index}
        function closeTerminal(index){if(index>=0&&index<terminalSessions.length&&terminalSessions.length>1){let next=terminalSessions.slice();next.splice(index,1);terminalSessions=next;terminalIndex=Math.min(terminalIndex,next.length-1)}}
        function execute(selected, config, payload) { source = selected; ssh = config; request = payload; return true }
        function openTerminal(config) { ssh = config; terminalCount++; return terminal.open(0,config) }
        function cancel() {}
    }
    QtObject {
        id: transferStub
        property bool busy: false
        property bool success: true
        property string status: "等待文件传输"
        property int progress: 0
        property var volumes: [{label:"TEST 磁盘",path:"E:/"}]
        property int selectedMode: -1
        property string source: ""
        property string destination: ""
        property var config: ({})
        function refreshVolumes() {}
        function localUrl(path) {return path}
        function localPath(url) {return url.toString()}
        function start(mode,from,to,options) {selectedMode=mode;source=from;destination=to;config=options;return true}
        function cancel() {}
    }
    QtObject {
        id: updaterStub
        property bool busy: false
        property bool updateAvailable: true
        property bool canDownload: true
        property bool downloadReady: false
        property bool uninstallAvailable: false
        property real progress: 0
        property string status: "发现测试版"
        property string latestVersion: "1.0.1"
        property int checked: 0
        property int downloaded: 0
        property int installed: 0
        function check(manual) {if(manual)checked++}
        function download() {downloaded++}
        function install() {installed++}
        function ignore() {}
        function openRelease() {}
        function uninstall() {}
    }
    Component { id: windowComponent; App.Main { backend: stub; networkBackend: networkStub; board: boardStub; transfer: transferStub; offlineSample:offlineStub;updater: updaterStub; appVersion: "1.0.0" } }
    function initTestCase() {
        appWindow = windowComponent.createObject(null)
        verify(appWindow !== null)
        wait(250)
        verify(appWindow.width < 1120, "新版初始窗口仍未缩小")
        verify(appWindow.height < 760, "新版初始窗口仍未缩小")
        compare(appWindow.pageIndex,8)
        compare(findChild(appWindow,"boardSource").currentIndex,2)
        compare(findChild(appWindow,"boardBus").currentIndex,3)
    }
    function cleanupTestCase() { appWindow.destroy() }
    function navigateTo(page) {appWindow.pageIndex=page}
    function chooseNetwork(mode) {
        appWindow.pageIndex=3;wait(40)
        const page=findChild(appWindow,"networkTerminalPage"), card=findChild(page,"networkChoice-"+mode)
        verify(card)
        if(!card.visible)findChild(page,"networkSwitchMode").clicked()
        tryCompare(card,"visible",true)
        mouseClick(card)
        tryCompare(findChild(page,"networkConnectButton"),"visible",true)
    }
    function test_primaryConnectionsOutsideDrawers() {
        appWindow.width=760;appWindow.height=500
        const page=findChild(appWindow,"terminalPage")
        const drawer=findChild(page,"connectionDrawer")
        drawer.close();wait(200)
        const button=findChild(page,"connectButton")
        verify(button.visible,"连接串口必须在抽屉关闭时可见")
        mouseClick(button);compare(stub.connected,true)
        mouseClick(button);compare(stub.connected,false)
        chooseNetwork(0)
        const net=findChild(appWindow,"networkConnectButton")
        verify(net.visible,"网络连接必须在主界面")
        mouseClick(net);compare(networkStub.connected,true)
        mouseClick(net);compare(networkStub.connected,false)
        appWindow.pageIndex=4;wait(100)
        findChild(appWindow,"boardBus").currentIndex=3
        const opener=findChild(appWindow,"sshTerminalButton")
        verify(opener.visible,"打开终端必须在主界面")
        mouseClick(opener);compare(boardStub.terminal.active,true)
        mouseClick(findChild(appWindow,"terminalSessionMore"))
        const disconnect=findChild(appWindow,"disconnectTerminal")
        tryCompare(disconnect,"visible",true);mouseClick(disconnect);compare(boardStub.terminal.active,false)
        grabImage(appWindow.contentItem).save(quickEvidenceDirectory+"/primary-terminal-small.png")
        appWindow.pageIndex=0
        grabImage(appWindow.contentItem).save(quickEvidenceDirectory+"/primary-serial-small.png")
        appWindow.width=860;appWindow.height=570
    }
    function test_compactWorkspaceAndDrawerPreservesDraft() {
        appWindow.width=860;appWindow.height=570
        appWindow.pageIndex=0
        const page=findChild(appWindow,"terminalPage")
        verify(waitForPolish(page))
        const receive=findChild(page,"receivePanel")
        verify(receive!==null,"缺少可验证的主体接收区")
        verify(receive.width>appWindow.width*0.85,"侧栏仍挤占主体宽度")
        verify(receive.height>appWindow.height*0.45,"接收区高度不足")
        const draft=findChild(page,"sendInput")
        draft.text="抽屉关闭后保留草稿"
        const opener=findChild(page,"connectionDrawerButton")
        verify(opener!==null)
        mouseClick(opener);tryCompare(findChild(page,"connectionDrawer"),"opened",true)
        const drawer=findChild(page,"connectionDrawer")
        findChild(page,"baudInput").text="460800"
        drawer.close();wait(250)
        compare(draft.text,"抽屉关闭后保留草稿")
        compare(findChild(page,"baudInput").text,"460800")
    }
    function init() {
        appWindow.pageIndex = 0; appWindow.parserSource = 0;appWindow.parserLinked=false
        appWindow.visible=true
        wait(30)
        const connection=findChild(appWindow,"connectionDrawer");if(connection)connection.close()
        const boardDrawer=findChild(appWindow,"boardDrawer");if(boardDrawer)boardDrawer.close()
        const navigation=findChild(appWindow,"navigationDrawer");if(navigation)navigation.close()
        const assistant=findChild(appWindow,"commandAssistantWindow");if(assistant)assistant.hide()
        const notice=findChild(appWindow,"updateNoticeDialog");if(notice)notice.close()
        wait(250)
        appWindow.discovery=null
        appWindow.settings=null
        appWindow.recentTask=null
        stub.connected = false; stub.demoCount = 0; stub.applyCount = 0
        networkStub.connected = false; networkStub.applyCount = 0
        boardStub.terminal.active=false;boardStub.terminal.mode=-1;boardStub.terminalCount=0
        findChild(appWindow,"boardPage").pickingNewTerminal=false
        findChild(appWindow,"boardPage").choosingTerminalMode=false
        findChild(appWindow,"boardPage").terminalModeChosen=true
        boardStub.terminal.adb.ready=true
        findChild(appWindow,"boardBus").currentIndex=3
        findChild(appWindow,"terminalMode").currentIndex=0
        findChild(appWindow,"terminalConnection").currentIndex=0
        findChild(appWindow,"terminalPage").selectedPort="TEST"
        wait(30)
    }
    function visualChild(item, name) {
        if (item.objectName === name) return item
        const children = item.children || []
        for (let i = 0; i < children.length; ++i) {
            const found = visualChild(children[i], name)
            if (found) return found
        }
        return null
    }
    function test_navigate() {
        navigateTo(1)
        compare(appWindow.pageIndex, 1)
        findChild(appWindow, "applyParserButton").clicked()
        compare(stub.applyCount, 1)
        navigateTo(2)
        compare(appWindow.pageIndex, 2)
    }
    function test_removedDevicesNavigationAndMigration() {
        compare(findChild(appWindow,"nav6"),null)
        appWindow.pageIndex=6
        compare(appWindow.pageIndex,8)
        migrationSettings.values=({"window/page":6})
        appWindow.settings=migrationSettings
        tryVerify(function(){return migrationSettings.values["window/page"]===0})
        compare(appWindow.pageIndex,8)
    }
    function test_startOnSerialAndRelevantBoardConfig() {
        migrationSettings.values=({"window/page":4})
        appWindow.settings=migrationSettings
        wait(30)
        compare(appWindow.pageIndex,0)
        appWindow.pageIndex=4
        boardStub.terminal.active=false
        findChild(appWindow,"boardDrawer").open();wait(80)
        const bus=findChild(appWindow,"boardBus")
        const source=findChild(appWindow,"boardSource")
        bus.currentIndex=3
        verify(!source.visible,"交互终端不应显示无效的桥接来源")
        appWindow.width=860;appWindow.height=570
        tryCompare(findChild(appWindow,"boardDrawer"),"position",1)
        const advanced=findChild(appWindow,"boardAdvancedButton")
        if(advanced.text==="收起高级")advanced.clicked()
        findChild(appWindow,"boardDrawerScroll").contentItem.contentY=0
        wait(50);grabImage(appWindow.contentItem).save(quickEvidenceDirectory+"/v110-board-config.png")
        const mode=findChild(appWindow,"terminalMode")
        mode.currentIndex=0;boardStub.terminal.active=true
        verify(!mode.enabled,"运行中的会话不可改为其他系统")
        boardStub.terminal.active=false
        bus.currentIndex=0;source.currentIndex=0
        verify(!findChild(appWindow,"sshHost").visible,"串口桥接不应展示无效SSH地址")
        source.currentIndex=2
        verify(findChild(appWindow,"sshHost").visible)
    }
    function test_serialRefreshAndStableSelection() {
        const box=findChild(appWindow,"serialPort")
        verify(box!==null)
        const page=findChild(appWindow,"terminalPage")
        const original=stub.ports
        page.selectedPort="TEST";page.restorePort()
        page.knownPorts=null;page.newPorts=[];page.recentPorts=[]
        page.updatePorts();compare(page.portNotice,"")
        page.updatePorts();compare(page.portNotice,"")
        const draft=findChild(page,"sendInput")
        draft.text="正在输入";draft.forceActiveFocus();verify(draft.activeFocus)
        stub.ports=[{name:"OTHER",label:"其他板"}]
        wait(10)
        verify(page.portNotice.includes("OTHER"))
        compare(draft.text,"正在输入");verify(draft.activeFocus)
        compare(page.selectedPort,"TEST")
        compare(box.currentIndex,-1)
        verify(!findChild(appWindow,"connectButton").enabled)
        stub.ports=[{name:"OTHER",label:"其他板"},original[0]]
        wait(10);compare(box.currentIndex,1)
        const before=stub.refreshCount
        box.popup.open();wait(20);box.popup.close()
        verify(stub.refreshCount>before)
        compare(stub.connected,false)
        const polling=stub.refreshCount
        wait(3100);verify(stub.refreshCount>polling)
        tryCompare(page,"portNotice","",1500)
        verify(box.currentText.includes("刚接入"))
        appWindow.pageIndex=2
        const hidden=stub.refreshCount
        wait(3100);compare(stub.refreshCount,hidden)
        stub.ports=original;page.selectedPort="TEST";page.restorePort()
    }
    function test_serialAuthorizationDialogTracksSession() {
        const page=findChild(appWindow,"terminalPage")
        appWindow.serialAccess=serialAccessStub
        stub.sessionId="test-session-one";stub.connected=true;stub.stateChanged()
        const button=findChild(page,"serialCodexAuthorization"),dialog=findChild(page,"serialAuthorizationDialog")
        tryCompare(button,"text","Codex · 关闭")
        try {
            mouseClick(button);tryCompare(dialog,"opened",true)
            const off=visualChild(dialog.contentItem,"serialAuthorization0"),read=visualChild(dialog.contentItem,"serialAuthorization1")
            verify(off.checked);mouseClick(read);tryCompare(button,"text","Codex · 只读")
            mouseClick(visualChild(dialog.contentItem,"serialAuthorization2"));tryCompare(button,"text","Codex · 收发")
            mouseClick(off);tryCompare(button,"text","Codex · 关闭")
            stub.sessionId="test-session-two";stub.stateChanged()
            tryCompare(dialog,"opened",false)
        } finally {
            dialog.close();serialAccessStub.authorization=0;appWindow.serialAccess=null
            stub.sessionId="";stub.connected=false;stub.stateChanged()
        }
    }
    function test_serialBoardPinsAndArrayOnlyFillDraft() {
        const page=findChild(appWindow,"terminalPage"),draft=findChild(page,"sendInput")
        const original=stub.ports
        const originalSize=[appWindow.width,appWindow.height]
        const pins=findChild(page,"serialPinDialog"),array=findChild(page,"serialArrayDialog")
        appWindow.width=760;appWindow.height=500
        stub.lastSend=""
        stub.ports=[{name:"A",label:"测试板 A",deviceKey:"fixture-A"},{name:"B",label:"测试板 B",deviceKey:"fixture-B"}]
        migrationSettings.values=({"serial/portName":"A"})
        appWindow.settings=migrationSettings;appWindow.quickCommands=serialCommandsStub;appWindow.pageIndex=0
        function choose(name) {
            mouseClick(findChild(page,"serialSendMore"))
            const menu=findChild(page,"serialSendMenu");tryCompare(menu,"opened",true)
            const item=visualChild(menu.contentItem,name)
            verify(item!==null,name)
            mouseClick(item)
        }
        try {
            tryCompare(page,"activeProfileKey","serialBoards/fixture-A")
            choose("manageSerialPins");tryCompare(pins,"opened",true)
            const pinA=visualChild(pins.contentItem,"serialPin-a")
            verify(pinA!==null)
            tryVerify(function(){return pinA.enabled && pinA.visible && pinA.width>50 && pinA.height>10})
            waitForRendering(pinA)
            mouseClick(pinA,14,pinA.height/2);tryVerify(function(){return page.pinnedIds[0]==="a"})
            pins.close();tryCompare(pins,"opened",false)
            mouseClick(visualChild(page,"pinned-a"));compare(draft.text,"board-a")
            compare(findChild(page,"sendMode").currentIndex,1)
            const preview=findChild(appWindow,"serialPayloadPreview")
            tryCompare(preview,"text","待发 9 字节 · 62 6F 61 72 64 2D 61 0D 0A")
            verify(preview.visible && !preview.truncated)
            page.selectedPort="B"
            compare(page.pinnedIds.length,0);compare(draft.text,"")
            choose("manageSerialPins");tryCompare(pins,"opened",true)
            const pinB=visualChild(pins.contentItem,"serialPin-b")
            verify(pinB!==null);waitForRendering(pinB);mouseClick(pinB,14,pinB.height/2)
            tryVerify(function(){return page.pinnedIds[0]==="b"})
            pins.close();tryCompare(pins,"opened",false)
            mouseClick(visualChild(page,"pinned-b"));compare(draft.text,"AA55")
            page.selectedPort="A";compare(page.pinnedIds[0],"a");compare(draft.text,"board-a")
            choose("openSerialArray");tryCompare(array,"opened",true)
            const apply=findChild(array,"applySerialArray"),input=findChild(array,"serialArrayInput")
            verify(!apply.enabled);input.text="{0xAA, 1}";verify(!apply.enabled)
            mouseClick(findChild(array,"previewSerialArray"));verify(apply.enabled)
            input.text="{1<<2}";verify(!apply.enabled)
            mouseClick(findChild(array,"previewSerialArray"));verify(!apply.enabled);compare(draft.text,"board-a")
            input.text="{0xAA, 1}";mouseClick(findChild(array,"previewSerialArray"))
            mouseClick(apply);tryCompare(array,"opened",false);compare(draft.text,"AA 01")
            tryCompare(preview,"text","待发 2 字节 · AA 01")
            compare(stub.lastSend,"")
        } finally {
            pins.close();array.close();appWindow.quickCommands=null;appWindow.settings=null;stub.ports=original
            appWindow.width=originalSize[0];appWindow.height=originalSize[1]
        }
    }
    function test_serialSnapshotSearchAndLiveOutput() {
        const page=findChild(appWindow,"terminalPage"),model=stub.terminal
        serialRowsFixture.clear();stub.terminal=serialRowsFixture.model
        try {
            serialRowsFixture.appendText("第一轮 error");wait(20)
            mouseClick(findChild(page,"serialMark"))
            serialRowsFixture.appendText("第二轮 error");wait(20)
            mouseClick(findChild(page,"serialFind"))
            const query=findChild(page,"serialSearchText"),output=findChild(page,"serialSearchResults")
            query.text="error";compare(page.searchHits.length,1)
            verify(!output.text.includes("第一轮"));verify(output.text.includes("第二轮"))
            serialRowsFixture.appendText("第三轮 error");wait(40)
            compare(page.searchHits.length,1);verify(!output.text.includes("第三轮"))
            keyClick(Qt.Key_Escape);tryCompare(page,"searching",false)
            compare(findChild(page,"terminalMessageList").count,3)
            mouseClick(findChild(page,"serialFind"))
            query.text="error";compare(page.searchHits.length,2);verify(output.text.includes("第三轮"))
        } finally {
            page.resetSearch();stub.terminal=model
        }
    }
    function test_serialRowsLayout_data() {
        return [{tag:"860-dark",w:860,h:570,light:false,expected:12},{tag:"860-light",w:860,h:570,light:true,expected:12},
                {tag:"760-dark",w:760,h:500,light:false,expected:10},{tag:"760-light",w:760,h:500,light:true,expected:10}]
    }
    function test_serialRowsLayout(data) {
        const page=findChild(appWindow,"terminalPage"),view=findChild(page,"terminalMessageList"),model=stub.terminal
        const oldSize=[appWindow.width,appWindow.height],oldTheme=appWindow.lightMode
        serialRowsFixture.clear();stub.terminal=serialRowsFixture.model;stub.connected=true
        appWindow.serialAccess=serialAccessStub;appWindow.width=data.w;appWindow.height=data.h;appWindow.lightMode=data.light
        page.timingExpanded=false;page.continuousMode=false;page.follow=true
        try {
            for(let i=1;i<=26;i++)serialRowsFixture.appendText("模拟接收 · 数据 "+i)
            tryCompare(view,"count",26);wait(120);view.positionViewAtEnd();wait(40)
            verify(view.visible);compare(appWindow.width,data.w);compare(appWindow.height,data.h)
            let complete=0
            for(let i=0;i<view.count;i++){
                const row=view.itemAtIndex(i)
                if(row && row.y>=view.contentY-0.5 && row.y+row.height<=view.contentY+view.height+0.5)complete++
            }
            console.info(data.tag+": complete="+complete+" viewport="+view.width+"x"+view.height)
            grabImage(appWindow.contentItem).save(quickEvidenceDirectory+"/phase2-"+data.tag+"-short.png")
            verify(complete>=data.expected,"完整短行 "+complete+"，应至少 "+data.expected)
            for(const name of ["serialPort","serialCodexAuthorization","connectButton","sendInput","sendButton"]){
                const ctrl=findChild(page,name),p=ctrl.mapToItem(appWindow.contentItem,0,0)
                verify(ctrl.visible && p.x>=0 && p.x+ctrl.width<=data.w+0.5 && p.y+ctrl.height<=data.h+0.5,name)
            }
            const message="中文：记录以下路径\nC:\\fixtures\\"+"目录_".repeat(22)+"\\status.log\n"+"0123456789ABCDEF".repeat(10)
            serialRowsFixture.appendText(message);tryCompare(view,"count",27);wait(60);view.positionViewAtEnd();wait(40)
            const entry=findChild(page,"terminalMessageText_"+serialRowsFixture.idAt(26))
            verify(entry!==null);compare(entry.text,message);verify(entry.lineCount>3)
            verify(entry.contentWidth<=entry.width+1)
            entry.selectAll();compare(entry.selectedText,message);entry.deselect()
            grabImage(appWindow.contentItem).save(quickEvidenceDirectory+"/phase2-"+data.tag+"-long.png")
        } finally {
            stub.terminal=model;stub.connected=false;appWindow.serialAccess=null
            appWindow.width=oldSize[0];appWindow.height=oldSize[1];appWindow.lightMode=oldTheme
        }
    }
    function test_inlineTargetsFillNetworkAndSshWithoutConnecting() {
        appWindow.discovery=inlineDiscovery
        chooseNetwork(0)
        const network=findChild(appWindow,"networkTerminalPage")
        const target=findChild(network,"networkTarget")
        verify(target!==null);compare(target.count,1)
        findChild(network,"networkDrawerButton").clicked()
        target.activated(0)
        compare(findChild(appWindow,"networkHost").text,"192.168.8.7")
        compare(findChild(appWindow,"networkPort").text,"2222")
        compare(networkStub.connected,false)
        appWindow.pageIndex=4;boardStub.terminal.active=false
        findChild(appWindow,"terminalMode").currentIndex=0;wait(30)
        const host=findChild(appWindow,"sshHost")
        const sshPicker=findChild(host.parent.parent,"networkTarget")
        verify(sshPicker!==null)
        const count=boardStub.terminalCount
        sshPicker.activated(0)
        compare(host.text,"192.168.8.7");compare(boardStub.terminalCount,count)
        compare(boardStub.terminal.active,false)
    }
    function test_updateActions() {
        appWindow.pageIndex=2
        findChild(appWindow,"settingsPage").showUpdates()
        appWindow.width=1120;appWindow.height=760
        wait(120)
        const check=findChild(appWindow,"checkUpdates")
        const download=findChild(appWindow,"downloadUpdate")
        const install=findChild(appWindow,"installUpdate")
        verify(check.enabled);verify(download.enabled);verify(!install.enabled)
        verify(!findChild(appWindow,"uninstallApp").enabled)
        const before=updaterStub.checked;mouseClick(check);compare(updaterStub.checked,before+1)
        mouseClick(download);compare(updaterStub.downloaded,1)
        updaterStub.busy=true;verify(!check.enabled);verify(!download.enabled)
        updaterStub.busy=false;updaterStub.downloadReady=true
        verify(install.enabled);verify(!download.enabled)
        mouseClick(install);compare(updaterStub.installed,1)
        updaterStub.downloadReady=false
        appWindow.width=1200;appWindow.height=800
    }
    function test_connectAndSend() {
        findChild(appWindow,"connectionDrawer").open()
        const input = findChild(appWindow, "baudInput")
        input.text = "921600"
        const button = findChild(appWindow, "connectButton")
        verify(button.enabled)
        button.clicked()
        compare(stub.lastConfig.baud, "921600")
        compare(stub.lastConfig.dataBits, 8)
        compare(stub.lastConfig.port, "TEST")
        const send = findChild(appWindow, "sendButton")
        verify(send.enabled)
        compare(findChild(appWindow, "sendMode").currentIndex, 1)
        findChild(appWindow, "sendInput").text = "你好，开发板"
        send.clicked()
        compare(stub.lastSend, "你好，开发板")
        findChild(appWindow,"connectionDrawer").open();button.clicked()
        compare(stub.connected, false)
        verify(!send.enabled)
    }
    function test_themeAndDemo() {
        appWindow.width=760;appWindow.height=500
        appWindow.openSettings()
        const settingsPage=findChild(appWindow,"settingsPage")
        tryVerify(function(){return visualChild(settingsPage,"settingsSection1")!==null})
        mouseClick(visualChild(settingsPage,"settingsSection1"))
        tryCompare(settingsPage,"section",1)
        const themeButton = findChild(appWindow, "themeButton")
        const before = themeButton.text
        tryVerify(function(){return themeButton.visible && themeButton.width>0 && themeButton.height>0})
        verify(waitForPolish(settingsPage.sectionScroll))
        appWindow.requestActivate()
        themeButton.forceActiveFocus(Qt.TabFocusReason)
        tryCompare(themeButton,"activeFocus",true)
        keyClick(Qt.Key_Return)
        tryVerify(function(){return themeButton.text!==before})
        mouseClick(findChild(appWindow,"returnFromTools"))
        compare(stub.demoCount, 0)
        mouseClick(findChild(appWindow, "demoButton"))
        compare(stub.demoCount, 1)
        appWindow.width=860;appWindow.height=570
    }
    function test_homeTasks_data() {
        return [{tag:"默认窗口",w:860,h:570},{tag:"最小窗口",w:760,h:500}]
    }
    function test_homeTasks(data) {
        appWindow.pageIndex=8;appWindow.width=data.w;appWindow.height=data.h
        const home=findChild(appWindow,"homePage")
        verify(waitForPolish(home))
        const names=["serial","terminal","files","recent"]
        for(const name of names) {
            const card=findChild(home,"home-"+name), end=card.mapToItem(home,card.width,card.height)
            verify(card.visible && card.width>0 && card.height>0)
            verify(end.x<=home.width && end.y<=home.height,name+" 超出首页")
        }
        verify(!findChild(home,"home-recent").enabled)
        const start=findChild(home,"home-serial")
        appWindow.requestActivate();start.forceActiveFocus(Qt.TabFocusReason);tryCompare(start,"activeFocus",true)
        keyClick(Qt.Key_Tab);tryCompare(findChild(home,"home-terminal"),"activeFocus",true)
        keyClick(Qt.Key_Return);tryCompare(appWindow,"pageIndex",4);compare(findChild(appWindow,"boardBus").currentIndex,3)
        mouseClick(findChild(appWindow,"homeButton"));mouseClick(findChild(home,"home-files"));compare(appWindow.pageIndex,5)
        mouseClick(findChild(appWindow,"homeButton"));mouseClick(start);compare(appWindow.pageIndex,0)
        verify(findChild(appWindow,"baudInput").visible)
        verify(!findChild(findChild(appWindow,"terminalPage"),"connectionDrawer").opened)
        compare(appWindow.recentTask,null)
        appWindow.width=860;appWindow.height=570
    }
    function test_helpHoverAndDisabledReason() {
        appWindow.pageIndex=8;appWindow.width=760;appWindow.height=500
        const home=findChild(appWindow,"homePage"), start=findChild(home,"home-serial")
        const disabled=findChild(home,"home-recent"), bubble=findChild(appWindow,"workbenchHelpBubble")
        verify(bubble);verify(!disabled.enabled)
        const work=appWindow.contentItem
        mouseMove(start);wait(220);verify(!bubble.visible)
        mouseMove(work,3,work.height-3);wait(630);verify(!bubble.visible)
        mouseMove(disabled);tryCompare(bubble,"visible",true,1400)
        verify(bubble.description.includes("最近任务"))
        const edge=bubble.mapToItem(work,bubble.width,bubble.height)
        verify(edge.x<=work.width && edge.y<=work.height)
        // 提示靠窗口底部，不能盖住触发卡片。
        const box=bubble.mapToItem(work,0,0), card=disabled.mapToItem(work,0,0)
        verify(edge.y<=card.y || box.y>=card.y+disabled.height)
        grabImage(work).save(quickEvidenceDirectory+"/phase5-help-760.png")
        mouseMove(bubble);wait(250);verify(bubble.visible)
        mouseWheel(bubble,10,10,0,-120);tryCompare(bubble,"visible",false,500)
        appWindow.width=860;appWindow.height=570
    }
    function test_helpKeyboardAndCloseOnNavigation() {
        appWindow.pageIndex=8
        const home=findChild(appWindow,"homePage"), first=findChild(home,"home-serial")
        const next=findChild(home,"home-terminal"), bubble=findChild(appWindow,"workbenchHelpBubble")
        verify(waitForPolish(home))
        mouseMove(appWindow.contentItem,4,appWindow.height-4)
        appWindow.requestActivate();first.forceActiveFocus(Qt.TabFocusReason)
        tryCompare(first,"activeFocus",true)
        keyClick(Qt.Key_Tab);tryCompare(next,"activeFocus",true)
        tryCompare(bubble,"visible",true,1400)
        verify(bubble.description.includes("终端会话"))
        keyClick(Qt.Key_Escape)
        tryCompare(bubble,"visible",false,500)
        verify(next.activeFocus);compare(appWindow.pageIndex,8)
        mouseMove(first);tryCompare(bubble,"visible",true,1400)
        appWindow.pageIndex=0;tryCompare(bubble,"visible",false,500)
    }
    function test_helpPausesDuringPortNotice() {
        const page=findChild(appWindow,"terminalPage"), port=findChild(page,"serialPort")
        const bubble=findChild(appWindow,"workbenchHelpBubble")
        page.newPorts=["TEST-NOTICE"]
        mouseMove(port);wait(690)
        tryCompare(findChild(appWindow,"newSerialPortNotice"),"visible",true)
        verify(!bubble.visible)
        page.newPorts=[]
        mouseMove(appWindow.contentItem,4,appWindow.height-4)
        mouseMove(port);tryCompare(bubble,"visible",true,1400)
        verify(bubble.description.includes("不会自动连接"))
    }
    function test_groupedToolsDirectRoutes() {
        appWindow.pageIndex=8
        const drawer=findChild(appWindow,"navigationDrawer")
        for(const route of [["network",3],["http",7,0],["mqtt",7,1],["sample",9],["peripherals",4]]) {
            mouseClick(findChild(appWindow,"navigationButton"));tryCompare(drawer,"opened",true)
            tryVerify(function(){return visualChild(drawer.contentItem,"tool-"+route[0])!==null})
            mouseClick(visualChild(drawer.contentItem,"tool-"+route[0]));tryCompare(drawer,"visible",false)
            compare(appWindow.pageIndex,route[1])
            if(route.length>2)compare(findChild(appWindow,"internetTabs").currentIndex,route[2])
        }
        verify(findChild(appWindow,"boardBus").currentIndex<3)
        compare(appWindow.recentTask,null)
    }
    function test_recentFromUseRecoversWithoutOpening() {
        migrationSettings.values=({"serial/portName":"TEST","serial/baud":"230400","serial/draft":"原草稿"})
        appWindow.hide()
        const win=createTemporaryObject(windowComponent,null,{settings:migrationSettings,updater:null})
        verify(win);compare(win.pageIndex,8)
        win.requestActivate()
        const home=findChild(win,"homePage")
        tryVerify(function(){return findChild(home,"home-serial")!==null})
        verify(waitForPolish(home))
        mouseClick(findChild(home,"home-serial"))
        tryCompare(win,"pageIndex",0)
        const baud=findChild(win,"baudInput"), connect=findChild(win,"connectButton")
        tryCompare(baud,"text","230400");tryCompare(connect,"enabled",true)
        const opens=stub.openCount
        mouseClick(connect);tryCompare(stub,"connected",true);compare(stub.openCount,opens+1)
        const task=migrationSettings.values["navigation/recentTask"]
        compare(task.task,"serial");compare(task.selection.port,"TEST")
        mouseClick(findChild(win,"homeButton"));verify(stub.connected)
        mouseClick(findChild(win,"settingsButton"))
        compare(win.pageIndex,2)
        const startup=findChild(win,"restoreOnStartup")
        tryVerify(function(){return startup.visible && startup.width>0})
        startup.forceActiveFocus(Qt.TabFocusReason);tryCompare(startup,"activeFocus",true)
        keyClick(Qt.Key_Space);tryCompare(win,"restoreOnStartup",true)
        compare(migrationSettings.values["navigation/restoreOnStartup"],true)
        compare(migrationSettings.values["navigation/recentTask"].time,task.time)
        mouseClick(findChild(win,"returnFromTools"));compare(win.pageIndex,8)
        mouseClick(findChild(home,"home-recent"));compare(win.pageIndex,0);verify(stub.connected)
        mouseClick(connect);tryCompare(stub,"connected",false)
        win.close()
        const original=stub.ports
        try {
            stub.ports=[{name:"OTHER",label:"其他设备"}]
            const restarted=createTemporaryObject(windowComponent,null,{settings:migrationSettings,updater:null})
            verify(restarted);tryCompare(restarted,"pageIndex",0)
            compare(findChild(restarted,"terminalPage").selectedPort,"TEST")
            verify(findChild(restarted,"terminalPage").portOffline)
            compare(findChild(restarted,"baudInput").text,"230400")
            compare(findChild(restarted,"sendInput").text,"原草稿")
            verify(!findChild(restarted,"connectButton").enabled)
            verify(!stub.connected);compare(stub.openCount,opens+1)
            compare(migrationSettings.values["navigation/recentTask"].time,task.time)
        } finally {stub.ports=original}
    }
    function test_invalidRecentFallsBackToHome() {
        migrationSettings.values=({"navigation/restoreOnStartup":true,
            "navigation/recentTask":{version:1,task:"serial",target:"离线端口",time:Date.now(),selection:{port:"TEST",baud:"invalid"}}})
        const win=createTemporaryObject(windowComponent,null,{settings:migrationSettings,updater:null})
        verify(win);wait(80);compare(win.pageIndex,8)
        verify(!findChild(findChild(win,"homePage"),"home-recent").enabled)
    }
    function test_discoveredTcpResetsOldMode() {
        chooseNetwork(2)
        verify(findChild(appWindow,"networkLocalPort").visible)
        findChild(appWindow,"networkTerminalPage").useDevice({type:"network",address:"192.0.2.50:8765",config:{host:"192.0.2.50",port:8765,mode:0}})
        compare(findChild(appWindow,"networkHost").text,"192.0.2.50")
        compare(findChild(appWindow,"networkPort").text,"8765")
        compare(networkStub.connected,false)
    }
    function test_networkAndParserSource() {
        chooseNetwork(0)
        compare(appWindow.pageIndex, 3)
        verify(waitForPolish(appWindow.contentItem))
        const host = findChild(appWindow, "networkHost")
        verify(host !== null)
        host.text = "192.0.2.10"
        findChild(appWindow, "networkPort").text = "8765"
        const connect = findChild(appWindow, "networkConnectButton")
        wait(100)
        connect.clicked()
        compare(networkStub.lastConfig.host, "192.0.2.10")
        compare(networkStub.lastConfig.port, 8765)
        compare(stub.connected, false)
        compare(findChild(appWindow, "networkSendMode").currentIndex, 1)
        findChild(appWindow, "networkSendInput").text = "网络中文"
        findChild(appWindow, "networkSendButton").clicked()
        compare(networkStub.lastSend, "网络中文")
        connect.clicked()
        compare(networkStub.connected, false)
        navigateTo(1)
        verify(waitForPolish(appWindow.contentItem))
        const parserSource = findChild(appWindow, "parserSource")
        parserSource.currentIndex = 1
        parserSource.activated(1)
        findChild(appWindow, "applyParserButton").clicked()
        compare(networkStub.applyCount, 1)
        compare(stub.applyCount, 0)
    }
    function test_boardSourcesAndTerminal() {
        navigateTo(4)
        compare(appWindow.pageIndex, 4)
        verify(waitForPolish(appWindow.contentItem))
        findChild(appWindow,"boardDrawer").open()
        const source = findChild(appWindow, "boardSource")
        const bus = findChild(appWindow, "boardBus")
        const execute = findChild(appWindow, "boardExecuteButton")
        wait(100)
        bus.currentIndex = 0
        findChild(appWindow, "boardTx").text = "0010"
        for (let selected = 0; selected < 3; ++selected) {
            source.currentIndex = selected
            execute.clicked()
            compare(boardStub.source, selected)
            compare(boardStub.request.bus, "i2c")
            compare(boardStub.request.address, 80)
            compare(boardStub.request.tx, "0010")
        }
        bus.currentIndex = 1
        verify(waitForPolish(appWindow.contentItem))
        execute.clicked()
        compare(boardStub.request.bus, "spi")
        compare(boardStub.request.device, "/dev/spidev0.0")
        bus.currentIndex = 2
        verify(waitForPolish(appWindow.contentItem))
        execute.clicked()
        compare(boardStub.request.bus, "usb")
        compare(boardStub.request.op, "list")
        bus.currentIndex = 0
        verify(waitForPolish(appWindow.contentItem))
        findChild(appWindow, "sshHost").text = "192.0.2.20"
        const scroll=findChild(appWindow,"boardDrawerScroll")
        scroll.contentItem.contentY=Math.max(0,scroll.contentItem.contentHeight-scroll.availableHeight);wait(100)
        wait(100)
        const open=findChild(appWindow, "sshTerminalButton");verify(open.enabled);open.clicked()
        compare(boardStub.terminalCount, 1)
        compare(boardStub.ssh.host, "192.0.2.20")
        boardStub.terminal.active=false;boardStub.terminal.mode=-1
    }
    function test_terminalDrawerAndSessionActions() {
        appWindow.width=860;appWindow.height=570;appWindow.pageIndex=4
        findChild(appWindow,"boardBus").currentIndex=3
        verify(waitForPolish(appWindow.contentItem))
        const panel=findChild(appWindow,"embeddedTerminalView")
        verify(panel!==null)
        const page=findChild(appWindow,"boardPage")
        page.terminalModeChosen=false
        verify(page.terminalPicker)
        mouseClick(visualChild(page,"terminalChoice-local"))
        tryCompare(page,"terminalPicker",false)
        const open=findChild(appWindow,"sshTerminalButton")
        tryVerify(function(){return open.visible && open.enabled && open.width>0})
        waitForRendering(open);mouseClick(open);tryCompare(boardStub.terminal,"active",true)
        verify(!panel.readOnly)
        verify(panel.height>appWindow.height*0.50,"终端画面未取得主要空间")
        mouseClick(findChild(appWindow,"interruptTerminal"))
        compare(boardStub.terminal.lastKey,"ctrlC")
        boardStub.terminal.close()
        tryCompare(panel,"readOnly",true)
        const before=boardStub.terminalSessions.length
        mouseClick(findChild(appWindow,"newTerminalButton"))
        verify(page.terminalPicker)
        mouseClick(visualChild(page,"terminalChoice-serial"))
        compare(boardStub.terminalSessions.length,before+1)
        compare(page.terminalTransport,"serial")
        boardStub.terminal.lastKey=""
    }
    function test_adbDiscoveryControls() {
        appWindow.pageIndex=4
        findChild(appWindow,"boardDrawer").open()
        const mode=findChild(appWindow,"terminalMode")
        mode.currentIndex=3
        wait(100)
        const adb=boardStub.terminal.adb
        tryCompare(adb,"enabled",true)
        const devices=findChild(appWindow,"adbDevices")
        verify(devices!==null,"Android 页缺少设备选择列表")
        compare(devices.currentIndex,0)
        const initialRefreshes=boardStub.terminal.adb.refreshCount
        devices.popup.open();wait(20);devices.popup.close()
        compare(boardStub.terminal.adb.refreshCount,initialRefreshes+1)
        const refresh=findChild(appWindow,"adbRefreshButton")
        const before=adb.refreshCount;refresh.clicked();compare(adb.refreshCount,before+1)
        const open=findChild(appWindow,"sshTerminalButton")
        adb.ready=false;tryCompare(open,"enabled",false)
        tryCompare(findChild(appWindow,"boardExecuteButton"),"enabled",false)
        adb.ready=true;tryCompare(open,"enabled",true);open.clicked()
        compare(boardStub.terminal.lastConfig.serial,"boardA")
        compare(boardStub.terminal.lastConfig.adb,adb.resolvedPath)
        boardStub.terminal.active=false;boardStub.terminal.mode=-1
        mode.currentIndex=0;tryCompare(adb,"enabled",false)
    }
    function test_commandAssistant() {
        appWindow.pageIndex=4
        findChild(appWindow,"boardBus").currentIndex=3
        verify(waitForPolish(appWindow.contentItem))
        findChild(appWindow,"boardDrawer").open()
        const mode=findChild(appWindow,"terminalMode")
        verify(mode!==null)
        mode.currentIndex=2
        const scroll=findChild(appWindow,"boardDrawerScroll")
        scroll.contentItem.contentY=Math.max(0,scroll.contentItem.contentHeight-scroll.availableHeight)
        wait(100)
        findChild(appWindow,"sshTerminalButton").clicked()
        compare(boardStub.terminal.mode,2)
        findChild(appWindow,"commandAssistantButton").clicked()
        const assistant=findChild(appWindow,"commandAssistantWindow")
        const full=findChild(appWindow,"terminalFullLibraryButton")
        verify(full!==null);full.clicked()
        verify(assistant!==null);tryCompare(assistant,"visible",true)
        compare(assistant.width,760);compare(assistant.height,580)
        const edit=findChild(assistant,"commandEdit")
        edit.text="echo 可编辑"
        findChild(assistant,"applyCommandButton").clicked()
        compare(boardStub.terminal.lastFill,"echo 可编辑")
        compare(boardStub.terminal.lastKey,"")
        const system=findChild(assistant,"assistantSystem")
        system.currentIndex=0
        tryCompare(findChild(assistant,"applyCommandButton"),"enabled",false)
        const search=findChild(assistant,"commandSearch")
        search.text="不存在";tryCompare(assistant,"entryCount",0)
        search.text="";tryCompare(assistant,"entryCount",1)
        assistant.close()
        wait(80)
        findChild(appWindow,"boardAdvancedButton").clicked();wait(100)
        const terminalScroll=findChild(appWindow,"boardDrawerScroll")
        terminalScroll.contentItem.contentY=Math.max(0,terminalScroll.contentItem.contentHeight-terminalScroll.availableHeight)
        wait(50)
        visualChild(findChild(appWindow,"boardDrawer").contentItem,"terminalKey_enter").clicked()
        compare(boardStub.terminal.lastKey,"enter")
        boardStub.terminal.lastKey=""
        boardStub.terminal.active=false;boardStub.terminal.mode=-1;mode.currentIndex=0
    }
    function test_compactUsbLayout() {
        appWindow.width = 1120; appWindow.height = 760; appWindow.pageIndex = 4
        findChild(appWindow,"boardDrawer").open()
        findChild(appWindow, "boardBus").currentIndex = 2
        findChild(appWindow, "usbOperation").currentIndex = 1
        verify(waitForPolish(appWindow.contentItem))
        wait(100)
        const screenshot = grabImage(appWindow.contentItem)
        verify(screenshot.width > 0)
        screenshot.save("usb-compact.png")
        const viewport = findChild(appWindow, "boardDrawerScroll").contentItem
        viewport.contentY = Math.max(0, viewport.contentHeight - viewport.height)
        wait(100)
        findChild(appWindow, "boardExecuteButton").clicked()
        compare(boardStub.request.bus, "usb")
        compare(boardStub.request.op, "read")
        compare(boardStub.request.endpoint, 129)
        findChild(appWindow, "usbOperation").currentIndex = 0
        findChild(appWindow, "boardBus").currentIndex = 0
        viewport.contentY = 0
        appWindow.width = 1200; appWindow.height = 800
    }
    function test_dataRulesAndChart() {
        appWindow.pageIndex=1
        const view=findChild(appWindow,"protocolView")
        view.currentIndex=1;view.activated(1)
        verify(waitForPolish(appWindow.contentItem));wait(100)
        findChild(appWindow,"dataFormat").currentIndex=3
        findChild(appWindow,"dataSchema").text='[{"name":"x","offset":0,"type":"u16"}]'
        verify(waitForPolish(appWindow.contentItem));wait(100)
        findChild(appWindow,"dataRulesToggle").checked=true;wait(50)
        mouseClick(findChild(appWindow,"applyDataButton"))
        compare(stub.analysis.format,"binary")
        compare(JSON.parse(stub.analysis.schema)[0].name,"x")
        findChild(appWindow,"dataOutput").currentIndex=1
        verify(waitForPolish(appWindow.contentItem));wait(100)
        const chartImage=grabImage(appWindow.contentItem);verify(chartImage.width>0);chartImage.save("chart-layout.png")
        compare(findChild(appWindow,"chartField").currentText,"temperature")
        verify(!findChild(findChild(appWindow,"liveDataPanel"),"fileFormat").visible)
        view.currentIndex=0;view.activated(0)
    }
    function test_dataCompactRulesAndMedia() {
        appWindow.width=1120;appWindow.height=760;appWindow.pageIndex=1
        const view=findChild(appWindow,"protocolView")
        view.currentIndex=1;view.activated(1)
        const panel=findChild(appWindow,"dataFormat").parent.parent.parent
        panel.showRules=true
        findChild(appWindow,"dataFormat").currentIndex=3
        findChild(appWindow,"dataOutput").currentIndex=0
        verify(waitForPolish(appWindow.contentItem));wait(100)
        const rulesImage=grabImage(appWindow.contentItem);verify(rulesImage.width>0);rulesImage.save("data-compact.png")
        // 实例化播放器控件并加载本地视频，不调用播放。
        appWindow.pageIndex=9
        const offline=findChild(appWindow,"offlineSamplePage")
        compare(findChild(offline,"fileFormat").count,17)
        offlineStub.mediaKind="video"
        offlineStub.mediaUrl=Qt.resolvedUrl("../fixtures/sample.mp4")
        offlineStub.changed()
        verify(waitForPolish(appWindow.contentItem));wait(250)
        compare(findChild(offline,"dataOutput").currentIndex,3)
        const mediaImage=grabImage(appWindow.contentItem);verify(mediaImage.width>0);mediaImage.save("media-compact.png")
        offlineStub.mediaUrl="";offlineStub.mediaKind="";offlineStub.changed()
        findChild(appWindow,"dataOutput").currentIndex=0
        view.currentIndex=0;view.activated(0)
        appWindow.width=1200;appWindow.height=800
    }
    function test_selectedReceiveTrialAndReturn() {
        const oldModel=stub.terminal, oldAnalysis=stub.analysis
        try {
            serialRowsFixture.selectExampleFrame()
            stub.terminal=serialRowsFixture.model;stub.analysis=sampleDecoderFixture
            verify(sampleDecoderFixture.configure("utf8","[]"))
            findChild(appWindow,"serialParserButton").clicked()
            compare(appWindow.pageIndex,1)
            compare(findChild(appWindow,"protocolView").currentIndex,3)
            const panel=findChild(appWindow,"liveDataPanel")
            const inspectors=panel.parent.children.filter(function(item){return item.online===true})
            compare(inspectors.length,1)
            findChild(inspectors[0],"sampleSchema").text='[{"name":"温度","offset":0,"type":"u16","endian":"be","scale":0.01}]'
            findChild(inspectors[0],"sampleTrial").clicked()
            compare(findChild(inspectors[0],"sampleValue").text,"25")
            verify(findChild(inspectors[0],"sampleHex").text.includes("09 C4"))
            compare(stub.applyCount,0)
            verify(sampleDecoderFixture.enabled)
            appWindow.pageIndex=appWindow.parserReturnPage
            compare(appWindow.pageIndex,0)
            compare(stub.terminal.selectedCount,1)
            compare(stub.terminal.selectedPacket().hex,"AA 55 09 C4 0D 0A")
        } finally {stub.terminal=oldModel;stub.analysis=oldAnalysis;serialRowsFixture.clear()}
    }
    function test_fileTransferSelection() {
        appWindow.pageIndex=5;verify(waitForPolish(appWindow.contentItem));wait(100)
        const mode=findChild(appWindow,"transferMode"),start=findChild(appWindow,"transferStart")
        mode.currentIndex=0
        findChild(appWindow,"transferFile").text="C:/test.bin"
        findChild(appWindow,"transferFolder").text="E:/"
        mouseClick(start)
        compare(transferStub.selectedMode,0);compare(transferStub.destination,"E:/")
        mode.currentIndex=1;verify(waitForPolish(appWindow.contentItem));wait(100)
        verify(!start.enabled)
        findChild(appWindow,"transferHost").text="192.0.2.30"
        findChild(appWindow,"transferRemote").text="/tmp/test.bin"
        findChild(appWindow,"transferOverwrite").checked=true
        verify(start.enabled)
        mouseClick(start)
        compare(transferStub.selectedMode,1);compare(transferStub.config.remote,"/tmp/test.bin")
        const image=grabImage(appWindow.contentItem);verify(image.width>0);image.save("transfer-layout.png")
        mode.currentIndex=2;verify(waitForPolish(appWindow.contentItem));wait(100)
        mouseClick(start);compare(transferStub.selectedMode,2);compare(transferStub.destination,"C:/test.bin")
        appWindow.width=1120;appWindow.height=760
        verify(waitForPolish(appWindow.contentItem));wait(100)
        const compactImage=grabImage(appWindow.contentItem);verify(compactImage.width>0);compactImage.save("transfer-compact.png")
        appWindow.width=1200;appWindow.height=800
        mode.currentIndex=0
    }
}

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Dialogs
import "../components" as C

Item {
    id: root
    required property var files
    property var settings: null
    property var transfer: null
    property var toolManager: null
    signal toolSettingsRequested(string componentId)
    signal taskUsed(string target, var selection)
    signal sampleRequested(var bytes, string name, bool truncated)
    readonly property bool configReady: !settings || form.ready
    property bool choosingSource: true
    readonly property var sources: [
        {mode:3,title:"本机或 U 盘",description:"本机磁盘和可移动卷",icon:"▱",tint:C.Theme.accent},
        {mode:4,title:"共享目录",description:"Windows SMB 共享",icon:"▦",tint:C.Theme.blue},
        {mode:2,title:"SFTP",description:"通过 SSH 访问设备文件",icon:"▣",tint:C.Theme.dark?"#bba7ec":"#765daf"},
        {mode:0,title:"ADB 设备",description:"USB 或网络 ADB",icon:">_",tint:C.Theme.orange},
        {mode:1,title:"MTP 设备",description:"USB 便携设备",icon:"◇",tint:C.Theme.accent}
    ]
    readonly property string sourceTitle: ["ADB 设备","MTP 设备","SFTP","本机或 U 盘","共享目录"][transport.currentIndex] || "文件管理"
    readonly property string taskTarget: choosingSource ? "选择文件来源" : kind==="sftp" ? host.text || "未设置主机" : kind==="adb" ? selectedPort || "未选择设备" : sourceTitle
    readonly property string taskStatus: choosingSource ? "本机 / 设备文件" : sourceTitle+(remotePath.text ? " · "+remotePath.text : " · 未打开目录")
    readonly property bool configurableSource: kind==="adb" || kind==="sftp"
    function showFileSettings(group, anchor) {
        fileSettings.group=group
        fileSettings.returnFocus=anchor
        if(group==="upload")writePermission.checked=false
        fileSettings.open()
    }
    onVisibleChanged:if(!visible && fileSettings && fileSettings.visible)fileSettings.close()
    function selectSource(index) {
        if(busy || !Number.isInteger(index) || index<0 || index>=5)return
        transport.currentIndex=index
        choosingSource=false
        if(settings)settings.setValue("fileBrowser/transport",index)
    }
    function restoreTask(selection) {
        if(busy || !selection || !Number.isInteger(selection.transport) || selection.transport<0 || selection.transport>=5)return
        selectSource(selection.transport)
        if(kind==="sftp") {
            if(Number.isInteger(selection.system) && selection.system>=0 && selection.system<4)sftpSystem.currentIndex=selection.system
            if(typeof selection.host==="string")host.text=selection.host
            if(typeof selection.user==="string")user.text=selection.user
            if(typeof selection.port==="string")port.text=selection.port
        } else if(kind==="adb" && typeof selection.serial==="string") {
            selectedPort=selection.serial
            if(adb)adb.selectedSerial=selectedPort
        }
        if(typeof selection.path==="string")remotePath.text=selection.path
    }
    property bool updating: false
    property bool awaitingBrowse: false
    property var pendingBrowse: null
    property var lastLocation: null
    property bool invalidateAfterBusy: false
    property var history: []
    property var selected: null
    property var pendingDelete: null
    property string deleteTarget: ""
    property string sortColumn: "name"
    property bool sortDescending: false
    function fileType(entry) {
        if(entry.link)return "符号链接"
        if(entry.directory)return "文件夹"
        const dot=entry.name.lastIndexOf(".")
        return dot>0 ? entry.name.slice(dot+1).toUpperCase()+" 文件" : "文件"
    }
    function fileSize(entry) {
        if(entry.directory || entry.size===undefined)return "—"
        const bytes=Number(entry.size)
        return bytes<1024 ? bytes+" B" : bytes<1048576 ? (bytes/1024).toFixed(1)+" KB" : (bytes/1048576).toFixed(1)+" MB"
    }
    function sortBy(column) {sortDescending=sortColumn===column ? !sortDescending : false;sortColumn=column}
    readonly property var sortedEntries: {
        const column=sortColumn, direction=sortDescending?-1:1
        return (files ? files.entries.slice() : []).sort(function(a,b) {
            if(!!a.directory!==!!b.directory)return a.directory?-1:1
            const x=column==="size"?Number(a.size || 0):column==="type"?fileType(a):a.name.toLowerCase()
            const y=column==="size"?Number(b.size || 0):column==="type"?fileType(b):b.name.toLowerCase()
            return (x<y?-1:x>y?1:0)*direction
        })
    }
    readonly property bool addressDirty: !!files && !!files.listed && (smb ? uncPath(remotePath.text)!==files.path : remotePath.text!==files.path)
    readonly property bool fileSelected: !!selected && !addressDirty && !selected.directory && !selected.link
    readonly property bool canPreview: !!files && typeof files.readPreview==="function" && (kind==="local" || kind==="adb")
    property bool awaitingPreview: false
    property bool previewOpen: false
    property string previewOrigin: ""
    property string previewTarget: ""
    property real previewScrollPosition: 0
    property int searchPosition: -1
    readonly property var previewData: files && files.preview ? files.preview : ({})
    function requestPreview(item) {
        if(!item || item.directory || item.link || !files || busy || addressDirty)return false
        if(!canPreview){pathError="此来源不支持限量预览，请使用下载。";return false}
        pathError=""
        previewOrigin=kind==="local" && !smb && !files.path.startsWith("//") ? "本地" : "设备端"
        previewTarget=kind==="adb" ? targetSerial : smb ? sourceTitle : ""
        previewScrollPosition=listing.contentY
        awaitingPreview=true
        if(files.readPreview(item.id))return true
        awaitingPreview=false;return false
    }
    function closePreview() {
        if(!previewOpen)return
        previewOpen=false
        files.clearPreview()
        Qt.callLater(function(){listing.contentY=previewScrollPosition;listing.forceActiveFocus()})
    }
    function revealPreview(position) {
        const viewport=previewScroll.contentItem
        viewport.contentY=Math.max(0,Math.min(viewport.contentHeight-previewScroll.availableHeight,previewBody.positionToRectangle(position).y))
    }
    function updatePreviewSearch() {
        const value=previewSearch.text
        if(!value){searchPosition=-1;previewBody.deselect();return}
        let index=previewBody.text.indexOf(value,searchPosition<0?0:searchPosition+value.length)
        if(index<0)index=previewBody.text.indexOf(value)
        searchPosition=index
        if(index<0)previewBody.deselect()
        else {previewBody.select(index,index+value.length);revealPreview(index)}
    }
    function requestDelete() {
        if(!selected || busy || addressDirty)return
        pendingDelete=selected
        deleteTarget=kind+"|"+files.path+"|"+JSON.stringify(config())
        deleteDialog.open()
    }
    readonly property bool smb: transport.currentIndex===4
    readonly property string kind: ["adb","mtp","sftp","local","local"][transport.currentIndex] || "adb"
    property string pathError: ""
    function uncPath(value) {
        const path=value.replace(/\\/g,"/").replace(/\/+$/,"")
        if(!/^\/\/[^/]+\/[^/]+(?:\/.*)?$/.test(path))return ""
        const parts=path.slice(2).split("/")
        for(const part of parts)if(!part || part==="." || part===".." || /[\x00-\x1f:*?"<>|]/.test(part))return ""
        return path
    }
    function sftpDefaults() {
        if(kind!=="sftp" || !remotePath || (form && form.restoring))return
        updating=true
        remotePath.text=["/","/sdcard","/C:/Users","/"][sftpSystem.currentIndex] || "/"
        user.text=["root","shell","",""][sftpSystem.currentIndex] || ""
        updating=false;invalidate()
    }
    readonly property bool busy: !!files && files.busy
    readonly property var adb: files ? files.adb : null
    readonly property string targetSerial: adb ? adb.selectedSerial : ""
    onTargetSerialChanged: {
        if(form && form.ready && !form.restoring && targetSerial)selectedPort=targetSerial
        if(kind==="adb")invalidate()
    }
    function config() {return {adb:adbTool.text,serial:adb?adb.selectedSerial:"",host:host.text,user:user.text,port:Number(port.text),key:identity.text}}
    function invalidate() {
        if(updating)return
        pathError=""
        if(deleteDialog && deleteDialog.visible)deleteDialog.reject()
        if(previewOpen){previewOpen=false;if(files)files.clearPreview()}
        selected=null;history=[];lastLocation=null;if(writePermission)writePermission.checked=false
        if(awaitingPreview && files && busy)files.cancel()
        if(busy){invalidateAfterBusy=true;return}
        invalidateAfterBusy=false
        if(files)files.reset()
    }
    function open(path,action) {
        if(!files || busy)return false
        pathError=""
        if(smb) {
            path=uncPath(path)
            if(!path){pathError="请输入有效的 UNC 共享目录，例如 \\\\主机\\共享；不支持相对路径。";return false}
        }
        const previous=files.listed ? {path:files.path,id:selected?selected.id:"",scroll:listing.contentY} : lastLocation
        const restore=action==="back" && history.length ? history[history.length-1] : null
        pendingBrowse={previous:previous,restore:restore}
        awaitingBrowse=true
        selected=null
        writePermission.checked=false
        if(files.browse(kind,path,config()))return true
        awaitingBrowse=false;pendingBrowse=null;return false
    }
    function goBack() {if(history.length && !busy)open(history[history.length-1].path,"back")}
    function goParent() {
        if(files && files.canGoParent && !addressDirty && !busy)open(files.parentPath,"parent")
    }
    onKindChanged: {
        updating=true
        if(remotePath)remotePath.text=kind==="adb"?"/sdcard":kind==="sftp"?(["/","/sdcard","/C:/Users","/"][sftpSystem.currentIndex] || "/"):""
        updating=false;invalidate()
    }
    onSmbChanged: {
        if(!remotePath || (transport.currentIndex!==3 && transport.currentIndex!==4))return
        updating=true;remotePath.text="";updating=false;invalidate()
    }
    Binding {target:root.adb;property:"enabled";value:root.visible && !root.choosingSource && root.kind==="adb";when:root.adb!==null}
    Connections {
        target:root.files
        function onChanged() {
            if(!root.files.busy && root.invalidateAfterBusy){
                root.awaitingBrowse=false;root.pendingBrowse=null;root.awaitingPreview=false;root.invalidate();return
            }
            if(!root.files.busy && root.awaitingBrowse) {
                root.awaitingBrowse=false
                const navigation=root.pendingBrowse
                root.pendingBrowse=null
                if(root.files.success && navigation){
                    const path=root.files.path
                    if(navigation.restore)root.history=root.history.slice(0,-1)
                    else if(navigation.previous && navigation.previous.path!==path)root.history=root.history.concat([navigation.previous]).slice(-100)
                    root.lastLocation={path:path,id:"",scroll:0}
                    root.updating=true;remotePath.text=path;root.updating=false
                    if(navigation.restore){
                        root.selected=root.files.entries.find(item=>item.id===navigation.restore.id) || null
                        Qt.callLater(function(){listing.contentY=navigation.restore.scroll})
                    }else listing.positionViewAtBeginning()
                    const selection={transport:transport.currentIndex,path:path}
                    if(root.kind==="sftp")Object.assign(selection,{system:sftpSystem.currentIndex,host:host.text,user:user.text,port:port.text})
                    if(root.kind==="adb")selection.serial=root.targetSerial
                    root.taskUsed(root.sourceTitle+(path?" · "+path:""),selection)
                }
            }
            if(!root.files.busy && root.awaitingPreview){
                root.awaitingPreview=false
                if(root.files.success && typeof root.files.preview.path==="string"){
                    root.previewOpen=true;previewSearch.text="";root.searchPosition=-1
                    Qt.callLater(function(){root.revealPreview(0);previewBody.forceActiveFocus()})
                }
            }
        }
    }
    C.PersistentForm {
        id:form;settings:root.settings;scope:"fileBrowser"
        fields:[{key:"transport",object:transport,property:"currentIndex"},{key:"sftpSystem",object:sftpSystem,property:"currentIndex"},{key:"path",object:remotePath,property:"text"},
            {key:"host",object:host,property:"text"},{key:"user",object:user,property:"text"},{key:"port",object:port,property:"text"},
            {key:"identity",object:identity,property:"text"},{key:"adbTool",object:adbTool,property:"text"},
            {key:"serial",object:root,property:"selectedPort"},{key:"source",object:localFile,property:"text"},
            {key:"saveDirectory",object:saveDirectory,property:"text"}]
        onRestored:{
            const saved=root.settings.value("fileBrowser/transport",-1)
            root.choosingSource=!Number.isInteger(saved) || saved<0 || saved>=5
            if(root.adb){root.adb.executablePath=adbTool.text;if(root.selectedPort)root.adb.selectedSerial=root.selectedPort;else root.selectedPort=root.adb.selectedSerial}
            writePermission.checked=false
        }
    }
    // 使用PersistentForm允许的选择字段，内容为ADB序列号或网络端点。
    property string selectedPort: ""
    Dialog {
        id:deleteDialog;objectName:"browserDeleteDialog";modal:true;title:"确认永久删除"
        x:Math.max(0,(root.width-width)/2);y:Math.max(0,(root.height-height)/2);width:Math.min(460,root.width-24)
        closePolicy:Popup.CloseOnEscape
        contentItem:ColumnLayout {
            spacing:16
            Label {Layout.fillWidth:true;wrapMode:Text.Wrap;textFormat:Text.PlainText;text:root.pendingDelete?"永久删除“"+root.pendingDelete.name+"”？"+(root.pendingDelete.directory?"目录中的文件和子目录也将删除。":"")+"\n此操作不进入回收站，不能撤回。":""}
            RowLayout {
                Layout.alignment:Qt.AlignRight
                C.ActionButton {text:"取消";onClicked:deleteDialog.reject()}
                C.ActionButton {objectName:"browserConfirmDelete";text:"永久删除";danger:true;onClicked:deleteDialog.accept()}
            }
        }
        onAccepted: {
            if(root.pendingDelete && root.files && root.deleteTarget===root.kind+"|"+root.files.path+"|"+JSON.stringify(root.config()))
                root.files.removeEntry(root.pendingDelete.id,true)
            root.selected=null;root.pendingDelete=null
        }
        onRejected:root.pendingDelete=null
    }
    FileDialog {id:sourceDialog;title:"选择要上传的文件";onAccepted:localFile.text=root.transfer.localPath(selectedFile)}
    FolderDialog {id:saveDialog;title:"选择下载保存目录";onAccepted:saveDirectory.text=root.transfer.localPath(selectedFolder)}
    FileDialog {
        id:previewSave;title:"另存已读取的字节";fileMode:FileDialog.SaveFile
        onAccepted:if(root.previewOpen && root.files)root.files.savePreview(selectedFile)
    }
    ColumnLayout {
        anchors.fill:parent;anchors.margins:12;spacing:10;visible:root.choosingSource
        Text {text:"从哪里浏览文件？";font.pixelSize:24;font.weight:Font.DemiBold;color:C.Theme.text}
        Text {text:"只展示所选来源对应的目录和认证入口。";font.pixelSize:13;color:C.Theme.muted}
        GridLayout {
            Layout.fillWidth:true;Layout.fillHeight:true;columns:3;uniformCellWidths:true;uniformCellHeights:true;columnSpacing:12;rowSpacing:12
            Repeater {
                model:root.sources
                Button {
                    id:sourceCard;required property var modelData
                    objectName:"fileSource-"+modelData.mode;text:modelData.title
                    Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumWidth:0;padding:12
                    hoverEnabled:true;focusPolicy:Qt.StrongFocus
                    Accessible.description:modelData.description
                    C.HelpAnchor {target:sourceCard;description:sourceCard.modelData.description}
                    onClicked:root.selectSource(modelData.mode)
                    Keys.onReturnPressed:function(event){if(!event.isAutoRepeat)click()}
                    Keys.onEnterPressed:function(event){if(!event.isAutoRepeat)click()}
                    background:Rectangle {
                        radius:11;color:C.Theme.panel;border.width:sourceCard.visualFocus?2:1
                        border.color:sourceCard.hovered || sourceCard.visualFocus ? sourceCard.modelData.tint : C.Theme.line
                    }
                    contentItem:ColumnLayout {
                        spacing:6
                        Text {text:sourceCard.modelData.icon;color:sourceCard.modelData.tint;font.pixelSize:20;font.family:"Consolas"}
                        Text {text:sourceCard.text;color:C.Theme.text;font.pixelSize:18;font.weight:Font.DemiBold}
                        Text {text:sourceCard.modelData.description;color:C.Theme.muted;font.pixelSize:12;Layout.fillWidth:true;wrapMode:Text.Wrap}
                        Item {Layout.fillHeight:true}
                    }
                }
            }
        }
        Text {text:"已保存的来源可以直接恢复。";font.pixelSize:12;color:C.Theme.muted}
    }
    ColumnLayout {
        anchors.fill:parent;anchors.margins:10;spacing:9;visible:root.previewOpen
        RowLayout {
            Layout.fillWidth:true
            Text {Layout.fillWidth:true;text:root.previewData.name || "";textFormat:Text.PlainText;elide:Text.ElideMiddle;color:C.Theme.text;font.bold:true;font.pixelSize:22}
            C.ActionButton {objectName:"filePreviewBack";text:"返回目录";helpText:"回到原目录，保留文件选区与列表位置。";onClicked:root.closePreview()}
            C.ActionButton {objectName:"filePreviewSave";text:"另存已读…";enabled:!root.busy;helpText:"将已读的字节另存到本机，不修改源文件。";onClicked:previewSave.open()}
        }
        TextEdit {
            Layout.fillWidth:true;Layout.maximumHeight:44;clip:true;readOnly:true;selectByMouse:true;wrapMode:TextEdit.WrapAnywhere;textFormat:TextEdit.PlainText
            color:C.Theme.muted;font.pixelSize:12;text:root.previewOrigin+(root.previewTarget?" · "+root.previewTarget:"")+" / "+(root.previewData.path || "")
        }
        C.Panel {
            Layout.fillWidth:true;Layout.fillHeight:true
            ColumnLayout {
                anchors.fill:parent;anchors.margins:10;spacing:6
                RowLayout {
                    Layout.fillWidth:true
                    Text {
                        Layout.fillWidth:true;color:C.Theme.accent;font.pixelSize:12;elide:Text.ElideRight
                        text:"只读 · 前 "+(root.previewData.length ?? 0)+" 字节"+
                            (root.previewData.size>=0?" / 共 "+root.previewData.size+" 字节":"")+
                            (root.previewData.truncated?" · 已截断":"")
                    }
                    C.ActionButton {text:"看开头";implicitHeight:28;onClicked:root.revealPreview(0)}
                    C.ActionButton {text:"已读末尾";implicitHeight:28;onClicked:root.revealPreview(previewBody.length)}
                    C.ActionButton {
                        objectName:"filePreviewSample";text:"试解此文件";implicitHeight:28
                        helpText:"将已读取的字节送入独立离线试解，保留当前文件位置。"
                        enabled:root.previewData.length>0
                        onClicked:root.sampleRequested(root.previewData.bytes,root.previewData.name,root.previewData.truncated)
                    }
                }
                RowLayout {
                    Layout.fillWidth:true
                    C.InputBox {
                        id:previewSearch;objectName:"filePreviewSearch";Layout.fillWidth:true;implicitHeight:30
                        placeholderText:"查找已读取的文本";onTextChanged:{root.searchPosition=-1;root.updatePreviewSearch()}
                        onAccepted:root.updatePreviewSearch()
                    }
                    Text {color:C.Theme.muted;font.pixelSize:11;text:!previewSearch.text?"":root.searchPosition<0?"没有匹配":"第 "+(root.searchPosition+1)+" 个字符处"}
                    C.ActionButton {text:"下一处";implicitHeight:28;enabled:root.searchPosition>=0;onClicked:root.updatePreviewSearch()}
                }
                Item {
                    Layout.fillWidth:true;Layout.fillHeight:true
                    ScrollView {
                        id:previewScroll;anchors.fill:parent;contentWidth:availableWidth;clip:true
                        TextArea {
                            id:previewBody;objectName:"filePreviewBody";readOnly:true;selectByMouse:true;persistentSelection:true
                            leftPadding:previewGutter.width+6
                            textFormat:TextEdit.PlainText;wrapMode:TextEdit.WrapAnywhere;font.family:"Consolas";font.pixelSize:14
                            text:root.previewData.text || "";color:C.Theme.text;background:null
                            Keys.onEscapePressed:root.closePreview()
                        }
                    }
                    Item {
                        id:previewGutter;objectName:"filePreviewGutter";clip:true
                        anchors.left:parent.left;anchors.top:parent.top;anchors.bottom:parent.bottom;width:45
                        readonly property real scrollY: previewScroll.contentItem.contentY
                        readonly property var starts: {
                            const text=previewBody.text
                            const positions=[0]
                            for(let i=text.indexOf("\n");i>=0;i=text.indexOf("\n",i+1))positions.push(i+1)
                            return positions
                        }
                        readonly property var visibleLines: {
                            if(!root.previewOpen || !previewBody.width || !previewBody.contentHeight || !previewBody.lineCount || !height)return []
                            // 以正文光标的位置为准，软换行不增加行号；只绘制视口中的行。
                            let first=0, end=starts.length
                            while(first<end){
                                const mid=(first+end)>>1
                                const rect=previewBody.positionToRectangle(starts[mid])
                                if(rect.y+rect.height<scrollY)first=mid+1
                                else end=mid
                            }
                            const lines=[]
                            for(let i=first;i<starts.length;i++){
                                const rect=previewBody.positionToRectangle(starts[i])
                                const y=rect.y-scrollY
                                if(y>=height)break
                                lines.push({number:i+1,y:y,height:rect.height})
                            }
                            return lines
                        }
                        Repeater {
                            model:previewGutter.visibleLines
                            Text {
                                required property var modelData
                                objectName:"filePreviewLineNumber-"+modelData.number
                                width:previewGutter.width-8;y:modelData.y;height:modelData.height
                                horizontalAlignment:Text.AlignRight;verticalAlignment:Text.AlignVCenter
                                font.family:"Consolas";font.pixelSize:12;color:C.Theme.muted;text:modelData.number
                            }
                        }
                    }
                }
            }
        }
        Text {
            Layout.fillWidth:true;elide:Text.ElideRight;textFormat:Text.PlainText
            color:root.files && !root.files.success?C.Theme.red:C.Theme.muted;font.pixelSize:11
            text:root.files?root.files.status:""
        }
    }
    Drawer {
        id:fileSettings;objectName:"browserSettingsDrawer";parent:root
        width:Math.min(330,root.width-32);height:root.height;edge:Qt.RightEdge
        interactive:false;focus:true
        closePolicy:Popup.CloseOnEscape | Popup.CloseOnPressOutside
        property string group:"source"
        property Item returnFocus:null
        onOpened:{settingsScroll.contentItem.contentY=0;closeFileSettings.forceActiveFocus()}
        onClosed: {
            if(group==="upload")writePermission.checked=false
            const previous=returnFocus
            returnFocus=null
            Qt.callLater(function(){if(root.visible && previous && previous.visible && previous.enabled)previous.forceActiveFocus()})
        }
        background:Rectangle {color:C.Theme.panel;border.color:C.Theme.line}
            ScrollView {
                id:settingsScroll;objectName:"browserSettingsScroll"
                anchors.fill:parent;anchors.margins:14;contentWidth:availableWidth;clip:true
                Keys.onEscapePressed:fileSettings.close()
                ColumnLayout {
                    width:settingsScroll.availableWidth;spacing:9
                    RowLayout {
                        Layout.fillWidth:true
                        Text {Layout.fillWidth:true;text:({source:"设置目标",advanced:"高级配置",upload:"上传到当前目录",download:"下载选中文件"})[fileSettings.group];color:C.Theme.text;font.pixelSize:16;font.weight:Font.DemiBold}
                        C.ActionButton {id:closeFileSettings;objectName:"closeFileSettings";text:"关闭";implicitHeight:28;onClicked:fileSettings.close()}
                    }
                    C.SelectBox {id:transport;objectName:"fileTransport";visible:false;model:["USB / 网络 · ADB","USB · MTP 便携设备","网络 · SFTP（各系统）","本地 / USB磁盘","网络 · SMB Windows共享"]}
                    Text {visible:fileSettings.group==="source";Layout.fillWidth:true;wrapMode:Text.Wrap;font.pixelSize:11;color:C.Theme.muted;text:root.kind==="adb"?"USB 需调试授权；网络 ADB 需设备已开放服务。仅在点击连接后接入网络设备。":"目标需启用 SSH/SFTP，请预先核对主机指纹并配置密钥或 ssh-agent；此页不支持交互密码认证。"}
                    C.SelectBox {
                        objectName:"fileAdbDevices";visible:fileSettings.group==="source" && root.kind==="adb";Layout.fillWidth:true;enabled:!root.busy
                        model:root.adb?root.adb.devices:[];textRole:"label"
                        currentIndex:{for(let i=0;i<count;i++)if(model[i].serial===root.adb.selectedSerial)return i;return -1}
                        displayText:currentIndex>=0?currentText:"等待已授权的USB / 网络ADB设备"
                        onActivated:function(index){root.adb.selectedSerial=model[index].serial;root.selectedPort=model[index].serial;root.invalidate()}
                        popup.onAboutToShow:if(root.adb)root.adb.refresh()
                    }
                    Text {visible:fileSettings.group==="source" && root.kind==="adb";Layout.fillWidth:true;wrapMode:Text.Wrap;text:root.adb?root.adb.status:"ADB未加载";font.pixelSize:10;color:C.Theme.muted}
                    C.AdbNetwork {visible:fileSettings.group==="source" && root.kind==="adb";Layout.fillWidth:true;adb:root.adb;settings:root.settings;scope:"fileAdbNetwork";editable:!root.busy}
                    C.SelectBox {id:sftpSystem;objectName:"fileSftpSystem";visible:fileSettings.group==="source" && root.kind==="sftp";Layout.fillWidth:true;enabled:!root.busy;model:["Linux","Android（SSH服务）","Windows（OpenSSH）","通用 SFTP"];onCurrentIndexChanged:root.sftpDefaults()}
                    Text {visible:fileSettings.group==="source" && root.kind==="sftp";Layout.fillWidth:true;wrapMode:Text.Wrap;font.pixelSize:10;color:C.Theme.muted;text:sftpSystem.currentIndex===2?"Windows OpenSSH目录示例 /C:/Users；填写远端Windows账户。受服务端根目录/权限限制，请按实际路径修改。":sftpSystem.currentIndex===1?"Android需额外启用SSH/SFTP服务；账户及目录以该服务为准，USB调试不提供SFTP。":"填写SSH服务端账户及绝对目录；系统选项只提供默认提示，不会自动访问。"}
                    C.InputBox {id:host;objectName:"fileHost";visible:fileSettings.group==="source" && root.kind==="sftp";Layout.fillWidth:true;placeholderText:"SSH / SFTP 主机或 IP";enabled:!root.busy;onTextChanged:root.invalidate()}
                    RowLayout {
                        visible:fileSettings.group==="source" && root.kind==="sftp";Layout.fillWidth:true
                        C.InputBox {id:user;objectName:"fileUser";Layout.fillWidth:true;text:"root";placeholderText:sftpSystem.currentIndex===2?"远端Windows账户":sftpSystem.currentIndex===1?"SSH服务账户":"SSH用户名";enabled:!root.busy;onTextChanged:root.invalidate()}
                        C.InputBox {id:port;Layout.preferredWidth:70;text:"22";validator:IntValidator {bottom:1;top:65535} enabled:!root.busy;onTextChanged:root.invalidate()}
                    }
                    C.InputBox {id:identity;objectName:"fileIdentity";visible:fileSettings.group==="advanced" && root.kind==="sftp";Layout.fillWidth:true;placeholderText:"SSH 私钥路径（可选）";enabled:!root.busy;onTextChanged:root.invalidate()}
                    C.InputBox {id:adbTool;objectName:"fileAdbTool";visible:fileSettings.group==="advanced" && root.kind==="adb";Layout.fillWidth:true;placeholderText:"adb.exe 路径（留空自动寻找）";enabled:!root.busy;onEditingFinished:{if(root.adb)root.adb.executablePath=text;root.invalidate()}}
                    Text {visible:fileSettings.group==="upload" || fileSettings.group==="download";Layout.fillWidth:true;wrapMode:Text.Wrap;textFormat:Text.PlainText;color:C.Theme.muted;font.pixelSize:12;text:fileSettings.group==="upload"?"目标："+(root.files?root.files.path:""):"文件："+(root.selected?root.selected.name:"")}
                    C.InputBox {id:localFile;objectName:"browserUploadFile";visible:fileSettings.group==="upload";Layout.fillWidth:true;placeholderText:"本地来源文件";enabled:!root.busy;onTextChanged:writePermission.checked=false}
                    C.ActionButton {text:"选择本地文件";visible:fileSettings.group==="upload";Layout.fillWidth:true;enabled:!!root.transfer && !root.busy;onClicked:sourceDialog.open()}
                    CheckBox {id:writePermission;objectName:"browserAllowWrite";visible:fileSettings.group==="upload" && root.kind==="sftp";text:"允许写入 / 覆盖远端同名文件";palette.windowText:C.Theme.text;enabled:!root.busy}
                    C.ActionButton {objectName:"browserUpload";text:"上传文件";visible:fileSettings.group==="upload";Layout.fillWidth:true;primary:true;enabled:root.canUpload && localFile.text!=="" && (root.kind!=="sftp" || writePermission.checked);onClicked:if(root.files.upload(localFile.text,writePermission.checked))fileSettings.close()}
                    C.InputBox {id:saveDirectory;objectName:"browserSaveDirectory";visible:fileSettings.group==="download";Layout.fillWidth:true;placeholderText:"本地保存目录";enabled:!root.busy}
                    C.ActionButton {text:"选择保存目录";visible:fileSettings.group==="download";Layout.fillWidth:true;enabled:!!root.transfer && !root.busy;onClicked:saveDialog.open()}
                    C.ActionButton {objectName:"browserDownload";text:"下载选中文件";visible:fileSettings.group==="download";Layout.fillWidth:true;primary:true;enabled:!!root.files && !root.busy && root.fileSelected && saveDirectory.text!=="";onClicked:if(root.files.download(root.selected.id,saveDirectory.text))fileSettings.close()}
                    Text {visible:fileSettings.group==="upload" || fileSettings.group==="download";Layout.fillWidth:true;wrapMode:Text.Wrap;text:fileSettings.group==="upload"?(root.kind==="sftp"?"上传前须授权写入；同名文件可能被覆盖。":"目标存在同名文件时拒绝覆盖。"):"仅下载选中的普通文件。";color:C.Theme.subtle;font.pixelSize:11}
                }
            }
    }
    readonly property bool canUpload: !!files && !busy && !addressDirty && files.path!==""
    ColumnLayout {
                anchors.fill:parent;anchors.margins:12;spacing:8;visible:!root.choosingSource && !root.previewOpen
                RowLayout {
                    Layout.fillWidth:true
                    ColumnLayout {
                        Layout.fillWidth:true;spacing:2
                        Text {text:"设备文件";color:C.Theme.text;font.pixelSize:22;font.weight:Font.DemiBold}
                        Text {Layout.fillWidth:true;text:root.sourceTitle+(root.taskTarget!==root.sourceTitle?" · "+root.taskTarget:"");textFormat:Text.PlainText;elide:Text.ElideRight;color:C.Theme.muted;font.pixelSize:12}
                    }
                    C.ActionButton {objectName:"switchFileSource";text:"切换来源";implicitHeight:30;enabled:!root.busy;onClicked:root.choosingSource=true}
                    C.ActionButton {id:configureTarget;objectName:"configureFileTarget";text:"设置目标";implicitHeight:30;visible:root.configurableSource;enabled:!root.busy;onClicked:root.showFileSettings("source",configureTarget)}
                    C.ActionButton {id:fileAdvanced;objectName:"fileAdvanced";text:"高级";implicitHeight:30;visible:root.configurableSource;enabled:!root.busy;onClicked:root.showFileSettings("advanced",fileAdvanced)}
                }
                C.ToolHint {
                    objectName:"fileToolHint";Layout.fillWidth:true;manager:root.toolManager
                    tools:root.kind==="sftp"?["sftp"]:root.kind==="adb"?["adb"]:[]
                    paths:({adb:root.adb && root.adb.resolvedPath?root.adb.resolvedPath:adbTool.text})
                    onSettingsRequested:function(componentId){root.toolSettingsRequested(componentId)}
                }
                RowLayout {
                    Layout.fillWidth:true
                    C.ActionButton {objectName:"browserBack";text:"后退";implicitWidth:53;enabled:root.history.length>0 && !root.busy;helpText:"回到上一个浏览位置。";disabledHelp:root.busy?"当前文件任务仍在运行。":"没有上一个浏览位置。";onClicked:root.goBack()}
                    C.ActionButton {objectName:"browserParent";text:"上一级";implicitWidth:59;enabled:!!root.files && !!root.files.canGoParent && !root.addressDirty && !root.busy;helpText:"打开当前目录的父目录。";disabledHelp:root.busy?"当前文件任务仍在运行。":root.addressDirty?"先打开地址栏中的位置。":"当前没有可打开的父目录。";onClicked:root.goParent()}
                    C.InputBox {
                        id:remotePath;objectName:"browserPath";Layout.fillWidth:true;text:"/sdcard";placeholderText:root.smb?"\\\\主机\\共享\\目录":root.kind==="mtp"?"留空列出便携设备；也可粘贴Shell目录ID":"目录路径（共享目录可填UNC）"
                        enabled:!root.busy;onTextChanged:{if(writePermission)writePermission.checked=false;root.pathError=""}
                        onAccepted:root.open(text,false)
                    }
                    C.ActionButton {objectName:"browserOpen";text:root.awaitingBrowse?"读取中…":"打开目录";implicitWidth:86;enabled:!!root.files && !root.busy;onClicked:root.open(remotePath.text,false)}
                }
                RowLayout {
                    Layout.fillWidth:true;visible:!!root.files && !!root.files.clipboardName
                    Text {Layout.fillWidth:true;elide:Text.ElideMiddle;color:C.Theme.accent;font.pixelSize:11;textFormat:Text.PlainText;text:root.files?(root.files.clipboardCut?"待剪切：":"待复制：")+root.files.clipboardName+" · 打开目标目录后粘贴":""}
                    C.ActionButton {text:"清空";implicitHeight:26;implicitWidth:52;enabled:!root.busy;onClicked:root.files.clearClipboard()}
                }
                C.Panel {
                    Layout.fillWidth:true;Layout.fillHeight:true
                    ColumnLayout {
                        anchors.fill:parent;anchors.margins:10;spacing:6
                        RowLayout {
                            Layout.fillWidth:true
                            Text {Layout.fillWidth:true;text:root.files && root.files.path ? root.files.path : "目录";textFormat:Text.PlainText;elide:Text.ElideMiddle;color:C.Theme.text;font.pixelSize:15;font.weight:Font.DemiBold}
                            C.ActionButton {id:showUpload;objectName:"browserUploadOptions";text:"上传文件…";implicitHeight:28;enabled:root.canUpload;onClicked:root.showFileSettings("upload",showUpload)}
                        }
                Rectangle {
                    objectName:"browserDetailsHeader";Layout.fillWidth:true;Layout.preferredHeight:30;color:C.Theme.raised
                    RowLayout {
                        anchors.fill:parent;anchors.leftMargin:8;anchors.rightMargin:16;spacing:8
                        Repeater {
                            model:[{key:"name",label:"名称"},{key:"type",label:"类型"},{key:"size",label:"大小"}]
                            Text {
                                required property var modelData
                                Layout.fillWidth:modelData.key==="name";Layout.preferredWidth:modelData.key==="name"?160:modelData.key==="type"?90:76
                                text:modelData.label+(root.sortColumn===modelData.key?(root.sortDescending?" ↓":" ↑"):"")
                                color:C.Theme.muted;font.pixelSize:11
                                MouseArea {anchors.fill:parent;cursorShape:Qt.PointingHandCursor;onClicked:root.sortBy(parent.modelData.key)}
                            }
                        }
                    }
                }
                ListView {
                    id:listing;objectName:"browserEntries";Layout.fillWidth:true;Layout.fillHeight:true;clip:true;spacing:0
                    Keys.onPressed:function(event) {
                        if(root.busy)return
                        if(event.matches(StandardKey.Copy) && root.fileSelected){root.files.copyEntry(root.selected.id,false);event.accepted=true}
                        else if(event.matches(StandardKey.Cut) && root.fileSelected){root.files.copyEntry(root.selected.id,true);event.accepted=true}
                        else if(event.matches(StandardKey.Paste) && !root.addressDirty && root.files.clipboardName){root.files.paste();event.accepted=true}
                        else if(event.key===Qt.Key_Delete && !root.addressDirty && root.selected){root.requestDelete();event.accepted=true}
                        else if((event.key===Qt.Key_Return || event.key===Qt.Key_Enter) && root.selected && !root.addressDirty){
                            if(root.selected.directory)root.open(root.selected.id,true)
                            else root.requestPreview(root.selected)
                            event.accepted=true
                        }
                    }
                    model:root.sortedEntries;ScrollBar.vertical:ScrollBar{}
                    delegate:Rectangle {
                        required property var modelData
                        required property int index
                        width:listing.width;height:32;radius:2;color:root.selected && root.selected.id===modelData.id?C.Theme.accentFill:mouse.containsMouse?C.Theme.raised:"transparent"
                        border.color:root.selected && root.selected.id===modelData.id?C.Theme.accent:"transparent"
                        RowLayout {
                            anchors.fill:parent;anchors.leftMargin:8;anchors.rightMargin:16;spacing:8
                            RowLayout {
                                Layout.fillWidth:true;spacing:7
                                Item {
                                    Layout.preferredWidth:18;Layout.preferredHeight:18
                                    Rectangle {x:1;y:2;width:8;height:4;radius:1;color:"#d9a441";visible:modelData.directory}
                                    Rectangle {x:1;y:5;width:modelData.directory?17:13;height:modelData.directory?11:12;radius:1;color:modelData.directory?"#efc365":"#b6cce3";border.color:modelData.directory?"#d9a441":"#7590ab"}
                                }
                                Text {text:modelData.name;Layout.fillWidth:true;elide:Text.ElideMiddle;color:C.Theme.text;font.pixelSize:12;textFormat:Text.PlainText}
                            }
                            Text {text:root.fileType(modelData);Layout.preferredWidth:90;elide:Text.ElideRight;color:C.Theme.muted;font.pixelSize:11}
                            Text {text:root.fileSize(modelData);Layout.preferredWidth:76;horizontalAlignment:Text.AlignRight;color:C.Theme.muted;font.pixelSize:11}
                        }
                        MouseArea {
                            id:mouse;anchors.fill:parent;hoverEnabled:true
                            onClicked:{listing.forceActiveFocus();root.selected=modelData}
                            onDoubleClicked:{
                                if(root.addressDirty)return
                                root.selected=modelData
                                if(modelData.directory)root.open(modelData.id,true)
                                else root.requestPreview(modelData)
                            }
                        }
                    }
                    Text {anchors.centerIn:parent;visible:listing.count===0;text:root.busy?"正在访问设备…":"尚未读取目录，或当前目录为空";color:C.Theme.subtle;font.pixelSize:12}
                }
                    }
                }
                RowLayout {
                    Layout.fillWidth:true;spacing:6
                    Text {
                        Layout.fillWidth:true;elide:Text.ElideRight;textFormat:Text.PlainText;color:C.Theme.muted;font.pixelSize:12
                        text:root.addressDirty?"打开新地址后可操作。":root.selected?"已选 "+root.selected.name:"未选择文件"
                    }
                    C.ActionButton {objectName:"browserCopy";text:"复制";implicitWidth:58;implicitHeight:32;enabled:!root.busy && root.fileSelected;onClicked:root.files.copyEntry(root.selected.id,false)}
                    C.ActionButton {objectName:"browserCut";text:"剪切";implicitWidth:58;implicitHeight:32;enabled:!root.busy && root.fileSelected && root.selected.deletable!==false;onClicked:root.files.copyEntry(root.selected.id,true)}
                    C.ActionButton {objectName:"browserPaste";text:"粘贴";implicitWidth:58;implicitHeight:32;enabled:!!root.files && !root.busy && !root.addressDirty && !!root.files.clipboardName && root.files.path!=="";onClicked:root.files.paste()}
                    C.ActionButton {objectName:"browserDelete";text:"删除…";danger:true;implicitWidth:65;implicitHeight:32;enabled:!!root.files && !root.busy && !root.addressDirty && !!root.selected && root.files.path!=="" && root.selected.deletable!==false;onClicked:root.requestDelete()}
                    C.ActionButton {id:showDownload;objectName:"browserDownloadOptions";text:"下载…";implicitWidth:70;implicitHeight:32;enabled:!!root.files && !root.busy && root.fileSelected;helpText:"将当前选中的文件下载到指定本机目录。";disabledHelp:root.busy?"请等待当前任务完成。":"请先选择一个文件。";onClicked:root.showFileSettings("download",showDownload)}
                    C.ActionButton {objectName:"browserPreview";text:"只读预览";primary:root.canPreview;implicitWidth:86;implicitHeight:32;enabled:root.canPreview && root.fileSelected && !root.busy;helpText:"仅读取所选文件的前 64 KiB，不修改源文件。";disabledHelp:!root.canPreview?"此来源不支持限量读取，请使用下载。":root.busy?"请等待当前任务完成。":"请先选择一个文件。";onClicked:root.requestPreview(root.selected)}
                }
                ProgressBar {Layout.fillWidth:true;visible:root.busy;from:0;to:100;value:root.files?root.files.progress:0;indeterminate:root.busy}
                RowLayout {
                    Layout.fillWidth:true
                    TextArea {id:statusText;objectName:"browserStatus";Layout.fillWidth:true;Layout.maximumHeight:85;readOnly:true;selectByMouse:true;wrapMode:TextEdit.WrapAnywhere;text:root.pathError || (root.files?root.files.status:"文件管理未加载");color:root.pathError || (root.files && !root.files.success)?C.Theme.red:C.Theme.muted;font.pixelSize:11;background:null}
                    C.CopyTextButton {editor:statusText}
                    C.ActionButton {text:"取消";visible:root.busy;onClicked:root.files.cancel()}
                    Text {visible:!root.busy;color:C.Theme.subtle;font.pixelSize:11;text:root.canPreview?"双击目录进入，双击文本预览":"双击目录进入，选中文件可下载"}
                }
    }
}

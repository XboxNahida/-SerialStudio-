import QtQuick
import QtTest
import SerialWorkbench 1.0 as App

TestCase {
    id:tests;name:"设备文件管理";when:windowShown;visible:true;width:1000;height:650
    property var page:null
    property var api:files
    property var preferences:settings
    QtObject {
        id:files
        property bool busy:false
        property bool success:true
        property string path:""
        property string kind:""
        property bool listed:false
        property bool canGoParent:false
        property string parentPath:""
        property var preview:({})
        property string status:"等待操作"
        property int progress:0
        property var entries:[]
        property int visits:0
        property int transfers:0
        property string clipboardName:""
        property bool clipboardCut:false
        property int deletions:0
        property int previewReads:0
        property string previewId:""
        property var last:({})
        property QtObject adb:QtObject {
            property bool enabled:false
            property string selectedSerial:"B"
            property string executablePath:""
            property string status:"两台设备"
            property var devices:[{serial:"A",label:"A"},{serial:"B",label:"B"}]
            function refresh(){}
        }
        signal changed()
        function browse(type,value,options){visits++;kind=type;busy=true;last={path:value,options:options};changed();return true}
        function complete(){
            path=last.path;entries=[{name:"data.bin",id:path+"/data.bin",directory:false,size:12}]
            const parts=path.replace(/\/+$/,"").split("/")
            canGoParent=path.startsWith("//")?parts.length>4:path!=="" && path!=="/"
            parentPath=parts.slice(0,-1).join("/") || "/"
            listed=true;busy=false;success=true;changed()
        }
        function reset(){if(busy)return;path="";entries=[];preview=({});listed=false;canGoParent=false;parentPath="";changed()}
        function upload(local,permission){last={local:local,permission:permission};transfers++;return true}
        function download(id,folder){last={id:id,folder:folder};transfers++;return true}
        function readPreview(id){previewId=id;previewReads++;busy=true;changed();return true}
        function completePreview(){preview={path:previewId,name:"fixture.log",text:"start\nneedle\nlast",length:17,size:400,truncated:true};busy=false;success=true;changed()}
        function clearPreview(){preview=({});changed()}
        function copyEntry(id,cut){clipboardName="data.bin";clipboardCut=!!cut;last={id:id,cut:!!cut};changed();return true}
        function paste(){last={paste:true};transfers++;changed();return true}
        function removeEntry(id,confirmed){last={id:id,confirmed:confirmed};deletions++;changed();return true}
        function clearClipboard(){clipboardName="";changed()}
        function cancel(){busy=false;changed()}
    }
    QtObject {id:settings;property var saved:({});function value(key,fallback){return saved[key]===undefined?fallback:saved[key]}function setValue(key,value){saved[key]=value;return true}}
    Component {id:factory;App.FileBrowser {width:1000;height:650;files:tests.api;settings:tests.preferences}}
    QtObject {
        id:legacyTransfer
        property bool busy:false
        property bool success:true
        property int progress:0
        property string status:"等待操作"
        property var volumes:[]
        function refreshVolumes(){}
    }
    property var legacyApi:legacyTransfer
    Component {id:transferFactory;App.TransferPage {width:1000;height:650;controller:tests.legacyApi;files:tests.api}}
    function field(name){const value=findChild(page,name);verify(value!==null,name);return value}
    function openDrawer(trigger) {
        mouseClick(field(trigger))
        tryCompare(field("browserSettingsDrawer"),"opened",true)
    }
    function test_minimumViewportFormsRemainReachable(){
        page.width=760;page.height=500
        for(const mode of [0,2,4]) {
            page.selectSource(mode)
            wait(60)
            const open=field("browserOpen")
            verify(open.mapToItem(page,open.width,0).x<=page.width)
            verify(field("browserPath").width>80)
            verify(field("browserEntries").width>700)
            verify(!field("browserSettingsDrawer").visible)
            grabImage(page).save(quickEvidenceDirectory+"/cross-files-small-"+mode+".png")
        }
    }
    function test_drawerShowsOnlyRequestedGroupAndRestoresFocus(){
        page.selectSource(2)
        verify(!field("fileHost").visible);verify(!field("fileIdentity").visible)
        openDrawer("configureFileTarget")
        verify(field("fileHost").visible);verify(!field("fileIdentity").visible)
        verify(!field("browserUploadFile").visible);verify(!field("browserSaveDirectory").visible)
        field("fileHost").text="test-board.local"
        field("fileHost").forceActiveFocus()
        tryCompare(field("fileHost"),"activeFocus",true)
        keyClick(Qt.Key_Escape)
        tryCompare(field("browserSettingsDrawer"),"visible",false)
        tryCompare(field("configureFileTarget"),"activeFocus",true)
        openDrawer("fileAdvanced")
        verify(field("fileIdentity").visible);verify(!field("fileHost").visible);verify(!field("fileAdbTool").visible)
        mouseClick(field("closeFileSettings"))
        tryCompare(field("browserSettingsDrawer"),"visible",false)
        compare(page.taskTarget,"test-board.local");compare(files.visits,0)
    }
    function test_smbIndependentEntryAndShareRootBoundary(){
        compare(field("fileTransport").count,5)
        page.selectSource(4)
        compare(page.kind,"local");compare(page.smb,true)
        verify(!page.open("C:/",false));compare(files.visits,0)
        verify(!page.open("//server",false));compare(files.visits,0)
        verify(page.open("\\\\server\\share\\folder",false));compare(files.kind,"local")
        files.complete();wait(10);page.goParent();compare(files.last.path,"//server/share")
        files.complete();wait(10);const visits=files.visits;page.goParent();compare(files.visits,visits)
        verify(!page.open("//server/share/../other",false));compare(files.visits,visits)
        field("fileTransport").currentIndex=3;compare(page.smb,false)
    }
    function test_smbRestoreDoesNotBrowseAndLegacyLocalUncRemainsUsable(){
        field("fileTransport").currentIndex=4
        field("browserPath").text="\\\\server\\share\\资料"
        page.destroy();page=factory.createObject(tests);wait(30)
        compare(field("fileTransport").currentIndex,4)
        compare(field("browserPath").text,"\\\\server\\share\\资料")
        compare(files.visits,0)
        field("fileTransport").currentIndex=3
        verify(page.open("//server/share",false));compare(files.kind,"local")
        files.complete()
        field("fileTransport").currentIndex=4
        field("fileTransport").currentIndex=2
        compare(field("browserPath").text,"/")
    }
    function test_sftpSystemDefaultsAndPersistence(){
        field("fileTransport").currentIndex=2
        field("fileSftpSystem").currentIndex=1
        compare(field("browserPath").text,"/sdcard")
        field("fileSftpSystem").currentIndex=2
        compare(field("browserPath").text,"/C:/Users")
        compare(field("fileUser").text,"")
        field("fileUser").text="alice";field("browserPath").text="/D:/资料"
        page.destroy();page=factory.createObject(tests);wait(30)
        compare(field("fileSftpSystem").currentIndex,2)
        compare(field("fileUser").text,"alice");compare(field("browserPath").text,"/D:/资料")
        compare(files.visits,0)
    }
    function test_automaticAdbSelectionPersistsWithoutConnecting(){
        files.adb.selectedSerial="192.0.2.1:5555";wait(10)
        compare(settings.saved["fileBrowser/serial"],"192.0.2.1:5555")
        page.destroy();page=null;wait(10);files.adb.selectedSerial="B"
        page=factory.createObject(tests);wait(30)
        compare(files.adb.selectedSerial,"192.0.2.1:5555")
        compare(files.visits,0)
    }
    function test_explorerSortingKeepsEntryIdentity(){
        page.selectSource(0)
        files.entries=[{id:"file2",name:"z.bin",size:2048,directory:false},{id:"folder",name:"资料",size:0,directory:true},{id:"file1",name:"a.txt",size:3,directory:false}]
        compare(page.sortedEntries[0].id,"folder")
        compare(page.sortedEntries[1].id,"file1")
        page.selected=files.entries[0]
        page.sortColumn="size";page.sortDescending=true
        compare(page.sortedEntries[0].id,"folder")
        compare(page.sortedEntries[1].id,"file2")
        compare(page.selected.id,"file2")
        compare(page.fileType(files.entries[2]),"TXT 文件")
        wait(50);grabImage(page).save(quickEvidenceDirectory+"/v110-file-details.png")
    }
    function init(){
        files.busy=false;files.visits=0;files.transfers=0;files.deletions=0;files.previewReads=0;files.clipboardName="";files.reset()
        settings.saved=({});files.adb.selectedSerial="B";page=factory.createObject(tests);verify(page!==null);wait(30)
    }
    function cleanup(){page.destroy();page=null;wait(10)}
    function test_startAndRestoreDoNotReadFiles(){
        compare(files.visits,0);compare(files.transfers,0);compare(field("fileTransport").currentIndex,0)
        verify(page.choosingSource)
        for(let n=0;n<5;n++)verify(field("fileSource-"+n).visible)
        mouseClick(field("fileSource-2"));verify(!page.choosingSource)
        field("fileHost").text="board.local";field("browserPath").text="/home/user"
        field("browserAllowWrite").checked=true
        field("fileHost").text="other.local";compare(field("browserAllowWrite").checked,false)
        compare(files.visits,0);compare(files.transfers,0)
        page.destroy();page=factory.createObject(tests);wait(30)
        verify(!page.choosingSource);compare(field("fileTransport").currentIndex,2);compare(field("fileHost").text,"other.local")
        compare(field("browserPath").text,"/home/user");compare(field("browserAllowWrite").checked,false)
        compare(files.visits,0);compare(files.transfers,0)
    }
    function test_adbSelectionAndExplicitFileDownload(){
        page.selectSource(0)
        field("fileAdbDevices").activated(1);compare(files.adb.selectedSerial,"B")
        mouseClick(field("browserOpen"));compare(files.visits,1);compare(files.last.options.serial,"B");compare(files.last.path,"/sdcard")
        files.complete();wait(20);compare(field("browserEntries").count,1)
        page.selected=files.entries[0];openDrawer("browserDownloadOptions")
        field("browserSaveDirectory").text="C:/downloads"
        mouseClick(field("browserDownload"));compare(files.transfers,1);compare(files.last.id,"/sdcard/data.bin")
        tryCompare(field("browserSettingsDrawer"),"visible",false)
        field("fileTransport").currentIndex=3;compare(page.selected,null);compare(files.entries.length,0)
        verify(!field("browserDownload").enabled)
    }
    function test_mtpNeedsNoDriveAndSftpWriteIsExplicit(){
        page.selectSource(1);compare(field("browserPath").text,"")
        mouseClick(field("browserOpen"));compare(files.kind,"mtp");compare(files.last.path,"");files.complete()
        field("fileTransport").currentIndex=2;field("fileHost").text="linux-board";field("browserPath").text="/tmp"
        mouseClick(field("browserOpen"));files.complete();wait(20)
        openDrawer("browserUploadOptions")
        field("browserUploadFile").text="C:/sample.bin";verify(!field("browserUpload").enabled)
        field("browserAllowWrite").checked=true
        mouseClick(field("closeFileSettings"))
        tryCompare(field("browserSettingsDrawer"),"visible",false)
        openDrawer("browserUploadOptions");verify(!field("browserAllowWrite").checked)
        field("browserAllowWrite").checked=true;field("browserUploadFile").text="C:/other.bin"
        compare(field("browserAllowWrite").checked,false)
        field("browserAllowWrite").checked=true;verify(field("browserUpload").enabled)
        mouseClick(field("browserUpload"));compare(files.transfers,1);compare(files.last.permission,true)
        tryCompare(field("browserSettingsDrawer"),"visible",false)
        field("browserAllowWrite").checked=true;field("browserPath").text="/different"
        compare(field("browserAllowWrite").checked,false)
        field("browserAllowWrite").checked=true;page.open("/subdirectory",true)
        compare(field("browserAllowWrite").checked,false);files.complete()
    }
    function test_busyTransferKeepsCancellationPageReachable(){
        page.destroy();page=transferFactory.createObject(tests);wait(30)
        files.busy=true
        verify(!field("legacyTransferTab").enabled)
        files.busy=false;mouseClick(field("legacyTransferTab"));compare(page.legacy,true)
        legacyTransfer.busy=true
        verify(!field("fileBrowserTab").enabled)
        legacyTransfer.busy=false
    }
    function test_automaticAdbTargetChangeInvalidatesOldListing(){
        page.selectSource(0)
        mouseClick(field("browserOpen"));files.complete();wait(20)
        page.selected=files.entries[0];files.adb.selectedSerial="A";wait(10)
        compare(files.entries.length,0);compare(page.selected,null)
        mouseClick(field("browserOpen"));compare(files.busy,true)
        files.adb.selectedSerial="B";files.complete();wait(20)
        compare(files.entries.length,0);verify(!field("browserDownload").enabled)
    }
    function test_clipboardButtonsAndDeleteConfirmation(){
        page.selectSource(0)
        verify(!field("browserPaste").enabled);verify(!field("browserCut").enabled)
        mouseClick(field("browserOpen"));files.complete();wait(20);page.selected=files.entries[0]
        grabImage(page).save(quickEvidenceDirectory+"/file-actions-toolbar.png")
        mouseClick(field("browserCopy"));compare(files.clipboardCut,false);compare(files.last.id,"/sdcard/data.bin")
        mouseClick(field("browserCut"));compare(files.clipboardCut,true);compare(files.transfers,0)
        mouseClick(field("browserDelete"));wait(30);compare(files.deletions,0);verify(field("browserDeleteDialog").visible)
        grabImage(tests.Window.window.contentItem).save(quickEvidenceDirectory+"/file-actions-delete.png")
        field("browserDeleteDialog").reject();compare(files.deletions,0)
        mouseClick(field("browserDelete"));wait(30);mouseClick(field("browserConfirmDelete"));compare(files.deletions,1);compare(files.last.confirmed,true)
        field("fileTransport").currentIndex=3;compare(files.clipboardName,"data.bin")
        field("browserPath").text="C:/out"
        mouseClick(field("browserOpen"));files.complete();wait(20)
        verify(field("browserPaste").enabled);mouseClick(field("browserPaste"));compare(files.transfers,1)
        files.busy=true;verify(!field("browserDelete").enabled);verify(!field("browserPaste").enabled)
    }
    function test_parentAndBackAreIndependent(){
        page.selectSource(0)
        verify(!field("browserBack").enabled);verify(!field("browserParent").enabled)
        verify(page.open("/first",false));files.complete()
        verify(page.open("/another/nested",false));files.complete()
        verify(field("browserBack").enabled);verify(field("browserParent").enabled)
        mouseClick(field("browserParent"));compare(files.last.path,"/another");files.complete()
        mouseClick(field("browserBack"));compare(files.last.path,"/another/nested");files.complete()
        mouseClick(field("browserBack"));compare(files.last.path,"/first");files.complete()
        verify(!field("browserBack").enabled)
    }
    function test_previewKeepsDirectoryAndDoesNotDownload(){
        page.selectSource(0);verify(page.open("/logs",false));files.complete()
        page.selected=files.entries[0]
        mouseClick(field("browserPreview"));compare(files.previewReads,1);compare(files.transfers,0)
        files.completePreview();tryCompare(page,"previewOpen",true)
        const body=field("filePreviewBody")
        verify(body.readOnly);compare(body.text,"start\nneedle\nlast")
        compare(field("filePreviewGutter").visibleLines.map(line=>line.number),[1,2,3])
        body.selectAll();compare(body.selectedText,"start\nneedle\nlast")
        field("filePreviewSearch").text="needle";compare(body.selectedText,"needle")
        grabImage(page).save(quickEvidenceDirectory+"/file-readonly-preview.png")
        mouseClick(field("filePreviewBack"));tryCompare(page,"previewOpen",false)
        compare(page.selected.id,"/logs/data.bin");compare(files.visits,1)
        page.selectSource(2);verify(page.open("/var/log",false));files.complete()
        page.selected=files.entries[0];verify(!field("browserPreview").enabled)
        verify(!page.requestPreview(page.selected));compare(files.previewReads,1);compare(files.transfers,0)
    }
}

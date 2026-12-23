import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../components" as C
import "../components/CommandGuide.js" as Guide

Drawer {
    id: root
    objectName: "terminalCommandsPanel"
    required property var controller
    property var repository: null
    property int selectedMode: 0
    property string targetLabel: ""
    signal fullLibraryRequested()
    property var preparedTarget: null
    property string preparedSession: ""
    property string preparedLabel: ""
    property int preparedMode: 0
    property bool targetChanged: false
    property int repositoryRevision: 0
    property string selectedId: ""
    property var fields: []
    property string notice: ""
    readonly property var allEntries: {
        const revision=repositoryRevision
        const catalogRevision=controller ? controller.catalogRevision : 0
        return Guide.entriesFor(controller,repository,preparedMode).filter(entry=>entry.interaction!=="editor-key" && !entry.hex)
    }
    readonly property var favorites: allEntries.filter(entry=>entry.favorite)
    readonly property var shown: search.text.trim()
        ? allEntries.filter(entry=>Guide.matches(entry,search.text)).slice(0,40)
        : favorites.length ? favorites.slice(0,8)
        : (Guide.commonIds[preparedMode] || []).map(id=>allEntries.find(entry=>entry.id===id)).filter(entry=>!!entry)
    readonly property var entry: shown.find(item=>item.id===selectedId) || ({})
    readonly property string preview: fields.map(field=>field.value).filter(value=>value.length>0).join(" ")
    readonly property bool complete: Guide.validSingleLine(preview) && fields.every(field=>!field.required || field.value.trim().length>0)
    readonly property bool canFill: !targetChanged && !!preparedSession && !!controller && controller===preparedTarget &&
        controller.sessionId===preparedSession && controller.active && !controller.inputBusy && controller.mode===preparedMode
    edge: Qt.RightEdge
    width: Math.min(364,parent.width-24)
    height: parent.height
    modal: true
    focus: true
    padding: 14
    background: Rectangle {color:C.Theme.panel;border.color:C.Theme.line}
    onAboutToShow: {
        preparedMode=selectedMode
        preparedTarget=controller
        preparedSession=controller && controller.active ? String(controller.sessionId || "") : ""
        preparedLabel=targetLabel || Guide.targetKey(controller)
        targetChanged=false;notice="";search.text=""
        select(shown[0])
    }
    onOpened: search.forceActiveFocus()
    onControllerChanged: checkTarget()
    onShownChanged: if(visible && !shown.some(item=>item.id===selectedId))select(shown[0])
    Connections {
        target:root.controller;ignoreUnknownSignals:true
        function onChanged() {root.checkTarget()}
        function onSessionIdChanged() {root.checkTarget()}
        function onCatalogChanged() {root.repositoryRevision++}
    }
    Connections {
        target:root.repository;ignoreUnknownSignals:true
        function onChanged() {root.repositoryRevision++}
    }
    function checkTarget() {
        if(visible && (controller!==preparedTarget || preparedSession!==(controller && controller.active ? String(controller.sessionId || "") : "")))
            targetChanged=true
    }
    function select(item) {
        selectedId=item ? item.id : ""
        fields=item ? Guide.quickParts(item) : []
        notice=""
    }
    function setValue(index,value) {
        fields=fields.map((field,i)=>i===index?Object.assign({},field,{value:value}):field)
    }
    function fill() {
        if(!canFill || !complete || !entry.id)return false
        if(!controller.fill(preview)) {notice=controller.status || "填入失败";return false}
        close()
        return true
    }
    function favorite() {
        if(!repository || !entry.id)return
        let ok
        if(entry.custom)ok=repository.put(Guide.scopeFor(preparedMode),Object.assign({},entry,{text:entry.example,favorite:!entry.favorite}))
        else if(entry.favoriteId)ok=repository.remove(Guide.scopeFor(preparedMode),entry.favoriteId)
        else ok=repository.put(Guide.scopeFor(preparedMode),{builtinId:entry.id,title:entry.title,text:entry.example,hex:false,favorite:true})
        if(ok)repositoryRevision++
        else notice=repository.error || "未能保存收藏"
    }
    contentItem: ColumnLayout {
        spacing: 6
        RowLayout {
            Layout.fillWidth:true
            Text {Layout.fillWidth:true;text:"常用指令";font.pixelSize:20;font.weight:Font.DemiBold;color:C.Theme.text}
            C.ActionButton {text:"关闭";implicitHeight:29;onClicked:root.close()}
        }
        Text {
            Layout.fillWidth:true;elide:Text.ElideRight;textFormat:Text.PlainText
            text:"目标："+(root.preparedLabel || "未打开终端");color:C.Theme.muted;font.pixelSize:12
        }
        Rectangle {Layout.fillWidth:true;implicitHeight:1;color:C.Theme.line}
        C.InputBox {
            id:search;objectName:"terminalCommonSearch";Layout.fillWidth:true;implicitHeight:31
            placeholderText:"按用途搜索，例如剩余空间";Accessible.name:"按用途搜索指令"
        }
        Text {text:search.text.trim()?"匹配结果":root.favorites.length?"我的常用":"推荐 · 当前系统";color:C.Theme.muted;font.pixelSize:11}
        ListView {
            id:commands;objectName:"terminalCommonList"
            Layout.fillWidth:true;Layout.preferredHeight:Math.max(28,Math.min(84,count*27));clip:true
            model:root.shown;spacing:2;ScrollBar.vertical:ScrollBar {}
            delegate:C.ActionButton {
                required property var modelData
                width:commands.width-height*0.25;height:25;implicitHeight:25;leftPadding:7;rightPadding:7
                primary:root.selectedId===modelData.id
                text:Guide.titleFor(modelData)+(modelData.favorite?"  ★":"")
                onClicked:root.select(modelData)
            }
            Text {anchors.centerIn:parent;visible:commands.count===0;text:"没有匹配的单行指令";color:C.Theme.muted;font.pixelSize:12}
        }
        ScrollView {
            id:detail;Layout.fillHeight:true;Layout.fillWidth:true;contentWidth:availableWidth;clip:true
            ColumnLayout {
                width:detail.availableWidth;visible:!!root.entry.id;spacing:5
                Text {
                    Layout.fillWidth:true;wrapMode:Text.Wrap;textFormat:Text.PlainText;color:C.Theme.text;font.pixelSize:12
                    text:root.entry.usage || root.entry.description || "按下方预览核对指令。"
                }
                Text {
                    visible:!!root.entry.location;Layout.fillWidth:true;wrapMode:Text.Wrap;textFormat:Text.PlainText
                    text:root.entry.location || "";color:C.Theme.muted;font.pixelSize:10
                }
                Repeater {
                    model:root.fields.length
                    ColumnLayout {
                        id:part
                        required property int index
                        readonly property var field: root.fields[index] || ({})
                        visible:!!field.editable && !String(field.label || "").startsWith("选项")
                        Layout.fillWidth:true;spacing:3
                        Text {text:(part.field.label || "")+(part.field.required?" · 必填":"");textFormat:Text.PlainText;color:C.Theme.muted;font.pixelSize:11}
                        C.InputBox {
                            objectName:"terminalCommonParameter"+part.index
                            Layout.fillWidth:true;implicitHeight:29;text:part.field.value || "";maximumLength:4096
                            font.family:"Consolas";Accessible.name:part.field.label || "指令参数"
                            onTextEdited:root.setValue(part.index,text)
                        }
                    }
                }
                Text {text:"将填入";color:C.Theme.muted;font.pixelSize:11}
                TextField {
                    id:previewField;objectName:"terminalCommonPreview";Layout.fillWidth:true
                    text:root.preview;readOnly:true;selectByMouse:true;font.family:"Consolas"
                    color:C.Theme.text;background:Rectangle {color:C.Theme.consoleBg;radius:6;border.color:C.Theme.line}
                }
                Text {
                    Layout.fillWidth:true;wrapMode:Text.Wrap;textFormat:Text.PlainText;text:Guide.resultHint(root.entry)
                    color:C.Theme.muted;font.pixelSize:11
                }
            }
        }
        Text {
            Layout.fillWidth:true;wrapMode:Text.Wrap;textFormat:Text.PlainText
            text:root.notice || (root.targetChanged?"目标已变更，请关闭后重新选择会话。":root.preparedSession?"":"未打开终端，可浏览或复制。")
            visible:text.length>0;color:root.notice || root.targetChanged?C.Theme.orange:C.Theme.muted;font.pixelSize:11
        }
        RowLayout {
            visible:!!root.entry.id;Layout.fillWidth:true
            C.ActionButton {
                objectName:"terminalCommonFill";text:"填入终端 · 不回车";primary:true
                Layout.fillWidth:true;implicitHeight:32;enabled:root.canFill && root.complete
                helpText:"把这条单行命令追加到「"+root.preparedLabel+"」，不按回车。"
                disabledHelp:root.targetChanged?"会话已更换，请先核对新的目标。":!root.canFill?"请打开同一目标的可写终端。":"请先填写必填参数。"
                onClicked:root.fill()
            }
            C.CopyTextButton {editor:previewField}
            C.ActionButton {text:root.entry.favorite?"已收藏":"收藏";implicitHeight:30;enabled:!!root.repository;onClicked:root.favorite()}
        }
        C.ActionButton {
            objectName:"terminalFullLibraryButton";text:"打开完整指令库 →";Layout.fillWidth:true;implicitHeight:31
            onClicked:{root.close();root.fullLibraryRequested()}
        }
    }
}

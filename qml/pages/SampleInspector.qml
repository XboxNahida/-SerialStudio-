import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../components" as C

C.Panel {
    id: root
    property var workspace: null
    property var packet: ({})
    property string sourceName: ""
    property string schema: ""
    property bool online: false
    property var result: ({})
    signal applyRequested(string rule)
    function resetDraft() {draft.text=root.schema;edit.checked=false;result=({});selected.currentIndex=0}
    function trial() {
        result=!packet.hex ? {error:"请选择有字节内容的样本"} :
            !packet.valid ? {error:"此报文校验或解析失败，原始字节仍可查看"} :
            workspace && typeof workspace.previewFields==="function" ?
                workspace.previewFields(packet.bytes,draft.text,packet.truncated) : {error:"数据工作区未加载"}
        selected.currentIndex=0
    }
    onPacketChanged: resetDraft()
    onSchemaChanged: {if(!edit.checked)draft.text=schema;result=({})}
    readonly property var chosen: result.fields && selected.currentIndex>=0 ? result.fields[selected.currentIndex] : null
    readonly property int byteCount: packet.hex ? Math.floor((packet.hex.length+1)/3):0
    readonly property int fieldStart: chosen ? packet.offset+chosen.offset:0
    readonly property int firstByte: Math.max(0,fieldStart-16)
    readonly property int endByte: Math.min(byteCount,firstByte+128)
    function byteMarkup() {
        if(!byteCount)return "没有可查看的字节"
        const hex=packet.hex, start=firstByte*3, end=endByte*3, a=fieldStart*3
        const b=chosen ? Math.min(end,a+chosen.length*3-1):a
        const before=firstByte>0?"… ":"", after=endByte<byteCount?" …":""
        return before+(chosen?hex.slice(start,a)+"<b style='background-color:"+C.Theme.accentFill+";color:"+C.Theme.accent+"'>"+
            hex.slice(a,b)+"</b>"+hex.slice(b,end):hex.slice(start,end))+after
    }
    ColumnLayout {
        anchors.fill:parent;anchors.margins:12;spacing:8
        RowLayout {
            Layout.fillWidth:true
            Text {text:"原始报文";color:C.Theme.text;font.pixelSize:15;font.weight:Font.DemiBold}
            Text {text:root.byteCount+" 字节";color:C.Theme.accent;font.pixelSize:12}
            Item {Layout.fillWidth:true}
            C.ActionButton {id:edit;checkable:true;text:checked?"收起规则":"编辑字段规则";implicitHeight:30}
        }
        Text {
            Layout.fillWidth:true;elide:Text.ElideRight;color:C.Theme.muted;font.pixelSize:11
            text:[root.sourceName,root.packet.heading,root.packet.source,root.packet.demo?"离线演示":""].filter(Boolean).join(" · ")
        }
        C.Panel {
            Layout.fillWidth:true;Layout.preferredHeight:52;color:C.Theme.consoleBg
            ScrollView {
                anchors.fill:parent;anchors.margins:4;clip:true
                TextArea {
                    objectName:"sampleHex";readOnly:true;selectByMouse:true;textFormat:TextEdit.RichText;wrapMode:TextEdit.Wrap
                    text:root.byteMarkup();color:C.Theme.text;font.family:"Consolas";font.pixelSize:13;background:null
                }
            }
        }
        Text {
            visible:root.byteCount>0;Layout.fillWidth:true;wrapMode:Text.Wrap;color:root.packet.truncated?C.Theme.orange:C.Theme.subtle;font.pixelSize:11
            text:(root.packet.truncated?"读取已截断；不可当作完整报文试解。 ":"")+
                (root.endByte<root.byteCount || root.firstByte>0?"当前显示原报文第 "+root.firstByte+"～"+(root.endByte-1)+" 字节。 ":"")+
                "字段偏移从"+(root.online?"有效载荷":"样本")+"第 0 字节起。"
        }
        Text {
            visible:edit.checked;Layout.fillWidth:true;wrapMode:Text.Wrap;color:C.Theme.muted;font.pixelSize:11
            text:"字节范围：offset / length　·　类型与字节序：type / endian　·　换算：scale / bias"
        }
        ScrollView {
            visible:edit.checked;Layout.fillWidth:true;Layout.preferredHeight:77;clip:true
            TextArea {
                id:draft;objectName:"sampleSchema";text:root.schema;selectByMouse:true;wrapMode:TextEdit.WrapAnywhere
                color:C.Theme.text;font.family:"Consolas";font.pixelSize:11
                onTextChanged:root.result=({})
                background:Rectangle {color:C.Theme.consoleBg;radius:6;border.color:C.Theme.line}
            }
        }
        RowLayout {
            Layout.fillWidth:true
            Text {text:"字段解释";color:C.Theme.text;font.pixelSize:14;font.weight:Font.DemiBold}
            Item {Layout.fillWidth:true}
            C.ActionButton {objectName:"sampleTrial";text:"试解样本";implicitHeight:30;enabled:root.byteCount>0;helpText:"仅用当前样本预览字段值，不改在线规则。";disabledHelp:"请先选中有字节内容的报文或样本。";onClicked:root.trial()}
            C.ActionButton {visible:root.online && edit.checked;text:"应用到会话";implicitHeight:30;helpText:"将规则用于此会话之后的数据。";onClicked:root.applyRequested(draft.text)}
        }
        Text {
            visible:!!root.result.error;Layout.fillWidth:true;wrapMode:Text.Wrap;text:root.result.error || ""
            color:C.Theme.red;font.pixelSize:11;objectName:"sampleError"
        }
        C.SelectBox {id:selected;visible:count>0;Layout.fillWidth:true;textRole:"name";model:root.result.fields || []}
        Text {
            objectName:"sampleValue";visible:!!root.chosen;Layout.fillWidth:true;elide:Text.ElideRight
            text:root.chosen ? String(root.chosen.value):"";color:C.Theme.accent;font.pixelSize:24;font.weight:Font.Bold
        }
        Text {
            visible:!!root.chosen;Layout.fillWidth:true;elide:Text.ElideRight;color:C.Theme.muted;font.pixelSize:11
            text:root.chosen ? "偏移 "+root.chosen.offset+" · "+root.chosen.length+" 字节 · "+root.chosen.type+
                (root.chosen.raw!==undefined ? (root.chosen.endian==="be"?" · 大端":" · 小端")+" · "+
                root.chosen.raw+" × "+root.chosen.scale+" + "+root.chosen.bias:""):""
        }
        Item {Layout.fillHeight:true;Layout.minimumHeight:0}
        Text {
            Layout.fillWidth:true;color:C.Theme.subtle;font.pixelSize:11;elide:Text.ElideRight
            text:root.online?"试解不会修改在线规则；应用后才影响当前会话。":"离线试解与在线会话隔离。"
        }
    }
}

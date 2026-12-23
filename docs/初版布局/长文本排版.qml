import QtQuick
import QtQuick.Window

// 独立评审原型。沿用串口成品稿的外壳；正文完全由 Qt Quick 排版、选择与折行。
Window {
    id: win
    visible: true
    width: scene.width; height: scene.height
    property int step: 0
    readonly property var widths: [860,760,760]
    readonly property var heights: [570,500,500]
    readonly property var outputFiles: ["31-串口长文本·默认窗口.png","32-串口长文本·最小窗口.png","33-串口长报文·大字详情.png"]
    property var reports: []
    readonly property var examples: [
        {t:"14:45:01.016",d:"RX",s:"温度通道启动：已加载上次保存的校准系数，等待第一组稳定采样。若三秒内没有新数据，请检查传感器的供电与接线；原始报文仍会保存在接收记录中。"},
        {t:"14:45:01.028",d:"RX",s:"config=/mnt/storage/diagnostics/session_2026_12_22/temperature_probe/channel_02/calibration/settings.json  加载完成，设备名称：实验台二号。"},
        {t:"14:45:02.140",d:"RX",s:"AA55"+"019AF20CDE345678".repeat(9)+"0D0A"},
        {t:"14:45:02.198",d:"RX",s:"Status: OK\n采样恢复，下一次输出间隔 1000 ms。"},
        {t:"14:45:03.201",d:"TX",s:"AT+STATUS?"},
        {t:"14:45:03.216",d:"RX",s:"state=ready; sample_count=128"}
    ]
    readonly property string longHex: "AA55"+"019AF20CDE345678".repeat(31)+"0D0A"
    FontLoader { id:zh; source:"file:///C:/Windows/Fonts/msyh.ttc" }
    FontLoader { id:mono; source:"file:///C:/Windows/Fonts/consola.ttf" }
    Item {
        id: scene
        width:win.widths[win.step]; height:win.heights[win.step]
        Image {anchors.fill:parent; source:win.step===0?"页面/02-串口工作区.png":"页面/30-串口·最小窗口.png";fillMode:Image.Stretch; smooth:true}
        Rectangle {x:115;y:150;width:115;height:28;color:"white"
            Text {anchors.verticalCenter:parent.verticalCenter;x:3;text:win.step===2?"单条查看":"浏览历史";color:"#536b79";font.family:zh.name;font.pixelSize:11} }
        Rectangle {x:19;y:parent.height-28;width:302;height:26;color:"#f2f5f7"
            Text {anchors.verticalCenter:parent.verticalCenter;x:3;text:"COM7 已打开  ·  最近接收 14:45:03";color:"#536b79";font.family:zh.name;font.pixelSize:11} }
        Rectangle {
            id: frame
            x:19;y:182;width:parent.width-38;height:parent.height-110-y-1
            color:"white"
            Text {x:15;y:1;text:win.step===2?"单条报文详情":"时间";font.family:zh.name;font.pixelSize:11;color:"#536b79"}
            Text {visible:win.step!==2;x:135;y:1;text:"方向";font.family:zh.name;font.pixelSize:11;color:"#536b79"}
            Text {x:win.step===2?144:194;y:1;text:win.step===2?"RX   /   14:45:02.140   /   原始 HEX · 252 字节   /   字号 17":"内容 · 自动换行";font.family:zh.name;font.pixelSize:11;color:"#536b79"}
            Flickable {
                id: flick
                x:4;y:21;width:parent.width-8;height:parent.height-23;clip:true
                contentWidth:width;contentHeight:rows.height;boundsBehavior:Flickable.StopAtBounds
                Column {
                    id:rows;width:flick.width
                    Repeater {
                        id:rep;model:win.step===2?[{t:"",d:"",s:win.longHex}]:win.examples
                        delegate:Rectangle {
                            id:line
                            required property var modelData
                            required property int index
                            property alias editor:body
                            width:rows.width;height:Math.ceil(body.contentHeight)+6
                            color:index%2?"#f5f8f9":"#ffffff"
                            Text {visible:win.step!==2;x:12;y:3;text:line.modelData.t;color:"#536b79";font.family:"Consolas";font.pixelSize:12}
                            Text {visible:win.step!==2;x:131;y:3;text:line.modelData.d;color:line.modelData.d==="TX"?"#345fa6":"#007564";font.family:"Consolas";font.pixelSize:12;font.bold:true}
                            TextEdit {
                                id:body;x:win.step===2?13:190;y:2;width:line.width-x-13;height:implicitHeight
                                readOnly:true;selectByMouse:true;textFormat:TextEdit.PlainText; wrapMode:TextEdit.WrapAtWordBoundaryOrAnywhere
                                font.family:/[^\x00-\x7F]/.test(line.modelData.s)?zh.name:mono.name;font.pixelSize:win.step===2?17:14;color:"#1b3040";text:line.modelData.s
                                selectionColor:"#d9efe9";selectedTextColor:"#1b3040"
                            }
                        }
                    }
                }
            }
            Rectangle {visible:rows.height>flick.height;x:parent.width-5;y:flick.y+flick.visibleArea.yPosition*flick.height;width:3;height:Math.max(15,flick.visibleArea.heightRatio*flick.height);radius:2;color:"#9cb1bc"}
        }
    }
    function measure() {
        if(zh.status!==FontLoader.Ready || mono.status!==FontLoader.Ready)throw Error("示例字体未载入")
        const info=[]
        for(let n=0;n<rep.count;n++) {
            const item=rep.itemAt(n), ed=item.editor
            ed.selectAll()
            if(ed.selectedText!==item.modelData.s) throw Error("复制正文与输入不一致: "+n)
            ed.deselect()
            const ys=new Set();let right=0
            for(let k=0;k<=ed.length;k++){
                const r=ed.positionToRectangle(k)
                right=Math.max(right,r.x)
                ys.add(Math.round(r.y*10)/10)
            }
            if(right>ed.width+1 || ed.contentWidth>ed.width+1)throw Error("正文横向溢出: "+n+" / "+right+" / "+ed.width)
            info.push({chars:ed.length,lines:ys.size,width:ed.width,occupied:Math.round(right),copy:true})
        }
        if(win.step<2 && info.slice(0,3).some(x=>x.lines<2)) throw Error("样本未实际触发折行")
        flick.contentY=Math.max(0,rows.height-flick.height)
        if(flick.contentY+flick.height+1<rows.height)throw Error("最后一条无法滚入视口")
        flick.contentY=0
        win.reports.push({window:scene.width+"x"+scene.height,px:win.step===2?17:14,rows:info,contentHeight:rows.height,visibleHeight:flick.height,scrollEnd:true})
    }
    Timer {
        id:drive;interval:420;running:true;repeat:false
        onTriggered:{
            try{
                win.measure()
                const file=Qt.resolvedUrl("页面/"+win.outputFiles[win.step]).toString()
                if(!scene.grabToImage(function(r){
                    if(!r.saveToFile(decodeURIComponent(file.replace(/^file:\/\/\//,"")))){console.error("无法写入: "+file);Qt.exit(2);return}
                    if(win.step===2){console.log("WRAP_REPORT "+JSON.stringify(win.reports));Qt.quit()}
                    else{win.step++;flick.contentY=0;drive.restart()}
                },Qt.size(scene.width*2,scene.height*2))) {console.error("抓取失败");Qt.exit(3)}
            }catch(e){console.error(e);Qt.exit(4)}
        }
    }
}

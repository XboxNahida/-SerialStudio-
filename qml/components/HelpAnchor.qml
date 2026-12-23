import QtQuick

QtObject {
    id: root
    required property Item target
    property string description: ""
    property string unavailable: ""
    readonly property var host: target ? target.Window.window : null
    readonly property var router: host && host.workbenchHelp!==undefined?host.workbenchHelp:null
    property var registered: null
    function sync() {
        const next=description || unavailable ? router:null
        if(registered===next)return
        if(registered)registered.removeTarget(root)
        registered=next
        if(registered)registered.addTarget(root)
    }
    onRouterChanged:sync()
    onDescriptionChanged:sync()
    onUnavailableChanged:sync()
    Component.onCompleted:sync()
    Component.onDestruction:if(registered)registered.removeTarget(root)
}

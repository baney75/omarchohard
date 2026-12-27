import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io

Item {
    id: root
    property QtObject bar: null
    property string moduleName: ""
    property var settings: ({})
    property string fixedEdge: "center"
    property bool inTraySection: false
    property bool underFullscreen: false
    readonly property bool vertical: bar?.vertical ?? false
    readonly property color ink: bar?.barForeground ?? "#f6f9ff"
    readonly property color paper: bar?.background ?? "#101928"
    readonly property string helper: decodeURIComponent(Qt.resolvedUrl("pins.py").toString().replace(/^file:\/\//, ""))
    readonly property alias panel: popup
    property var rows: []
    property var snapshot: null
    property string note: ""
    implicitWidth: vertical ? bar.barSize : badge.width + 16
    implicitHeight: bar?.barSize ?? 34

    property int generation: 0
    property bool refreshPending: false
    property string launchError: ""
    function run(process, args) {
        process.command = ["/usr/bin/python3", "-I", "-B", helper].concat(args)
        process.running = true
    }
    function refresh() {
        refreshPending = storage.running
        if (!refreshPending && popup.visible) run(storage, ["menu"])
    }
    function toggle() {
        if (bar?.sessionLocked) return
        popup.visible = !popup.visible
        if (popup.visible) {
            generation++
            launchError = ""
            snapshot = null
            note = "Loading pins..."
            refresh()
        }
    }
    Timer {
        interval: 2500
        running: storage.running
        onTriggered: {
            root.snapshot = null
            root.note = "Pins unavailable. Reconnect your home folder and reopen."
            storage.running = false
        }
    }
    Process {
        id: storage
        stdout: SplitParser {
            onRead: data => {
                if (root.refreshPending) return
                const reply = JSON.parse(data)
                root.note = reply.message
                if (reply.snapshot !== null || !root.rows.length) root.rows = reply.rows
                root.snapshot = reply.snapshot
            }
        }
        onExited: code => {
            if (code !== 0 && !root.note.startsWith("Pins unavailable")) {
                root.snapshot = null
                root.note = "Check your home folder and reopen Campus."
            }
            if (root.refreshPending) Qt.callLater(root.refresh)
        }
    }
    Timer {
        interval: 8500
        running: launcher.running
        onTriggered: {
            if (launcher.started === root.generation)
                root.launchError = "Launch timed out. Reconnect and retry."
            launcher.started = -1
            launcher.running = false
        }
    }
    Process {
        id: launcher
        property int started
        stdout: SplitParser {
            onRead: data => {
                const reply = JSON.parse(data)
                if (launcher.started !== root.generation) return
                root.launchError = reply.message
                if (!reply.message && launcher.started === root.generation) popup.visible = false
            }
        }
        onExited: code => {
            if (code !== 0 && launcher.started === root.generation) root.launchError = "Could not launch. Check Python 3 and retry."
        }
    }
    Row {
        id: badge
        anchors.centerIn: parent
        spacing: 6
        Image { width: 20; height: 20; source: "../share/omarchohard/icons/omarchohard.svg" }
        Text { visible: !root.vertical; anchors.verticalCenter: parent.verticalCenter
            text: "Campus"; color: root.ink; font.pixelSize: 14; font.weight: Font.DemiBold }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggle()
        Accessible.name: "Campus"
        Accessible.role: Accessible.Button
    }
    Connections {
        target: root.bar
        ignoreUnknownSignals: true
        function onSessionLockedChanged() { if (root.bar.sessionLocked) popup.visible = false }
    }
    PopupWindow {
        id: popup
        color: "transparent"
        implicitWidth: Math.min(334, (root.QsWindow.window?.screen?.width ?? 390) - 24)
        implicitHeight: Math.min(534, (root.QsWindow.window?.screen?.height ?? 760) - 66)
        anchor {
            item: root
            adjustment: PopupAdjustment.Slide
            edges: root.bar?.position === "bottom" ? Edges.Top : Edges.Bottom
            gravity: root.bar?.position === "bottom" ? Edges.Top : Edges.Bottom
        }
        Rectangle {
            anchors.fill: parent
            radius: 16
            color: Qt.rgba(root.paper.r, root.paper.g, root.paper.b, .99)
            border.color: Qt.alpha(root.ink, .25)
            Flickable {
                anchors.fill: parent
                anchors.margins: 14
                contentHeight: sheet.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                Column {
                    id: sheet
                    width: parent.width
                    spacing: 4
                    Row {
                        width: parent.width
                        height: 36
                        Text { text: "Campus"; color: root.ink; width: parent.width - 64
                            anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 20; font.bold: true }
                        Button { text: "Close"; flat: true; palette.buttonText: root.ink
                            onClicked: popup.visible = false }
                    }
                    Text {
                        text: root.launchError || root.note || "Pin apps to keep them at the top."
                        width: parent.width
                        wrapMode: Text.WordWrap
                        font.pixelSize: 13
                        color: Qt.alpha(root.ink, .85)
                        bottomPadding: 7
                    }
                    Repeater {
                        model: root.rows
                        delegate: Rectangle {
                            id: row
                            required property var modelData
                            width: sheet.width
                            height: 38
                            radius: 9
                            color: Qt.alpha(root.ink, launch.hovered || star.hovered ? .15 : modelData.pinned ? .08 : .025)
                            Button {
                                id: launch
                                objectName: "open-" + row.modelData.key
                                anchors.left: parent.left
                                anchors.right: star.left
                                height: parent.height
                                enabled: !launcher.running
                                background: Item {}
                                contentItem: Row {
                                    leftPadding: 5
                                    spacing: 10
                                    Image {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 24
                                        height: 24
                                        readonly property string app: row.modelData.key
                                        source: ["microsoft","outlook","teams","onedrive"].includes(app)
                                            ? "../share/omarchohard/icons/" + (app === "microsoft" ? "m365" : app) + ".svg"
                                            : app + ".svg"
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: row.modelData.name
                                        font.pixelSize: 15
                                        color: root.ink
                                    }
                                }
                                Accessible.name: row.modelData.name
                                onClicked: {
                                    root.launchError = ""
                                    launcher.started = root.generation
                                    root.run(launcher, ["open", row.modelData.key])
                                }
                            }
                            Button {
                                id: star
                                objectName: "pin-" + row.modelData.key
                                anchors.right: parent.right
                                height: parent.height
                                width: 66
                                background: Item {}
                                enabled: root.snapshot !== null && !storage.running
                                contentItem: Text {
                                    text: row.modelData.pinned ? "Unpin" : "Pin"
                                    color: Qt.alpha(root.ink, .8)
                                    font.pixelSize: 13
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                                Accessible.name: contentItem.text + " " + row.modelData.name
                                onClicked: {
                                    root.launchError = ""
                                    root.run(storage, ["pin", row.modelData.key, root.snapshot])
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

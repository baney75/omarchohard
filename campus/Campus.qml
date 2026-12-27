import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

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
        if (finder.visible) { finder.visible = false; return }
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
        function onSessionLockedChanged() { if (root.bar.sessionLocked) { popup.visible = false; finder.visible = false } }
    }
    readonly property alias finder: finder
    PanelWindow {
        id: finder
        color: "transparent"
        visible: false
        screen: root.QsWindow.window?.screen ?? null
        implicitWidth: Math.min(504, (screen?.width ?? 390) - 32)
        anchors.top: true
        margins.top: Math.round((screen?.height ?? 670) * .18)
        implicitHeight: Math.min(118 + Math.min(6, results.length) * 53, Math.floor((screen?.height ?? 670) * .75))
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        exclusionMode: ExclusionMode.Ignore
        property int revision: 0
        property string error: ""
        readonly property var results: {
            if (!visible) return []
            const term = search.text.trim().toLowerCase()
            const matches = []
            for (const app of DesktopEntries.applications.values) {
                const id = app.id || ""
                if (app.noDisplay || app.hidden || !app.name || !/^[^./\x00-\x1f\x7f-][^/\x00-\x1f\x7f]{0,239}$/.test(id)) continue
                const label = app.name.replace(/\s+/g, " ").trim()
                const name = label.toLowerCase()
                if (label && (name.includes(term) || (id.toLowerCase() + ".desktop").includes(term)))
                    matches.push({id, name: label, icon: app.icon || "", rank: name === term ? 0 : name.startsWith(term) ? 1 : 2})
            }
            return matches.sort((a, b) => a.rank - b.rank || a.name.localeCompare(b.name))
        }
        function openApp(index) {
            if (handoff.running || !visible || root.bar?.sessionLocked || !results[index]) return
            error = ""
            handoff.started = revision
            handoff.command = ["/usr/bin/gtk-launch", "--", results[index].id + ".desktop"]
            handoff.running = true
        }
        onVisibleChanged: {
            revision++
            error = ""
            if (visible) list.currentIndex = 0
        }
        Process {
            id: handoff
            property int started
            onExited: code => {
                if (started !== finder.revision) return
                if (code === 0) finder.visible = false
                else finder.error = "Could not open app. Check the installation and retry."
            }
        }
        Timer {
            interval: 7500
            running: handoff.running
            onTriggered: {
                if (handoff.started === finder.revision) finder.error = "Launch timed out. Try again."
                handoff.started = -1
                handoff.running = false
            }
        }
        Rectangle {
            anchors.fill: parent
            color: root.paper
            radius: 16
            border.color: Qt.alpha(root.ink, .25)
            // Unload the editor on close or lock, including its undo history.
            Loader {
                id: search
                active: finder.visible
                readonly property string text: item?.text ?? ""
                anchors { left: parent.left; top: parent.top; right: close.left; margins: 14 }
                height: 42
                onLoaded: item.forceActiveFocus()
                sourceComponent: TextField {
                    objectName: "app-query"
                    focus: true
                    leftPadding: 12
                    color: root.ink
                    placeholderText: "Search installed apps"
                    placeholderTextColor: Qt.alpha(root.ink, .65)
                    font.pixelSize: 16
                    maximumLength: 128
                    background: Rectangle { radius: 9; color: Qt.alpha(root.ink, .075); border.color: Qt.alpha(root.ink, .35) }
                    onTextChanged: { list.currentIndex = 0; finder.error = "" }
                    onTextEdited: finder.revision++
                    onAccepted: finder.openApp(list.currentIndex)
                    Keys.onEscapePressed: finder.visible = false
                    Keys.onDownPressed: list.incrementCurrentIndex()
                    Keys.onUpPressed: list.decrementCurrentIndex()
                }
            }
            Button {
                id: close
                anchors { top: parent.top; right: parent.right; margins: 14 }
                height: 42
                text: "Close"
                palette.buttonText: root.ink
                flat: true
                focusPolicy: Qt.NoFocus
                onClicked: finder.visible = false
            }
            Text {
                id: hint
                anchors { top: search.bottom; left: parent.left; right: parent.right; margins: 15 }
                color: Qt.alpha(root.ink, .78)
                font.pixelSize: 13
                wrapMode: Text.WordWrap
                text: finder.error || (handoff.running ? "Opening app..." : list.count ? "Use ↑ and ↓ to choose. Enter opens the app." : "No installed apps match. Try another name.")
            }
            ListView {
                id: list
                anchors { top: hint.bottom; bottom: parent.bottom; left: parent.left; right: parent.right; margins: 14 }
                clip: true
                spacing: 3
                model: finder.results
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                delegate: Button {
                    id: hit
                    required property int index
                    required property var modelData
                    objectName: "result-" + modelData.id
                    width: list.width
                    height: 50
                    focusPolicy: Qt.NoFocus
                    Accessible.name: modelData.name
                    background: Rectangle {
                        radius: 9
                        color: Qt.alpha(root.ink, hit.ListView.isCurrentItem ? .16 : hit.hovered ? .09 : .025)
                        Rectangle {
                            visible: hit.ListView.isCurrentItem
                            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                            width: 3; height: 26; radius: 2
                            color: root.ink
                        }
                    }
                    contentItem: Item {
                        clip: true
                        Image {
                            id: symbol
                            anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
                            width: 28; height: 28
                            readonly property string icon: hit.modelData.icon
                            source: (/^[A-Za-z0-9_-][A-Za-z0-9_.-]{0,127}$/.test(icon) && Quickshell.iconPath(icon, true)) || "school.svg"
                        }
                        Column {
                            anchors { left: symbol.right; leftMargin: 12; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            Text { width: parent.width; color: root.ink; font.pixelSize: 15; text: hit.modelData.name; textFormat: Text.PlainText; maximumLineCount: 1; elide: Text.ElideRight }
                            Text { width: parent.width; color: Qt.alpha(root.ink, .66); font.pixelSize: 12; text: hit.modelData.id; textFormat: Text.PlainText; maximumLineCount: 1; elide: Text.ElideRight }
                        }
                    }
                    onClicked: finder.openApp(index)
                }
            }
        }
    }
    PopupWindow {
        id: popup
        color: "transparent"
        implicitWidth: Math.min(334, (root.QsWindow.window?.screen?.width ?? 390) - 24)
        implicitHeight: Math.min(578, (root.QsWindow.window?.screen?.height ?? 760) - 66)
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
                    Button {
                        objectName: "find-apps"
                        width: parent.width
                        height: 38
                        id: findApps
                        Accessible.name: "Find installed apps"
                        contentItem: Row {
                            spacing: 10
                            leftPadding: 8
                            Item {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 18; height: 18
                                Rectangle { width: 13; height: 13; radius: 7; border.width: 2; border.color: root.ink; color: "transparent" }
                                Rectangle { x: 10; y: 13; width: 8; height: 2; rotation: 45; color: root.ink }
                            }
                            Text { anchors.verticalCenter: parent.verticalCenter; text: "Find installed apps"; color: root.ink; font.pixelSize: 15 }
                        }
                        background: Rectangle { radius: 9; color: Qt.alpha(root.ink, findApps.hovered ? .19 : .11) }
                        onClicked: {
                            if (root.bar?.sessionLocked) return
                            popup.visible = false
                            finder.visible = true
                        }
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

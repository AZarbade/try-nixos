import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.SystemTray
import Quickshell.Wayland

ShellRoot {
    id: root

    property bool launcherOpen: false
    property string query: ""
    property bool networkConnected: false
    property string networkText: "Network"
    property string volumeText: "Audio"
    property bool volumeAvailable: false
    property int selectedIndex: 0
    property var allApps: DesktopEntries.applications.values
    property var filteredApps: {
        const search = query.trim().toLowerCase();
        let apps = allApps ? allApps.slice() : [];
        if (search.length > 0) {
            apps = apps.filter(app => {
                const name = (app.name || "").toLowerCase();
                const comment = (app.comment || "").toLowerCase();
                const keywords = (app.keywords || []).join(" ").toLowerCase();
                return name.includes(search) || comment.includes(search) || keywords.includes(search);
            });
        }
        apps.sort((a, b) => (a.name || "").localeCompare(b.name || ""));
        return apps;
    }

    function toggleLauncher() {
        launcherOpen = !launcherOpen;
        if (launcherOpen) {
            query = "";
            searchInput.text = "";
            selectedIndex = 0;
        }
    }

    function launchApp(index) {
        const app = filteredApps[index];
        if (!app) {
            return;
        }
        app.execute();
        launcherOpen = false;
    }

    function moveSelection(delta) {
        if (filteredApps.length === 0) {
            selectedIndex = 0;
            return;
        }
        selectedIndex = Math.max(0, Math.min(filteredApps.length - 1, selectedIndex + delta));
        appsList.positionViewAtIndex(selectedIndex, ListView.Contain);
    }

    IpcHandler {
        target: "launcher"

        function toggle(): void {
            root.toggleLauncher();
        }

        function open(): void {
            if (!root.launcherOpen) {
                root.toggleLauncher();
            }
        }

        function close(): void {
            if (root.launcherOpen) {
                root.toggleLauncher();
            }
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }

    Process {
        id: networkProcess
        command: ["/run/current-system/sw/bin/nmcli", "-t", "-f", "STATE", "general"]
        stdout: StdioCollector {
            onStreamFinished: {
                const state = text.trim();
                root.networkConnected = state.indexOf("connected") === 0;
                root.networkText = root.networkConnected ? "Online" : "Offline";
            }
        }
    }

    Timer {
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!networkProcess.running) {
                networkProcess.running = true;
            }
        }
    }

    Process {
        id: volumeProcess
        command: ["/run/current-system/sw/bin/wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]
        stdout: StdioCollector {
            onStreamFinished: {
                const match = text.match(/Volume:\s*([0-9.]+)/);
                if (!match) {
                    return;
                }
                const muted = text.includes("[MUTED]");
                root.volumeAvailable = true;
                root.volumeText = muted ? "Muted" : Math.round(parseFloat(match[1]) * 100) + "%";
            }
        }
    }

    Timer {
        interval: 5000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!volumeProcess.running) {
                volumeProcess.running = true;
            }
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: Component {
            PanelWindow {
                id: wallpaper
                required property var modelData
                screen: modelData
                anchors {
                    top: true
                    bottom: true
                    left: true
                    right: true
                }
                color: "transparent"
                focusable: false
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Background
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#0b1020" }
                        GradientStop { position: 0.55; color: "#141b31" }
                        GradientStop { position: 1.0; color: "#1d2a48" }
                    }
                }

                Rectangle {
                    width: parent.width * 0.55
                    height: width
                    radius: width / 2
                    x: parent.width * 0.48
                    y: -width * 0.35
                    color: "#263a66"
                    opacity: 0.35
                }

                Rectangle {
                    width: parent.width * 0.42
                    height: width
                    radius: width / 2
                    x: -width * 0.22
                    y: parent.height - width * 0.55
                    color: "#223056"
                    opacity: 0.35
                }

                Column {
                    anchors.centerIn: parent
                    spacing: 10

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Try NixOS"
                        color: "#dbe4ff"
                        opacity: 0.16
                        font.family: "DejaVu Sans"
                        font.weight: Font.Bold
                        font.pixelSize: Math.max(64, wallpaper.width * 0.10)
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "NixOS · Hyprland · Quickshell"
                        color: "#a9b8e8"
                        opacity: 0.35
                        font.family: "DejaVu Sans"
                        font.pixelSize: 20
                    }
                }
            }
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: Component {
            PanelWindow {
                id: bar
                required property var modelData
                screen: modelData
                anchors {
                    top: true
                    left: true
                    right: true
                }
                implicitHeight: 40
                exclusiveZone: 40
                color: "#121722"
                focusable: false
                exclusionMode: ExclusionMode.Normal
                WlrLayershell.layer: WlrLayer.Top

                Rectangle {
                    anchors.fill: parent
                    color: "#121722"
                }

                Rectangle {
                    anchors {
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                    }
                    height: 1
                    color: "#2a3550"
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 14

                    Text {
                        text: "NixOS"
                        color: "#89b4fa"
                        font.family: "DejaVu Sans"
                        font.weight: Font.Bold
                        font.pixelSize: 14
                    }

                    Rectangle {
                        width: 1
                        height: 20
                        color: "#2a3550"
                    }

                    Row {
                        spacing: 6

                        Repeater {
                            model: Hyprland.workspaces

                            delegate: Rectangle {
                                required property var modelData
                                width: 28
                                height: 24
                                radius: 7
                                color: modelData.focused ? "#89b4fa" : (modelData.active ? "#34415f" : "transparent")

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.name
                                    color: modelData.focused ? "#11131a" : "#cdd6f4"
                                    font.family: "DejaVu Sans"
                                    font.weight: modelData.focused ? Font.Bold : Font.Normal
                                    font.pixelSize: 12
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: modelData.activate()
                                }
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    Text {
                        Layout.maximumWidth: 320
                        text: Hyprland.activeToplevel && Hyprland.activeToplevel.title ? Hyprland.activeToplevel.title : "Try NixOS"
                        color: "#aeb9d6"
                        elide: Text.ElideRight
                        font.family: "DejaVu Sans"
                        font.pixelSize: 13
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        spacing: 10

                        Rectangle {
                            width: 8
                            height: 8
                            radius: 4
                            color: root.networkConnected ? "#a6e3a1" : "#f38ba8"
                        }

                        Text {
                            text: root.networkText
                            color: "#cdd6f4"
                            font.family: "DejaVu Sans"
                            font.pixelSize: 12
                        }

                        Text {
                            visible: root.volumeAvailable
                            text: root.volumeText
                            color: "#cdd6f4"
                            font.family: "DejaVu Sans"
                            font.pixelSize: 12
                        }

                        Repeater {
                            model: SystemTray.items

                            delegate: Item {
                                required property var modelData
                                width: 22
                                height: 22

                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    source: modelData.icon || ""
                                    sourceSize: Qt.size(18, 18)
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    visible: status === Image.Ready
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: !modelData.icon
                                    text: (modelData.title || "?").charAt(0).toUpperCase()
                                    color: "#cdd6f4"
                                    font.family: "DejaVu Sans"
                                    font.pixelSize: 12
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                    onClicked: mouse => {
                                        if (mouse.button === Qt.MiddleButton) {
                                            modelData.secondaryActivate();
                                        } else {
                                            modelData.activate();
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: 1
                        height: 20
                        color: "#2a3550"
                    }

                    Text {
                        text: Qt.formatDateTime(clock.date, "ddd dd MMM  HH:mm")
                        color: "#cdd6f4"
                        font.family: "DejaVu Sans"
                        font.weight: Font.Medium
                        font.pixelSize: 13
                    }
                }
            }
        }
    }

    PanelWindow {
        id: launcherWindow
        visible: root.launcherOpen
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        focusable: true
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        WlrLayershell.namespace: "try-nixos-launcher"

        MouseArea {
            anchors.fill: parent
            onClicked: root.toggleLauncher()
        }

        Timer {
            interval: 60
            running: root.launcherOpen
            repeat: false
            onTriggered: searchInput.forceActiveFocus()
        }

        Rectangle {
            id: launcherCard
            anchors.centerIn: parent
            width: Math.min(parent.width - 80, 680)
            height: Math.min(parent.height - 140, 460)
            radius: 18
            color: "#161c2b"
            border.color: "#34415f"
            border.width: 1

            MouseArea {
                anchors.fill: parent
                onClicked: {}
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Text {
                        text: "Try NixOS"
                        color: "#89b4fa"
                        font.family: "DejaVu Sans"
                        font.weight: Font.Bold
                        font.pixelSize: 18
                    }

                    Rectangle {
                        width: 1
                        height: 22
                        color: "#2a3550"
                    }

                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        color: "#e6ecff"
                        selectionColor: "#89b4fa"
                        selectedTextColor: "#11131a"
                        font.family: "DejaVu Sans"
                        font.pixelSize: 18
                        clip: true
                        selectByMouse: true
                        focus: root.launcherOpen
                        onTextChanged: {
                            if (root.query !== text) {
                                root.query = text;
                            }
                            root.selectedIndex = 0;
                        }
                        onAccepted: root.launchApp(root.selectedIndex)
                        Keys.onEscapePressed: root.toggleLauncher()
                        Keys.onUpPressed: root.moveSelection(-1)
                        Keys.onDownPressed: root.moveSelection(1)

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: parent.text.length === 0
                            text: "Search applications…"
                            color: "#7f8aa8"
                            font.family: "DejaVu Sans"
                            font.pixelSize: 18
                        }
                    }

                    Text {
                        text: "Esc"
                        color: "#7f8aa8"
                        font.family: "DejaVu Sans"
                        font.pixelSize: 11
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: "#2a3550"
                }

                ListView {
                    id: appsList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 4
                    model: root.filteredApps
                    currentIndex: root.selectedIndex

                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        width: appsList.width
                        height: 56
                        radius: 10
                        color: index === root.selectedIndex ? "#2b3655" : (appMouse.containsMouse ? "#222a40" : "transparent")

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 12

                            Rectangle {
                                Layout.preferredWidth: 36
                                Layout.preferredHeight: 36
                                radius: 9
                                color: "#263250"

                                Image {
                                    id: appIcon
                                    anchors.fill: parent
                                    anchors.margins: 5
                                    source: modelData.icon ? Quickshell.iconPath(modelData.icon, true) : ""
                                    sourceSize: Qt.size(28, 28)
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    visible: status === Image.Ready
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: appIcon.status !== Image.Ready
                                    text: (modelData.name || "?").charAt(0).toUpperCase()
                                    color: "#89b4fa"
                                    font.family: "DejaVu Sans"
                                    font.weight: Font.Bold
                                    font.pixelSize: 16
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.name
                                    color: "#e6ecff"
                                    elide: Text.ElideRight
                                    font.family: "DejaVu Sans"
                                    font.pixelSize: 14
                                }

                                Text {
                                    Layout.fillWidth: true
                                    visible: text.length > 0
                                    text: modelData.comment || ""
                                    color: "#8f9bb8"
                                    elide: Text.ElideRight
                                    font.family: "DejaVu Sans"
                                    font.pixelSize: 11
                                }
                            }
                        }

                        MouseArea {
                            id: appMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: root.launchApp(index)
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    visible: root.filteredApps.length === 0
                    horizontalAlignment: Text.AlignHCenter
                    text: "No applications match"
                    color: "#7f8aa8"
                    font.family: "DejaVu Sans"
                    font.pixelSize: 14
                }

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        text: root.filteredApps.length + " applications"
                        color: "#7f8aa8"
                        font.family: "DejaVu Sans"
                        font.pixelSize: 11
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    Text {
                        text: "↑↓ move   Enter open   Esc close"
                        color: "#7f8aa8"
                        font.family: "DejaVu Sans"
                        font.pixelSize: 11
                    }
                }
            }
        }
    }
}

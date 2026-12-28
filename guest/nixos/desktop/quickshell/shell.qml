import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.SystemTray
import Quickshell.Wayland

ShellRoot {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") || "/home/nixos"
    readonly property string desktopDir: homeDir + "/.config/try-nixos/desktop"
    readonly property string configPath: desktopDir + "/config.json"
    readonly property string overlayPath: desktopDir + "/overlay.qml"

    property var config: root.initialConfig
    property string configError: ""
    property string overlayError: ""
    property bool overlayActive: false
    property int overlayRevision: 0
    property var notchHoveredScreen: null
    property var notchPinnedScreen: null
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

    function deepClone(value) {
        if (Array.isArray(value)) {
            return value.map(item => root.deepClone(item));
        }
        if (value && typeof value === "object") {
            const result = {};
            for (const key in value) {
                result[key] = root.deepClone(value[key]);
            }
            return result;
        }
        return value;
    }

    function deepMerge(base, override) {
        if (base && typeof base === "object" && !Array.isArray(base)
                && override && typeof override === "object" && !Array.isArray(override)) {
            const result = root.deepClone(base);
            for (const key in override) {
                if (key in result && result[key] && typeof result[key] === "object" && !Array.isArray(result[key])
                        && override[key] && typeof override[key] === "object" && !Array.isArray(override[key])) {
                    result[key] = root.deepMerge(result[key], override[key]);
                } else {
                    result[key] = root.deepClone(override[key]);
                }
            }
            return result;
        }
        return root.deepClone(override);
    }

    function defaultsObject() {
        try {
            return JSON.parse(defaultsFile.text() || "{}");
        } catch (error) {
            console.warn("try-nixos-desktop: defaults are unavailable: " + error);
            return {};
        }
    }

    function readConfigDefaults() {
        const defaults = root.defaultsObject();
        try {
            const text = userConfigFile.text();
            if (!text || !text.trim().length) {
                return defaults;
            }
            const user = JSON.parse(text);
            if (!user || typeof user !== "object" || Array.isArray(user)) {
                throw new Error("configuration must be a JSON object");
            }
            return root.deepMerge(defaults, user);
        } catch (error) {
            return defaults;
        }
    }

    function loadConfig() {
        try {
            const defaults = root.defaultsObject();
            const text = userConfigFile.text();
            if (!text || !text.trim().length) {
                config = defaults;
                configError = "";
                return;
            }
            const user = JSON.parse(text);
            if (!user || typeof user !== "object" || Array.isArray(user)) {
                throw new Error("configuration must be a JSON object");
            }
            config = root.deepMerge(defaults, user);
            configError = "";
        } catch (error) {
            configError = String(error);
            console.warn("try-nixos-desktop: keeping previous desktop settings: " + configError);
        }
    }

    function reloadOverlay() {
        overlayActive = false;
        overlayRevision += 1;
        overlayReloadTimer.restart();
    }

    readonly property var initialConfig: root.readConfigDefaults()
    readonly property var theme: root.config.theme || ({})
    readonly property var wallpaper: root.config.wallpaper || ({})
    readonly property var notch: root.config.notch || ({})
    readonly property var launcher: root.config.launcher || ({})
    readonly property bool activeFullscreen: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.hasFullscreen : false
    readonly property bool notchVisible: root.notch.enabled !== false && (!root.notch.hideInFullscreen || !root.activeFullscreen)

    onActiveFullscreenChanged: {
        if (root.activeFullscreen) {
            root.closeNotch();
        }
    }

    function wallpaperFillMode() {
        switch (root.wallpaper.imageFillMode) {
        case "PreserveAspectFit": return Image.PreserveAspectFit;
        case "Stretch": return Image.Stretch;
        case "Tile": return Image.Tile;
        default: return Image.PreserveAspectCrop;
        }
    }

    function wallpaperSource() {
        const image = root.wallpaper.image || "";
        if (!image.length) {
            return "";
        }
        if (image.startsWith("file:") || image.startsWith("qrc:")) {
            return image;
        }
        if (image.startsWith("/")) {
            return "file://" + image;
        }
        const expanded = image.startsWith("~/") ? root.homeDir + image.slice(1) : root.desktopDir + "/" + image;
        return "file://" + expanded;
    }

    function isNotchExpanded(screen) {
        return root.notchVisible && (root.notchHoveredScreen === screen || root.notchPinnedScreen === screen);
    }

    function setNotchHover(screen, hovered) {
        if (!root.notchVisible) {
            return;
        }
        if (hovered) {
            root.notchHoveredScreen = screen;
        } else if (root.notchHoveredScreen === screen) {
            root.notchHoveredScreen = null;
        }
    }

    function toggleNotchPin(screen) {
        if (!root.notchVisible) {
            return;
        }
        if (root.notchPinnedScreen === screen) {
            root.notchPinnedScreen = null;
        } else {
            root.notchPinnedScreen = screen;
            root.notchHoveredScreen = screen;
        }
    }

    function closeNotch() {
        root.notchPinnedScreen = null;
        root.notchHoveredScreen = null;
    }

    function activateWorkspace(workspace) {
        if (workspace) {
            workspace.activate();
        }
    }

    function switchWorkspaceByWheel(direction) {
        Hyprland.dispatch("workspace " + (direction > 0 ? "e+1" : "e-1"));
    }

    function workspaceOccupied(workspace) {
        if (!workspace) {
            return false;
        }
        if (workspace.focused || workspace.active) {
            return true;
        }
        const toplevels = workspace.toplevels;
        if (!toplevels) {
            return false;
        }
        const values = toplevels.values;
        return values ? values.length > 0 : false;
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

    FileView {
        id: defaultsFile
        path: Qt.resolvedUrl("defaults.json")
        blockLoading: true
        preload: true
        printErrors: true
    }

    FileView {
        id: userConfigFile
        path: root.configPath
        blockLoading: true
        preload: true
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onTextChanged: root.loadConfig()
        onLoaded: root.loadConfig()
        onLoadFailed: root.loadConfig()
    }

    FileView {
        id: overlayFile
        path: root.overlayPath
        blockLoading: true
        preload: true
        printErrors: false
        watchChanges: true
        onFileChanged: {
            reload();
            root.reloadOverlay();
        }
        onTextChanged: {
            if (overlayRevision === 0) {
                root.reloadOverlay();
            }
        }
        onLoaded: {
            if (overlayRevision === 0) {
                root.reloadOverlay();
            }
        }
        onLoadFailed: {
            overlayActive = false;
        }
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

    IpcHandler {
        target: "desktop"

        function reload(): void {
            userConfigFile.reload();
            overlayFile.reload();
            root.loadConfig();
            root.reloadOverlay();
        }
    }

    Timer {
        id: overlayReloadTimer
        interval: 50
        repeat: false
        onTriggered: {
            root.overlayActive = overlayFile.text().trim().length > 0;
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
                id: wallpaperWindow
                required property var modelData
                screen: modelData
                anchors { top: true; bottom: true; left: true; right: true }
                color: "transparent"
                focusable: false
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Background
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

                Rectangle {
                    anchors.fill: parent
                    visible: root.wallpaper.kind === "gradient"
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: root.wallpaper.gradientStart }
                        GradientStop { position: 0.55; color: root.wallpaper.gradientMiddle }
                        GradientStop { position: 1.0; color: root.wallpaper.gradientEnd }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    visible: root.wallpaper.kind !== "gradient"
                    color: root.wallpaper.kind === "image" ? root.theme.background : root.wallpaper.color
                }

                Image {
                    anchors.fill: parent
                    visible: root.wallpaper.kind === "image" && root.wallpaperSource().length > 0
                    source: root.wallpaperSource()
                    fillMode: root.wallpaperFillMode()
                    asynchronous: true
                    cache: false
                }

                Rectangle {
                    visible: root.wallpaper.kind === "gradient"
                    width: parent.width * 0.55
                    height: width
                    radius: width / 2
                    x: parent.width * 0.48
                    y: -width * 0.35
                    color: root.wallpaper.orbPrimary
                    opacity: root.wallpaper.orbOpacity
                }

                Rectangle {
                    visible: root.wallpaper.kind === "gradient"
                    width: parent.width * 0.42
                    height: width
                    radius: width / 2
                    x: -width * 0.22
                    y: parent.height - width * 0.55
                    color: root.wallpaper.orbSecondary
                    opacity: root.wallpaper.orbOpacity
                }

                Column {
                    visible: root.wallpaper.showTitle !== false
                    anchors.centerIn: parent
                    spacing: 10

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.wallpaper.title || "Try NixOS"
                        color: root.theme.foreground
                        opacity: 0.16
                        font.family: root.theme.fontFamily
                        font.weight: Font.Bold
                        font.pixelSize: Math.max(64, wallpaperWindow.width * 0.10)
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.wallpaper.subtitle || ""
                        color: root.theme.foregroundMuted
                        opacity: 0.35
                        font.family: root.theme.fontFamily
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
                id: notchCatcherWindow
                required property var modelData
                screen: modelData
                anchors { top: true; bottom: true; left: true; right: true }
                visible: root.notchVisible && root.notchPinnedScreen === modelData
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                focusable: true
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
                WlrLayershell.namespace: "try-nixos-notch-catcher"

                FocusScope {
                    id: catcherFocus
                    anchors.fill: parent
                    focus: parent.visible
                    onVisibleChanged: {
                        if (visible) {
                            forceActiveFocus();
                        }
                    }
                    Keys.onEscapePressed: root.closeNotch()

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.closeNotch()
                    }
                }
            }
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: Component {
            PanelWindow {
                id: notchWindow
                required property var modelData
                readonly property bool expanded: root.isNotchExpanded(modelData)
                screen: modelData
                anchors { top: true }
                implicitWidth: expanded ? root.notch.expandedWidth : root.notch.compactWidth
                implicitHeight: expanded ? root.notch.expandedHeight : root.notch.compactHeight
                visible: root.notchVisible
                color: "transparent"
                focusable: false
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                WlrLayershell.namespace: "try-nixos-notch"

                Behavior on implicitWidth {
                    NumberAnimation { duration: root.notch.animationDuration; easing.type: Easing.OutCubic }
                }
                Behavior on implicitHeight {
                    NumberAnimation { duration: root.notch.animationDuration; easing.type: Easing.OutCubic }
                }

                Rectangle {
                    id: notchShape
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: -radius
                    width: parent.width
                    height: parent.height + radius
                    radius: notchWindow.expanded ? root.notch.expandedCornerRadius : root.notch.cornerRadius
                    color: root.notch.background
                    border.color: root.notch.border
                    border.width: 1
                    Behavior on radius {
                        NumberAnimation { duration: root.notch.animationDuration; easing.type: Easing.OutCubic }
                    }
                }

                MouseArea {
                    id: notchBackgroundArea
                    anchors.fill: parent
                    onClicked: root.toggleNotchPin(notchWindow.modelData)
                }

                Item {
                    id: compactContent
                    anchors.fill: parent
                    visible: !notchWindow.expanded
                    opacity: notchWindow.expanded ? 0 : 1
                    Behavior on opacity {
                        NumberAnimation { duration: root.notch.animationDuration; easing.type: Easing.OutCubic }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 15
                        anchors.rightMargin: 15
                        spacing: 10

                        Row {
                            spacing: 4
                            Repeater {
                                model: Hyprland.workspaces
                                delegate: Rectangle {
                                    id: compactWorkspace
                                    required property var modelData
                                    readonly property bool occupied: root.workspaceOccupied(modelData)
                                    visible: occupied
                                    width: occupied ? Math.max(22, compactWorkspaceText.implicitWidth + 12) : 0
                                    height: 20
                                    radius: 6
                                    color: modelData.focused ? root.theme.accent : (compactWorkspaceMouse.containsMouse ? root.notch.foregroundMuted : root.notch.workspaceBackground)
                                    Behavior on color { ColorAnimation { duration: 120 } }

                                    Text {
                                        id: compactWorkspaceText
                                        anchors.centerIn: parent
                                        text: modelData.name
                                        color: modelData.focused ? root.theme.onAccent : root.notch.foreground
                                        font.family: root.theme.fontFamily
                                        font.weight: modelData.focused ? Font.Bold : Font.Medium
                                        font.pixelSize: root.theme.fontSizeSmall
                                    }

                                    MouseArea {
                                        id: compactWorkspaceMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onClicked: root.activateWorkspace(modelData)
                                    }
                                }
                            }
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: Qt.formatDateTime(clock.date, root.notch.clockFormat || "ddd HH:mm")
                            color: root.notch.foreground
                            font.family: root.theme.fontFamily
                            font.weight: Font.DemiBold
                            font.pixelSize: root.theme.fontSizeNormal
                        }
                    }
                }

                Item {
                    id: expandedContent
                    anchors.fill: parent
                    visible: notchWindow.expanded
                    opacity: notchWindow.expanded ? 1 : 0
                    Behavior on opacity {
                        NumberAnimation { duration: Math.min(root.notch.animationDuration, 160); easing.type: Easing.OutCubic }
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 18
                        anchors.rightMargin: 18
                        anchors.topMargin: 10
                        anchors.bottomMargin: 14
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            ColumnLayout {
                                spacing: 0
                                Text {
                                    text: Qt.formatDateTime(clock.date, root.notch.dateFormat || "dddd d MMMM")
                                    color: root.notch.foregroundMuted
                                    font.family: root.theme.fontFamily
                                    font.pixelSize: root.theme.fontSizeSmall
                                }
                                Text {
                                    text: Qt.formatDateTime(clock.date, root.notch.largeTimeFormat || "HH:mm")
                                    color: root.notch.foreground
                                    font.family: root.theme.fontFamily
                                    font.weight: Font.Bold
                                    font.pixelSize: 30
                                }
                            }

                            Item { Layout.fillWidth: true }

                            ColumnLayout {
                                visible: root.notch.showSystemStatus !== false
                                spacing: 5
                                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter

                                RowLayout {
                                    spacing: 6
                                    Rectangle {
                                        width: 8
                                        height: 8
                                        radius: 4
                                        color: root.networkConnected ? root.theme.success : root.theme.danger
                                    }
                                    Text {
                                        text: root.networkText
                                        color: root.notch.foreground
                                        font.family: root.theme.fontFamily
                                        font.pixelSize: root.theme.fontSizeSmall
                                    }
                                }

                                Text {
                                    visible: root.volumeAvailable
                                    text: root.volumeText
                                    color: root.notch.foregroundMuted
                                    font.family: root.theme.fontFamily
                                    font.pixelSize: root.theme.fontSizeSmall
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 1
                            color: root.notch.border
                            opacity: 0.8
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            RowLayout {
                                spacing: 5
                                Repeater {
                                    model: Hyprland.workspaces
                                    delegate: Rectangle {
                                        id: expandedWorkspace
                                        required property var modelData
                                        readonly property bool occupied: root.workspaceOccupied(modelData)
                                        visible: occupied
                                        Layout.preferredWidth: occupied ? Math.max(26, expandedWorkspaceText.implicitWidth + 14) : 0
                                        Layout.preferredHeight: visible ? 24 : 0
                                        radius: 8
                                        color: modelData.focused ? root.theme.accent : (expandedWorkspaceMouse.containsMouse ? root.notch.foregroundMuted : root.notch.workspaceBackground)
                                        Behavior on color { ColorAnimation { duration: 120 } }

                                        Text {
                                            id: expandedWorkspaceText
                                            anchors.centerIn: parent
                                            text: modelData.name
                                            color: modelData.focused ? root.theme.onAccent : root.notch.foreground
                                            font.family: root.theme.fontFamily
                                            font.weight: modelData.focused ? Font.Bold : Font.Medium
                                            font.pixelSize: root.theme.fontSizeNormal
                                        }

                                        MouseArea {
                                            id: expandedWorkspaceMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            onClicked: root.activateWorkspace(modelData)
                                        }
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }

                            RowLayout {
                                visible: root.notch.showSystemStatus !== false
                                spacing: 4
                                Repeater {
                                    model: SystemTray.items
                                    delegate: Item {
                                        required property var modelData
                                        Layout.preferredWidth: 20
                                        Layout.preferredHeight: 20

                                        Image {
                                            anchors.fill: parent
                                            anchors.margins: 2
                                            source: modelData.icon || ""
                                            sourceSize: Qt.size(16, 16)
                                            fillMode: Image.PreserveAspectFit
                                            smooth: true
                                            visible: status === Image.Ready
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            visible: !modelData.icon
                                            text: (modelData.title || "?").charAt(0).toUpperCase()
                                            color: root.notch.foregroundMuted
                                            font.family: root.theme.fontFamily
                                            font.pixelSize: root.theme.fontSizeSmall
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
                        }
                    }
                }

                MouseArea {
                    id: notchHoverArea
                    anchors.fill: parent
                    z: 100
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                    onEntered: root.setNotchHover(notchWindow.modelData, true)
                    onExited: root.setNotchHover(notchWindow.modelData, false)
                    onWheel: wheel => {
                        if (wheel.angleDelta.y < 0) root.switchWorkspaceByWheel(1);
                        else if (wheel.angleDelta.y > 0) root.switchWorkspaceByWheel(-1);
                    }
                }
            }
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: Component {
            PanelWindow {
                id: overlayWindow
                required property var modelData
                screen: modelData
                anchors { top: true; bottom: true; left: true; right: true }
                color: "transparent"
                focusable: false
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                visible: root.overlayActive

                Loader {
                    id: overlayLoader
                    anchors.fill: parent
                    active: root.overlayActive
                    source: root.overlayActive ? "file://" + root.overlayPath : ""
                    onStatusChanged: {
                        if (status === Loader.Error) {
                            root.overlayError = "overlay.qml failed to load";
                            console.warn("try-nixos-desktop: overlay.qml failed to load");
                        } else if (status === Loader.Ready) {
                            root.overlayError = "";
                        }
                    }
                    onLoaded: {
                        if (item) {
                            try { item.desktopTheme = root.theme; } catch (error) {}
                            try { item.desktopConfig = root.config; } catch (error) {}
                        }
                    }
                }
            }
        }
    }

    PanelWindow {
        id: launcherWindow
        visible: root.launcherOpen
        anchors { top: true; bottom: true; left: true; right: true }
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
            width: Math.min(parent.width - root.launcher.horizontalMargin, root.launcher.width)
            height: Math.min(parent.height - root.launcher.verticalMargin, root.launcher.height)
            radius: root.launcher.radius
            color: root.launcher.background
            border.color: root.launcher.border
            border.width: 1

            MouseArea {
                anchors.fill: parent
                onClicked: {}
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: root.launcher.padding
                spacing: root.launcher.spacing

                RowLayout {
                    Layout.fillWidth: true
                    spacing: root.launcher.spacing

                    Text {
                        text: "Try NixOS"
                        color: root.theme.accent
                        font.family: root.theme.fontFamily
                        font.weight: Font.Bold
                        font.pixelSize: root.theme.fontSizeLarge
                    }

                    Rectangle {
                        width: 1
                        height: 22
                        color: root.theme.border
                    }

                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        color: root.launcher.foreground
                        selectionColor: root.theme.accent
                        selectedTextColor: root.theme.onAccent
                        font.family: root.theme.fontFamily
                        font.pixelSize: root.theme.fontSizeLarge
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
                            text: root.launcher.placeholder || "Search applications…"
                            color: root.theme.foregroundSubtle
                            font.family: root.theme.fontFamily
                            font.pixelSize: root.theme.fontSizeLarge
                        }
                    }

                    Text {
                        text: "Esc"
                        color: root.theme.foregroundSubtle
                        font.family: root.theme.fontFamily
                        font.pixelSize: root.theme.fontSizeSmall
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: root.theme.border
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
                        radius: root.theme.radius
                        color: index === root.selectedIndex ? root.theme.selection : (appMouse.containsMouse ? root.theme.selectionHover : "transparent")

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 12

                            Rectangle {
                                Layout.preferredWidth: 36
                                Layout.preferredHeight: 36
                                radius: 9
                                color: root.theme.backgroundMiddle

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
                                    color: root.theme.accent
                                    font.family: root.theme.fontFamily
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
                                    color: root.launcher.foreground
                                    elide: Text.ElideRight
                                    font.family: root.theme.fontFamily
                                    font.pixelSize: root.theme.fontSizeMedium
                                }

                                Text {
                                    Layout.fillWidth: true
                                    visible: text.length > 0
                                    text: modelData.comment || ""
                                    color: root.theme.foregroundSubtle
                                    elide: Text.ElideRight
                                    font.family: root.theme.fontFamily
                                    font.pixelSize: root.theme.fontSizeSmall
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
                    color: root.theme.foregroundSubtle
                    font.family: root.theme.fontFamily
                    font.pixelSize: root.theme.fontSizeMedium
                }

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        text: root.filteredApps.length + " applications"
                        color: root.theme.foregroundSubtle
                        font.family: root.theme.fontFamily
                        font.pixelSize: root.theme.fontSizeSmall
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: "↑↓ move   Enter open   Esc close"
                        color: root.theme.foregroundSubtle
                        font.family: root.theme.fontFamily
                        font.pixelSize: root.theme.fontSizeSmall
                    }
                }
            }
        }
    }

    Component.onCompleted: {
        root.loadConfig();
        root.reloadOverlay();
    }
}

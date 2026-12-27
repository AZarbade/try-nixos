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
    readonly property var bar: root.config.bar || ({})
    readonly property var launcher: root.config.launcher || ({})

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

    function widgetComponent(id) {
        switch (id) {
        case "logo": return logoWidget;
        case "divider": return dividerWidget;
        case "workspaces": return workspacesWidget;
        case "spacer": return spacerWidget;
        case "window": return windowWidget;
        case "network": return networkWidget;
        case "volume": return volumeWidget;
        case "tray": return trayWidget;
        case "clock": return clockWidget;
        case "text": return textWidget;
        default: return spacerWidget;
        }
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

    Component { id: logoWidget
        Item {
            property var widgetData
            implicitWidth: logoText.implicitWidth
            implicitHeight: logoText.implicitHeight
            Text {
                id: logoText
                text: root.bar.logo || "NixOS"
                color: root.theme.accent
                font.family: root.theme.fontFamily
                font.weight: Font.Bold
                font.pixelSize: root.theme.fontSizeMedium
            }
        }
    }

    Component { id: dividerWidget
        Item {
            property var widgetData
            implicitWidth: dividerRect.width
            implicitHeight: dividerRect.height
            Rectangle {
                id: dividerRect
                width: 1
                height: 20
                color: root.bar.border
            }
        }
    }

    Component { id: workspacesWidget
        Item {
            property var widgetData
            implicitWidth: workspaceRow.implicitWidth
            implicitHeight: workspaceRow.implicitHeight
            Row {
                id: workspaceRow
                spacing: 6
                Repeater {
                    model: Hyprland.workspaces
                    delegate: Rectangle {
                        required property var modelData
                        width: 28
                        height: 24
                        radius: 7
                        color: modelData.focused ? root.theme.accent : (modelData.active ? root.theme.accentMuted : "transparent")
                        Text {
                            anchors.centerIn: parent
                            text: modelData.name
                            color: modelData.focused ? root.theme.onAccent : root.theme.foregroundMuted
                            font.family: root.theme.fontFamily
                            font.weight: modelData.focused ? Font.Bold : Font.Normal
                            font.pixelSize: root.theme.fontSizeSmall
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: modelData.activate()
                        }
                    }
                }
            }
        }
    }

    Component { id: spacerWidget
        Item {
            property var widgetData
            implicitWidth: 0
            implicitHeight: 1
        }
    }

    Component { id: windowWidget
        Item {
            property var widgetData
            implicitWidth: Math.min(windowTitle.implicitWidth, 320)
            implicitHeight: windowTitle.implicitHeight
            width: implicitWidth
            Text {
                id: windowTitle
                width: parent.width
                text: Hyprland.activeToplevel && Hyprland.activeToplevel.title ? Hyprland.activeToplevel.title : "Try NixOS"
                color: root.theme.foregroundMuted
                elide: Text.ElideRight
                font.family: root.theme.fontFamily
                font.pixelSize: root.theme.fontSizeNormal
            }
        }
    }

    Component { id: networkWidget
        Item {
            property var widgetData
            implicitWidth: networkRow.implicitWidth
            implicitHeight: networkRow.implicitHeight
            RowLayout {
                id: networkRow
                spacing: 8
                Rectangle {
                    width: 8
                    height: 8
                    radius: 4
                    color: root.networkConnected ? root.theme.success : root.theme.danger
                }
                Text {
                    text: root.networkText
                    color: root.theme.foregroundMuted
                    font.family: root.theme.fontFamily
                    font.pixelSize: root.theme.fontSizeSmall
                }
            }
        }
    }

    Component { id: volumeWidget
        Item {
            property var widgetData
            visible: root.volumeAvailable
            implicitWidth: root.volumeAvailable ? volumeText.implicitWidth : 0
            implicitHeight: root.volumeAvailable ? volumeText.implicitHeight : 0
            Text {
                id: volumeText
                visible: root.volumeAvailable
                text: root.volumeText
                color: root.theme.foregroundMuted
                font.family: root.theme.fontFamily
                font.pixelSize: root.theme.fontSizeSmall
            }
        }
    }

    Component { id: trayWidget
        Item {
            property var widgetData
            implicitWidth: trayRow.implicitWidth
            implicitHeight: trayRow.implicitHeight
            RowLayout {
                id: trayRow
                spacing: 4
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
                            color: root.theme.foregroundMuted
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

    Component { id: clockWidget
        Item {
            property var widgetData
            implicitWidth: clockText.implicitWidth
            implicitHeight: clockText.implicitHeight
            Text {
                id: clockText
                text: Qt.formatDateTime(clock.date, widgetData && widgetData.format ? widgetData.format : "ddd dd MMM  HH:mm")
                color: root.theme.foregroundMuted
                font.family: root.theme.fontFamily
                font.weight: Font.Medium
                font.pixelSize: root.theme.fontSizeNormal
            }
        }
    }

    Component { id: textWidget
        Item {
            property var widgetData
            implicitWidth: freeText.implicitWidth
            implicitHeight: freeText.implicitHeight
            Text {
                id: freeText
                text: widgetData && widgetData.text ? widgetData.text : ""
                color: root.theme.foregroundMuted
                font.family: root.theme.fontFamily
                font.pixelSize: root.theme.fontSizeSmall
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
                id: barWindow
                required property var modelData
                screen: modelData
                anchors {
                    top: root.bar.position !== "bottom"
                    bottom: root.bar.position === "bottom"
                    left: true
                    right: true
                }
                implicitHeight: root.bar.height
                exclusiveZone: root.bar.height
                color: root.bar.background
                focusable: false
                exclusionMode: ExclusionMode.Normal
                WlrLayershell.layer: WlrLayer.Top

                Rectangle {
                    anchors.fill: parent
                    color: root.bar.background
                }

                Rectangle {
                    anchors {
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                    }
                    height: 1
                    visible: root.bar.position !== "bottom"
                    color: root.bar.border
                }

                Rectangle {
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                    }
                    height: 1
                    visible: root.bar.position === "bottom"
                    color: root.bar.border
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: root.bar.margin
                    anchors.rightMargin: root.bar.margin
                    spacing: root.bar.spacing

                    Repeater {
                        model: root.bar.widgets || []

                        delegate: Item {
                            id: widgetSlot
                            required property var modelData
                            visible: modelData.visible !== false
                            implicitWidth: widgetLoader.item ? widgetLoader.item.implicitWidth : 0
                            implicitHeight: widgetLoader.item ? widgetLoader.item.implicitHeight : 0
                            Layout.fillWidth: modelData.id === "spacer"
                            Layout.preferredWidth: implicitWidth
                            Layout.preferredHeight: implicitHeight
                            Layout.maximumWidth: modelData.id === "window" ? 320 : Infinity

                            Loader {
                                id: widgetLoader
                                anchors.verticalCenter: parent.verticalCenter
                                sourceComponent: root.widgetComponent(widgetSlot.modelData.id)
                            }

                            Binding {
                                target: widgetLoader.item
                                property: "widgetData"
                                value: widgetSlot.modelData
                                when: widgetLoader.item !== null
                            }
                        }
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

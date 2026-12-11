pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    preferredRepresentation: compactRepresentation

    // The CLI helper installed next to the applet. The plasmoid lives in
    // <home>/.local/share/plasma/plasmoids/org.deck.tdpcontrol, so the home
    // directory can be recovered from our own location.
    readonly property string backend: {
        var url = Qt.resolvedUrl(".").toString();
        var match = url.match(/^file:\/\/(.*)\/\.local\/share\/plasma\/plasmoids\//);
        return match ? decodeURIComponent(match[1]) + "/.local/bin/tdpctl" : "/home/deck/.local/bin/tdpctl";
    }

    property var state: ({})
    property bool available: false
    property bool busy: false
    property string statusText: ""

    readonly property var profiles: state.profiles || []
    readonly property string profile: state.profile || ""
    readonly property var tdp: state.tdp || ({})
    readonly property var gpu: state.gpu || ({})
    readonly property var battery: state.battery || ({})

    function t(pl, en) {
        return Qt.locale().name.indexOf("pl") === 0 ? pl : en;
    }

    function profileName(id) {
        var pl = {"low-power": "Oszczędny", "power-saver": "Oszczędny", "balanced": "Zbalansowany", "performance": "Wydajny"};
        var en = {"low-power": "Power Saver", "power-saver": "Power Saver", "balanced": "Balanced", "performance": "Performance"};
        var fallback = id.split(/[-_]/).map(function (w) { return w.charAt(0).toUpperCase() + w.slice(1); }).join(" ");
        return t(pl[id] || fallback, en[id] || fallback);
    }

    function profileIcon(id) {
        if (id === "performance")
            return "speedometer";
        if (id === "balanced")
            return "battery-good";
        return "battery-caution";
    }

    function applyState(j) {
        root.busy = false;
        if (!j || j.ok === false) {
            root.available = false;
            root.statusText = (j && j.error) ? j.error : t("Brak danych z steamos-manager", "No data from steamos-manager");
            return;
        }
        root.state = j;
        root.available = true;
        root.statusText = "";
    }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: function (sourceName, data) {
            var out = (data["stdout"] || "").trim();
            var code = data["exit code"];
            try {
                var j = JSON.parse(out);
                root.applyState(j);
            } catch (e) {
                root.busy = false;
                root.available = false;
                root.statusText = t("Błąd backendu", "Backend error") + (code !== undefined ? " (" + code + ")" : "");
            }
            exec.disconnectSource(sourceName);
        }
        function run(cmd) {
            connectSource(cmd);
        }
    }

    function refresh() {
        exec.run(root.backend + " json");
    }

    function run(cmd) {
        root.busy = true;
        exec.run(root.backend + " " + cmd);
        later.restart();
        busyTimer.restart();
    }

    function setProfile(id) {
        if (id === root.profile)
            return;
        root.run("set-profile " + id);
    }

    function setTdp(watts) {
        root.run("set-tdp " + Math.round(watts));
    }

    function setGpuManual(on) {
        root.run("set-gpu-level " + (on ? "manual" : "auto"));
    }

    function setGpuClock(mhz) {
        root.run("set-gpu-clock " + Math.round(mhz));
    }

    function setChargeLimit(percent) {
        root.run("set-charge-limit " + Math.round(percent));
    }

    Timer {
        id: poll
        interval: root.expanded ? 3000 : 10000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    // One refresh shortly after a command so the popup shows the new state
    Timer {
        id: later
        interval: 700
        repeat: false
        onTriggered: root.refresh()
    }

    // Never leave the UI locked if the backend hangs
    Timer {
        id: busyTimer
        interval: 4000
        repeat: false
        onTriggered: root.busy = false
    }

    compactRepresentation: MouseArea {
        id: compact
        Layout.minimumWidth: Kirigami.Units.iconSizes.smallMedium
        Layout.minimumHeight: Kirigami.Units.iconSizes.smallMedium
        hoverEnabled: true
        onClicked: root.expanded = !root.expanded

        Kirigami.Icon {
            anchors.fill: parent
            source: root.profile ? root.profileIcon(root.profile) : "speedometer"
            active: compact.containsMouse
        }
    }

    fullRepresentation: Item {
        implicitWidth: Kirigami.Units.gridUnit * 19
        implicitHeight: panel.implicitHeight + Kirigami.Units.largeSpacing * 2

        ColumnLayout {
            id: panel
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing

            // Header
            RowLayout {
                Layout.fillWidth: true
                Kirigami.Icon {
                    source: "speedometer"
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: Kirigami.Units.iconSizes.small
                }
                Kirigami.Heading {
                    level: 3
                    text: root.t("Zasilanie", "Power")
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    text: root.state.device || ""
                    opacity: 0.6
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                }
            }

            // The three built-in power modes
            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                visible: root.profiles.length > 0

                Repeater {
                    model: root.profiles
                    delegate: QQC2.Button {
                        id: profileButton
                        required property string modelData
                        Layout.fillWidth: true
                        highlighted: root.profile === modelData
                        icon.name: root.profileIcon(modelData)
                        text: root.profileName(modelData)
                        onClicked: root.setProfile(modelData)
                    }
                }
            }

            Kirigami.Separator {
                Layout.fillWidth: true
                visible: root.tdp.available === true || root.gpu.available === true
            }

            // TDP limit
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                visible: root.tdp.available === true

                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Label {
                        text: root.t("Limit TDP", "TDP limit")
                        Layout.fillWidth: true
                    }
                    QQC2.Label {
                        text: root.tdp.enabled === true && root.tdp.value > 0 ? root.tdp.value + " W" : "auto"
                        font.bold: true
                    }
                    QQC2.Switch {
                        id: tdpSwitch
                        property bool syncing: false
                        onToggled: if (!syncing) root.run(checked ? "enable-tdp" : "disable-tdp")
                        Connections {
                            target: root
                            function onStateChanged() {
                                tdpSwitch.syncing = true;
                                tdpSwitch.checked = root.tdp.enabled === true;
                                tdpSwitch.syncing = false;
                            }
                        }
                    }
                }

                QQC2.Slider {
                    id: tdpSlider
                    Layout.fillWidth: true
                    enabled: root.tdp.enabled === true
                    from: root.tdp.min || 0
                    to: root.tdp.max || 0
                    stepSize: 1
                    snapMode: QQC2.Slider.SnapAlways
                    onMoved: tdpApply.restart()
                    onPressedChanged: if (!pressed) root.setTdp(value)
                    Timer {
                        id: tdpApply
                        interval: 250
                        onTriggered: if (!tdpSlider.pressed) root.setTdp(tdpSlider.value)
                    }
                    Connections {
                        target: root
                        function onStateChanged() {
                            if (!tdpSlider.pressed)
                                tdpSlider.value = root.tdp.enabled === true && root.tdp.value > 0 ? root.tdp.value : tdpSlider.from;
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing
                    visible: root.tdp.enabled === true

                    Repeater {
                        model: [5, 10, 15, 18, 20, 25, 30]
                        delegate: QQC2.Button {
                            id: presetButton
                            required property int modelData
                            visible: modelData >= (root.tdp.min || 0) && modelData <= (root.tdp.max || 0)
                            Layout.fillWidth: visible
                            text: modelData + " W"
                            flat: true
                            onClicked: root.setTdp(modelData)
                        }
                    }

                    QQC2.TextField {
                        id: tdpInput
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 4
                        placeholderText: "W"
                        inputMethodHints: Qt.ImhDigitsOnly
                        validator: IntValidator {
                            bottom: root.tdp.min || 0
                            top: root.tdp.max || 0
                        }
                        onAccepted: if (acceptableInput) root.setTdp(parseInt(text))
                    }
                }
            }

            // Manual GPU clock
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                visible: root.gpu.available === true

                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Label {
                        text: root.t("Taktowanie GPU", "GPU clock")
                        Layout.fillWidth: true
                    }
                    QQC2.Label {
                        text: root.gpu.manual ? root.gpu.clock + " MHz" : "auto"
                        font.bold: true
                    }
                    QQC2.Switch {
                        id: gpuSwitch
                        property bool syncing: false
                        onToggled: if (!syncing) root.setGpuManual(checked)
                        Connections {
                            target: root
                            function onStateChanged() {
                                gpuSwitch.syncing = true;
                                gpuSwitch.checked = root.gpu.manual === true;
                                gpuSwitch.syncing = false;
                            }
                        }
                    }
                }

                QQC2.Slider {
                    id: gpuSlider
                    Layout.fillWidth: true
                    enabled: root.gpu.manual === true
                    from: root.gpu.clockMin || 0
                    to: root.gpu.clockMax || 0
                    stepSize: 50
                    snapMode: QQC2.Slider.SnapAlways
                    onMoved: gpuApply.restart()
                    onPressedChanged: if (!pressed) root.setGpuClock(value)
                    Timer {
                        id: gpuApply
                        interval: 250
                        onTriggered: if (!gpuSlider.pressed) root.setGpuClock(gpuSlider.value)
                    }
                    Connections {
                        target: root
                        function onStateChanged() {
                            if (!gpuSlider.pressed)
                                gpuSlider.value = root.gpu.manual === true && root.gpu.clock > 0 ? root.gpu.clock : gpuSlider.from;
                        }
                    }
                }
            }

            // Battery charge limit
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                visible: root.battery.available === true

                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Label {
                        text: root.t("Limit ładowania", "Charge limit")
                        Layout.fillWidth: true
                    }
                    QQC2.Label {
                        text: root.battery.limit > 0 ? root.battery.limit + "%" : root.t("wyłączony", "off")
                        font.bold: true
                    }
                    QQC2.Switch {
                        id: chargeSwitch
                        property bool syncing: false
                        onToggled: if (!syncing) root.run(checked ? "set-charge-limit 80" : "set-charge-limit off")
                        Connections {
                            target: root
                            function onStateChanged() {
                                chargeSwitch.syncing = true;
                                chargeSwitch.checked = root.battery.limit > 0;
                                chargeSwitch.syncing = false;
                            }
                        }
                    }
                }

                QQC2.Slider {
                    id: chargeSlider
                    Layout.fillWidth: true
                    enabled: root.battery.limit > 0
                    from: root.battery.min || 10
                    to: 100
                    stepSize: 5
                    snapMode: QQC2.Slider.SnapAlways
                    onPressedChanged: if (!pressed) root.setChargeLimit(value)
                    Connections {
                        target: root
                        function onStateChanged() {
                            if (!chargeSlider.pressed)
                                chargeSlider.value = root.battery.limit > 0 ? root.battery.limit : 80;
                        }
                    }
                }
            }

            QQC2.Label {
                Layout.fillWidth: true
                visible: text.length > 0
                text: root.statusText
                color: Kirigami.Theme.negativeTextColor
                wrapMode: Text.WordWrap
                font.pointSize: Kirigami.Theme.smallFont.pointSize
            }
        }
    }

    // Right-click tray menu entries
    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: root.t("Odśwież", "Refresh")
            icon.name: "view-refresh"
            onTriggered: root.refresh()
        }
    ]
}

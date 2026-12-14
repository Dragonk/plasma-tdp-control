import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: panel
    property var applet

    // Latched GPU slider range/value so periodic polling never moves the
    // range or the knob under the user's finger.
    property int gpuMin: 0
    property int gpuMax: 0
    property bool gpuDirty: false

    spacing: Kirigami.Units.smallSpacing

    function syncGpu(force) {
        var g = applet.gpu || ({});
        if (!g.available)
            return;
        var mn = Number(g.clockMin || 0);
        var mx = Number(g.clockMax || 0);
        if (!gpuSlider.pressed && !panel.gpuDirty) {
            if (mx > 0 && (force || panel.gpuMax <= 0 || mx > mn)) {
                panel.gpuMin = mn;
                panel.gpuMax = mx;
            }
            gpuSlider.value = g.manual === true && g.clock > 0 ? g.clock : panel.gpuMin;
        }
    }

    Component.onCompleted: {
        console.log("TDP Control panel loaded");
        syncGpu(true);
    }

    Connections {
        target: applet
        function onStateChanged() { panel.syncGpu(false); }
    }

    // Header
    RowLayout {
        Layout.fillWidth: true
        QQC2.Label {
            text: applet.t("Zasilanie", "Power")
            font.bold: true
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.2
            Layout.fillWidth: true
        }
        QQC2.Label {
            text: applet.state.device || ""
            opacity: 0.6
            font.pointSize: Kirigami.Theme.smallFont.pointSize
        }
    }

    // The three built-in power modes
    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        visible: applet.profiles.length > 0

        Repeater {
            model: applet.profiles
            QQC2.Button {
                required property string modelData
                Layout.fillWidth: true
                highlighted: applet.profile === modelData
                icon.name: applet.profileIcon(modelData)
                text: applet.profileName(modelData)
                onClicked: applet.setProfile(modelData)
            }
        }
    }

    // Steam keeps its own copy of the profile for Gaming Mode
    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        visible: applet.state.steamProfile !== undefined &&
                 applet.state.steamProfile !== ""

        QQC2.Label {
            Layout.fillWidth: true
            text: applet.t("Profil Steam: %1", "Steam profile: %1").replace("%1", applet.profileName(applet.state.steamProfile))
            opacity: 0.75
            font.pointSize: Kirigami.Theme.smallFont.pointSize
        }
        QQC2.Button {
            visible: applet.state.steamProfile !== applet.profile
            text: applet.t("Synchronizuj", "Sync")
            flat: true
            onClicked: applet.syncNow()
        }
    }

    // Warn when the performance mode cannot deliver because TDP is capped
    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        visible: applet.profile === "performance" &&
                 applet.tdp.available === true &&
                 applet.tdp.enabled === true &&
                 applet.tdp.value < applet.tdp.max

        QQC2.Label {
            Layout.fillWidth: true
            text: applet.t("Moc ograniczona limitem TDP: %1 W", "Power capped by the TDP limit: %1 W").replace("%1", applet.tdp.value)
            wrapMode: Text.WordWrap
            opacity: 0.75
            font.pointSize: Kirigami.Theme.smallFont.pointSize
        }
        QQC2.Button {
            text: applet.t("Maksimum", "Max")
            flat: true
            onClicked: applet.setTdp(applet.tdp.max)
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: Kirigami.Theme.disabledTextColor
        opacity: 0.3
        visible: applet.tdp.available === true || applet.gpu.available === true || applet.battery.available === true
    }

    // TDP limit
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        visible: applet.tdp.available === true

        RowLayout {
            Layout.fillWidth: true
            QQC2.Label {
                text: applet.t("Limit TDP", "TDP limit")
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: applet.tdp.enabled === true && applet.tdp.value > 0 ? applet.tdp.value + " W" : "auto"
                font.bold: true
            }
            QQC2.Switch {
                id: tdpSwitch
                property bool syncing: false
                onToggled: if (!syncing) applet.run(checked ? "enable-tdp" : "disable-tdp")
                Connections {
                    target: applet
                    function onStateChanged() {
                        tdpSwitch.syncing = true;
                        tdpSwitch.checked = applet.tdp.enabled === true;
                        tdpSwitch.syncing = false;
                    }
                }
            }
        }

        QQC2.Slider {
            id: tdpSlider
            Layout.fillWidth: true
            enabled: applet.tdp.enabled === true
            from: applet.tdp.min || 0
            to: applet.tdp.max || 0
            stepSize: 1
            snapMode: QQC2.Slider.SnapAlways
            onMoved: tdpApply.restart()
            onPressedChanged: if (!pressed) applet.setTdp(value)
            Timer {
                id: tdpApply
                interval: 250
                onTriggered: if (!tdpSlider.pressed) applet.setTdp(tdpSlider.value)
            }
            Connections {
                target: applet
                function onStateChanged() {
                    if (!tdpSlider.pressed)
                        tdpSlider.value = applet.tdp.enabled === true && applet.tdp.value > 0 ? applet.tdp.value : tdpSlider.from;
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            visible: applet.tdp.enabled === true

            Repeater {
                model: [5, 10, 15, 18, 20, 25, 30]
                QQC2.Button {
                    required property int modelData
                    visible: modelData >= (applet.tdp.min || 0) && modelData <= (applet.tdp.max || 0)
                    Layout.fillWidth: visible
                    text: modelData + " W"
                    flat: true
                    onClicked: applet.setTdp(modelData)
                }
            }

            QQC2.TextField {
                id: tdpInput
                Layout.preferredWidth: Kirigami.Units.gridUnit * 4
                placeholderText: "W"
                inputMethodHints: Qt.ImhDigitsOnly
                validator: IntValidator {
                    bottom: applet.tdp.min || 0
                    top: applet.tdp.max || 0
                }
                onAccepted: if (acceptableInput) applet.setTdp(parseInt(text))
            }
        }
    }

    // Manual GPU clock
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        visible: applet.gpu.available === true

        RowLayout {
            Layout.fillWidth: true
            QQC2.Label {
                text: applet.t("Taktowanie GPU", "GPU clock")
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: applet.gpu.manual ? applet.gpu.clock + " MHz" : "auto"
                font.bold: true
            }
            QQC2.Switch {
                id: gpuSwitch
                property bool syncing: false
                onToggled: if (!syncing) applet.setGpuManual(checked)
                Connections {
                    target: applet
                    function onStateChanged() {
                        gpuSwitch.syncing = true;
                        gpuSwitch.checked = applet.gpu.manual === true;
                        gpuSwitch.syncing = false;
                    }
                }
            }
        }

        QQC2.Slider {
            id: gpuSlider
            Layout.fillWidth: true
            enabled: applet.gpu.manual === true
            from: panel.gpuMin
            to: panel.gpuMax
            stepSize: 100
            snapMode: QQC2.Slider.SnapAlways
            onMoved: {
                panel.gpuDirty = true;
                gpuApply.restart();
                gpuDirtyTimer.restart();
            }
            onPressedChanged: {
                if (pressed) {
                    panel.gpuDirty = true;
                } else if (panel.gpuMax > panel.gpuMin) {
                    panel.gpuDirty = true;
                    applet.setGpuClock(value);
                    gpuDirtyTimer.restart();
                }
            }
            Timer {
                id: gpuApply
                interval: 250
                onTriggered: if (!gpuSlider.pressed) applet.setGpuClock(gpuSlider.value)
            }
            Timer {
                id: gpuDirtyTimer
                interval: 2000
                onTriggered: {
                    panel.gpuDirty = false;
                    panel.syncGpu(false);
                }
            }
        }
    }

    // Battery charge limit
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        visible: applet.battery.available === true

        RowLayout {
            Layout.fillWidth: true
            QQC2.Label {
                text: applet.t("Limit ładowania", "Charge limit")
                Layout.fillWidth: true
            }
            QQC2.Label {
                text: applet.battery.limit > 0 ? applet.battery.limit + "%" : applet.t("wyłączony", "off")
                font.bold: true
            }
            QQC2.Switch {
                id: chargeSwitch
                property bool syncing: false
                onToggled: if (!syncing) applet.run(checked ? "set-charge-limit 80" : "set-charge-limit off")
                Connections {
                    target: applet
                    function onStateChanged() {
                        chargeSwitch.syncing = true;
                        chargeSwitch.checked = applet.battery.limit > 0;
                        chargeSwitch.syncing = false;
                    }
                }
            }
        }

        QQC2.Slider {
            id: chargeSlider
            Layout.fillWidth: true
            enabled: applet.battery.limit > 0
            from: applet.battery.min || 10
            to: 100
            stepSize: 5
            snapMode: QQC2.Slider.SnapAlways
            onPressedChanged: if (!pressed) applet.setChargeLimit(value)
            Connections {
                target: applet
                function onStateChanged() {
                    if (!chargeSlider.pressed)
                        chargeSlider.value = applet.battery.limit > 0 ? applet.battery.limit : 80;
                }
            }
        }
    }

    QQC2.Label {
        Layout.fillWidth: true
        visible: text.length > 0
        text: applet.statusText
        color: Kirigami.Theme.negativeTextColor
        wrapMode: Text.WordWrap
        font.pointSize: Kirigami.Theme.smallFont.pointSize
    }
}

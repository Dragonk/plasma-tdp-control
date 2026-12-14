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
    property string lastSeenProfile: ""
    property string lastJson: ""

    readonly property var profiles: state.profiles || []
    readonly property string profile: state.profile || ""
    readonly property var tdp: state.tdp || ({})
    readonly property var gpu: state.gpu || ({})
    readonly property var battery: state.battery || ({})

    toolTipMainText: "TDP Control"
    toolTipSubText: {
        var parts = [];
        if (root.profile)
            parts.push(root.profileName(root.profile));
        if (root.tdp.available === true)
            parts.push(root.tdp.enabled === true ? root.tdp.value + " W" : "auto TDP");
        return parts.join(" · ");
    }

    function t(pl, en) {
        return Qt.locale().name.indexOf("pl") === 0 ? pl : en;
    }

    function profileName(id) {
        if (!id)
            return "";
        var pl = {"low-power": "Oszczędny", "power-saver": "Oszczędny", "balanced": "Zbalansowany", "performance": "Wydajny"};
        var en = {"low-power": "Power Saver", "power-saver": "Power Saver", "balanced": "Balanced", "performance": "Performance"};
        var fallback = id.split(/[-_]/).map(function (w) { return w.charAt(0).toUpperCase() + w.slice(1); }).join(" ");
        return t(pl[id] || fallback, en[id] || fallback);
    }

    function profileIcon(id) {
        if (id === "performance")
            return "battery-060-profile-performance";
        if (id === "balanced")
            return "battery-060-profile-balanced";
        return "battery-060-profile-powersave";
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
        if (j.profile && j.profile !== root.lastSeenProfile) {
            var first = root.lastSeenProfile === "";
            root.lastSeenProfile = j.profile;
            if (!first)
                resync.restart();
        }
    }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: function (sourceName, data) {
            // Write commands do not answer with JSON; the follow-up refresh
            // fetches the new state instead.
            if (!/\sjson$/.test(sourceName)) {
                exec.disconnectSource(sourceName);
                return;
            }
            var out = (data["stdout"] || "").trim();
            var code = data["exit code"];
            if (out === root.lastJson && root.available) {
                root.busy = false;
                exec.disconnectSource(sourceName);
                return;
            }
            try {
                var j = JSON.parse(out);
                root.lastJson = out;
                root.applyState(j);
            } catch (e) {
                root.busy = false;
                root.available = false;
                var err = (data["stderr"] || "").trim().split("\n").pop();
                root.statusText = t("Błąd backendu", "Backend error") +
                    (err ? ": " + err : (code !== undefined ? " (" + code + ")" : ""));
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
        root.run("set-profile " + id);
        resync.restart();
    }

    function syncNow() {
        root.run("sync");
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
        interval: controlPopup.visible ? 3000 : 10000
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

    // Keep Steam's stored profile and the PPD/steamos-manager state aligned
    Timer {
        id: syncTimer
        interval: 30000
        repeat: true
        running: true
        triggeredOnStart: false
        onTriggered: root.syncNow()
    }

    // After a profile change, sync once the write has settled
    Timer {
        id: resync
        interval: 2000
        repeat: false
        onTriggered: root.syncNow()
    }

    compactRepresentation: MouseArea {
        id: compact
        Layout.minimumWidth: Kirigami.Units.iconSizes.smallMedium
        Layout.minimumHeight: Kirigami.Units.iconSizes.smallMedium
        hoverEnabled: true
        onClicked: controlPopup.visible = !controlPopup.visible

        Kirigami.Icon {
            anchors.fill: parent
            source: root.profile ? root.profileIcon(root.profile) : "speedometer"
            active: compact.containsMouse
        }
    }

    fullRepresentation: TdpPanel {
        applet: root
    }

    PlasmaCore.AppletPopup {
        id: controlPopup
        visible: false
        appletInterface: root
        hideOnWindowDeactivate: true

        mainItem: QQC2.ScrollView {
            id: controlScroll
            width: Kirigami.Units.gridUnit * 21
            height: Kirigami.Units.gridUnit * 30
            contentWidth: availableWidth
            contentHeight: panelItem.implicitHeight

            TdpPanel {
                id: panelItem
                applet: root
                width: controlScroll.availableWidth
            }
        }
    }

    // Right-click tray menu entries
    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: root.t("Odśwież", "Refresh")
            icon.name: "view-refresh"
            onTriggered: root.refresh()
        },
        PlasmaCore.Action {
            text: root.t("Tryb zasilania", "Power mode")
            enabled: false
        },
        PlasmaCore.Action {
            text: root.profileName("performance")
            checkable: true
            checked: root.profile === "performance"
            onTriggered: root.setProfile("performance")
        },
        PlasmaCore.Action {
            text: root.profileName("balanced")
            checkable: true
            checked: root.profile === "balanced"
            onTriggered: root.setProfile("balanced")
        },
        PlasmaCore.Action {
            text: root.profileName("low-power")
            checkable: true
            checked: root.profile === "low-power" || root.profile === "power-saver"
            onTriggered: root.setProfile(root.profiles.indexOf("low-power") !== -1 ? "low-power" : "power-saver")
        }
    ]
}

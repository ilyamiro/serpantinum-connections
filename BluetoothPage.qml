import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import qs.sdk

Page {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool on: adapter !== null && adapter.enabled
    readonly property var devices: on ? adapter.devices.values : []
    readonly property var known: order(devices.filter(device => device.paired || device.connected))
    readonly property var others: order(devices.filter(device => {
        if (device.paired || device.connected) return false;
        if (!showUnnamed && device.deviceName === "") return false;
        if (on && adapter.discovering && seenMacs.length > 0) {
            return seenMacs.indexOf(String(device.address || "").toLowerCase()) >= 0;
        }
        return true;
    }))
    readonly property bool hasConnected: known.some(device => device.connected)
    property bool showUnnamed: false
    property var audioInfo: ({})
    property var seenMacs: []
    property var audioJob: null
    property var seenJob: null
    property string pairing: ""

    title: "Bluetooth"

    function refreshAudio() {
        if (!plugin || !on || !hasConnected || audioJob) return;
        let buffer = "";
        const current = plugin.run(["bash", plugin.path + "/bt_audio.sh"], {
            "onLine": line => { buffer += line; },
            "onExit": () => {
                if (root.audioJob !== current) return;
                root.audioJob = null;
                try {
                    const parsed = JSON.parse(buffer.trim() || "{}");
                    if (parsed && typeof parsed === "object") root.audioInfo = parsed;
                } catch (e) {}
            }
        });
        audioJob = current;
    }

    function refreshSeen() {
        if (!plugin || !on || !adapter.discovering || seenJob) return;
        let buffer = "";
        const current = plugin.run(["bash", plugin.path + "/bt_seen.sh"], {
            "onLine": line => { buffer += line; },
            "onExit": () => {
                if (root.seenJob !== current) return;
                root.seenJob = null;
                try {
                    const parsed = JSON.parse(buffer.trim() || "[]");
                    if (Array.isArray(parsed)) root.seenMacs = parsed;
                } catch (e) {}
            }
        });
        seenJob = current;
    }

    function audioLabel(address) {
        const entry = audioInfo[String(address || "").toLowerCase()];
        if (!entry) return "";
        const prof = entry.profile === "a2dp" ? "A2DP" : (entry.profile === "hfp" ? "HFP" : "");
        const codec = entry.codec ? String(entry.codec) : "";
        return [prof, codec].filter(part => part !== "").join(" · ");
    }

    function order(list) {
        return list.sort((a, b) => b.connected - a.connected || a.name.localeCompare(b.name));
    }

    function scan(wanted) {
        if (on && adapter.discovering !== wanted) adapter.discovering = wanted;
    }

    function glyph(icon) {
        const icons = { "headset": "󰋎", "headphones": "󰋋", "audio": "󰓃", "keyboard": "󰌌", "mouse": "󰍽", "gaming": "󰊴", "phone": "󰄜", "computer": "󰌢", "camera": "󰄀", "printer": "󰐪", "watch": "󰢗", "display": "󰍹", "tablet": "󰓶" };
        const found = Object.keys(icons).find(name => String(icon).indexOf(name) >= 0);
        return found ? icons[found] : "󰂯";
    }

    onOnChanged: {
        scan(true);
        if (!on) {
            audioInfo = ({});
            seenMacs = [];
        } else {
            refreshAudio();
            refreshSeen();
        }
    }
    onHasConnectedChanged: {
        if (hasConnected) refreshAudio();
        else audioInfo = ({});
    }
    Component.onCompleted: {
        scan(true);
        refreshAudio();
        refreshSeen();
    }
    Component.onDestruction: {
        scan(false);
        if (audioJob) audioJob.stop();
        if (seenJob) seenJob.stop();
    }

    Timer {
        interval: 3000
        repeat: true
        running: root.on && root.hasConnected
        onTriggered: root.refreshAudio()
    }

    Timer {
        interval: 3000
        repeat: true
        running: root.on && root.adapter.discovering
        onTriggered: root.refreshSeen()
    }

    actions: [
        PluginButton {
            visible: root.on
            icon: root.showUnnamed ? "󰈈" : "󰈉"
            text: root.showUnnamed ? root.plugin.t("hide_unnamed", "Hide unnamed") : root.plugin.t("show_unnamed", "Show unnamed")
            onClicked: root.showUnnamed = !root.showUnnamed
        },
        ScanButton {
            plugin: root.plugin
            visible: root.on
            scanning: root.on && root.adapter.discovering
            onClicked: root.scan(!root.adapter.discovering)
        },
        LiveSwitch {
            visible: root.adapter !== null
            main: root.main
            on: root.on
            onToggled: checked => root.adapter.enabled = checked
        }
    ]

    component Device: ListRow {
        id: row

        required property var modelData
        required property int index
        busy: modelData.pairing || modelData.state === BluetoothDeviceState.Connecting || modelData.state === BluetoothDeviceState.Disconnecting
        readonly property bool paired: modelData.paired

        popup: root.popup
        icon: root.glyph(modelData.icon)
        title: modelData.name
        on: modelData.connected
        order: index
        key: modelData.address
        places: root.places
        text: {
            if (modelData.pairing) return plugin.t("pairing", "Pairing…");
            if (modelData.state === BluetoothDeviceState.Connecting) return plugin.t("connecting", "Connecting…");
            if (!modelData.connected) return paired ? "" : modelData.address;
            return [
                plugin.t("connected", "Connected"),
                root.audioLabel(modelData.address),
                modelData.batteryAvailable ? plugin.t("battery", "Battery {number}%").replace("{number}", Math.round(modelData.battery * 100)) : ""
            ].filter(part => part !== "").join(" · ");
        }
        onClicked: {
            if (modelData.pairing) modelData.cancelPair();
            else if (busy) return;
            else if (modelData.connected) modelData.disconnect();
            else if (paired) modelData.connect();
            else {
                root.pairing = modelData.address;
                modelData.pair();
            }
        }
        onPairedChanged: {
            if (!paired || root.pairing !== modelData.address) return;
            root.pairing = "";
            modelData.trusted = true;
            if (!modelData.connected) modelData.connect();
        }

        PluginButton {
            text: row.modelData.pairing ? row.plugin.t("cancel", "Cancel") : (row.modelData.connected ? row.plugin.t("disconnect", "Disconnect") : (row.paired ? row.plugin.t("connect", "Connect") : row.plugin.t("pair", "Pair")))
            accentColor: row.level
            opacity: row.busy && !row.modelData.pairing ? 0.5 : 1
            onClicked: row.clicked()
        }

        PluginButton {
            visible: row.paired
            icon: "󰆴"
            iconFontSize: root.popup.s(15)
            horizontalPadding: 0
            Layout.preferredWidth: implicitHeight
            textColor: row.plugin.theme.red
            accentColor: row.level
            onClicked: row.modelData.forget()
        }
    }

    Notice {
        Layout.fillWidth: true
        plugin: root.plugin
        visible: root.known.length === 0 && root.others.length === 0
        busy: root.on && root.adapter.discovering
        icon: "󰂲"
        title: root.adapter === null ? plugin.t("no_bluetooth", "No Bluetooth adapter found") : (!root.on ? plugin.t("bluetooth_off", "Bluetooth is off") : (busy ? plugin.t("searching_devices", "Looking for devices") : plugin.t("no_devices", "No devices found")))
    }

    Repeater {
        model: ScriptModel { values: root.known }

        Device {}
    }

    Caption {
        popup: root.popup
        visible: root.others.length > 0
        text: root.plugin.t("available", "Available")
    }

    Repeater {
        model: ScriptModel { values: root.others }

        Device {}
    }
}

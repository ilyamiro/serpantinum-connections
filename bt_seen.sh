#!/usr/bin/env bash
# Print lowercase MAC addresses currently seen by BlueZ (devices with RSSI during discovery).
# Works across multiple adapters (hci0, hci1, ...).
command -v busctl >/dev/null 2>&1 || { echo "[]"; exit 0; }
busctl --json=short call org.bluez / org.freedesktop.DBus.ObjectManager GetManagedObjects 2>/dev/null | awk '
BEGIN { RS = "\"/org/bluez/hci[0-9]+/dev_" ; printf "[" }
NR > 1 && /"RSSI"/ { m = tolower(substr($0, 1, 17)); gsub(/_/, ":", m); printf "%s\"%s\"", (n++ ? "," : ""), m }
END { print "]" }'

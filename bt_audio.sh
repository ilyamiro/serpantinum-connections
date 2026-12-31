#!/usr/bin/env bash
# Print Bluetooth audio profile and codec map from PipeWire/PulseAudio:
# {"aa:bb:cc:dd:ee:ff":{"profile":"a2dp","codec":"SBC"}}
command -v pactl >/dev/null 2>&1 || { echo "{}"; exit 0; }
LC_ALL=C pactl list cards 2>/dev/null | awk '
/^Card #/ { mac = ""; delete desc; inprof = 0; next }
/^[ \t]*Name: bluez_card\./ {
    mac = $2; sub(/^bluez_card\./, "", mac); gsub(/_/, ":", mac); mac = tolower(mac)
    delete desc; inprof = 0; next
}
/^[ \t]*Profiles:/ { inprof = (mac != ""); next }
inprof && /^[ \t]+[^ \t]+: / && !/Active Profile:/ {
    k = $1; sub(/:$/, "", k); d = $0; sub(/^[ \t]+[^ \t]+: /, "", d); desc[k] = d; next
}
/^[ \t]*Active Profile: / && mac != "" {
    p = $3; inprof = 0
    kind = (p ~ /^a2dp/) ? "a2dp" : (p ~ /headset|hfp|hsp/) ? "hfp" : (p == "off") ? "off" : "other"
    codec = ""
    if (match(desc[p], /codec [^)]*/)) codec = substr(desc[p], RSTART + 6, RLENGTH - 6)
    out = out (out == "" ? "" : ",") "\"" mac "\":{\"profile\":\"" kind "\",\"codec\":\"" codec "\"}"
    mac = ""
}
END { print "{" out "}" }
'

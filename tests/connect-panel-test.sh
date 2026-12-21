#!/usr/bin/env bash
# Checks connect-panel (the Wi-Fi and Bluetooth panel) and the places that
# open it. Run from anywhere:  bash tests/connect-panel-test.sh
#
# 1. The plain helpers inside the script (signal fan, Wi-Fi channels,
#    security names, wrong-password detection, earbud card from budslink's
#    data), run with Python but without GTK or any real service.
# 2. Super+B, Super+Shift+W and the bar's Bluetooth and Wi-Fi modules open
#    it, and the theme writes every colour name it reads.
# Passing here does NOT prove the panel works on the live desktop: that
# needs NetworkManager, BlueZ and gtk4-layer-shell for real.

set -uo pipefail

repo=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
panel="$repo/home/bin/.local/bin/connect-panel"
waybar="$repo/home/waybar/.config/waybar"

passes=0
failures=0
check() {
    local message=$1
    shift
    if "$@"; then passes=$((passes + 1)); else failures=$((failures + 1)); echo "FAIL: $message"; fi
}
not() { ! "$@"; }

check "script is executable" test -x "$panel"
check "script compiles" python3 -c "import ast,sys; ast.parse(open(sys.argv[1]).read())" "$panel"

# -- 1. helpers ------------------------------------------------------------
out=$(python3 - "$panel" <<'EOF' 2>&1
import importlib.machinery, importlib.util, json, sys
loader = importlib.machinery.SourceFileLoader("panel", sys.argv[1])
spec = importlib.util.spec_from_loader("panel", loader)
p = importlib.util.module_from_spec(spec)
loader.exec_module(p)          # main() only runs when started as a program

def ok(name, cond):
    print(("ok " if cond else "FAIL ") + name)

ok("fan: strong = 4 parts", p.signal_level(90) == 4)
ok("fan: weak = 1 part", p.signal_level(10) == 1)
ok("fan: middle", p.signal_level(50) == 3 and p.signal_level(30) == 2)
ok("channel 2.4 GHz", p.channel(2437) == ("2.4 GHz", 6))
ok("channel 5 GHz", p.channel(5220) == ("5 GHz", 44))
ok("channel 6 GHz", p.channel(5975) == ("6 GHz", 5))
ok("channel unknown", p.channel(900) == ("", 0))
ok("security open", p.security_name(False, 0, 0) == "")
ok("security WPA2", p.security_name(True, 0, 0x100) == "WPA2")
ok("security WPA3", p.security_name(True, 0, 0x400) == "WPA3")
ok("security WPA2/3 mixed shows WPA3", p.security_name(True, 0, 0x500) == "WPA3")
ok("security enterprise", p.security_name(True, 0x200, 0x200) == "Enterprise")
ok("security WEP", p.security_name(True, 0, 0) == "WEP")
aps = [{"ssid": "Home", "strength": 40}, {"ssid": "Home", "strength": 80},
       {"ssid": "", "strength": 99}, {"ssid": "cafe", "strength": 60}]
best = p.strongest_per_name(aps)
ok("one entry per name, strongest first, nameless dropped",
   [(a["ssid"], a["strength"]) for a in best] == [("Home", 80), ("cafe", 60)])
ok("wrong password from no secrets", p.failure_text(7, True) == "Wrong password")
ok("wrong password from handshake", p.failure_text(8, True) == "Wrong password")
ok("open network never 'wrong password'", p.failure_text(7, False) != "Wrong password")
ok("not found", p.failure_text(53, True) == "Network not found")
ok("bluez: out of reach", p.bluez_error_text("org.bluez.Error.Failed", "br-connection-page-timeout").startswith("Not reachable"))
ok("bluez: pairing failed", p.bluez_error_text("org.bluez.Error.AuthenticationFailed", "") == "Pairing failed")
ok("bluez: already connected is no error", p.bluez_error_text("org.bluez.Error.AlreadyConnected", "") == "")
ok("icon headphones", p.device_icon("audio-headset") == p.ICON["headphones"])
ok("icon mouse", p.device_icon("input-mouse") == p.ICON["mouse"])
ok("icon unknown", p.device_icon(None) == p.ICON["device"])
ok("kind phone", p.device_kind("phone") == "Phone")
ok("budslink path to BlueZ path",
   p.budslink_bluez_path("/io/github/maniacx/BudsLink/Devices/hci0/dev_AA_BB") == "/org/bluez/hci0/dev_AA_BB")

config = {"battery1Icon": "bbm-earbuds-left", "battery2Icon": "bbm-earbuds-right",
          "battery3Icon": "bbm-case", "toggle1Button1Name": "Off", "toggle1Button2Name": "Ambient",
          "optionsBox1": ["slider", "check-button"], "box1SliderTitle": "Ambient Level",
          "box1CheckButton": ["Focus on Voice"]}
state = {"battery1Level": 80, "battery2Level": 75, "battery3Level": 50,
         "battery1Status": "discharging", "battery2Status": "discharging",
         "battery3Status": "not-reported", "toggle1State": 2, "toggle1Visible": True,
         "optionsBoxVisible": 1, "box1SliderValue": 70, "box1CheckButton1State": 1}
card = p.parse_buds(json.dumps(config), json.dumps(state))
ok("buds: every battery keeps its tile, unreported case has no level",
   [(b["short"], b["level"]) for b in card["batteries"]] == [("L", 80), ("R", 75), ("Case", None)])
ok("buds: modes from budslink", card["modes"] == ["Off", "Ambient"] and card["mode"] == 2)
ok("buds: level slider", card["slider"] == {"key": "box1SliderValue", "title": "Ambient Level", "value": 70})
ok("buds: Focus on Voice", card["checks"] == [{"key": "box1CheckButton1State", "title": "Focus on Voice", "on": True}])
state.update(battery3Status="charging", optionsBoxVisible=0)
card = p.parse_buds(json.dumps(config), json.dumps(state))
ok("buds: case level while it reports", [b["level"] for b in card["batteries"]] == [80, 75, 50])
state.update(battery1Level=0, battery1Status="charging")
card = p.parse_buds(json.dumps(config), json.dumps(state))
ok("buds: an earbud reading 0 (in the case) shows no level", card["batteries"][0]["level"] is None)
ok("buds: no slider while ambient is off", card["slider"] is None and card["checks"] == [])
ok("buds: broken data is ignored", p.parse_buds("{", "{}") is None)
ok("wired: connected", p.wired_status(100, True) == "Connected")
ok("wired: connecting", p.wired_status(70, True) == "Connecting…")
ok("wired: no cable", p.wired_status(20, False) == "Cable unplugged")
ok("wired: cable but off", p.wired_status(30, True) == "Not connected")
ok("wired: failed", p.wired_status(120, True) == "Couldn't connect")
ok("level snaps to steps of 5", [p.snap5(v) for v in (0, 2, 3, 47, 52.4, 99, 120, -4)] == [0, 0, 5, 45, 50, 100, 100, 0])
ok("page: bluetooth", p.page_from_args(["bluetooth"]) == "bluetooth" and p.page_from_args(["--demo", "bt"]) == "bluetooth")
ok("page: Wi-Fi is the default", p.page_from_args([]) == "wifi" and p.page_from_args(["wifi", "--demo"]) == "wifi")
EOF
)
while IFS= read -r line; do
    case $line in
        "ok "*) passes=$((passes + 1)) ;;
        *) failures=$((failures + 1)); echo "FAIL: ${line#FAIL }" ;;
    esac
done <<<"$out"

check "a click outside closes it (backdrop layer)" grep -q 'click.connect("pressed", lambda \*_: self.hide())' "$panel"
check "mouse leaving does not close it" not grep -q 'notify::is-active' "$panel"

check "takes the keyboard while open (Esc works)" grep -q 'KeyboardMode.EXCLUSIVE)' "$panel"
check "later opens skip GTK (socket fast path)" grep -q 'if send_to_running(page_from_args(sys.argv\[1:\]), demo):' "$panel"

# -- 2. what opens it, and its colours ---------------------------------------
keys="$repo/home/mango/.config/mango/binds.conf"
check "Super+B opens the Bluetooth panel" grep -qx 'bind=SUPER,b,spawn,/home/punhing/.local/bin/connect-panel bluetooth' "$keys"
check "Super+Shift+W opens the Wi-Fi panel" grep -qx 'bind=SUPER+SHIFT,w,spawn,/home/punhing/.local/bin/connect-panel wifi' "$keys"
check "only one Super+B" test "$(grep -c '^bind=SUPER,b,' "$keys")" = 1
check "only one Super+Shift+W" test "$(grep -c '^bind=SUPER+SHIFT,w,' "$keys")" = 1
check "bar Bluetooth and Wi-Fi clicks open it" python3 - "$waybar/config.jsonc" <<'PY'
import json, re, sys
text = re.sub(r"^\s*//.*$", "", open(sys.argv[1]).read(), flags=re.M)
m = json.loads(text)
assert m["bluetooth"]["on-click"].endswith("/connect-panel bluetooth")
assert m["network"]["on-click"].endswith("/connect-panel wifi")
assert "network" in m["modules-right"] and "custom/network-menu" not in m["modules-right"]
PY
check "Wi-Fi module styled like the others" grep -qx '#network,' "$waybar/style.css"
check "Wi-Fi accent while connected" grep -qx '#network.wifi,' "$waybar/style.css"

env_conf="$repo/home/mango/.config/mango/environment.conf"
check "session points the panel at Waybar's colours" \
    grep -qx 'env=CONNECT_PANEL_COLOURS,/home/punhing/.config/waybar/colors.css' "$env_conf"
template="$repo/home/theme-switcher/.config/theme-switcher/templates/.config/waybar/colors.css"
for name in surface surface_container surface_container_high hover on_surface \
            on_surface_variant outline_variant primary on_primary error; do
    check "theme writes @$name for the panel" grep -q "^@define-color $name {{colors\." "$template"
done
for palette in "$repo"/home/theme-switcher/.config/theme-switcher/palettes/*.colors; do
    for key in surface surface_container surface_container_high surface_container_highest \
               on_surface on_surface_variant outline_variant primary on_primary error; do
        check "$(basename "$palette") has $key" grep -q "^$key = #" "$palette"
    done
done
for pkg in python-gobject gtk4 gtk4-layer-shell networkmanager bluez bluez-utils otf-firamono-nerd; do
    check "$pkg in the package list" grep -qx "$pkg" "$repo/packages/pacman.txt"
done

echo "connect-panel: $passes passed, $failures failed"
((failures == 0))

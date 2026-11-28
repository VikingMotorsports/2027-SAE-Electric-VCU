#!/bin/bash
# =============================================================================
# start_dashboard.sh — start everything the car's Pi needs for a run:
#   1. Turns on the VCUWIFI hotspot (creates it the first time) so the pit
#      computer can connect to the Pi at 10.42.0.1
#   2. Makes sure the CAN interface is up
#   3. Opens the driver display on the Pi's screen. It reads CAN and
#      publishes pedal data over MQTT to the pit display.
#
# Usage (on the Pi, from anywhere — over SSH or a desktop terminal):
#   ./start_dashboard.sh                         # normal: hotspot + can0
#   CAN_CHANNEL=vcan0 ./start_dashboard.sh       # bench test with virtual CAN
#   HOTSPOT=0 ./start_dashboard.sh               # skip the hotspot (stay on current Wi-Fi)
#
# Needs root for the hotspot and CAN setup. If you're not root it re-runs
# itself with sudo. The dashboard window itself runs as DASH_USER.
# At boot it's started by vms-dashboard.service (see README.md).
# =============================================================================
set -u

# ── Settings ─────────────────────────────────────────────────────────────────
HOTSPOT_NAME="VCUWIFI"              # NetworkManager connection name
HOTSPOT_SSID="VCUWIFI"              # Wi-Fi network name the pit computer joins
HOTSPOT_PASSWORD="vikingmotorsports" # Wi-Fi password (8+ characters)
WIFI_IFACE="wlan0"
DASH_USER="vms"                     # desktop user the dashboard window runs as
CAN_BITRATE=500000
CAN_CHANNEL="${CAN_CHANNEL:-can0}"
HOTSPOT="${HOTSPOT:-1}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_PATH="$SCRIPT_DIR/$(basename "${BASH_SOURCE[0]}")"

# ── Re-run as root if needed (keeps our settings across sudo) ────────────────
if [ "$EUID" -ne 0 ]; then
    exec sudo CAN_CHANNEL="$CAN_CHANNEL" HOTSPOT="$HOTSPOT" "$SCRIPT_PATH" "$@"
fi

# ── 1. Hotspot ───────────────────────────────────────────────────────────────
if [ "$HOTSPOT" = "1" ]; then
    if ! nmcli -t -f NAME connection show | grep -qx "$HOTSPOT_NAME"; then
        echo "[start_dashboard] Creating hotspot '$HOTSPOT_SSID' (first run)..."
        nmcli device wifi hotspot ifname "$WIFI_IFACE" con-name "$HOTSPOT_NAME" \
            ssid "$HOTSPOT_SSID" password "$HOTSPOT_PASSWORD"
        # Only come up when this script asks, so the Pi still joins normal
        # Wi-Fi when the dashboard isn't running.
        nmcli connection modify "$HOTSPOT_NAME" connection.autoconnect no
    fi

    echo "[start_dashboard] Starting hotspot '$HOTSPOT_SSID'..."
    for attempt in 1 2 3; do
        nmcli connection up "$HOTSPOT_NAME" && break
        echo "[start_dashboard] Hotspot attempt $attempt failed, retrying..."
        sleep 3
    done
    sleep 3   # let the hotspot settle before the pit computer tries to connect
else
    echo "[start_dashboard] HOTSPOT=0, leaving Wi-Fi as it is"
fi

# ── 2. CAN interface ─────────────────────────────────────────────────────────
# Wait for the adapter to appear (it can show up a few seconds after boot).
for i in $(seq 1 15); do
    ip link show "$CAN_CHANNEL" >/dev/null 2>&1 && break
    [ "$i" = 1 ] && echo "[start_dashboard] Waiting for $CAN_CHANNEL..."
    sleep 1
done
if ! ip link show "$CAN_CHANNEL" >/dev/null 2>&1; then
    echo "[start_dashboard] ERROR: $CAN_CHANNEL not found. Is the Vulcan adapter plugged in?"
    echo "                  See ../CAN_Interface/README.md. To test without hardware, use CAN_CHANNEL=vcan0."
    exit 1
fi
# If nothing configured it yet (e.g. 80-can.network not installed), bring it up here.
if ! ip link show "$CAN_CHANNEL" | grep -q "state UP\|state UNKNOWN"; then
    echo "[start_dashboard] Bringing up $CAN_CHANNEL"
    case "$CAN_CHANNEL" in
        vcan*) ip link set "$CAN_CHANNEL" up ;;
        *)     ip link set "$CAN_CHANNEL" up type can bitrate "$CAN_BITRATE" ;;
    esac
fi

# ── 3. Driver display ────────────────────────────────────────────────────────
DASH_UID="$(id -u "$DASH_USER")"
RUNTIME_DIR="/run/user/$DASH_UID"

# At boot, wait for the desktop to be ready before opening the window.
for i in $(seq 1 60); do
    [ -S "$RUNTIME_DIR/wayland-0" ] && break
    [ "$i" = 1 ] && echo "[start_dashboard] Waiting for the desktop to start..."
    sleep 1
done

echo "[start_dashboard] Starting driver display on $CAN_CHANNEL"
cd "$SCRIPT_DIR"
exec runuser -u "$DASH_USER" -- env \
    XDG_RUNTIME_DIR="$RUNTIME_DIR" \
    DISPLAY=:0 \
    QT_QPA_PLATFORM=xcb \
    CAN_CHANNEL="$CAN_CHANNEL" \
    PYTHONUNBUFFERED=1 \
    "$SCRIPT_DIR/venv/bin/python" "$SCRIPT_DIR/driver_display.py"

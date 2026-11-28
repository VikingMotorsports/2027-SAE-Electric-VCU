# Raspberry Pi (VMS Pi)

Everything in this folder runs on the car's Raspberry Pi.

| Folder            | Contents                                                                    |
| ----------------- | --------------------------------------------------------------------------- |
| `Driver_Display/` | Driver dashboard (PyQt / pygame). Reads CAN, publishes to MQTT. `pystart.sh` launches it |
| `CAN_Interface/`  | Vulcan CAN adapter firmware, a sample CAN receiver, and systemd config for `can0` |
| `MQTT_Test/`      | Test publisher that sends fake pedal data over MQTT                         |

The pit display (runs on the pit computer, **not** the Pi) lives in [`../Pit_Display`](../Pit_Display).

---

## Standard Operating Procedure

Every Pi used on this project is set up with the same settings:

| Setting  | Value   |
| -------- | ------- |
| Hostname | `vmspi` |
| Username | `vms`   |
| Password | `vms`   |

Connect with:

```
ssh vms@vmspi
```

Password: `vms`. If `vmspi` doesn't resolve, try `vmspi.local`, or use the IP address (see [Finding the Pi](#finding-the-pi)).

---

## Setting Up a New SD Card with USB Gadget Mode

In USB gadget mode the Pi shows up as a USB network adapter. **One USB-C cable** between your computer and the Pi powers it and gives you SSH/VNC access. You don't need Wi-Fi, a monitor, or a keyboard.

Official guide (read this first): **[USB gadget mode in Raspberry Pi OS: SSH over USB](https://www.raspberrypi.com/news/usb-gadget-mode-in-raspberry-pi-os-ssh-over-usb/)**

### Requirements

- **Raspberry Pi 4, 5, 500, or Zero 2 W.** On the Pi 4/5, use the **USB-C port on the board**.
- **Raspberry Pi OS Trixie**, image dated **20 Oct 2025 or newer** (includes the `rpi-usb-gadget` package)
- **[Raspberry Pi Imager](https://www.raspberrypi.com/software/) 2.0 or newer**
- **Windows only:** a one-time driver install, `rpi-usb-gadget-driver-setup.exe`, from the [rpi-usb-gadget releases page](https://github.com/raspberrypi/rpi-usb-gadget/releases)

### Writing the SD Card

1. Open Raspberry Pi Imager and choose your Pi model and a **Raspberry Pi OS (Trixie)** image.
   - If the *Enable USB Gadget Mode* option in step 3 doesn't appear, follow the manifest steps in the official guide linked above.
2. In **Customisation**, set:
   - Hostname: `vmspi`
   - Username: `vms`
   - Password: `vms`
   - Enable SSH (password authentication)
3. In **Interfaces & Features**, turn on **Enable USB Gadget Mode**.
4. Write the card, put it in the Pi, and connect the Pi's **USB-C port** to your computer.
5. Wait for first boot. It takes a few minutes and may reboot once. The Pi appears as a new network adapter on your computer, e.g. *"Raspberry Pi USB Remote NDIS Network Device"* on Windows.
6. Connect: `ssh vms@vmspi`

### Enabling Gadget Mode on an Existing Install

Run these on the Pi (it must be Trixie; check with `cat /etc/os-release`):

```bash
sudo apt update
sudo apt install rpi-usb-gadget
sudo rpi-usb-gadget on
sudo reboot
```

### Power Notes

- Some laptop USB ports can't supply enough power for a Pi 4/5, especially with a display or a CAN adapter attached. Random reboots or the connection dropping usually mean a power problem.
- Plug straight into the computer. Avoid hubs and docks.
- While gadget mode is on, the USB-C port works only for networking and power, not for USB devices.

---

## Getting the Pi Online

You have two options. Pick whichever fits.

### Option A: Share Your Computer's Internet Over USB-C

The Pi gets internet through your computer, which is useful for `apt` and `git pull`.

**Windows:**
1. Plug in the Pi and wait for its network adapter to appear.
2. Press `Win+R` and run `ncpa.cpl`.
3. Right-click your internet adapter (e.g. **Wi-Fi**), then **Properties → Sharing**.
4. Check **"Allow other network users to connect through this computer's Internet connection"**, and in the dropdown pick the Pi's adapter.
5. Give the Pi up to about 60 seconds to get an address.

If it doesn't work, turn sharing off on **all** adapters, plug in the Pi, then turn it back on. Windows can bind sharing to the wrong adapter if the Pi was unplugged when you enabled it.

**macOS:** System Settings → General → Sharing → Internet Sharing. Share from Wi-Fi to the *Raspberry Pi USB Gadget* interface.

### Option B: Use SSH/VNC Over USB to Set Up Wi-Fi on the Pi

Without internet sharing, the Pi uses a fixed address on the USB link: **`10.12.194.1`**. Connect over SSH (or VNC), then join a Wi-Fi network from the Pi:

```bash
# Interactive menu
sudo nmtui

# Or one line
sudo nmcli dev wifi connect "<SSID>" password "<password>"

# List saved connections (the driver display start script brings up "VCUWIFI")
nmcli con show
```

---

## VNC (Remote Desktop)

1. On the Pi, enable VNC: `sudo raspi-config` → **Interface Options** → **VNC** → Enable.
2. On your computer, open a VNC viewer (e.g. RealVNC Viewer or TigerVNC) and connect to `vmspi` (or `vmspi.local` or `10.12.194.1`).
3. Log in as `vms` / `vms`.

From the desktop you can also set up Wi-Fi with the network icon in the taskbar.

---

## Software Setup (MQTT Broker and Driver Display)

The Pi runs the **MQTT broker** (Mosquitto). The driver display publishes pedal data to it, and the pit display software on the pit computer subscribes to it. Do this once on every new SD card. All commands run on the Pi. The Pi needs internet (see [Getting the Pi Online](#getting-the-pi-online)).

### 1. Clone the Repo

```bash
cd ~/Desktop
git clone https://github.com/VikingMotorsports/2027-SAE-Electric-VCU.git
cd 2027-SAE-Electric-VCU
git checkout <branch>        # e.g. P1
```

### 2. Install the MQTT Broker and System Packages

```bash
sudo apt update
sudo apt install -y mosquitto mosquitto-clients python3-venv python3-pyqt6
```

PyQt6 comes from apt rather than pip because pip builds it very slowly on a Pi.

### 3. Let Other Machines Connect to the Broker

By default, Mosquitto 2.x **only accepts connections from the Pi itself**, so the pit display can't connect until you add this config:

```bash
sudo tee /etc/mosquitto/conf.d/vms.conf > /dev/null <<'EOF'
# VMS telemetry: accept MQTT from any machine on the network (pit display)
listener 1883 0.0.0.0
allow_anonymous true
EOF
sudo systemctl enable --now mosquitto
sudo systemctl restart mosquitto
```

Check it: `ss -ltn | grep 1883` should show `0.0.0.0:1883`.

> Anonymous access is fine on the car's private hotspot. Don't do this on a public network.

### 4. Create the Python Environment

`pystart.sh` expects a venv named `venv` inside `Driver_Display/` (git ignores it):

```bash
cd ~/Desktop/2027-SAE-Electric-VCU/Raspberry_Pi/Driver_Display
python3 -m venv --system-site-packages venv     # --system-site-packages picks up apt's PyQt6
venv/bin/pip install "paho-mqtt<2" python-can
```

> **Keep paho-mqtt below 2.0.** The code uses the 1.x `mqtt.Client(client_id=...)` style, which fails on 2.x.

### 5. Test MQTT

On the Pi, run the test publisher (sends a fake pedal value counting 0–19, four times a second):

```bash
cd ~/Desktop/2027-SAE-Electric-VCU/Raspberry_Pi
Driver_Display/venv/bin/python MQTT_Test/mqtt_ota_output.py
```

In a second SSH session, watch the messages arrive:

```bash
mosquitto_sub -h localhost -t pedal -v
# pedal {"timestamp": 1795900444.18, "pedal_position": 1}
```

### 6. Connect the Pit Display

The pit display (`../Pit_Display/Dashboard-V3.py`) runs on the **pit computer**, not the Pi. On the pit computer (Windows, PowerShell), from the `Pit_Display` folder, first-time setup:

```powershell
py -3.12 -m venv venv
venv\Scripts\python -m pip install flask flask-socketio "paho-mqtt<2"
```

> Use `py -3.12` (a normal Python install), **not** a bare `python` that might be KiCad's bundled Python. Run `where python` to check.

Run it, then open **http://localhost:5000**:

```powershell
$env:PI_IP = "10.12.194.1"      # optional, see the table below (default is 10.42.0.1)
venv\Scripts\python Dashboard-V3.py
```

Set the `PI_IP` environment variable to wherever the Pi is reachable:

| How the pit computer is connected            | `PI_IP`                         |
| -------------------------------------------- | ------------------------------- |
| Pi's hotspot (`VCUWIFI`), the race setup     | `10.42.0.1` (default)           |
| USB-C cable (gadget mode)                    | `10.12.194.1`                   |
| Same Wi-Fi network as the Pi                 | the Pi's IP (`hostname -I` on the Pi) |

### MQTT Message Format

Topic `pedal`, JSON payload. The keys must match what `Pit_Display/dashboard.js` reads:

```json
{"timestamp": 1795900444.18, "pedal_position": 37}
```

---

## Finding the Pi

If `vmspi` doesn't resolve:

- Try `vmspi.local`. Windows sometimes needs Bonjour/mDNS installed for `.local` names.
- Over USB without internet sharing, the Pi is always at `10.12.194.1`.
- On Windows, run `arp -a` and look under the Pi's USB adapter for its IP.

---

## Checking Which Version of the Repo Is on the Pi

```bash
cd ~/<path-to-repo>
git log -1 --oneline      # current commit
git branch -vv            # branch, ahead/behind remote
git status                # uncommitted changes on the Pi
```

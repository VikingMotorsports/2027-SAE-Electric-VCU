# Driver Display

The driver's dashboard, running on the car's Pi. It reads pedal data from the CAN bus, shows it on the Pi's screen (PyQt6), and publishes it over MQTT to the [pit display](../../Pit_Display).

```text
CAN bus (can0) → driver_display.py → Pi screen
                                  └→ MQTT (topic "pedal") → mosquitto on the Pi → pit computer
```

| File                    | What it is                                                     |
| ----------------------- | -------------------------------------------------------------- |
| `driver_display.py`     | The dashboard (current version)                                |
| `start_dashboard.sh`    | **Use this to start it.** Turns on the hotspot, checks CAN, and opens the dashboard |
| `vms-dashboard.service` | systemd service that runs `start_dashboard.sh` at boot         |
| `Old/`                  | Earlier dashboard versions (pygame, keyboard-input PyQt), kept for reference |
| `venv/`                 | Python environment (not in git; see [setup](../README.md#software-setup-mqtt-broker-and-driver-display)) |

Before using any of this, finish the one-time setup in [`Raspberry_Pi/README.md`](../README.md#software-setup-mqtt-broker-and-driver-display): Mosquitto, the venv, and the Python packages.

---

## Starting the Dashboard

On the Pi, over SSH or from a terminal on the Pi's desktop:

```bash
~/Desktop/2027-SAE-Electric-VCU/Raspberry_Pi/Driver_Display/start_dashboard.sh
```

The script does the following:

1. **Turns on the `VCUWIFI` hotspot.** The first time, it creates it. The Pi becomes `10.42.0.1` on that network.
2. **Waits for `can0`** (up to 15 s) and brings it up at 500 kbit/s if needed.
3. **Opens the dashboard on the Pi's screen**, even if you started it over SSH.

It needs root for the hotspot and CAN, so it asks for the `sudo` password (`vms`) if you're not root. Stop it with **Ctrl+C**.

### Options

| Command                                   | Use                                                       |
| ----------------------------------------- | --------------------------------------------------------- |
| `./start_dashboard.sh`                    | Normal, at the car: hotspot plus the real CAN bus (`can0`) |
| `CAN_CHANNEL=vcan0 ./start_dashboard.sh`  | Bench test with virtual CAN (see [CAN_Interface](../CAN_Interface/README.md#testing-without-hardware-virtual-can)) |
| `HOTSPOT=0 ./start_dashboard.sh`          | Skip the hotspot and stay on the current Wi-Fi (bench testing over home Wi-Fi/USB) |

### The `VCUWIFI` Hotspot

| Setting  | Value               |
| -------- | ------------------- |
| SSID     | `VCUWIFI`           |
| Password | `vikingmotorsports` |
| Pi's IP  | `10.42.0.1`         |

To change these, edit the settings at the top of `start_dashboard.sh`, then delete the old hotspot so it's recreated: `sudo nmcli connection delete VCUWIFI`.

> **The hotspot takes over the Pi's Wi-Fi.** While it's on, the Pi isn't on any other Wi-Fi network (no internet, and no SSH over home Wi-Fi). Use the USB-C cable (`ssh vms@10.12.194.1`) to get in. To go back to normal Wi-Fi:
> ```bash
> sudo nmcli connection down VCUWIFI
> ```
> NetworkManager then reconnects to the saved Wi-Fi on its own. The hotspot is set to *not* turn on by itself, only when this script runs.

---

## Starting Automatically at Boot (`vms-dashboard.service`)

Once this is installed, powering on the Pi is enough. It boots to the desktop, turns on the hotspot, and opens the dashboard with no laptop needed.

**Install:**

```bash
cd ~/Desktop/2027-SAE-Electric-VCU/Raspberry_Pi/Driver_Display
sudo cp vms-dashboard.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now vms-dashboard
```

> If the repo isn't at `/home/vms/Desktop/2027-SAE-Electric-VCU`, edit the `ExecStart=` path in the copied service file (`sudo nano /etc/systemd/system/vms-dashboard.service`) and run `sudo systemctl daemon-reload`.

**Everyday commands:**

```bash
systemctl status vms-dashboard          # is it running?
journalctl -u vms-dashboard -f          # live log (Ctrl+C to stop watching)
sudo systemctl restart vms-dashboard    # restart after a git pull
sudo systemctl stop vms-dashboard       # stop it for now (hotspot stays on; see above)
```

**Uninstall / stop it starting at boot:**

```bash
sudo systemctl disable --now vms-dashboard
sudo rm /etc/systemd/system/vms-dashboard.service
sudo systemctl daemon-reload
```

**Notes:**
- **CAN adapter:** if `can0` isn't there (adapter unplugged), the script exits and systemd retries every 5 s, so the dashboard opens as soon as the adapter is plugged in. The log shows `can0 not found` while it waits.
- **Desktop login:** the Pi must boot to the desktop with **auto-login** as `vms`. This is the Raspberry Pi OS default, and it's set in `sudo raspi-config` → System Options → Boot / Auto Login. The window opens on that desktop.
- **Wi-Fi at boot:** with the service enabled, the Pi comes up as the hotspot every boot, not on your normal Wi-Fi. For development, either disable the service or connect over USB-C.

---

## MQTT Details

| Setting | Value                                               |
| ------- | --------------------------------------------------- |
| Broker  | `localhost:1883` (Mosquitto runs on this Pi)        |
| Topic   | `pedal`                                             |
| Payload | `{"timestamp": 1795900444.18, "pedal_position": 37}` |

An accelerator message is sent whenever the value changes. Brake is shown on the driver display but isn't sent over MQTT yet.

> Only **one** copy of `driver_display.py` should run at a time. Both copies use the MQTT client ID `publisher_001` and would keep disconnecting each other. If you see `Connected to broker` printed over and over, check with `pgrep -af driver_display`.

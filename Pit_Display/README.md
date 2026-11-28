# Pit Display

Live telemetry dashboard for the pit crew. It runs on the **pit computer**, not the Pi. It subscribes to the MQTT broker on the car's Raspberry Pi and shows the data in a browser.

```text
Pi (mosquitto, topic "pedal") → Dashboard-V3.py (Flask + MQTT) → browser at http://localhost:5000
```

| File / folder               | What it is                                                     |
| --------------------------- | -------------------------------------------------------------- |
| `Dashboard-V3.py`           | Flask server: subscribes to MQTT and pushes data to the browser |
| `templates/index.html`      | Page layout                                                    |
| `static/dashboard.js`       | Charts and live updates in the browser                         |
| `static/style.css`          | Styling                                                        |
| `static/images/`            | Logos (`psu_logo.png`, `VMS_logo.png`). **Not in the repo yet**, so add them here |
| `MQTT_Test/mqtt_receiver_v1.py` | Simple command-line MQTT receiver, for debugging without the web page |

Flask needs `index.html` in `templates/` and the CSS/JS in `static/`. Don't move them back to the top folder.

---

## First-Time Setup (Windows)

From this folder in PowerShell:

```powershell
py -3.12 -m venv venv
venv\Scripts\python -m pip install flask flask-socketio "paho-mqtt<2"
```

> Use `py -3.12` (a normal Python install), not a bare `python`. If KiCad is installed, `python` may be KiCad's bundled Python (check with `where python`), and installing packages there can break KiCad.

## Running It

1. Connect the pit computer to the Pi (see the table below).
2. Start the server:
   ```powershell
   venv\Scripts\python Dashboard-V3.py
   ```
3. Open **http://localhost:5000**.

The console should print `Connected to MQTT broker` and `Subscribed to topic: pedal`, then a `Data received: ...` line for each message. If the Pi isn't reachable, the page still loads but shows no live data.

### Which Pi Address to Use

The script connects to `10.42.0.1` by default. To use a different address, set `PI_IP` before running:

| How the pit computer is connected                     | Command before running                |
| ----------------------------------------------------- | ------------------------------------- |
| Joined the Pi's **`VCUWIFI`** hotspot (race setup)     | nothing, the default is `10.42.0.1`   |
| **USB-C** cable to the Pi (gadget mode)                | `$env:PI_IP = "10.12.194.1"`          |
| Same normal Wi-Fi network as the Pi                    | `$env:PI_IP = "<Pi's IP>"` (`hostname -I` on the Pi) |

`$env:PI_IP` only lasts for that PowerShell window. Clear it with `Remove-Item Env:PI_IP`.

The hotspot password and other hotspot details are in [`Raspberry_Pi/Driver_Display/README.md`](../Raspberry_Pi/Driver_Display/README.md#the-vcuwifi-hotspot).

## Testing Without the Car

On the Pi, run the test publisher. It sends a fake pedal value counting 0–19:

```bash
~/Desktop/2027-SAE-Electric-VCU/Raspberry_Pi/Driver_Display/venv/bin/python \
  ~/Desktop/2027-SAE-Electric-VCU/Raspberry_Pi/MQTT_Test/mqtt_ota_output.py
```

The pedal chart should start moving. To test the real dashboard code without CAN hardware, use virtual CAN; see [`Raspberry_Pi/CAN_Interface/README.md`](../Raspberry_Pi/CAN_Interface/README.md#testing-without-hardware-virtual-can).

## Message Format

Topic `pedal`, JSON. The keys must match what `static/dashboard.js` reads:

```json
{"timestamp": 1795900444.18, "pedal_position": 37}
```

`dashboard.js` also handles `pack_voltage`, `pack_current`, `pack_power`, `state_of_charge`, `battery_temp`, `motor_temp`, `battery_voltage` and `steering_angle`, which the car doesn't send yet.

# CAN Interface (Vulcan Adapter)

The Pi talks to the car's CAN bus through the **Vulcan** USB-to-CAN adapter. The adapter runs **candleLight** firmware, so Linux sees it as a standard SocketCAN interface named **`can0`**. The `gs_usb` driver is already in the Raspberry Pi OS kernel, so you don't need to install a driver.

| File                        | What it is                                                         |
| --------------------------- | ------------------------------------------------------------------ |
| `80-can.network`            | systemd-networkd config: brings `can0` up at **500 kbit/s** whenever the adapter is plugged in |
| `vulcan_fw_candlelight.bin` | candleLight firmware for the Vulcan adapter                        |
| `CAN_RECEIVER_SAMPLE.py`    | Minimal example that prints every CAN frame on `can0`              |

## CAN Messages Used by the Dashboard

| ID      | Signal      | Payload                        |
| ------- | ----------- | ------------------------------ |
| `0x080` | Accelerator | byte 1 = position, 0–100 (%)   |
| `0x040` | Brake       | byte 1 = position, 0–100 (%)   |

---

## Installing `80-can.network` on the Pi

Do this once per SD card. It makes `can0` come up automatically at 500 kbit/s at boot and whenever the Vulcan is plugged in.

> **Why the extra steps:** Raspberry Pi OS manages Wi-Fi and USB with **NetworkManager**, and **systemd-networkd** is disabled by default. This `.network` file is read by systemd-networkd, so you have to enable it. It's safe to run both: networkd only touches interfaces matched by a `.network` file, and this one matches only `can0`.

All commands run on the Pi, from the repo folder:

```bash
cd ~/Desktop/2027-SAE-Electric-VCU/Raspberry_Pi/CAN_Interface
```

**1. Copy the config into place:**

```bash
sudo cp 80-can.network /etc/systemd/network/
```

**2. Enable systemd-networkd:**

```bash
sudo systemctl enable --now systemd-networkd
```

**3. Disable "wait-online".** Step 2 also enables `systemd-networkd-wait-online`, which can delay boot by up to 2 minutes waiting for networks networkd doesn't manage:

```bash
sudo systemctl disable systemd-networkd-wait-online.service
```

**4. Apply the config.** Plug in the Vulcan adapter, then:

```bash
sudo systemctl restart systemd-networkd
```

**5. Check it:**

```bash
ip -details link show can0       # look for "state UP" and "bitrate 500000"
networkctl status can0           # should say "configured"
candump can0                     # shows live CAN frames (Ctrl+C to stop); needs can-utils
```

If `can0` doesn't exist at all, the adapter isn't detected. Check `lsusb` and `dmesg | tail` after plugging it in, and see [Flashing the Vulcan](#flashing-the-vulcan).

> **No networkd?** `Driver_Display/start_dashboard.sh` also brings `can0` up at 500 kbit/s if it finds it down. So the dashboard works without this file, but other tools (like `candump`) only see the bus after the dashboard has started once.

### Undo

```bash
sudo rm /etc/systemd/network/80-can.network
sudo systemctl disable --now systemd-networkd
```

---

## Tools

```bash
sudo apt install -y can-utils     # candump, cansend, cangen
candump can0                      # watch traffic
cansend can0 080#0032             # send accelerator = 50 (0x32)
```

`CAN_RECEIVER_SAMPLE.py` imports `pygame` even though it doesn't use it. Install pygame in the venv first (`../Driver_Display/venv/bin/pip install pygame`), or just use `candump`.

---

## Testing Without Hardware (Virtual CAN)

You can test the whole dashboard → MQTT → pit display path without the Vulcan, using a virtual CAN interface:

```bash
sudo modprobe vcan
sudo ip link add dev vcan0 type vcan
sudo ip link set up vcan0
```

Then start the dashboard on it (`CAN_CHANNEL=vcan0 ../Driver_Display/start_dashboard.sh`) and send fake pedal frames with `cansend vcan0 080#0032`. `vcan0` disappears on reboot, so re-run the three commands above.

---

## Flashing the Vulcan

New adapters may need the firmware in this folder. The flashing steps for this adapter haven't been written down yet. candleLight devices are usually flashed over USB DFU with `dfu-util`: put the board in bootloader mode (BOOT jumper or button), then run:

```bash
sudo apt install -y dfu-util
sudo dfu-util -a 0 -s 0x08000000:leave -D vulcan_fw_candlelight.bin
```

Confirm the bootloader procedure for your board before flashing, and update this section once it's been done.

#!/bin/bash

nmcli con up VCUWIFI
#waiting for Wifi to be up before starting script
sleep 3
source venv/bin/activate

python3  driver_display.py

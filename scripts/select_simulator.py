#!/usr/bin/env python3
"""Print the UDID of the newest available iPhone simulator."""
import json
import subprocess
import sys

raw = subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"], text=True)
data = json.loads(raw)["devices"]
candidates = []
for runtime, devices in data.items():
    if "iOS" not in runtime:
        continue
    for device in devices:
        if device.get("isAvailable") and "iPhone" in device.get("name", ""):
            candidates.append((runtime, device["name"], device["udid"]))
if not candidates:
    raise SystemExit("No available iPhone simulator")
candidates.sort()
print(candidates[-1][2])
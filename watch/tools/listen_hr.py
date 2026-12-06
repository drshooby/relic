# /// script
# requires-python = ">=3.10"
# dependencies = ["bleak>=0.22"]
# ///
"""Connect to any standard BLE heart rate sensor and print readings.

Run from your own terminal (macOS asks that terminal app for Bluetooth permission):

    uv run watch/tools/listen_hr.py

Works against the Relic HR iPhone relay, a chest strap, or anything else that
advertises the Heart Rate Service (0x180D). Ctrl-C prints a summary. This is a
verification tool; the real Mac-side producer (Go, into Kinesis) comes later.
"""

import asyncio
import statistics
import sys
import time
from datetime import datetime, timezone

from bleak import BleakClient, BleakScanner

HR_SERVICE = "0000180d-0000-1000-8000-00805f9b34fb"
HR_MEASUREMENT = "00002a37-0000-1000-8000-00805f9b34fb"


def parse_measurement(data: bytes) -> dict:
    """Decode a Heart Rate Measurement (0x2A37) value per the Bluetooth SIG spec."""
    flags = data[0]
    i = 1
    if flags & 0x01:  # bit 0: BPM is uint16 instead of uint8
        bpm = int.from_bytes(data[i : i + 2], "little")
        i += 2
    else:
        bpm = data[i]
        i += 1

    contact = {2: "no contact", 3: "contact"}.get((flags >> 1) & 0x03)  # bits 1-2

    energy_kj = None
    if flags & 0x08:  # bit 3: energy expended present
        energy_kj = int.from_bytes(data[i : i + 2], "little")
        i += 2

    rr_ms = []
    if flags & 0x10:  # bit 4: RR intervals present, uint16 in units of 1/1024 s
        while i + 1 < len(data):
            rr_ms.append(round(int.from_bytes(data[i : i + 2], "little") * 1000 / 1024))
            i += 2

    return {"bpm": bpm, "contact": contact, "energy_kj": energy_kj, "rr_ms": rr_ms}


async def main() -> None:
    print("scanning for a heart rate sensor (0x180D)... start the workout on the watch")
    device = await BleakScanner.find_device_by_filter(
        lambda _dev, adv: HR_SERVICE in (u.lower() for u in adv.service_uuids),
        timeout=60,
    )
    if device is None:
        sys.exit("nothing advertising 0x180D within 60s")
    print(f"found {device.name or '(no name)'} -- connecting")

    gone = asyncio.Event()
    arrivals: list[float] = []
    rr_seen = 0

    def on_notify(_char, data: bytearray) -> None:
        nonlocal rr_seen
        now = time.monotonic()
        gap = f"{now - arrivals[-1]:5.2f}s" if arrivals else "  --  "
        arrivals.append(now)
        m = parse_measurement(bytes(data))
        rr_seen += len(m["rr_ms"])
        stamp = datetime.now(timezone.utc).isoformat(timespec="milliseconds")
        extras = []
        if m["contact"]:
            extras.append(m["contact"])
        if m["rr_ms"]:
            extras.append(f"rr={m['rr_ms']}")
        print(f"{stamp}  {m['bpm']:3d} bpm  gap {gap}  raw {bytes(data).hex()}  {' '.join(extras)}")

    async with BleakClient(device, disconnected_callback=lambda _c: gone.set()) as client:
        await client.start_notify(HR_MEASUREMENT, on_notify)
        print("subscribed -- Ctrl-C to stop\n")
        try:
            await gone.wait()
            print("\nsensor disconnected")
        except asyncio.CancelledError:
            pass

    gaps = [b - a for a, b in zip(arrivals, arrivals[1:])]
    print(f"\n{len(arrivals)} readings", end="")
    if gaps:
        print(f", gap median {statistics.median(gaps):.2f}s (min {min(gaps):.2f}, max {max(gaps):.2f})", end="")
    print(f", RR intervals seen: {rr_seen}")


if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        pass

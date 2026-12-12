"""Independent Python versions of the UmbraKit formulas.

The expected numbers in UmbraKit/Tests come from this file, so every Swift
test checks the Swift code against a second, separate implementation.
Run: python3 design/test_vectors.py
"""
import datetime
import math
import zlib


def crc16_modbus(data):
    crc = 0xFFFF
    for b in data:
        crc ^= b
        for _ in range(8):
            crc = (crc >> 1) ^ 0xA001 if crc & 1 else crc >> 1
    return crc


def frame(cmd, seq, args):
    payload = bytes([0x23, seq, cmd]) + bytes(args)
    length = len(payload) + 4
    head = bytes([0xAA, 0x01, length & 0xFF, length >> 8, 0x00, 0x01])
    c16 = crc16_modbus(head)
    return head + bytes([c16 & 0xFF, c16 >> 8]) + payload + zlib.crc32(payload).to_bytes(4, "little")


def trimp(hr, rest, mx, minutes, male=True):
    r = max(0, min(1, (hr - rest) / (mx - rest)))
    a, b = (0.64, 1.92) if male else (0.86, 1.67)
    return minutes * r * a * math.exp(b * r)


def recovery(s):
    return 100 / (1 + math.exp(-1.2 * s))


def sunset(y, m, d, lat, lon, rise=False):
    mid = datetime.datetime(y, m, d, tzinfo=datetime.timezone.utc)
    jd = mid.timestamp() / 86400 + 2440587.5 + 0.5
    t = (jd - 2451545) / 36525
    r = math.radians
    l0 = (280.46646 + t * (36000.76983 + t * 0.0003032)) % 360
    m_ = 357.52911 + t * (35999.05029 - 0.0001537 * t)
    e = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
    c = (math.sin(r(m_)) * (1.914602 - t * (0.004817 + 0.000014 * t))
         + math.sin(r(2 * m_)) * (0.019993 - 0.000101 * t) + math.sin(r(3 * m_)) * 0.000289)
    om = 125.04 - 1934.136 * t
    app = l0 + c - 0.00569 - 0.00478 * math.sin(r(om))
    mo = 23 + (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60
    ob = mo + 0.00256 * math.cos(r(om))
    dec = math.asin(math.sin(r(ob)) * math.sin(r(app)))
    yv = math.tan(r(ob / 2)) ** 2
    eq = 4 * math.degrees(yv * math.sin(2 * r(l0)) - 2 * e * math.sin(r(m_))
                          + 4 * e * yv * math.sin(r(m_)) * math.cos(2 * r(l0))
                          - 0.5 * yv * yv * math.sin(4 * r(l0)) - 1.25 * e * e * math.sin(2 * r(m_)))
    cos_h = math.cos(r(90.833)) / (math.cos(r(lat)) * math.cos(dec)) - math.tan(r(lat)) * math.tan(dec)
    if not -1 <= cos_h <= 1:
        return None
    h = math.degrees(math.acos(cos_h))
    return mid + datetime.timedelta(minutes=720 - 4 * lon - eq + (-4 if rise else 4) * h)


if __name__ == "__main__":
    print("IMU frame     ", frame(0x6A, 0xF1, [1, 1, 0, 0, 0]).hex(" "))
    print("battery frame ", frame(0x1A, 0x01, []).hex(" "))
    print("realtime frame", frame(0x03, 0x02, [1]).hex(" "))
    print("TRIMP male/female", trimp(150, 60, 190, 1), trimp(150, 60, 190, 1, False))
    print("load", sum(trimp(h, 60, 190, 1) for h in [100, 120, 140, 160]))
    print("strain(100), strain(50)", 21 * (1 - math.exp(-1)), 21 * (1 - math.exp(-0.5)))
    print("recovery +1 HRV sd / bad night", recovery(0.6), recovery(-1.0))
    print("Keytel m/f", (-55.0969 + 0.6309 * 140 + 0.1988 * 75 + 0.2017 * 23) / 4.184,
          (-20.4022 + 0.4472 * 140 - 0.1263 * 60 + 0.074 * 23) / 4.184)
    print("Uth", 15.3 * 192 / 55)
    print("RMSSD", math.sqrt((10 ** 2 + 5 ** 2 + 15 ** 2) / 3))
    print("Amsterdam sunset 21 Dec (UTC)", sunset(2026, 12, 21, 52.3676, 4.9041))
    print("New York sunset 12 Dec (UTC)", sunset(2026, 12, 12, 40.7128, -74.0060))

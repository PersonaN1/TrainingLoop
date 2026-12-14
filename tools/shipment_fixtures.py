"""Shared test links of shipment format v1 (TECH T14): Swift and the web page's JS read the same file.
Packs with Python's zlib, a different DEFLATE than Apple's, so the tests also show the two agree.
Run from the repository root: python3 tools/shipment_fixtures.py
v1 cases never change once released: old links must keep reading. Add new cases at the end."""
import base64, json, zlib

OUT = "Packages/TrainingLoopCore/Tests/TrainingLoopCoreTests/Fixtures/shipments-v1.json"

def pack(obj, version=1):
    raw = json.dumps(obj, ensure_ascii=False, separators=(",", ":"), sort_keys=True).encode()
    c = zlib.compressobj(9, zlib.DEFLATED, -15)
    return b64(bytes([version]) + c.compress(raw) + c.flush())

def b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()

T1 = "AAECAwQFBgcICQoLDA0ODw"  # 00010203-0405-0607-0809-0a0b0c0d0e0f
T2 = "EBESExQVFhcYGRobHB0eHw"
S1 = "ICEiIyQlJicoKSorLC0uLw"
S2 = "MDEyMzQ1Njc4OTo7PD0-Pw"

minimal = {"c": "Алексей", "t": [{"id": T1, "n": "Ноги", "i": [
    {"b": 1, "st": [{"r": 8, "w": 60}, {"r": 8, "w": 60}, {"r": 6, "w": 70}], "rs": 120}]}]}

full = {
    "c": "Алексей Тренер",
    "k": "Неделя 3: добавляем вес в приседе",
    "x": [
        {"n": "Отжимания на кольцах", "m": "repsAndTime", "g": "chest", "mu": ["midChest", "triceps"],
         "e": "other"},
        {"n": "Выпады назад с гирей", "m": "reps", "w": True, "g": "legs", "mu": ["quads", "glutes"],
         "e": "kettlebell", "sd": True},
    ],
    "t": [
        {"id": T1, "n": "Ноги + кор", "nt": "Разминка 10 минут", "i": [
            {"b": 1, "st": [{"r": 5, "w": 100}, {"r": 5, "w": 102.5}], "rs": 180, "nt": "пауза внизу 1 с"},
            {"x": 1, "st": [{"r": 10, "w": 16, "2": 1}, {"r": 10, "w": 16, "R": {"r": 8, "w": 16}}], "rs": 90},
            {"ss": [
                {"x": 0, "st": [{"r": 20, "s": 60}], "rs": 0},
                {"b": 2, "st": [{"r": 12}], "rs": 0},
            ], "ri": 15, "ra": 90},
        ]},
        {"id": T2, "n": "Верх", "i": [{"b": 3, "st": [{"r": 10}], "rs": 60}]},
    ],
    "s": [
        {"id": S1, "d": 20261208, "m": 1140, "t": T1},
        {"id": S2, "d": 20261210, "n": "Бег 5 км"},
    ],
}

cases = [
    {"name": "minimal", "payload": pack(minimal), "json": minimal},
    {"name": "full", "payload": pack(full), "json": full},
    {"name": "unknown keys are skipped", "payload": pack({**minimal, "zz": [1, 2], "t": [{**minimal["t"][0], "q": "new"}]}),
     "json": minimal},
    {"name": "newer format version", "payload": pack(minimal, version=2), "error": "newerVersion"},
    {"name": "newer built-in exercise", "payload": pack({**minimal, "t": [{**minimal["t"][0], "i": [{"b": 9999, "st": [{"r": 5}], "rs": 60}]}]}),
     "error": "newerVersion"},
    {"name": "newer measure", "payload": pack({**full, "x": [{**full["x"][0], "m": "distance"}, full["x"][1]]}),
     "error": "newerVersion"},
    {"name": "cut short", "payload": pack(full)[:-40], "error": "damaged"},
    {"name": "session without its template", "payload": pack({**minimal, "s": [{"id": S1, "d": 20261208, "t": T2}]}),
     "error": "damaged"},
    {"name": "custom exercise index out of range", "payload": pack({**minimal, "t": [{**minimal["t"][0], "i": [{"x": 0, "st": [], "rs": 0}]}]}),
     "error": "damaged"},
    {"name": "not base64url", "payload": "abc$%", "error": "notAShipment"},
    {"name": "empty", "payload": "", "error": "notAShipment"},
]

# Packed by Swift (ShipmentCodec, Apple's COMPRESSION_ZLIB): the web page must read the app's own links.
SWIFT_MADE = "AXWSy07CQBSGX6U56y6mA9TSnRdAUTFKIiamCy5jUykovYiGNMGwZGF0z8YnIAIBY9RXmL6RZ6Y1KomLNjN___Ofb05nAE0wgT_HQ77g73wRD0GFtpAmKMzxeYsflAyKPpjnA2iBSQnVNUoMFRzcwbZb6YfB1U41UypTR-vWi5d73iYWdMDUCVEhQNOFUdg9PTi7qW4dEVKzN7KHTu2uD5H6OzGfJlZa-y7VSOE4LBU7pNntlQuVjo2JXcH1iEwziCwZjESOfDfA1NAgevFPPo1HfMmnCn_BM634Mh5htYcn0AwE8pNCD8ycCn0UCYksgSIc-R8DlZmeMCQ-XZhOwJS1RqJlozULgt2CSWRePcnzkFHDXr7_zUoTnD8wlMgh6ykMujLrLtxkc_jZEl3krP4ZbDqrCf_gM76CFAoTGMptFgQuazDXRZ-NgstsP_lh4LFruQzRDb2w3hI72w0D5oOVpj7FYzFjPo_HSnyviA7y-ryKW4JQgRcyOQ2xQNYv"

def unpack(payload):
    data = base64.urlsafe_b64decode(payload + "=" * (-len(payload) % 4))
    return json.loads(zlib.decompress(data[1:], -15))

cases.append({"name": "packed by Swift", "payload": SWIFT_MADE, "json": unpack(SWIFT_MADE)})

# Added 12.12.2026: the coach's ID `ci` (optional; links without it keep reading).
C1 = "QEFCQ0RFRkdISUpLTE1OTw"  # 40414243-4445-4647-4849-4a4b4c4d4e4f
with_coach = {**minimal, "ci": C1}
cases.append({"name": "coach ID", "payload": pack(with_coach), "json": with_coach})
cases.append({"name": "coach ID that doesn't read is skipped", "payload": pack({**minimal, "ci": "short"}),
              "json": minimal})

with open(OUT, "w") as f:
    json.dump(cases, f, ensure_ascii=False, indent=1)
    f.write("\n")
print(f"{len(cases)} cases -> {OUT}")

"""Built-in exercises by number with RU/EN names and measure, for the shipment web page (TECH T14):
the page shows a coach's link as text without its own copy of the catalog.
Run from the repository root: python3 tools/export_catalog.py site/s/catalog.json"""
import json, re, sys

CORE = "Packages/TrainingLoopCore/Sources/TrainingLoopCore/"
numbered = re.findall(r'^\s+"([a-z0-9_]+)",$', open(CORE + "BuiltinExerciseNumbers.swift").read(), re.M)
catalog = {key: (measure, weighted == "true") for key, measure, weighted in re.findall(
    r'BuiltinExercise\(key: "([a-z0-9_]+)".*?measure: \.(\w+), weighted: (true|false)',
    open(CORE + "BuiltinExercises.swift").read())}
strings = json.load(open(CORE + "Exercises.xcstrings"))["strings"]

def name(key, lang):
    return strings[key]["localizations"][lang]["stringUnit"]["value"]

out = [None if key not in catalog else
       {"key": key, "ru": name(key, "ru"), "en": name(key, "en"), "m": catalog[key][0], "w": catalog[key][1]}
       for key in numbered]  # index + 1 = number; None — taken out of the catalog
assert len(out) == len(numbered) and all(out), "every numbered exercise is in the catalog"
with open(sys.argv[1], "w") as f:
    json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
print(f"{len(out)} exercises -> {sys.argv[1]}")

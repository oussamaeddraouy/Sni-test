#!/usr/bin/env python3
"""Static project checks only; not a substitute for Xcode's compiler."""
import json
import plistlib
import re
import struct
import subprocess
import xml.etree.ElementTree as ET
from pathlib import Path

root = Path(__file__).resolve().parents[1]
src = root / "VideoGoLite"
project = root / "VideoGoLite.xcodeproj" / "project.pbxproj"

# A small parser for the generated OpenStep project file, including quoted strings.
def parse_openstep(path):
    raw = re.sub(r"(?m)^//.*$", "", path.read_text())
    tokens = re.findall(r'"(?:\\.|[^"\\])*"|[{}()=;,]|[^\s{}()=;,]+', raw)
    i = 0
    def take(expected=None):
        nonlocal i
        value = tokens[i]
        i += 1
        if expected is not None:
            assert value == expected, (value, expected)
        return value
    def string(token):
        return json.loads(token) if token.startswith('"') else token
    def value():
        if tokens[i] == "{":
            take("{")
            result = {}
            while tokens[i] != "}":
                key = string(take())
                take("=")
                result[key] = value()
                take(";")
            take("}")
            return result
        if tokens[i] == "(":
            take("(")
            result = []
            while tokens[i] != ")":
                result.append(value())
                if tokens[i] != ")":
                    take(",")
            take(")")
            return result
        return string(take())
    result = value()
    assert i == len(tokens)
    return result

px = parse_openstep(project)
objects = px["objects"]
app_project = objects[px["rootObject"]]
assert app_project["isa"] == "PBXProject"
target = objects[app_project["targets"][0]]
assert target["productType"] == "com.apple.product-type.application"
assert len(target["buildPhases"]) == 3
for obj in objects.values():
    for key in ("fileRef", "productReference", "buildConfigurationList", "mainGroup", "productRefGroup"):
        if key in obj:
            assert obj[key] in objects, (key, obj)
    for key in ("children", "files", "targets", "buildPhases", "buildConfigurations"):
        for ref in obj.get(key, []):
            assert ref in objects, (key, ref)

phases = [objects[x] for x in target["buildPhases"]]
source_phase = next(p for p in phases if p["isa"] == "PBXSourcesBuildPhase")
source_names = {objects[objects[x]["fileRef"]]["path"] for x in source_phase["files"]}
assert source_names == {p.name for p in src.glob("*.swift")}
for obj in objects.values():
    if obj["isa"] == "PBXFileReference" and obj["sourceTree"] != "BUILT_PRODUCTS_DIR":
        assert (src / obj["path"]).exists(), obj["path"]
scheme = ET.parse(root / "VideoGoLite.xcodeproj/xcshareddata/xcschemes/VideoGoLite.xcscheme")
for ref in scheme.iter("BuildableReference"):
    assert ref.attrib["BlueprintIdentifier"] in objects
print("PASS: OpenStep project, source references, build phases and shared scheme")

for p in src.rglob("*.json"):
    json.loads(p.read_text())
for p in [src/"Info.plist", src/"VideoGoLite.entitlements", src/"PrivacyInfo.xcprivacy"]:
    plistlib.loads(p.read_bytes())
assert "audio" in plistlib.loads((src/"Info.plist").read_bytes())["UIBackgroundModes"]
rules = json.loads((src/"ContentRules.json").read_text())
for rule in rules:
    re.compile(rule["trigger"]["url-filter"])
    assert rule["action"]["type"] == "block"
print(f"PASS: JSON, XML property lists and {len(rules)} bundled rule structures")

keys = {}
for lang in ("en", "fr", "ar"):
    strings = (src/f"{lang}.lproj/Localizable.strings").read_text()
    matches = re.findall(r'^"([^"]+)" = "((?:\\.|[^"\\])*)";$', strings, re.M)
    keys[lang] = {k for k,_ in matches}
    assert len(keys[lang]) == len(matches) == len(strings.splitlines())
assert keys["en"] == keys["fr"] == keys["ar"]
used = set()
for p in src.glob("*.swift"):
    used.update(re.findall(r'"((?:action|browser|settings|search|home|player|blocker|filters|theme|favorites|history|section)\.[A-Za-z0-9]+)"', p.read_text()))
assert used - {"filters.json"} <= keys["en"], used - keys["en"]
print(f"PASS: {len(keys['en'])} localization keys in all three languages")

icon = (src/"Assets.xcassets/AppIcon.appiconset/AppIcon.png").read_bytes()
assert icon[:8] == b"\x89PNG\r\n\x1a\n"
w,h,depth,colortype = struct.unpack(">IIBB",icon[16:26])
assert (w,h,depth,colortype) == (1024,1024,8,2), (w,h,depth,colortype)
print("PASS: 1024x1024 opaque RGB app icon")
subprocess.run(["bash","-n",str(root/"scripts/build-ipa.sh")],check=True)
print("PASS: IPA build script Bash syntax")
print("NOT TESTED: Swift compilation, simulator, device playback and signing (requires macOS/Xcode).")

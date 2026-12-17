#!/usr/bin/env python3
"""Legt die Abzeichen aus src/shared/Config/Badges.luau auf Roblox an und trägt ihre IDs ein.

Aufruf (aus dem Repository-Ordner):
    python3 tools/roblox/badges.py --dry   # nur anzeigen, was passieren würde
    python3 tools/roblox/badges.py         # anlegen und IDs eintragen

Sicher mehrfach ausführbar: Abzeichen mit eingetragener ID werden übersprungen, gleichnamige
Abzeichen des Spiels werden wiederverwendet statt doppelt angelegt.

Kosten: Roblox erlaubt pro Spiel und Tag (UTC) fünf kostenlose Abzeichen, jedes weitere kostet
100 Robux. Das Skript sendet expectedCost=0. Ist das Gratis-Kontingent aufgebraucht, lehnt Roblox
deshalb ab (Fehler 18), statt Robux abzubuchen.

Schlüssel: Der Open-Cloud-API-Schlüssel braucht die Berechtigung
legacy-universe.badge:manage-and-spend-robux für dieses Spiel. Er wird aus der Umgebungsvariable
ROBLOX_API_KEY gelesen. Ohne sie geht die Anfrage ohne Schlüssel hinaus (für eine Umgebung, deren
Proxy den Schlüssel selbst einsetzt). Ausgegeben wird er nie.
"""
import json
import os
import re
import subprocess
import sys
import uuid

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CFG = os.path.join(REPO, "src", "shared", "Config", "Badges.luau")
ICONS = os.path.join(REPO, "assets", "store", "badges")
UNIVERSE = "5740602968"
FREE_PER_DAY = 5
DRY = "--dry" in sys.argv


def curl(args):
    cmd = ["curl", "-sS", "--max-time", "90", "-w", "\n%{http_code}"]
    key = os.environ.get("ROBLOX_API_KEY", "").strip()
    config = None
    if key:
        if not re.fullmatch(r"[A-Za-z0-9+/=._-]+", key):
            sys.exit("ROBLOX_API_KEY enthält unerwartete Zeichen")
        # über stdin statt Kommandozeile, damit der Schlüssel nicht in der Prozessliste steht
        cmd += ["--config", "-"]
        config = 'header = "x-api-key: %s"\n' % key
    out = subprocess.run(cmd + args, capture_output=True, text=True, input=config)
    body, _, code = out.stdout.rpartition("\n")
    try:
        data = json.loads(body) if body.strip() else {}
    except json.JSONDecodeError:
        data = {"raw": body[:400]}
    return int(code or 0), data


def parse_config():
    src = open(CFG, encoding="utf-8").read()
    items = []
    for block in re.finditer(r"\{\s*key = \"(\w+)\",\s*id = (\d+),\s*image = (\d+),(.*?)rule = ", src, re.S):
        rest = block.group(4)
        name = re.search(r'name = "([^"]*)"', rest).group(1)
        desc = re.search(r'description = "([^"]*)"', rest).group(1)
        items.append({"key": block.group(1), "id": int(block.group(2)), "image": int(block.group(3)),
                      "name": name, "description": desc})
    return items


def existing_badges():
    """Abzeichen des Spiels (öffentliche Liste), Name -> (ID, Bild-ID)."""
    found, cursor = {}, ""
    while True:
        url = "https://badges.roblox.com/v1/universes/%s/badges?limit=100&sortOrder=Asc" % UNIVERSE
        if cursor:
            url += "&cursor=" + cursor
        code, data = curl([url])
        if code != 200:
            raise SystemExit("Abzeichen-Liste: HTTP %d %s" % (code, data))
        for b in data.get("data") or []:
            found[b["name"]] = (int(b["id"]), int(b.get("displayIconImageId") or b.get("iconImageId") or 0))
        cursor = data.get("nextPageCursor") or ""
        if not cursor:
            return found


def create(item):
    icon = os.path.join(ICONS, item["key"] + ".png")
    if not os.path.isfile(icon):
        raise SystemExit("Symbol fehlt: " + icon)
    code, data = curl([
        "-X", "POST", "https://apis.roblox.com/legacy-badges/v1/universes/%s/badges" % UNIVERSE,
        "--form-string", "name=" + item["name"],
        "--form-string", "description=" + item["description"],
        "--form-string", "paymentSourceType=1",
        "--form-string", "expectedCost=0",
        "--form-string", "isActive=true",
        "--form-string", "idempotencyKey=" + str(uuid.uuid4()),
        "-F", "files=@%s;type=image/png" % icon,
    ])
    if code != 200:
        raise SystemExit("Anlegen von %s: HTTP %d %s" % (item["key"], code, data))
    return data


def write_ids(ids):
    src = open(CFG, encoding="utf-8").read()
    for key, (badge_id, image_id) in ids.items():
        pattern = re.compile(r'(key = "%s",\s*id = )\d+(,\s*image = )\d+(,)' % re.escape(key))
        src, n = pattern.subn(r"\g<1>%d\g<2>%d\g<3>" % (badge_id, image_id), src)
        if n != 1:
            raise SystemExit("ID für %s nicht eintragbar" % key)
    open(CFG, "w", encoding="utf-8").write(src)


def main():
    items = parse_config()
    if len(items) == 0:
        raise SystemExit("Keine Abzeichen in " + CFG)
    todo = [i for i in items if i["id"] == 0]
    if not todo:
        print("Alle %d Abzeichen haben schon eine ID." % len(items))
        return
    existing = existing_badges()
    new_count = sum(1 for i in todo if i["name"] not in existing)
    if new_count > FREE_PER_DAY:
        raise SystemExit("%d neue Abzeichen, kostenlos sind nur %d pro Tag." % (new_count, FREE_PER_DAY))
    ids = {}
    for item in todo:
        if item["name"] in existing:
            badge_id, image_id = existing[item["name"]]
            ids[item["key"]] = (badge_id, image_id)
            print("%-11s vorhanden   %d  %s" % (item["key"], badge_id, item["name"]))
            continue
        if DRY:
            print("%-11s würde angelegt  %s | %s" % (item["key"], item["name"], item["description"]))
            continue
        data = create(item)
        badge_id = int(data.get("id") or 0)
        image_id = int(data.get("iconImageId") or data.get("displayIconImageId") or 0)
        if not badge_id:
            raise SystemExit("Keine ID für %s: %s" % (item["key"], data))
        ids[item["key"]] = (badge_id, image_id)
        print("%-11s angelegt    %d  %s | %s" % (item["key"], badge_id, data.get("name"), data.get("description")))
    if ids and not DRY:
        write_ids(ids)
        print("IDs eingetragen:", len(ids))


if __name__ == "__main__":
    main()

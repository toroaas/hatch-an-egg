# Hatch an Egg: Ei-Sammel-Simulator

Ein eigenständiges, sofort spielbares Roblox-Spiel für das Konto **toroaas** (Tobi).
Es ist ein bunter Ei-Sammel-Simulator auf Deutsch, allein oder mit Freunden spielbar.

- **Experience:** https://www.roblox.com/games/16625983471
- **Universe-ID:** `5720722054` · **Place-ID:** `16625983471`
- **Aktuell veröffentlichte Place-Version:** Revision 8 (23.12.2026, 13:32:38 UTC)
- **Sichtbarkeit:** noch `PRIVATE` (siehe Abschnitt „Veröffentlichungsstand“)

## Spielprinzip

1. Lauf über die bunten Eier auf den fünf Ei-Generatoren. Ein Ei wird sofort aufgehoben,
   solange dein Rucksack Platz hat (am Anfang 10 Eier).
2. Lauf mit deinen Eiern über die goldene **Verkaufsstation**. Du bekommst Coins für jedes Ei.
3. Kauf dir im Upgrade-Panel (unten links) oder an den vier Stationen (Taste **E**) Verbesserungen.
4. Seltene Eier sind mehr wert – der **Gold-Generator** in der Mitte hat bessere Chancen.

### Eier und Werte

| Seltenheit | Farbe | Wert pro Ei | Startchance |
| --- | --- | --- | --- |
| Gewöhnlich | Weiß | 5 Coins | 62 % |
| Selten | Grün | 14 Coins | 25 % |
| Edel | Blau | 40 Coins | 10 % |
| Episch | Violett (leuchtet) | 120 Coins | 2,6 % |
| Legendär | Gold (leuchtet) | 400 Coins | 0,4 % |

### Upgrades (je 10 Stufen)

| Upgrade | Wirkung pro Stufe | Startkosten |
| --- | --- | --- |
| Turbo-Schuhe | +3 Tempo (16 → 43) | 40 Coins |
| Großer Rucksack | +4 Trageplätze (10 → 46) | 35 Coins |
| Glücks-Ei | bessere Chancen auf seltene Eier | 60 Coins |
| Goldene Hände | +35 % Coins pro Ei (×1 → ×4,15) | 50 Coins |

Die Kosten steigen pro Stufe um den Faktor 1,5 bis 1,6.

## Was liegt wo

```
src/
  ReplicatedStorage/GameConfig.luau                     -> ModuleScript "GameConfig" in ReplicatedStorage
  ServerScriptService/GameServer.server.luau            -> Script "GameServer" in ServerScriptService
  StarterPlayer/StarterPlayerScripts/GameClient.client.luau -> LocalScript "GameClient" in StarterPlayerScripts
build/build_rbxlx.py                                    -> baut dist/HatchAnEgg.rbxlx aus src/
dist/HatchAnEgg.rbxlx                                   -> Build-Ergebnis (Roblox-XML, Version 4), nicht eingecheckt
```

- **GameConfig** (ModuleScript): gemeinsame Werte für Server und Client – Seltenheiten, Werte,
  Chancen, Upgrade-Namen, Kostenformeln, Tempo/Kapazität/Coin-Faktor, Würfelfunktion und Zahlenformat
  mit Tausenderpunkt. So können Server und GUI nie auseinanderlaufen.
- **GameServer** (Script): baut die komplette Welt zur Laufzeit mit `Instance.new`:
  Boden, Wege, Spawn mit Regenbogenbogen, goldene Verkaufsstation, vier Upgrade-Plattformen mit
  `ProximityPrompt`, fünf Ei-Generatoren, Schilder mit `SurfaceGui`, Bäume, Blumen, Wolken,
  unsichtbare Begrenzungswände, Himmel/Atmosphäre. Außerdem: Remotes anlegen, Eier spawnen
  (max. 7 pro Generator, alle 1,6 s ein neues), Aufheben mit Kapazitätsprüfung, Verkaufen,
  Upgrades, Tempo setzen, Speichern per DataStore mit Fallback.
- **GameClient** (LocalScript): baut die GUI (Coins, Eier/Kapazität, Tipp, vier Upgrade-Buttons,
  Werte-Legende, Speicherhinweis, Popup-Texte), fragt den Spielstand an, schickt Kaufwünsche
  an den Server und spielt Soundeffekte und Popups ab.
- **build/build_rbxlx.py**: erzeugt die `.rbxlx` mit allen Services (Workspace, Lighting,
  ReplicatedFirst, ReplicatedStorage, ServerScriptService, ServerStorage, StarterPlayer mit
  StarterPlayerScripts und StarterCharacterScripts, StarterGui, SoundService, Teams, Players),
  legt die Skripte mit ihren Quelltexten hinein und prüft das Ergebnis (XML wohlgeformt,
  Services vorhanden, keine Geheimnisse, keine Token-artigen Zeichenketten).
- **dist/HatchAnEgg.rbxlx**: die veröffentlichte Place-Datei (Build-Ergebnis, ca. 48 KB, in
  `.gitignore`). Wegen der Laufzeit-Welt besteht sie fast nur aus den drei Skripten.

## Steuerung

- Laufen: `W A S D` / Pfeiltasten / Stick
- Eier aufheben: einfach darüber laufen
- Verkaufen: über die goldene Platte laufen (alles auf einmal)
- Upgrades: Buttons unten links oder `E` an der jeweiligen Station

## Speichern

Der Server speichert Coins, Upgrade-Stufen und die Eier im Rucksack pro Spieler in einem DataStore
(`HatchAnEgg_v1`, Schlüssel `Player_<UserId>`). Gespeichert wird beim Verlassen, alle 120 Sekunden
und beim Herunterfahren des Servers (`BindToClose`).

Klappt das Laden oder Speichern nicht (z. B. DataStore nicht verfügbar), läuft das Spiel normal
weiter und hält den Fortschritt nur für die laufende Sitzung. Die GUI zeigt dann den Hinweis
„Speichern nicht verfuegbar – Fortschritt gilt nur fuer diese Sitzung“.

## Bauen

Voraussetzungen: Python 3.9 oder neuer. Keine weiteren Pakete nötig.

```bash
python3 build/build_rbxlx.py            # erzeugt dist/HatchAnEgg.rbxlx
python3 build/build_rbxlx.py --out /tmp/test.rbxlx
```

Wichtig für den Upload: Die Datei beginnt direkt mit `<roblox ...>` (keine XML-Declaration) und
endet exakt mit `</roblox>` (kein Zeilenumbruch danach). Der Upload-Parser der Roblox-Asset-API
lehnt sonst mit `Place Content Corrupted` ab. Das Build-Skript erzwingt beides.

Syntaxprüfung der Luau-Quellen (falls vorhanden):

```bash
stylua --check src
luau-compile src/ServerScriptService/GameServer.server.luau > /dev/null
```

## Veröffentlichen

Der API-Key wird **nie** ins Repo geschrieben. Er wird nur als HTTP-Header `x-api-key` benutzt:

```bash
# 1) Place veröffentlichen (multipart; request als JSON-Feld, fileContent als Datei)
curl -X PATCH "https://apis.roblox.com/assets/v1/assets/16625983471" \
  -H "x-api-key: $ROBLOX_API_KEY" \
  -F 'request={"assetId":16625983471,"assetType":"Place","published":true};type=application/json' \
  -F "fileContent=@dist/HatchAnEgg.rbxlx;type=application/octet-stream"
# -> {"operationId": "..."}  danach:
curl -H "x-api-key: $ROBLOX_API_KEY" "https://apis.roblox.com/assets/v1/operations/<operationId>"
# -> "done": true, "response": { "revisionId": "8", "revisionCreateTime": "2026-12-23T13:32:38.560Z", ... }
```

### Veröffentlichungsstand vom 23.12.2026

| Schritt | Endpunkt | Ergebnis |
| --- | --- | --- |
| Place veröffentlichen | `PATCH /assets/v1/assets/16625983471` (multipart) | **OK** – Revision 8, 13:32:38 UTC |
| Place-Name/Beschreibung setzen | `PATCH /cloud/v2/universes/5720722054/places/16625983471?updateMask=displayName,description` | **403** `Scope not authorized.` (Key hat `universe.place:write` nicht) |
| Experience öffentlich schalten | `POST /legacy-develop/v1/universes/5720722054/activate` | **403** `Scope not authorized.` (Key hat `legacy-universe:manage` nicht) |
| Sichtbarkeit per Universe-Patch | `PATCH /cloud/v2/universes/5720722054?updateMask=visibility` | **200**, aber `visibility` ist dort nur lesbar („accepted but not applied“), bleibt `PRIVATE` |
| Versionen-Endpunkt | `POST /universes/v1/5720722054/places/16625983471/versions?versionType=Published` | **403** `Scope not authorized.` |
| Publish über Assets-API | siehe oben | **OK** |

Was Tobi noch von Hand machen muss (Creator Hub, https://create.roblox.com/dashboard/creations):

1. Experience öffnen → **Name** auf `Hatch an Egg: Ei-Sammel-Simulator` ändern.
2. **Beschreibung** einfügen (Vorschlag):
   > Sammle bunte Eier, verkaufe sie an der goldenen Station und kaufe dir Upgrades!
   > • Lauf über Eier, um sie aufzuheben. Dein Rucksack hat nur begrenzt Platz.
   > • Bring die Eier zur goldenen Verkaufsstation und bekomme Coins.
   > • Kauf dir Turbo-Schuhe, einen größeren Rucksack, das Glücks-Ei oder goldene Hände.
   > • Je seltener das Ei, desto mehr Coins: Gewöhnlich, Selten, Edel, Episch und Legendär!
   > • Dein Fortschritt wird automatisch gespeichert.
   >
   > Viel Spaß beim Eiersammeln!
3. Unter **Settings → Permissions / Visibility** auf **Public** stellen. Falls Roblox meckert:
   zuerst den Alters-Fragebogen (Content Maturity Rating) ausfüllen.

Alternativ einen neuen API-Key mit den Scopes `universe.place:write` (für Name/Beschreibung)
und `legacy-universe:manage` (für Öffentlich-Schalten) anlegen und die beiden Schritte oben wiederholen.

## Sicherheit

- Kein API-Key, kein Token und keine `roblox.md` im Repo (`.gitignore` schützt zusätzlich).
- Das Build-Skript bricht ab, wenn eine Place-Datei `x-api-key`, `roblox_key` oder eine lange
  Token-artige Zeichenkette enthält.
- Der Key „Buffy Publish“ sollte nach Abschluss der Arbeiten im Creator Dashboard widerrufen
  oder rotiert werden, weil er in einem Chat-Dokument lag.

## Bekannte Grenzen

- Das Spiel wurde ohne Roblox Studio und ohne Roblox-Laufzeit gebaut. Geprüft wurden:
  Luau-Syntax (`luau-compile`), Lint (`luau-analyze`), Formatierung (`stylua`), die Rechenlogik
  in `GameConfig` (Standalone-Luau-Test) und die Annahme der Place-Datei durch die
  Roblox-Publish-Pipeline (Revision 8). Ein echter Probelauf im Roblox-Client war hier nicht möglich.
- Soundeffekte nutzen eingebaute Roblox-Sounds (`rbxasset://sounds/...`). Falls ein Sound auf
  einem Gerät fehlt, bleibt nur der Sound stumm – das Spiel läuft weiter.

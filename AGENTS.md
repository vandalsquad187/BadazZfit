# BadazZFit – AGENTS.md

Reverse-Engineering- und Umbau-Notizen für die Fitness-App **MSmartfit 2.2.0**
(umgebrandet zu **BadazzFit**, Package `com.badazz.fit`), die zum
Fitness-Armband **MU-SW-12A / 12C / 12F / 12G** gehört.

> Dieses Dokument ist die Wissensdatenbank der Session. Lies es vollständig,
> bevor du etwas an der App oder am Protokoll änderst – ein großer Teil der
> Arbeit ging verloren, weil Erkenntnisse nicht festgehalten wurden.

---

## 1. Zielsetzung

| # | Ziel | Status |
|---|------|--------|
| 1 | App entbloaten, umbenennen zu BadazzFit (`com.badazz.fit`) | **erledigt** (Stage 1) |
| 2 | Wetter-Sync-Hang beheben | **erledigt** (Patch `0001`) |
| 3 | **Bildschirmzeit des Watches auf 10 s einstellbar machen** | **Patch drauf, physikalischer Test ausstehend** |
| 4 | Eigenes Zifferblatt (Watchface) designt bekommen | offen |
| 5 | Stage 2 Debloat (`com/huawei`, `com/google/gms`, `com/google/firebase`) | offen, riskant |
| 6 | Eigene Android-Studio-App auf den extrahierten BLE-Libs (Sifli/CRP/KCT) | langfristig |

Sprache der Nutzerschnittstelle ist **Deutsch** – Antworten auf Deutsch.

---

## 2. Umgebung & Werkzeugkette

| Werkzeug | Pfad |
|---|---|
| JDK | `/usr/bin/java` (OpenJDK 17) |
| jadx | `/usr/bin/jadx` |
| apktool | `~/badazzfit-work/tools/apktool.jar` (2.12.1) |
| build-tools | `/home/x/android-sdk/build-tools/34.0.0` (`aapt2`, `zipalign`, `apksigner`) |
| adb | `/home/x/android-sdk/platform-tools/adb` |
| Signatur | `~/Downloads/badazzfit.keystore`, Passwort `badazz` |
| Quell-APK | `~/Downloads/BadazzFit.apk` (Fat-APK = alle 3 XAPK-Splits zusammengefügt) |
| Original-XAPK | `~/Downloads/MSmartfit_2.2.0_APKPure.xapk` |

Gerät/Watch:

- Host: Arch-basiert, `sudo` nur via `echo "." | sudo -S`.
- Handy: Xiaomi 2209116AG (sweet), Android 16, arm64, **kein Root**.
- adb-Serial: `f0f11b0f0013`.
- Watch über BLE, Name `5D:3C:4C:05:58:B4`, USB-ID des Fitipower-Controllers
  `18e3:9106` (USB-Weg wurde verworfen – App/Pfad ist der richtige).
- **Kein HCI-Snoop, kein Root** → Beobachtung nur über den App-eigenen Log.

### Bauen & Installieren

```bash
cd ~/badazzfit-work
java -jar tools/apktool.jar b -a /home/x/android-sdk/build-tools/34.0.0/aapt2 work -o out_unsigned.apk
/home/x/android-sdk/build-tools/34.0.0/zipalign -f -p 4 out_unsigned.apk out_aligned.apk
/home/x/android-sdk/build-tools/34.0.0/apksigner sign \
    --ks ~/Downloads/badazzfit.keystore --ks-pass pass:badazz --key-pass pass:badazz \
    --out BadazzFit.apk out_aligned.apk
adb install -r BadazzFit.apk
```

Decode von vorn (falls `work/` verloren geht):

```bash
java -jar tools/apktool.jar d -f -o work ~/Downloads/BadazzFit.apk
# dann patches/0001..0003 anwenden (siehe scripts/apply-patches.sh)
```

---

## 3. Patch-Inventar (`patches/`)

Alle Patches applyen sauber gegen `apktool_out/` (`patch --dry-run -p1`).

| Patch | Datei | Wirkung | In finale Version? |
|---|---|---|---|
| `0001-weather-hang-fix.patch` | `smali_classes4/bo/x.smali` | `:cond_9` ruft `bo/x.g(...)` statt `return-void` → Wetter wird auch ohne Standort/Permission geholt | **ja** |
| `0002-screen-duration-never-sent.patch` | `.../icCustomSetting/DeviceDisplayActivity.smali` | `initData()` erzeugt ein `e3` (DeviceDisplayConfig), sonst wird `02/EE` nie gesendet | **ja** |
| `0003-show-display-menu-row.patch` | `.../icCustomSetting/WatchSettingsActivity.smali` | erzwingt Capability-Bit `device_set_screen_duration_display` → Menüeintrag „Display & Helligkeit" erscheint | **ja** |
| `0004-DEBUG-force-logging.patch` | `.../init/LogInitializer.smali` | erzwingt `Loi/c.a = true` → dauerhaftes BLE-Logging | **NEIN – Debug only, vor Release zurückbauen** |
| `0005-DEBUG-force-02-27-screen-time.patch` | `.../manager/p5.smali` (`n0()`) | erzwingt Byte2 von `02/27` auf `10` – **wirkungslos**, Watch quittiert, wendet aber nicht an | **NEIN – vor Release zurückbauen** |

Alle Patches sind im Smali mit `# BADAZZFIX` / `# BADAZZPROBE` markiert:

```bash
grep -rn "BADAZZFIX\|BADAZZPROBE" work/smali*/ --include=*.smali
```

**Vor jedem Release:** `0004` und `0005` entfernen und neu bauen.

---

## 4. Das Kernproblem „Bildschirmzeit" (Session-Erkenntnis Nr. 1)

### Was die App zeigt

`DeviceDisplayActivity` (Layout `activity_settings_display.xml`, Titel
„Display & Helligkeit") enthält:

- `seekbar` → Helligkeit
- `sb_wake_up` → „Anheben zum aktivieren"
- `rv_duration` + `tv_title_duration` (`@string/screen_on_time` = „Bildschirmzeit")
  → Liste **`[5, 10, 15, 25, 30, 45, 60]`** (Sekunden)

### Was gesendet wird

`DeviceDisplayActivity.W()` baut ein 8-Byte-Payload und ruft
`ni/b.z(0x02, 0xEE, bytes)` → `p5.P(frame)`:

| Byte | Feld (`e3`) | Bedeutung |
|---|---|---|
| 0 | `a` | `luminance` (Helligkeit), Default `0x19` = 25 |
| 1 | `d` | **`lightUpTime` – Index in die Dauerliste, 1 = 10 s** |
| 2 | `b` | `theDashboard` → schaltet „Anheben zum aktivieren" (`0xff` = nicht unterstützt) |
| 3 | `c` | `isRaiseTheWrist` |
| 4–5 | `f` | `startTime` (lo, hi) |
| 6–7 | `g` | `endTime` (lo, hi) |

Feldnamen stammen aus `e3.toString()`:
`DeviceDisplayConfig(luminance=, dashboard=, isRaiseTheWrist=, lightUpTime=,
brightScaleList=, startTime=, endTime=)`.

**Vorschau des tatsächlich gesendeten Frames (10 s):**

```
Sende: BA 20 00 0D 00 32 00 50 02 00 EE 00 08  19 01 01 00 00 00 00 00
Antw:  BA 30 00 05 00 4D 00 50 02 00 EE 00 00        (ACK, leeres Payload)
```

### Warum vorher nie etwas ankam (die eigentliche Ursache)

1. `W()` beginnt mit `if-eqz v0, :cond_0` – gibt zurück, wenn `e3 == null`.
2. `e3` (Feld `DeviceDisplayActivity.d`) wird **ausschließlich** in
   `onGetEvent()` gesetzt, wenn EventBus-Event **`device_display_cof`** eintrifft.
3. Dieses Event wird in `p5.u(BB,Object)` gepostet – und zwar **nur** im
   Handler der **`02/F0`-Anzeige-Konfigurations-Read**.
4. **Dieser Watch antwortet auf `02/F0` nie** (Request `F0` → erwartete
   Response `F1`; im Probe-Test „timeout").
5. → `e3` bleibt für immer `null` → `W()` gibt zurück → **`02/EE` wurde von
   der App nie übertragen.**

> ⚠️ Alle früheren Aussagen „02/EE getestet, keine Wirkung" waren wertlos –
> es ging gar nichts raus. Ebenso der `02/27`-Test (siehe unten).

Patch `0002` umgeht das: `initData()` erzeugt ein `e3` mit den aktuellen
UI-Werten (`a=25`, `b=1`) und übernimmt den Dauer-Index aus dem Adapter
(`DurationAdapter.b`), damit UI und Frame nie auseinanderlaufen.

### Capability-Bit / Menüeintrag

- `device_set_screen_duration_display` wird in `p5` aus dem **`long2`-Bitfeld**
  des Watches berechnet (Shift/Maske), in `t.smali` zurückgesetzt.
- Dieses Watch-Setzt das Bit **nicht** → in `WatchSettingsActivity.initView()`
  (`if-eqz v8, :cond_21`) und in `UniversalSettingsActivity` (Zeile ~392,
  schreibt `xi/d.p`) wird die Zeile ausgeblendet.
- Patch `0003` noppt die Prüfung in `WatchSettingsActivity` → Zeile
  **„Display & Helligkeit"** erscheint (geklickt via `lm/n`, Index →
  `:pswitch_18` → `DeviceDisplayActivity`).

### Nächster Schritt

**Physischer Test steht aus:** Handy-UI steht auf 10 s, Frame wurde gesendet
und quittiert. Nun prüfen, ob das Watch-Display tatsächlich ~10 s anbleibt.

- ✅ Ja → `0004`/`0005` zurückbauen, sauberes Release bauen.
- ❌ Nein → `lightUpTime` evtl. **Sekundenwert statt Index**: Byte1 `0x0A`
  statt `0x01` testen. Danach alternative Main-Commands ausprobieren
  (`04`, `16`, `A7`-Varianten, Sifli/CRP/KCT-SDK-Befehle).

---

## 5. BLE-Protokoll

### Rahmenformat

```
[BA][dir][00][lenL][lenH][seqL][seqH][?][main][00][sub][00][payloadLen][payload…]
```

- `dir`: `0x20` = Senden, `0x30` = Empfangen.
- Empfangs-Nutzlast beginnt bei `b[13]`.
- Logcat zerlegt lange Nachrichten in 20-Byte-Kacheln → Frames müssen
  zusammengesetzt werden (neues Frame beginnt mit `BA`).

### Bestätigte Befehle (am Connect sichtbar)

`0A/AC`, `0A/A3`, `0A/A2`, `0A/A4`, `0A/AE`, `0A/A5`, `12/02`,
`04/41` (`32 00` = 50 %), `02/40`→`02/41`, `01/12`→`01/13`,
`02/2E`→`02/2F` (74 B), `02/27` (Set, ACK), `02/20` (1 B), `02/41` (4 B),
`02/EE` (Set, ACK – **seit Patch 0002 wirklich in Übertragung**).

Read/Response-Paarung: **Request `xx/yy` → Response `xx/(yy+1)`**
(`02/40→02/41`, `01/12→01/13`, `02/F0→02/F1`, `02/2E→02/2F`).

### Tot / nicht implementiert

`02/F0`, `02/F1`, `A7/19`, alle 16 Kandidaten aus dem Probe-Test
(`02/62 51 2A 64 73 71 10 F2 72 47 3E 70 44 42 2C F4`;
geantwortet hatten nur `02/3E, 02/51, 02/71, 02/73, 02/F2` – jeweils mit
**leerem Echo**, die anderen 11 Timeouts).

### Wichtige Parser / Klassen

| Datei | Rolle |
|---|---|
| `smali_classes4/li/b.smali` | Response-Parser. `sparse-switch` (ab ~Z19314) bildet Sub→Case: `0x2f→:sswitch_c` (Systemconfig, Keys `language/screen/pair/raise/wrist/...`), `-0xf (=0xF1)→:sswitch_12` (Anzeige-Config, Keys `theDashboard/isRaiseTheWrist/lightUpTime/brightScaleList`). `:sswitch_c` bei Z10454, 74-Byte-Pfad `:cond_6c` bei Z10644, `screen`-Key bei Z11382. |
| `smali_classes4/com/oplayer/orunningplus/manager/p5.smali` | Befehlswarteschlange & Dispatcher `u(BB,Object)`. `n0()` Z12769 = `02/27`-Set, `chageLanguage` Z9984, Capability-Setzer Z22909/Z23021, `02/26`-Read Z24083, `P([B)` Z4943 = Send-Einstieg (**gibt bei `!isConnected()` still zurück!**), `device_display_cof`-Post Z21705 (Ring) und Z25060 (`02/F0`-Handler). |
| `.../manager/e3.smali` | `DeviceDisplayConfig`, Felder `a..g`, Default `a=0x19`, sonst 0. |
| `.../manager/i5.smali` | parst `02/2F` und schreibt `screen` → Pref `system_screen` (Z287). |
| `.../manager/t.smali` | setzt Capability-Flags zurück (Z5994, Z6507). |
| `.../icCustomSetting/DeviceDisplayActivity.smali` | `W()` Z456, `initData()` Z571 (sendet `02/F0`), `onGetEvent()` Z1355, Adapter-Erzeugung Z1171. |
| `.../icCustomSetting/WatchSettingsActivity.smali` | Menüzeilen, `lm/n`-Listener (Z1482…), Capability-Prüfung Z2125. |
| `smali_classes4/lm/n.smali` | Menü-Click-Routing, packed-switch → Activities. |
| `smali_classes4/lm/d.smali` | `DeviceDisplayActivity`-Click-Listener: `onItemClick` setzt `e3.d = Index` und ruft `W()`; `g()` (Switch) setzt `e3.c` bzw. `e3.b`. |
| `.../icCustomSetting/DurationAdapter.smali` | Feld `b` = ausgewählter Index (Default 0), `c(I)` aktualisiert. |

### `02/27` („系统用户设置下发")

4-Byte-Payload `[Sprache, 12h-Format, system_screen(亮屏时间), 0]`, wird am
Connect und bei Sprachwechsel gesendet, Watch ACKed (`02/27 len=0`).
`system_screen`-Pref-Default = `0x6`. **Patch 0005 erzwang Byte2 = 10 →
keine Wirkung.** (`02/26` ist der zugehörige Read, u. a. in
`UniversalSettingsActivity:1124` und `ReminderSettingsActivity:2009`.)

`02/2F`-Key `screen` = **抬手亮屏 (Raise-to-Wake)**, *nicht* Bildschirmzeit.

---

## 6. Fallstricke beim Debuggen (unbedingt beachten)

1. **App-PID ändert sich bei jedem `am force-stop`.** Logcat-Filter
   (`grep <pid>`, `--pid=`) müssen nach jedem Neustart neu geholt werden.
   Mehrere „0 Treffer"-Irrtümer in dieser Session kamen daher.
2. **`命令发送 nextCommand 发SendData` vs. `sendInstruction`.**
   Die Warteschlange loggt `命令发送 nextCommand 发送数据 …`, direkte Sends
   (wie `02/EE`) laufen über `sendInstruction 发送数据 …`. **Beides greppen.**
3. **Logcat-Buffer wird von Audio-Logs geflutet.** Nutzen:
   - `adb logcat -b all -d -v time > f.log` (dump reicht meist)
   - gefiltert: `adb logcat -v time -s Slog:D SlogLib_Tag:D Oplayer:W OplayerErrorLog:E`
   - `adb logcat -b all -c` zum Resetten, `adb logcat -g` zur Kontrolle.
4. **Die Befehlswarteschlange serialisiert.** Nach einem Timeout
   (`超时 无数据返回`, `nextCommand 停止计时er`) kann sie stillstehen – dann
   gehen Tipps verloren. **Fix: App neu starten** (`am force-stop` +
   `am start`), danach ~15–25 s auf den Connect warten.
5. **Sichtbare „0 Sends" ist fast immer eine Mess-Falle** (falsches Zeitfenster,
   falsche PID, Queue steht). Erst dann Schlussfolgern, wenn
   `命令发送` *und* `sendInstruction` *und* `write TXchar` alle leer sind.
6. **Screencap-Skalierung:** Anzeige-Bilder sind 900×2000, Display ist
   1080×2400 → Faktor **1.2**. Besser: `adb shell uiautomator dump` und die
   `bounds` nehmen. Row-Mitte „10s" = `(540, 867)`.
7. **Capability-UI versteckt:** Das Watch-Settings-Menü zeigt die Display-Zeile
   nur bei gesetztem Bit – vorher per
   `adb shell am start -n com.badazz.fit/com.oplayer.orunningplus.function.main.icTodaySpecific.icCustomSetting.DeviceDisplayActivity`
   starten (geht auch direkt).
8. **Nicht anfassen:** `com/google/protobuf`, `gson`, `material`, `common`,
   `crypto/tink` (BLE-Protokoll hängt daran) und alles unter
   `com/oplayer/orunningplus/**` außer den explizit gepatchten Methoden
   (Java-Package bleibt erhalten, nur Application-ID ist `com.badazz.fit`).

---

## 7. Debloat-Status

- **Stage 1 erledigt:** App entlastet und zu `com.badazz.fit` umbenannt;
  App ist nicht vorinstalliert → Neupinstallation mit neuem Signaturschlüssel
  ist unkritisch.
- **Stage 2 offen:** `com/huawei`, `com/google/gms`, `com/google/firebase`.
  ⚠️ **Firebase liefert Remote Config (Wetter-API-URL)** → erst lokale
  Default-URL hinterlegen, dann entfernen.
- Fat-APK-Strategie: alle 3 XAPK-Splits in eine APK zusammengefügt.

---

## 8. Offene Aufgaben

1. **Bildschirmzeit-Test auswerten** (siehe Abschnitt 4) → ggf. Byte1 als
   Sekundenwert (`0x0A`) testen.
2. Ggf. Capability-Flag auch in `UniversalSettingsActivity` (Zeile ~392,
   `xi/d.p`) erzwingen, falls die Zeile dort gebraucht wird.
3. `0004` + `0005` vor jedem Release zurückbauen.
4. Eigenes Zifferblatt (Watchface).
5. Stage-2-Debloat (nach Firebase-Ersatz).
6. Langfristig: eigene App auf den extrahierten Sifli/CRP/KCT-Bibliotheken.

---

## 9. Reproduzierbarkeit

- Patches liegen in `patches/`, Build-Skripte in `scripts/`.
- Roh-Evidenz (BLE-Captures) in `logs/`.
- Decode-Bäume `work/` und `apktool_out/` sind **nicht** im Repo (je ~630 MB,
  46 000 Dateien) – sie lassen sich aus `~/Downloads/BadazzFit.apk` neu
  erzeugen; die Patches sind gegen `apktool_out/` verifiziert.

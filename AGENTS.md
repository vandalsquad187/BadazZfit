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
# dann patches/0001..0008 anwenden (siehe scripts/apply-patches.sh)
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
| `0006-screen-duration-seconds.patch` | `.../icCustomSetting/DeviceDisplayActivity.smali` (`W()`) | mappt den Dauer-Index `0..6` auf **Sekunden** `[5,10,15,25,30,45,60]` in Byte1 | **ja** |
| `0007-location-provider-fallback.patch` | `.../function/main/MainActivity.smali` (`onResume()`) | ohne „network"-Provider → `P = "gps"`, sonst `"passive"`; verhindert den Sprung über **beide** `requestLocationUpdates()` | **ja** |
| `0008-seed-current-location.patch` | `.../function/main/MainActivity.smali` (`onResume()`) | setzt `OSportApplication.j` aus `getLastKnownLocation(P)` → der1. Wetter-Sync rastet nicht mehr gegen den 1. GPS-Fix | **ja** |

Alle Patches applyen sauber gegen einen frischen Decode
(`patch --dry-run -p1 -N`, verifiziert am 2026-12-26). `0001` steckt bereits
in der Baseline-APK `~/Downloads/BadazzFit.apk` und wird daher übersprungen.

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
| 1 | `d` | **`lightUpTime` – nach Patch `0006` SEKUNDEN** (`0x0A` = 10 s); appseitig ein Index, Firmware ignoriert Index-Werte |
| 2 | `b` | `theDashboard` → schaltet „Anheben zum aktivieren" (`0xff` = nicht unterstützt) |
| 3 | `c` | `isRaiseTheWrist` |
| 4–5 | `f` | `startTime` (lo, hi) |
| 6–7 | `g` | `endTime` (lo, hi) |

Feldnamen stammen aus `e3.toString()`:
`DeviceDisplayConfig(luminance=, dashboard=, isRaiseTheWrist=, lightUpTime=,
brightScaleList=, startTime=, endTime=)`.

**Vorschau des tatsächlich gesendeten Frames (10 s, nach `0006`):**

```
Sende: BA 20 00 0D 00 90 00 50 02 00 EE 00 08  19 0A 00 01 00 00 00 00
Antw:  BA 30 00 05 00 4D 00 50 02 00 EE 00 00        (ACK, leeres Payload)
```

Vor `0006` stand in Byte1 der **Index** (`01` = 10 s-Row). Beobachtung:
Index 1 **und** Index 6 ließen das Display beide ~5 s an – ein Indextabelle
hätte Index 6 = 45/60 s ergeben, nie beobachtet. Byte1 als **Sekunden**
(`0A` = 10, `3C` = 60) erklärt beide Messungen, weil 1 s und 6 s an der
5-s-Untergrenze des Firmwares clammen.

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

### Stand / Nächster Schritt

- ✅ `02/EE` wird gesendet und quittiert (nach `0002`).
- ✅ Byte1 ist jetzt **Sekunden** (nach `0006`), Captures in
  `logs/02-EE-round2-frames.txt`: `64 3C` (60 s) und `64 0A` (10 s), beide ACK.
- ⏳ **Physischer Test offen:** bleibt das Watch-Display nach „10 s" ~10 s an?
  - Ja → `0004`/`0005` zurückbauen, Release bauen.
  - Nein → `02/EE` wird von der Firmware ignoriert → `A7/1B`
    (`ScreenRingDisplayActivity.W()`, 7-Byte-Payload, gleiche Semantik)
    bzw. andere Main-Commands (`04`, `16`) und ein Watch-Neustart zum
    Testen, ob der gespeicherte `02/27`-Wert beim Einschalten greift.

---

## 4b. Wetter im Zifferblatt (Session-Erkenntnis Nr. 2)

### Symptom

Zifferblatt zeigte nur „App verbinden"; App loggte
`当天天气请求失败` + `未获取到定位，并且本地没有天气数据，请求天气失败！！`.

### Ursachenkette (drei unabhängige Probleme)

1. **Standortdienste des Telefons waren AUS.**
   `Location Setting: false`, `settings secure location_mode = 0`,
   ausgelöst am 15:20:15 (`location [u0] disabled`). Alle Provider
   `enabled=false` → kein einziger Fix.
   Einschalten: `adb shell cmd location set-location-enabled true`
   (`settings put secure location_mode 3` allein reicht NICHT).

2. **`network`-Provider existiert/ist deaktiviert** (GMS-Netzwerk-Standort aus).
   `MainActivity.onResume()` prüfte `getProviders(true).contains("network")`
   und sprang bei Misserfolg mit `goto/16 :goto_1` **über beide**
   `requestLocationUpdates()`-Aufrufe → es wurde nie ein Listener registriert.
   → Patch `0007`: Rückfall auf `"passive"`, sonst `"gps"`.
   ⚠️ **Register-Falle:** Nach dem Patch muss `v0` wieder `"location"` sein
   (die Originalcode-Stelle macht später
   `qm.a.e(OSportApplication.d, v0, v3)` → `getSystemService(v0)`), sonst
   `NullPointerException` in `onResume()`. Und `v0`/`v2` müssen zum Merge bei
   `:cond_2` typkompatibel bleiben – sonst **`VerifyError`** und die App
   stürzt beim Starten ab (zweimal passiert, siehe Commits).

3. **Race: Wetter-Sync läuft vor dem ersten GPS-Fix.**
   Der Sync hängt am Firmware-Info-Event (`固件信息返回` → `x0()`), das auf
   diesem Handy ~25 s nach Start kommt – und ~0,5 s **vor** dem ersten
   `onLocationChanged` (gemessen: Sync 16:47:54.147, Fix 16:47:54.697).
   `bo/x.i()` braucht `OSportApplication.j != null` und scheitert sonst.
   → Patch `0008`: `onResume()` setzt `OSportApplication.j` aus
   `getLastKnownLocation(P)`.

### Erfolgreicher Ablauf (Build `BadazzFit_ee8.apk`, 16:57)

```
天气Api Key：8b76a3bcb5fab0478dabf8811f1d7d5c
今天天气请求成功 → cityName='Hamburg', currTemp=9.6
请求未来天气成功！！ (api.open-meteo.com)
发送天气，未来天气 … 天气发送详情：maxTemp=10.6 minTemp=8.2
```

und die tatsächlich ins Armband übertragenen Frames:

| Frame | Payload | Bedeutung | ACK |
|---|---|---|---|
| `03/30` | `08 0A 01 09` | min 8, max 10, code 1, temp 9 | `BA 30 … 03 0F 30 00 00` ✓ |
| `03/37` | `… 48 00 61 00 6D 00 62 00 75 00 72 00 67 00 …` = „Hamburg" (UTF-16LE) + 7× (min,max,code,temp) | 7-Tage-Prognose | `BA 30 … 03 0F 37 00 00` ✓ |

Bau: `b1.SendWeather2Device()` → `ni/b.z(0x03, 0x30, [low, high, code, temp])`
bzw. `z(0x03, 0x37, …)` → `p5.W(frame)`.

### Rahmenformat – Mode-Byte

`oi/a.d` (statisch) erscheint **zweimal** im Rahmen:

```
oi/a.b():  payloadFrame = [main][oi/a.d][sub][lenHi][lenLo][payload]
oi/a.a():  header        = [BA][d==0 ? 0x20 : 0x21][len][CRC(t|u)][seq] + payloadFrame
```

NormalFrames haben `d = 0` (`0x20`). `d` wird aus **empfangenen** GATT-
Notifications gesetzt (`ki/c.onCharacteristicChanged`: `value[1] & 0x0F`);
Wetter-Frames laufen mit `d = 0x0F` → Header-Byte `0x21`. `idx4/5` = CRC
(`oi/f.t` bei `d==0`, sonst `oi/f.u`), `idx6/7` = inkrementierte Seq-Nummer,
in ACKs zurückgespiegelt. **`0x21` ist also kein Fehler.**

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
9. **`VerifyError` / `NullPointerException` durch eigene Patches.** ART-
   verifiziert methodenweit: alle Pfade, die sich bei einem Label treffen,
   brauchen **identische Registertypen**. In `onResume()` muss `v0` danach
   wieder `String "location"` und `v2` ein `int` sein – sonst crasht die App
   beim Starten (`java.lang.VerifyError: register v0 has type Conflict`).
   Vor jedem Build: App einmal starten und
   `adb logcat -d | grep -E "VerifyError|FATAL EXCEPTION"` prüfen.
10. **Standortdienste prüfen, bevor man an Wetter-Syncs feilt:**
    `adb shell cmd location is-location-enabled` → muss `true` sein.
    `settings put secure location_mode 3` reicht auf Android 16 **nicht**;
    korrekt ist `adb shell cmd location set-location-enabled true`.
11. **`oi/a.d` (Mode-Byte) ändert sich dynamisch** aus empfangenen Frames.
    Header `0x21` statt `0x20` und `idx9 != 0` sind **kein** Fehler und
    bedeuten keinen anderen Befehl – nicht als „Frame kaputt" missdeuten.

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

1. **Bildschirmzeit-Test auswerten** (siehe Abschnitt 4): Build `BadazzFit_ee8.apk`
   trägt `0006` (Byte1 = Sekunden). „10 s" antippen und die Einschaltzeit des
   Armbands stoppen. Im Zweifel auch `02/27` nach einem Watch-Neustart prüfen
   (Wert wird gespeichert, aber nicht angewandt).
2. **Wetter-Test auswerten** (Abschnitt 4b): Zifferblatt sollte Hamburg
   (9.6 °C, 7 Tage) zeigen. Wenn nicht: Standortdienste prüfen (Fallstricke
   10) und nach einem App-Neustart noch einmal nach `03/30`/`03/37` suchen.
3. Ggf. Capability-Flag auch in `UniversalSettingsActivity` (Zeile ~392,
   `xi/d.p`) erzwingen, falls die Zeile dort gebraucht wird.
4. `0004` + `0005` vor jedem Release zurückbauen.
5. Eigenes Zifferblatt (Watchface).
6. Stage-2-Debloat (nach Firebase-Ersatz).
7. Langfristig: eigene App auf den extrahierten Sifli/CRP/KCT-Bibliotheken.

---

## 9. Reproduzierbarkeit

- Patches liegen in `patches/`, Build-Skripte in `scripts/`.
- Roh-Evidenz (BLE-Captures) in `logs/`.
- Decode-Bäume `work/` und `apktool_out/` sind **nicht** im Repo (je ~630 MB,
  46 000 Dateien) – sie lassen sich aus `~/Downloads/BadazzFit.apk` neu
  erzeugen; die Patches sind gegen `apktool_out/` verifiziert.

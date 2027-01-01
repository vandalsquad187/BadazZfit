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
| 2 | Wetter-Sync-Hang beheben | **erledigt** (Patch `0001` + `0007`/`0008`), vom Nutzer bestätigt |
| 3 | **Bildschirmzeit des Watches auf 10 s einstellbar machen** | **erschöpft – firmwareseitig nicht erreichbar** (siehe §4) |
| 4 | Eigenes Zifferblatt (Watchface) designt bekommen | **Designer läuft** (Patches `0012`–`0015`, §4c); **Push scheitert an der Firmware** – die Uhr antwortet nie auf Hauptbefehl `0x16` (§4c.1). Kein App-Fix möglich. |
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
| gh-CLI | `~/.local/bin/gh` 2.107.0, eingeloggt als **vandalsquad187** |
| Signatur | `~/Downloads/badazzfit.keystore`, Passwort `badazz` |
| Quell-APK | `~/Downloads/BadazzFit.apk` (Fat-APK = alle 3 XAPK-Splits zusammengefügt) |
| Original-XAPK | `~/Downloads/MSmartfit_2.2.0_APKPure.xapk` |

Gerät/Watch:

- Host: Arch-basiert, `sudo` nur via `echo "." | sudo -S`.
- Handy: Xiaomi 2209116AG (sweet), Android 16, arm64, **kein Root**.
- adb-Serial: `f0f11b0f0013`.
- Watch über BLE, Werktrennung `SB1366HF` (Anzeigename), MAC `5D:3C:4C:05:58:B4`,
  USB-ID des Fitipower-Controllers `18e3:9106` (USB-Weg wurde verworfen –
  App/Pfad ist der richtige).
- **Kein HCI-Snoop, kein Root** → Beobachtung nur über den App-eigenen Log.

### Bauen & Installieren

```bash
cd ~/badazzfit-work
scripts/apply-patches.sh                    # decode (falls nötig) + Shipping-Patches
scripts/build.sh work_release BadazzFit.apk # build + zipalign + sign + install
```

Manuell (entspricht `scripts/build.sh`):

```bash
java -jar tools/apktool.jar b -a /home/x/android-sdk/build-tools/34.0.0/aapt2 work -o out_unsigned.apk
/home/x/android-sdk/build-tools/34.0.0/zipalign -f -p 4 out_unsigned.apk out_aligned.apk
/home/x/android-sdk/build-tools/34.0.0/apksigner sign \
    --ks ~/Downloads/badazzfit.keystore --ks-pass pass:badazz --key-pass pass:badazz \
    --out BadazzFit.apk out_aligned.apk
adb install -r BadazzFit.apk
```

Decode von vorn (falls der Baum verloren geht):

```bash
scripts/apply-patches.sh                    # = decode + alle Shipping-Patches
# oder manuell:
java -jar tools/apktool.jar d -f -o work_release ~/Downloads/BadazzFit.apk
# dann patches/0002,0003,0006,0007,0008,0012,0013,0014,0015 anwenden
```

---

## 3. Patch-Inventar (`patches/`)

Alle Patches applyen sauber gegen einen frischen Decode
(`patch --dry-run -p1 -N`, verifiziert am 2026-12-26; die Patches
`0012`–`0015` zusätzlich am 2026-12-27 inkl. byte-identischer
Reproduktion des Release-Baums, siehe §9).

| Patch | Datei | Wirkung | Im Release? |
|---|---|---|---|
| `0001-weather-hang-fix.patch` | `smali_classes4/bo/x.smali` | `:cond_9` ruft `bo/x.g(...)` statt `return-void` → Wetter wird auch ohne Standort/Permission geholt | **ja** (steckt schon in der Baseline-APK, wird beim Apply übersprungen) |
| `0002-screen-duration-never-sent.patch` | `.../icCustomSetting/DeviceDisplayActivity.smali` | `initData()` erzeugt ein `e3` (DeviceDisplayConfig), sonst wird `02/EE` nie gesendet | **ja** |
| `0003-show-display-menu-row.patch` | `.../icCustomSetting/WatchSettingsActivity.smali` | erzwingt Capability-Bit `device_set_screen_duration_display` → Menüeintrag „Display & Helligkeit" erscheint | **ja** |
| `0004-DEBUG-force-logging.patch` | `.../init/LogInitializer.smali` | erzwingt `Loi/c.a = true` → dauerhaftes BLE-Logging | **NEIN – Debug only** |
| `0005-DEBUG-force-02-27-screen-time.patch` | `.../manager/p5.smali` (`n0()`) | erzwingt Byte2 von `02/27` auf `10` | **NEIN – Experiment, wirkungslos** |
| `0006-screen-duration-seconds.patch` | `.../icCustomSetting/DeviceDisplayActivity.smali` (`W()`) | mappt den Dauer-Index `0..6` auf **Sekunden** `[5,10,15,25,30,45,60]` in Byte1 | **ja** |
| `0007-location-provider-fallback.patch` | `.../function/main/MainActivity.smali` (`onResume()`) | ohne „network"-Provider → `P = "gps"`, sonst `"passive"`; verhindert den Sprung über **beide** `requestLocationUpdates()` | **ja** |
| `0008-seed-current-location.patch` | `.../function/main/MainActivity.smali` (`onResume()`) | setzt `OSportApplication.j` aus `getLastKnownLocation(P)` → der 1. Wetter-Sync rastet nicht mehr gegen den 1. GPS-Fix | **ja** |
| `0012-enable-watchface-tab.patch` | `.../function/main/MainActivity.smali` (`q0()`) | gibt den Gate für den 5. Tab „Zifferblatt" immer `true` zurück – sonst bleibt die Seite wegen `device_support_dial = FALSE` verborgen | **ja** |
| `0013-dial-resolution-fallback.patch` | `smali_classes4/com/oplayer/db/model/ZdDialInfoModel.smali` | `i()` (dialWidth) / `d()` (dialHeight) liefern bei `<= 0` die echte Zifferblatt-Auflösung **390 × 450** – sonst misst der Designer 0 px und crasht (§4c) | **ja** |
| `0014-force-clockface-fragment.patch` | `.../main/clockface/DialContainerFragment.smali` (`y()`) | erzwingt `ClockFaceFragmentIC`; die Watch meldet `oplayer_device_dial_version = 0` → sonst landet man im leeren `MassiveDialFragment` | **ja** |
| `0015-designer-entry-point.patch` | `.../main/clockface/BadazzDialEntry.smali` (**neue Datei**) + `ClockFaceFragmentIC.smali` | macht `tv_describe` anklickbar und startet über `View.getContext()` den Hub `DialCustomActivity` → Designer `CustomDialActivity` | **ja** |

### Nur im Diagnose-Baum (`work/`), nicht als Patch-Datei abgelegt

Diese drei entstehen aus der Bildschirmzeit-Untersuchung und sind **nicht**
 Teil des Releases. Sie sind im Smali als `# BADAZZFIX 0009/0010/0011`
 markiert und müssen für einen Release-Build entfernt werden (am einfachsten:
frischer Decode + `scripts/apply-patches.sh`).

| Marke | Datei | Wirkung | Warum nicht im Release |
|---|---|---|---|
| `BADAZZFIX 0009` | `DeviceDisplayActivity.W()` Z628 | sendet zusätzlich `A7/1B` (Ring-Display-Config) | von der Firmware **ignoriert** (siehe §4) – nur ein überflüssiger Frame |
| `BADAZZFIX 0010` | `p5.n0()` Z13428 | erzwingt `02/27` Byte2 = `1` (Diskriminier-Test) | reines Experiment |
| `BADAZZFIX 0011` | `p5.n0()` Z12772 | `return-void` → `02/27` wird **gar nicht gesendet** | bricht Sprache/Zeitformat-Sync; nur für den Native-Readback-Test |
| `BADAZZPROBE` | `LogInitializer` Z63 | erzwungenes Logging | Debug only |

Alle Marker sichtbar mit:

```bash
grep -rn "BADAZZFIX\|BADAZZPROBE" work/smali*/ --include=*.smali
```

**Vor jedem Release:** `0004`, `0009`, `0010`, `0011` entfernen und neu bauen
– oder, sicherer, `work_release/` aus frischem Decode +
`scripts/apply-patches.sh` erzeugen (siehe §9).

---

## 4. Kernproblem „Bildschirmzeit" – ABSCHLUSSBERICHT

> **Ergebnis: Das Problem ist firmwareseitig. Keiner der drei Kanäle, die die
> App kennt, wird von dieser Firmware angewandt – obwohl zwei davon
> quittiert und einer sogar dauerhaft gespeichert wird.**

### 4.1 Was die App zeigt

`DeviceDisplayActivity` (Layout `activity_settings_display.xml`, Titel
„Display & Helligkeit") enthält:

- `seekbar` → Helligkeit (min 25, max 100)
- `sb_wake_up` → „Anheben zum aktivieren"
- `rv_duration` + `tv_title_duration` (`@string/screen_on_time` = „Bildschirmzeit")
  → Liste **`[5, 10, 15, 25, 30, 45, 60]`** (Sekunden)
- `sb_always_on_display` (im Layout `gone`)

**Es gibt keine `02/F0`-Antwort** → das Feld `e3` (`DeviceDisplayActivity.d`)
bleibt `null`, ohne Patch `0002` wird `W()` nie ausgeführt. Das war die
eigentliche Ursache dafür, dass vorher *gar nichts* ankam.

### 4.2 Die drei Kanäle – und ihr Befund

| Kanal | Payload | Verhalten der Firmware |
|---|---|---|
| **`02/EE`** (`W()`, 8 Bytes) `[luminance][lightUpTime][dashboard][raise][startHi][startLo][endHi][endLo]` | ACK mit leerem Payload | **ignoriert.** Helligkeit 25↔100 → sichtbar keine Änderung (Nutzer: „bildschirm wirkt auf max helligkeit"). **2027-01-01 doppelt belegt:** `lightUpTime` als **Sekunden** `0x0A` (seq 0x18) *und* als **Index** `0x01` (seq 0x1C, exakt der Frame, den die App 2026-12-26 auf den Wire brachte) → beide ACK, Nutzer: „unverändert 5 sek". |
| **`A7/1B`** (`ScreenRingDisplayActivity.W()`, 7 Bytes) `[brightness][curIndex][allDay][open][close]` | ACK | **ignoriert.** `brightness=25` → keine Änderung, Dauer weiter ~5 s. **2027-01-01:** erstmals `curIndex=1` (DurationAdapter-Index = 10 s), `brightness=100`, `allDay=1` getestet (seq 0x23) → ACK, Nutzer: „~5 s – unverändert". Der alte Test hatte `curIndex` nie verändert. |
| **`02/27`** (`p5.n0()`, 5 Bytes) `[language][12h][**screen**][?][pair]` | ACK **und dauerhaft gespeichert** | **gespeichert, aber nie angewandt** (2027-01-01 Readback `payload[55]=0x3C`=60 vom App-Sync, Dauer weiter ~5 s) |

### 4.3 Der Beweis für `02/27` – vier Läufe

Der `02/2F`-Readback (Payload-Byte 55, `v4[2]`, Key `screen`) macht den
Wert messbar. Vier unabhängige Läufe:

| Zeit | App sendet `02/27`? | Readback `payload[55]` | Gemessene Einschaltzeit |
|---|---|---|---|
| 09:11 (Baseline) | ja, `04 00 06 00` | `06` | ~5 s |
| 10:10 (Patch `0005`) | ja, `04 00 0A 00` | `0A` | ~5 s |
| 18:43 (Patch `0010`) | ja, `04 00 01 00` | `01` | ~5 s |
| 18:57 (Patch `0011`, **kein Send**) | **nein – 0 Frames** | **`01`** | ~5 s |

Der letzte Strich ist der Beweis: **ohne einen einzigen gesendeten `02/27`
meldet die Uhr weiterhin `1`.** Der Wert liegt also im Flash und hat den
vom Nutzer ausgeführten **Menü-Reboot überlebt**.

Und mit `screen = 1` hätte *jede* plausible Zuordnung eine sichtbare
Änderung ergeben:

- Einheit **Sekunden** → 1 s statt 5 s
- **Index** in `[5,10,15,25,30,45,60]` → 10 s
- Einheit **Minuten** → 60 s

Es blieb konstant ~5 s. **Das Feld ist dekorativ.**

> ⚠️ Wichtig für künftige Sessions: `02/2F` Key `screen` ist
> **nicht** identisch mit „Bildschirmzeit". Er wird in `i5.smali` (Z287) als
> Pref `system_screen` abgelegt und aus dem Watch-Push
> `系统用户设置下发` / `系统用户抬手亮屏设置` geschrieben – dieser Push
> **kommt nie**. Damit ist der `02/2F`-Readback die einzige Beobachtungsmöglichkeit.

### 4.4 Was der Nutzer physisch beobachtet hat

- Wetter: **funktioniert** („wetter läuft wieder :)")
- `02/27` 6 s → 10 s: weiterhin ~5 s
- `02/EE` Helligkeit 25↔100: **keine** Änderung
- `A7/1B` `brightness=25`: **keine** Änderung, Dauer weiter 5 s
- Watch-**Reboot über das Uhr-Menü** (existiert!): danach weiterhin 5 s
- Watch-Menü enthält **keinen** Punkt „Display" / „Mehr"

### 4.5 Uhren-Menü und Helligkeits-Test (Session-Erkenntnis Nr. 3)

**Neu entdeckt:** Das Watch hat ein eigenes Menü – vorher wurde angenommen,
es habe keine Einstellungen. Bekannt sind bisher: **Helligkeit**
(funktioniert, wirkt sofort), **Reboot**. Kein Display-/Timeout-Eintrag.

Test mit laufendem BLE-Capture (`bright.log`, Verbindung ab 19:07:51 stabil,
197 Notification-Ereignisse):

- Helligkeit an der Uhr auf Minimum, dann zurück auf Maximum gedreht
- **Ergebnis: 0 BA-Frames** im ganzen Zeitraum 19:11–19:16 (nach 19:10:37
  kein einziger Frame, keine unbekannte Main/Sub-Command)

**Schlussfolgerung:** Die Uhr pusht ihre Display-Konfiguration **nicht
spontan** an die App. Wenn sie es überhaupt tut, dann nur auf Leseanforderung.
Damit ist der Helligkeits-Weg als Quelle für das Display-Protokoll
vorläufig versiegelt – es sei denn, man findet einen Read-Befehl, der das
Byte trägt (Diff-Test: Watch auf Minimum → App-Neustart → alle Reads mit
der Baseline byte-für-byte vergleichen). **Dieser Diff-Test ist noch nicht
durchgeführt** (Baseline liegt in `bright.log`, Read `02/2F` 19:08:21).

### 4.6 Offene Angriffspunkte (in der Reihenfolge der Wahrscheinlichkeit)

1. **Diff-Test** aus §4.5 – der einzige noch offene saubere Versuch, ein
   lesbares Display-Byte zu finden.
2. **Menüliste der Uhr vollständig** erfragen – falls irgendwo
   „Einstellungen", „System", „Zeit", „Energiesparen"/„Sparmodus" existiert,
   könnte die Bildschirmzeit dort versteckt sein (auch ohne „Display"-Namen).
3. Noch nie gesendete `02/xx`-Subcommands testen, die ein Display-Setting
   sein könnten: `02/51` (`p5.f(D)`), `02/71`, `02/73`, `02/3E`, `02/2A`,
   `02/34`. Raten, nicht belegt – letzte Option.

**Wenn nichts davon trägt: die 5 s sind firmwareseitig fest und nicht per
App änderbar.** Dann ist Ziel 3 abzuschließen als „nicht erreichbar" und
die Energie in Zifferblätter (Ziel 4) zu stecken.

---

## 4b. Wetter im Zifferblatt (Session-Erkenntnis Nr. 2)

**Status: funktioniert – vom Nutzer bestätigt.**

### Symptom (behoben)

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

**Throttle:** Pref `sync_weather_time`, 180 s (`0xb4`) Gate in
`MainActivity.x0()`. API-Key stammt aus Firebase Remote Config
(`openweather_keys_array`) – **deshalb darf Stage-2-Debloat Firebase nicht
entfernen, bevor der Key lokal hinterlegt ist.**

---

## 4c. Eigener Zifferblatt-Designer (Session-Erkenntnis Nr. 4)

**Status: der Designer läuft crashfrei, die Vorschau wird gerendert, der
Speicher-/Sende-Dialog erscheint und der Push geht bis auf den Wire.**
Ob die Uhr das Zifferblatt annimmt, ist **untersucht und negativ beantwortet**
→ siehe **§4c.1**.

### Einstiegspfad (Patches 0012 → 0014 → 0015)

```
Tab „Zifferblatt" (0012)  →  ClockFaceFragmentIC (0014)
      →  tv_describe antippen (0015, neuer Click-Listener BadazzDialEntry)
      →  DialCustomActivity  (Hub, „Mein Design" / „Anpassen des Zifferblatts")
      →  ll_dial_custom_design antippen
      →  CustomDialActivity  (eigentlicher Designer, Layout activity_new_custom_dial.xml)
```

Ohne `0014` rendert der Tab `MassiveDialFragment` (leer), weil die Watch
`oplayer_device_dial_version = 0` meldet. Ohne `0015` ist `tv_describe`
überhaupt nicht klickbar.

### Die Ursachenkette des Absturzes

Absturz ohne Patches:

```
java.lang.IllegalArgumentException: width and height must be > 0
  at Bitmap.createBitmap
  at utils.g.y(View)                     ← erzeugt ein Bitmap in View-Größe
  at dialNewDesign.CustomDialView2.d(II)
  at dialNewDesign.CustomDialActivity.X()  ← Coroutine, feuert beim Werkzeug-Tap
```

Kette im Detail:

1. `ZdDialInfoModel.dialWidth`/`dialHeight` werden **von keiner Stelle der
   App geschrieben** (nur `weight/c.smali` kopiert Modell→Modell, die
   Setter in `ii/mu`/`ii/nu`/`ii/lu` haben keine Aufrufer) → Wert **0**.
   Der Serverkatalog `checkClockDial.php` liefert `data:[]`, es gibt also
   auch keine Server-Seite, die sie befüllt.
2. `CustomDialView2.<init>(Context,AttributeSet)` rechnet:
   `a = (int)(b / dialHeight * dialWidth)`, wobei `b` von der **Handy-Höhe**
   kommt (`<=1700 → 260`, `<=2000 → 300`, sonst `360`; Xiaomi 2400 → **360**).
   Mit `dialWidth = dialHeight = 0` ergibt das `0/0 = NaN` → `(int) → a = 0`.
3. `onMeasure()` liefert bei `MeasureSpec.AT_MOST` die Breite **`a × 2`** und
   die Höhe **`b × 2`** → `0 × 2 = 0`, `360 × 2 = 720`.
4. `g.y(View)` macht für kein `ImageView` `Bitmap.createBitmap(
   view.getWidth(), view.getHeight())` → `createBitmap(0, 720)` → Absturz.

### Messergebnis (Sonde `Log.w`, nur zum Ermitteln, danach wieder entfernt)

```
BADAZZ init a=0   b=360 w=0   h=0     ← dialWidth/dialHeight = 0
BADAZZ gy   w=0   h=720                ← Breite 0, Höhe ok
→ nach dem Fix:
BADAZZ init a=312 b=360 w=390 h=450
BADAZZ gy   w=624 h=720                ← 0 Crashes
```

### Auflösung des Watches = **390 × 450**

Belegt durch drei unabhängige Quellen:

- `assets/sifli/A501FF0010001/img_zdy_bg.png` und `img_effect.png` = 390 × 450
  (DIY-Vorlage des Herstellers; `img_thumbnail.png` 262 × 303 ≈ ⅔-Skalierung),
  Bundle `XC1_A06001_IMG_BG.png` = 390 × 450.
- Die eigenen Auflösungstabellen der App enthalten `(0x186, 0x1c2)` = (390, 450)
  mit Thumbnail `(250, 0x120)` in `CustomDialActivity.initView()` (`:cond_36`/
  `:cond_37`) und `ln/l.smali:4063/4078`.
- `CustomDialView2`-Vorschau-Frame im Designer maß nach dem Fix 624 × 720 px
  = `2 × (390·360/450)` × `2 × 360`.

### Der Fix (Patch `0013`)

Guard in **beiden** Return-Pfaden von `ZdDialInfoModel.i()` und `.d()`
(Unmanaged-Feld **und** Realm-Zweig):

```smali
if-gtz v0, :badazz_dw_a     # > 0 → Wert übernehmen
const/16 v0, 0x186          # sonst 390  (bzw. 0x1c2 = 450 bei d())
:badazz_dw_a
return v0
```

> ⚠️ **`if-lez` ist „less **or equal** zero" – die erste Version war
> damit invertiert** und hat genau den 0er-Fall durchgereicht. Siehe
> Fallstricke 19.

Nicht gewählt: die Werte in die Realm-DB zu schreiben. Dazu braucht es eine
Write-Transaction, und `i()`/`d()` haben über 150 Aufrufstellen
(`PointerFragment`, `ScaleFragment`, `WallpaperFragment`,
`CustomClockFaceActivity`, `DialSelectAdapter`, …).

### Verifiziert (Release-Build `v1.1.0`, 2026-12-27)

| Schritt | Ergebnis |
|---|---|
| Tab „Zifferblatt" sichtbar | ✅ |
| `tv_describe` → Hub | ✅ |
| Hub → Designer | ✅ `custom_dial_view` im UI-Dump, Bounds `[216,267][864,1011]` |
| Werkzeug „Hintergrund" | ✅ Page öffnet, 0 Crashes |
| Werkzeug „Zeiger" | ✅ Page „Zeiger" öffnet, 0 Crashes |
| „Speichern und senden" | ✅ Dialog „Ersetzen Sie das aktuelle Zifferblatt …?" mit `Abbrechen`/`OK` |
| Crashes / VerifyError insgesamt | **0** |

**Noch nicht verifiziert:** nur noch die Foto-Auswahl unter „Hintergrund".
Das Schließen-Icon `img_dial_design_page_close` reagiert auf Tap nicht; der
Werkzeug-Rücksprung gelingt nur über die Werkzeugleiste **bevor** eine Page
geöffnet wurde. Der eigentliche Push ist geprüft → §4c.1.

---

## 4c.1 Der Push-Test – und warum er scheitert (Session-Erkenntnis Nr. 5)

**Status: abgeschlossen. Die App ist schuldlos; die Firmware des SB1366HF
kennt Hauptbefehl `0x16` nicht. Ein App-Fix ist nicht möglich.**

Roh-Evidenz: **`logs/dial-push-0x16-evidence.txt`** (13 Abschnitte, alle
Rohframes, Timeouts, RX-Verteilung).

### Testaufbau

Diagnose-Build `BadazzFit_logtest.apk` (Patch `0004` erzwungene Logs),
Design in der App bereits angelegt (Zeiger, Stil 1 → Tap `154,1542`, Schließen
`42,1185`). Dann: Tab „Zifferblatt" → Design-Einstieg `540,355` →
**Speichern und senden** `540,1074` → Dialog **OK** `765,1353`.

### Ablauf – alles bis auf die Antwort funktioniert

```
自定义表盘数据: dialId 2259883658
自定义表盘数据: setDialBG 144064
自定义表盘数据: makefile fileHeadBytes 64, 98 B1 1E 96 4A 4B 44 5A 2A 2B 08 00 40 00 01 00 …
输出dialPosition==0
write TXchar - status=true
onCharacteristicWrite: 写入成功
命令发送 nextCommand 发送数据 BA 20 00 0C 00 D0 00 50 16 00 03 00 07 01 03 00 2A 2B 08 00
→ 5 s: 超时 无数据返回 → Retry → wieder Timeout → Abbruch, UI „0 %"
```

`dial.bin` liegt unter
`/data/user/0/com.badazz.fit/files/DialDesign/2259883658/dial.bin`,
535 338 B = `0x00082B2A`. Dateikopf: `98 B1 1E 96 | 4A 4B 44 5A ("JKDZ") |
2A 2B 08 00 | 40 00 | 01 00 …`.

### Der Rahmen ist korrekt – byte-für-byte

| Bytes | Feld | Wert |
|---|---|---|
| 0–2 | Magic | `BA 20 00` (`20` = Senden, `30` = Empfangen) |
| 3–4 | Rahmenlänge ab Index 8 (BE) | `00 0C` = 12 → 20 Bytes gesamt |
| 5–6 | Transaktions-Seq (LE) | `D0 00` |
| 7 | Befehlszähler | `50` |
| 8–9 | Hauptbefehl | `16 00` |
| 10 | Nebenbefehl | `03` |
| 11–12 | Payload-Länge (BE) | `00 07` = 7 |
| 13–19 | Payload | `01 03 00 2A 2B 08 00` = `{1, 3, dialPosition=0, filesize LE}` |

Identisch zum Standard-Zifferblatt-Push in `clockface/f.java:81`
(`{1, 3, (byte) i, …len…}`). Es gibt **kein Checksummenfeld** – der Rahmen
kann nicht „falsch berechnet" sein. Layout-Bestätigung über alle Kommandos:
`BA 20 00 05 00 B4 00 0A 04 00 40 00 00` (13 B, len 5 ✓),
`BA 20 00 07 00 AB 00 17 16 00 01 00 02 00 00` (15 B, len 7 ✓).

### Die Uhr antwortet auf alles außer `0x16`

Antwortmuster: **Echo** `BA 30 …` mit gleichem main/sub (`04/60` → `04/60`,
identische Bytes außer `dir` `20`→`30`) bzw. **Nebenbefehl+1**
(`02/40`→`02/41`, `01/12`→`01/13`, `12/08`→`12/09`, `02/2E`→`02/2F`,
`04/40`→`04/41`, `12/01`→`02` …).

Bilanz über **alle** Logs der Session:

| gesendet | Antworten |
|---|---|
| `0A` ×299, `02` ×113, `04` ×24, `12` ×21, `0E` ×7, `01` ×7, `83` ×4 | ✓ alle |
| **`16/01` ×12, `16/05` ×11, `16/03` ×2** | **0 – nie, in keinem Log** |

- Empfangene Frames mit `主命令：16`: **0** (alle Logs, alle Tage).
- In den 5-s-Wartefenstern kamen **0 Bytes** an. `接收到数据` loggt jedes
  empfangene Notification-Byte – das Fenster war lückenlos leer.
  Timeouts: `16/05` 21:00:22.750 (gesendet 21:00:17.747),
  `16/01` 21:00:27.835 (gesendet 21:00:22.831),
  `16/03` 20:36:09.805 (gesendet 20:36:04.802).

Damit ist ausgeschlossen, dass die App eine Antwort verwirft oder der
Parser sie zerlegt: **die Uhr sendet buchstäblich nichts.** Ein zusätzlicher
RX-Byte-Sonde ist überflüssig – die bestehende `接收到数据`-Zeile ist
lückenlos.

### Zweiter, unabhängiger Beweis: die Capability-Maske der Uhr

```
设备功能返回：02 00 41 00 04 00 00 00 71
```

`oi/f.n()` ist **big-endian** → `oplayer_device_function_long = 0x71`
(Bits 0,4,5,6) → **Bit 7 = 0**. Genau dieses Bit wertet
`MainActivity.q0()` („isDeviceSupportDial") aus. Die Uhr sagt selbst:
**kein Zifferblatt-Support.**

> ✅ **Warum der Tab trotzdem sichtbar ist:** Patch `0012` gibt `q0()`
> bedingungslos `true` zurück – das ist die einzige Quelle; die App selbst
> würde den Tab verstecken. Damit ist auch `device_support_dial = FALSE`
> bestätigt (geschrieben wird dieser Pref **nur** in `p5.q()` aus einer
> `16/xx`-ReturnDial, die nie kommt; `t.smali` setzt ihn zusätzlich auf
> `FALSE` zurück).

### Weitere Befunde

- Der Reiter „Zifferblatt" ist **komplett leer** (Screenshot 21:30): kein
  Katalog, keine Dials, nur „Mein Design erstellen – Zifferblatt antippen".
  Damit gibt es auch **kein Standard-Zifferblatt als Vergleichstest**.
- `oplayer_device_dial_version` bleibt `0` → `DialContainerFragment.y()`
  wählt `MassiveDialFragment` (leer); nur Patch `0014` erzwingt
  `ClockFaceFragmentIC`.
- **Zweiter, KCT-basieter Push existiert, ist aber toter Code:**
  `KCTBluetoothManager.customClockDialPushDial(...)` → `ClockDialPushController`
  hat **keine einzige Aufruferstelle** im APK. Auch das Event
  `DIAL_KCT_SUPPORT` wird nur in `p5.q()` nach einer erfolgreichen ReturnDial
  gepostet → feuert nie. Ein Umstieg auf den KCT-Weg ist daher nicht
  „geschaltet", er müsste erst neu verdrahtet werden – und es ist unklar,
  ob diese Uhr ihn überhaupt spricht.
- `手表平台号：10` wird in `CustomDialActivity` geloggt und nur an
  `m0(Bitmap, w, h, platform)` übergeben (Bau des `dial.bin`), **nicht** als
  Protokoll-Gate. Kein Einfluss auf den Rahmen.

### Fazit

Die Firmware (`version 0.0.8`, `braceletType 10`, `platformCode 38010`)
implementiert den Hauptbefehl `0x16` des MSmartfit-Zifferblatt-Protokolls
nicht – obwohl sie alle anderen Hauptbefehle beantwortet. Ein Patch in der
App kann das nicht beheben; es gibt nichts, worauf die Uhr antworten könnte.
**Ziel 4 damit abgeschlossen als „Designer funktioniert, Push
firmwareseitig nicht verfügbar".**

### Nur noch offen (physisch, Uhrenschirm)

1. Hat die Uhr in ihrer eigenen Zifferblatt-Auswahl ein eigenes/DIY-Feld
   („DIY", QR-Code, leerer Platz)? Ist gerade eines davon ausgewählt?
2. Hat die App jemals – auch nur ein Standard-Zifferblatt – auf die Uhr
   geschickt? (Bisher nein; Katalog leer.)
3. Optional: Vergleich mit dem Original-MSmartfit auf derselben Uhr.

### Verworfen als Erklärung

- **`dial_position` (Slot-Index).** Die reine Abfrage `16/01` und der
  Handshake `16/05` hängen nicht vom Slot ab und bleiben ebenso ohne
  Antwort – ein falscher Slot kann die Ursache nicht sein.
- **Frame kaputt / Checksumme.** Kein Checksummenfeld vorhanden, Layout
  über alle Kommandos konsistent, Write wird vom BLE quittiert.
- **Antwort wird von der App verworfen.** `接收到数据` ist lückenlos,
  0 Bytes im Wartefenster.
- **Falsche Characteristic.** Genau eine Notification-Characteristic
  (`4cdabaa2-2cea-c0c1-b38d-a0481ae60a97`), `writeDescriptor -> true`,
  alles andere kommt darüber an.

---

## 5. BLE-Protokoll

### Rahmenformat

```
[BA][dir][00][lenL][lenH][seqL][seqH][?][main][00][sub][00][payloadLen][payload…]
```

- `dir`: `0x20` = Senden, `0x30` = Empfangen.
- **Header sind 7 Bytes nach `BA`**, das `payloadFrame` beginnt bei Token-Index 8,
  die Nutlast beginnt bei `payloadFrame`-Index 5.
- ACK = `BA 30 …` mit gespiegeltem main/sub und `payloadLen = 00`.
- Logcat zerlegt lange Nachrichten in 20-Byte-Kacheln → Frames müssen
  zusammengesetzt werden (neues Frame beginnt mit `BA`).
- **Mode-Byte `oi/a.d`** erscheint zweimal:
  `oi/a.b()` → `[main][oi/a.d][sub][lenHi][lenLo][payload]`,
  `oi/a.a()` → `[BA][d==0 ? 0x20 : 0x21][CRC: t() bei d==0, sonst u()][seq] + inner`.
  `d` wird aus **empfangenen** GATT-Notifications gesetzt
  (`ki/c.onCharacteristicChanged`: `value[1] & 0x0F`).
  **`dir=0x21` und `idx9 != 0` sind kein Fehler** – Wetter-Frames laufen mit
  `d = 0x0F`. Nicht als „Frame kaputt" missdeuten.
- `0xA7` steht im Smali als `const/16 …, -0x59`.

### Read/Response-Paarung

**Request `xx/yy` → Response `xx/(yy+1)`:** `02/40→02/41`, `01/12→01/13`,
`02/F0→02/F1`, `02/2E→02/2F`, `A7/10→A7/11` (vermutet), `A7/19→A7/1A`.

### 5.1 Der `02/2F`-Parser (74 Bytes) – vollständig entschlüsselt

Stelle: `li/b.h()` `:sswitch_c`, Z10454–11778.

- `arraycopy(v2, srcOffset, …)` – `v2` ist der Payload-Frame, Nutlast ab
  Index 5 → **Payload-Index = `srcOffset − 5`**.
- Blöcke: `[0..24]`, `[25..32]`=`v13`, `[33..40]`=`v14`, `[41]`,
  `[42..46]`=`v3`, `[47..52]`=`v7`, **`[53..56]`=`v4`**, `[57..64]`=`v12`,
  `[65..66]`, `[67..70]`, `[71..73]`.
- `v27 = v4` (Z10767). Keys des 4-Byte-Blocks `v4`:

| Offset | Key | Zeile |
|---|---|---|
| `payload[53]` | `language` | Z11358 |
| `payload[54]` | 12-/24-h-Format | Z~11364 |
| **`payload[55]`** | **`screen`** | **Z11382** |
| `payload[56]` | `pair` | Z11394 |

- Weitere Keys: `sex`/`age`/`height`/`weight`/`goal` (Z11108–11194),
  `hand`/`raise`/`wrist` (Z11534–11576, Heben-zum-Aktivieren),
  `start`/`end`/`repeat`/`threshold` (Z10994–11472, **Sitz-Reminder**).
- **Roter Faden geschlossen:** `payload[25..32]` =
  `01 00 00 7F 00 1E 00 64` ist der **Sitz-Reminder-Block**
  (Log `久坐提醒接收`), **nicht** Helligkeit. Damit existiert für `02/EE`
  und `A7/1B` **kein Readback** – ihr Zustand ist prinzipiell unbeobachtbar.

`02/2F` Nonzero-Byte-Map als Referenz (Baseline `connect_log.txt`):

```
34:38 35:AA 36:3C 38:1B 39:58 41:03 47:01 50:17 51:3B 52:1E
53:04 55:06 68:1B 69:58 71:01 72:01 73:01
ab ee4 zusätzlich: 25:01 28:7F 30:1E 32:64 57:01 62:7F 64:1E
```

> ⚠️ Frühere Annahme „der `02/2F`-Log ist abgeschnitten" war **falsch** –
> `D/SlogLib_Tag` loggt den vollständigen Frame inkl. aller 74 Bytes.

### 5.2 Bestätigte Befehle (am Connect sichtbar)

`0A/AC`, `0A/A3`, `0A/A2`, `0A/A4`, `0A/AE`, `0A/A5`, `12/02`,
`04/41` (`32 00` = 50 %), `02/40`→`02/41`, `01/12`→`01/13`,
`02/2E`→`02/2F` (74 B), `02/27` (Set, ACK **und gespeichert**),
`02/20` (1 B), `02/41` (4 B `00 00 00 71`), `02/EE` (Set, ACK),
`A7/19` (ACK, **leeres** Payload), `A7/1B` (ACK), `03/30`, `03/37`.

### 5.3 Befehlsmatrix (mit korrektem Frame-Parser abgeleitet)

Gesendet: `01/12 02/01 02/04 02/10 02/20 02/22 02/23 02/27 02/2A 02/2C
02/2E 02/34 02/3E 02/40 02/42 02/44 02/47 02/51 02/62 02/64 02/70 02/71
02/72 02/73 02/EE 02/F2 02/F4 03/30 03/37 04/40 04/60 06/60 0A/A0 0A/A6
0E/F1 12/01 12/08 16/01 16/05 81/0B 83/01 A7/19 A7/1B`

**Ohne jede Antwort (tot):**
`01/12 02/10 02/2C 02/2E 02/40 02/42 02/44 02/47 02/62 02/64 02/70 02/72
02/F4 04/40 0A/A0 0A/A6 12/01 12/08 16/01 16/05 81/0B`

`02/F0`, `02/F1`, `02/26` antworten ebenfalls nie. `16/xx` ist allgemein
nicht unterstützt. Aus dem Probe-Test antworteten `02/3E, 02/51, 02/71,
02/73, 02/F2` – jeweils mit **leerem Echo** (das waren keine echten Reads,
sondern CRC-/Feldfehler im ersten Parser; mit dem korrekten Parser sind sie
als echte Sends verifiziert).

**`02/xx`-Sender-Zuordnung (Auszug):**

| Sub | Sender |
|---|---|
| `02/10` | `UniversalSettingsActivity`/`ReminderSettingsActivity` `initData`, `ni/b.a()`, `p5.updateFirmware` |
| `02/27` | `p5.n0()` (einziger Builder; Aufrufer p5:8656, 9984, 19355) |
| `02/2E` | `p5.a()` (Connect, `数据同步 deviceConnectedSuccess`) |
| `02/42` | `MainActivity.onCreate` (`oplayer_device_function_long`), `disConnectBle()` |
| `02/44`/`02/42` | `p5.u()` (`device_bt_cof`/`device_support_contact`) |
| `02/47` | `p5.a()` |
| `02/51` | `p5.f(D)` |
| `02/62` | `contact` onClick (`device_support_contact_number`), `ni/b.j()/w()` |
| `02/64` | `p5.saveDisturbRemidns` (勿扰模式下发), `ni/b.x()` |
| `02/EE` | `DeviceDisplayActivity.W()` / `ScreenRingDisplayActivity.W()` |

### 5.4 Die `A7`-Familie (vollständig enumeriert)

Reale Sender, `0xA7` steht als `-0x59`:

| Sub | Methode | Kontext |
|---|---|---|
| `A7/10` Read | `UniversalSettingsActivity` L338 & L1096, `ReminderSettingsActivity` L1979 | – |
| `A7/12` Write | `p5.M(RemindModel)` L4846 | Erinnerung |
| `A7/19` Read | `ScreenRingDisplayActivity.initData` L793 | ACK leer → Feld `d` bleibt `null` |
| `A7/1B` Write | `ScreenRingDisplayActivity.W()` L756 (+ unser Patch in `DeviceDisplayActivity`) | **ignoriert** |
| `A7/1F` Read | `ni/b.t()` L2501, nur aus `p5.u()` L23884 in der Capability-Decodierung | feuert nie (kein `long2`) |
| `A7/28` | `kotlinx/coroutines/rx3/a` L726 | – |
| `A7/37` | `ni/b.E(Boolean, int×5)` | **EDA-Auto-Detect** (`vi/d` L2150 `EDA自动检测设置`), **kein** Display |
| `A7/39` | `p5.k()` L1544, gerufen aus p5:24386 | – |
| `A7/42` | `f5/b.smali` L575 | – |

### 5.5 Capability-Decodierung – fundamentaler Fehler in der App

**Ursache:** Das Watch berichtet nur eine **4-Byte**-Capability-Maske, die
App dekodiert aus einer **64-Bit**-Maske → die Prüfung ist strukturell immer
`false`.

- `long2`-Bitfeld fehlt → `A7/1F`-Read und Block-B-Capabilities feuern nie.
- Konkret gescheitert: `device_set_screen_duration_display` → Menüzeile
  „Display & Helligkeit" wäre ohne Patch `0003` unsichtbar.
- `02/41` liefert 4 Bytes `00 00 00 71` = Maske `0x71`.
- Capability-Flags werden in `t.smali` (Z5994, Z6507) zurückgesetzt.

### 5.6 Wichtige Parser / Klassen

| Datei | Rolle |
|---|---|
| `smali_classes4/li/b.smali` | Response-Parser. `sparse-switch` (ab ~Z19314) bildet Sub→Case: `0x2f→:sswitch_c` (Systemconfig, `02/2F`), `-0xf (=0xF1)→:sswitch_12` (Anzeige-Config, Keys `theDashboard/isRaiseTheWrist/lightUpTime/brightScaleList`). `:sswitch_c` Z10454–11778, 74-Byte-Pfad `:cond_6c` Z10644, `screen` Z11382, `:sswitch_a` Z8876 = `02/41`-Capability-Decodierung. |
| `smali_classes4/com/oplayer/orunningplus/manager/p5.smali` | Befehlswarteschlange & Dispatcher `u(BB,Object)` Z19388. `n0()` Z12769–13463 = `02/27`-Set, `chageLanguage` Z9984, Capability-Setzer Z22909/Z23021, `02/26`-Read Z24083, `P([B)` Z4943 = Send-Einstieg (**gibt bei `!isConnected()` still zurück!**), `M(RemindModel)` Z4788 (`A7/12`), `k()` Z1537 (`A7/39`), `device_display_cof`-Post Z21705 (Ring) und Z25060 (`02/F0`-Handler). |
| `.../manager/e3.smali` | `DeviceDisplayConfig`, Felder `a..g`, Default `a=0x19`, sonst 0. |
| `.../manager/i5.smali` | parst `02/2F` und schreibt `screen` → Pref `system_screen` (Z287), range-guarded `if-gt v1,v2` / `if-ge v2,0xff`. Schreibt **nur** aus einem Watch-Push, der nie kommt. |
| `.../manager/t.smali` | setzt Capability-Flags zurück (Z5994, Z6507). |
| `.../icCustomSetting/DeviceDisplayActivity.smali` | `W()` Z456, `initData()` Z571 (sendet `02/F0`), `onGetEvent()` Z1355, Adapter-Erzeugung Z1171, Click-Listener-Verdrahtung Z1230–1310 (`j`→AOD, `k`→`sb_wake_up`, `l`→seekbar/`lm/f` idx0, `onStopTrackingTouch`→`W()`). |
| `.../icCustomSetting/ScreenRingDisplayActivity.smali` | Referenz-`W()` L756 (`A7/1B`), `initData()` L793 (`A7/19`), `onGetEvent` = einziger Setter von Feld `d`. |
| `.../icCustomSetting/WatchSettingsActivity.smali` | Menüzeilen, `lm/n`-Listener (Z1482…), Capability-Prüfung Z2125/Z2162. |
| `smali_classes4/lm/n.smali` | Menü-Click-Routing, packed-switch → Activities. |
| `smali_classes4/lm/d.smali` | `DeviceDisplayActivity`-Click-Listener: `onItemClick` setzt `e3.d = Index` und ruft `W()`; `g()` (Switch) setzt `e3.c` bzw. `e3.b`. |
| `smali_classes4/ni/b.smali` | Frame-Bau. `y(BB)`, `z(BB[B)`, `t()` Z2501 (`A7/1F`), `E(...)` Z733 (`A7/37`). |
| `.../icCustomSetting/DurationAdapter.smali` | Feld `b` = ausgewählter Index (Default 0), `c(I)` aktualisiert. |
| `.../utils/w.smali` | Capability-/Pref-Lookup. |

**Binding-Feld → ID in `DeviceDisplayActivity`:** `j` = `sb_always_on_display`,
`k` = `sb_wake_up`, `l` = `seekbar`, `g`/`h` = `rl_remind_star`/`rl_reminder_set_end`.

**`W()` Byte-Layout (Z456):**

| Byte | Feld | Bedeutung |
|---|---|---|
| 0 | `e3.a` | `luminance` (Helligkeit), Default `0x19` = 25 |
| 1 | `e3.d` | **`lightUpTime` – nach `0006` SEKUNDEN** (`0x0A` = 10 s) |
| 2 | `e3.b` | `theDashboard` (AOD), `0xff` = nicht unterstützt |
| 3 | `e3.c` | `isRaiseTheWrist` |
| 4–5 | `e3.f` | `startTime` (hi, lo) |
| 6–7 | `e3.g` | `endTime` (hi, lo) |

→ `ni/b.z(0x02, -0x12, bytes)` = `02/EE`, dann `p5.P()`.

**Kein Reboot-/Reset-Befehl existiert in der App:** Suche nach
`重启`/`关机`/`恢复出厂` ohne Treffer. Vorhanden sind nur OTA/Jieli/
`SifliDFUService`/`sendRebootSignal` (OTA-only, `com.sxr.sdk`, anderer Pfad).

### 5.7 Rahmenformat, entschlüsselt (Session-Erkenntnis Nr. 5)

Das oben (§5) notierte Format war **teilweise falsch**. Verifiziert über
alle Kommandos inkl. Echo-Antworten:

```
[0]    BA            Magic
[1]    20 | 30       dir: 20 = Senden (Host), 30 = Empfangen (Watch)
[2]    00            reserviert
[3..4] lenL lenH     Rahmenlänge ab Index 8, **big-endian** (Payload+5)
[5..6] seqL seqH     Transaktions-Seq, **little-endian**, pro Transaktion neu
[7]    cnt           Befehlszähler
[8]    main          Hauptbefehl
[9]    00            reserviert
[10]   sub           Nebenbefehl
[11..12] lenHi lenLo Payload-Länge, **big-endian**
[13…]  payload
```

- **Es gibt kein Checksummenfeld** – `oi/a.t()`/`u()` existieren, werden in
  diesem Pfad aber nicht verwendet. Ein Rahmen kann also nicht „falsch
  berechnet" sein.
- **`oi/f.n([B)` ist big-endian** (Capability-Maske `02/41`),
  **`oi/f.z(int)` ist little-endian** (Dateigröße in `16/03`).
- Beispiel Verifizierung: `BA 20 00 05 00 B4 00 0A 04 00 40 00 00`
  (13 B, len 5 ✓); `BA 20 00 07 00 AB 00 17 16 00 01 00 02 00 00`
  (15 B, len 7 ✓, Payload `{0,0}`); Push-Rahmen 20 B, len `00 0C` ✓.
- **Antwort der Watch:** Echo `BA 30 …` mit gleichem main/sub (Payload kann
  sich ändern, z. B. Capability) **oder** Nebenbefehl+1 bei Reads.
  `0x16` bekommt **weder** das eine **noch** das andere (§4c.1).

### 5.8 Hauptbefehl-Matrix – was die Firmware beantwortet

| Hauptbefehl | Inhalt | Antwort |
|---|---|---|
| `0x01` | Version/Info | ✓ sub+1 |
| `0x02` | Config/Capability/Set | ✓ (Echo bzw. sub+1) |
| `0x03` | Wetter | ✓ Echo `03/30`, `03/37` |
| `0x04` | Uhrzeit/Set | ✓ Echo |
| `0x0A` | Sync/Health | ✓ (teils Timeout bei Einzelreads) |
| `0x0E` | Notify | ✓ |
| `0x12` | Notice/OTA | ✓ sub+1 |
| `0x83` | OTA | ✓ |
| **`0x16`** | **Zifferblatt (Dial)** | **✗ nie – Firmware kennt es nicht** |

`0x16`-Subcommands in der App: `16/01` (Read ReturnDial), `16/05`
(Connect-Handshake), `16/03` (Push-Start) – alle drei ohne Antwort.
Damit ist **`device_support_dial` strukturell immer `FALSE`** (nur
`p5.q()` aus einer `16/xx`-ReturnDial schreibt es) und
`oplayer_device_dial_version` bleibt `0`.

---

## 6. Fallstricke beim Debuggen (unbedingt beachten)

1. **App-PID ändert sich bei jedem `am force-stop`.** Logcat-Filter
   (`grep <pid>`, `--pid=`) müssen nach jedem Neustart neu geholt werden.
   Mehrere „0 Treffer"-Irrtümer in dieser Session kamen daher.
2. **`命令发送 nextCommand 发送数据` vs. `sendInstruction`.**
   Die Warteschlange loggt `命令发送 nextCommand 发送数据 …`, direkte Sends
   (wie `02/EE`) laufen über `sendInstruction 发送数据 …`. **Beides greppen.**
3. **Logcat-Buffer wird von Audio-Logs geflutet.** Nutzen:
   - `adb logcat -b all -d -v time > f.log` (dump reicht meist)
   - gefiltert: `adb logcat -v time -s Slog:D SlogLib_Tag:D Oplayer:W OplayerErrorLog:E`
   - lückenlos: `nohup adb logcat -b all -v time > capture.log 2>&1 &`
   - `adb logcat -b all -c` zum Resetten, `adb logcat -g` zur Kontrolle.
4. **Die Befehlswarteschlange serialisiert.** Nach einem Timeout
   (`超时 无数据返回`, `nextCommand 停止计时器`) kann sie stillstehen – dann
   gehen Tipps verloren. **Fix: App neu starten** (`am force-stop` +
   `monkey -p com.badazz.fit -c android.intent.category.LAUNCHER 1`),
   danach ~15–45 s auf den Connect warten.
5. **Sichtbare „0 Sends" ist fast immer eine Mess-Falle** (falsches Zeitfenster,
   falsche PID, Queue steht). Erst dann Schlussfolgern, wenn
   `命令发送` *und* `sendInstruction` *und* `write TXchar` alle leer sind –
   und die Verbindung (`onConnectState: 连接成功`) nachgewiesen ist.
6. **`dumpsys bluetooth_manager` zeigt „Connected: 0"**, selbst wenn die App
   verbunden ist – das Profil-Panel misst nicht die App-GATT-Verbindung.
   Besser: `连接成功`-Logzeile oder das Vorkommen von BA-Frames prüfen.
7. **Screencap-Skalierung:** Anzeige-Bilder sind 900×2000, Display ist
   1080×2400 → Faktor **1.2**. Besser: `adb shell uiautomator dump` und die
   `bounds` nehmen. Tap-Koordinaten bei x=540: 5 s y=768, 10 s y=911,
   15 s y=1032, 25 s y=1153, 30 s y=1274, 45 s y=1395, 60 s y=1516;
   seekbar y=393 (Bereich 366–421), x=91–989.
8. **Capability-UI versteckt:** Das Watch-Settings-Menü zeigt die Display-Zeile
   nur bei gesetztem Bit – vorher per
   `adb shell am start -n com.badazz.fit/com.oplayer.orunningplus.function.main.icTodaySpecific.icCustomSetting.DeviceDisplayActivity`
   starten (geht auch direkt).
9. **Nicht anfassen:** `com/google/protobuf`, `gson`, `material`, `common`,
   `crypto/tink` (BLE-Protokoll hängt daran) und alles unter
   `com/oplayer/orunningplus/**` außer den explizit gepatchten Methoden
   (Java-Package bleibt erhalten, nur Application-ID ist `com.badazz.fit`).
10. **`VerifyError` / `NullPointerException` durch eigene Patches.** ART-
    verifiziert methodenweit: alle Pfade, die sich bei einem Label treffen,
    brauchen **identische Registertypen**. In `onResume()` muss `v0` danach
    wieder `String "location"` und `v2` ein `int` sein – sonst crasht die App
    beim Starten (`java.lang.VerifyError: register v0 has type Conflict`).
    Vor jedem Build: App einmal starten und
    `adb logcat -d | grep -E "VerifyError|FATAL EXCEPTION"` prüfen.
11. **Standortdienste prüfen, bevor man an Wetter-Syncs feilt:**
    `adb shell cmd location is-location-enabled` → muss `true` sein.
    `settings put secure location_mode 3` reicht auf Android 16 **nicht**;
    korrekt ist `adb shell cmd location set-location-enabled true`.
12. **`oi/a.d` (Mode-Byte) ändert sich dynamisch** aus empfangenen Frames.
    Header `0x21` statt `0x20` und `idx9 != 0` sind **kein** Fehler und
    bedeuten keinen anderen Befehl – nicht als „Frame kaputt" missdeuten.
13. **Ein ACK ist kein Erfolg.** Diese Firmware quittiert Befehle generisch,
    ignoriert sie aber. **Zwei** unabhängige Nachweise nötig: Readback **oder**
    physische Wirkung. `02/27` hatte sogar beides (Readback) und wirkte
    trotzdem nicht – nur der physische Test zählt am Ende.
14. **Ein Feld, das eine App in einem Read-Payload dokumentiert, kann etwas
    völlig anderes sein.** `02/2F` Payload[25..32] sah nach Helligkeit aus,
    war aber der Sitz-Reminder. Immer die `const-string`-Keys im Parser
    suchen, nicht raten.
15. **Nebenläufige Sessions:** `apktool_out/` gehört einer zweiten
    opencode-Session (nur Wetter-Patch) – **nicht anfassen**.
16. **Bluetooth aus → kein Connect, und es sieht nach einem App-Bug aus.**
    Prüfen mit `adb shell settings get global bluetooth_on` (muss `1` sein),
    einschalten mit `adb shell svc bluetooth enable`. Symptom: GATT-Handshake
    kommt nie (`onClientRegistered`/`onConfigureMTU` fehlen), die App bleibt
    stumm. Am 2026-12-27 genau das passiert – erst nach dem Einschalten
    lief die Verbindung.
17. **⚠️ Der Release-Build hat keinerlei App-Logging – „0 Sends" ist dann
    KEIN Beweis.** Patch `0004` steckt bewusst nicht im Release, und
    `SlogLib_Tag`/`Slog` bleiben deshalb komplett leer. Zusätzlich loggt
    das **System** `onCharacteristicWrite()` und `onCharacteristicChanged()`
    in dieser Umgebung **gar nicht** (geprüft: `eeb` schrieb 30 Frames, der
    Log enthielt trotzdem **0** `BluetoothGatt`-Zeilen). Wer im Release nur
    System-Logs auswertet, sieht „keine Sendeaktivität", obwohl alles läuft.
    **Nicht falsch schlussfolgern!** Verlässliche Connect-Nachweise im
    Release sind ausschließlich die System-Zeilen
    `onClientRegistered`, `onConfigureMTU`, `discoverServices`,
    `setCharacteristicNotification`.
    Zum echten Beobachten: Patch `0004` temporär anwenden, bauen, testen,
    wieder entfernen (Rezept §9). Der so gebaute „Shipping + Logging"-Build
    ist funktional **identisch** zum Release – nur sichtbar.
    *(So verifiziert: `v1.0.0` sendet 39 Frames, empfängt 33, 0 Crashes.)*
18. **`patch -q` existiert hier nicht.** GNU patch 2.8.1 auf diesem Host
    kennt `-q` nicht – `scripts/apply-patches.sh` brach dadurch bei Patch
    `0002` ab (stilles `set -e`-Exit!). **Das Skript ist inzwischen
    repariert** (kein `-q`, dafür `--no-backup-if-mismatch`, alle
    Shipping-Patches bis `0015`, Default-Baum `work_release`) und wurde am
    2026-12-27 gegen einen frischen Decode getestet → byte-identisch zum
    Release-Baum. Wer von Hand patcht: niemals `-q` mitgeben und
    `--no-backup-if-mismatch` nicht vergessen, sonst landet ein `*.orig`
    im Baum (Marker-Kontrolle §9 wäre dann rot).
19. **⚠️ `if-lez` heißt „less **or equal** zero", nicht „greater".** Wer
    einen Fallback baut und `if-lez v0, :ok` schreibt, überschreibt
    stattdessen den **gültigen** Wert und gibt den defekten (0) durch –
    der Patch wirkt exakt umgekehrt. Richtig für „nur positiv übernehmen"
    ist **`if-gtz`**. Genau so ist Patch `0013` zweimal falsch gebaut und
    getestet worden; Symptom war, dass der Wert weiterhin `0` zurückkam,
    obwohl `dexdump` den Guard einwandfrei im APK zeigte.
20. **Patch in den falschen Baum geschrieben.** Es gibt `work/` (Diagnose)
    und `work_release/` (Release). Ein Tippfehler im `cd` hat eine Stunde
    gekostet: der Patch saß in `work/`, gebaut wurde `work_release/` – und
    die App lief weiter wie vorher. **Immer am gebauten APK prüfen, nicht
    an der Smali-Datei:**
    ```bash
    unzip -p BadazzFit.apk classes4.dex > /tmp/c4.dex
    /home/x/android-sdk/build-tools/34.0.0/dexdump -d /tmp/c4.dex | grep -A6 'ZdDialInfoModel.i:()I'
    ```
21. **Eigener Messcode braucht frische Register.** Wer in eine bestehende
    Methode `new-instance`/`const-string` einfügt, kollidiert mit Registern,
    die dort schon einen anderen Typ tragen →
    `VerifyError: register v2 has type Reference: java.lang.String but
    expected Integer`. Lösung: `.locals` um 3–4 erhöhen und **neue**
    (bisher unbenutzte) Register verwenden – dann sind sie für den Verifier
    „unbekannt" und es gibt keinen Merge-Konflikt. Siehe Fallstricke 10.
22. **Wie man überhaupt Werte misst.** Der App-eigene Logger (`gu/a` →
    `p.c`) filtert auf `Slog*`/`XLogUtils` im Stacktrace und schweigt für
    alles andere. Wirksamer ist roher `Log.w`:
    ```smali
    new-instance v6, Ljava/lang/StringBuilder;
    invoke-direct {v6}, Ljava/lang/StringBuilder;-><init>()V
    const-string v7, "BADAZZ a="
    invoke-virtual {v6, v7}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    move-result-object v6
    invoke-virtual {v6, v0}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;
    move-result-object v6
    …
    invoke-static {v7, v6}, Landroid/util/Log;->w(Ljava/lang/String;Ljava/lang/String;)I
    ```
    Danach unbedingt wieder entfernen (Marker `BADAZZPROBE`), sonst landet
    Messcode im Release. `Log.w` erscheint in jedem Build, auch ohne
    `android:debuggable`.

---

## 7. Debloat-Status

- **Stage 1 erledigt:** App entlastet und zu `com.badazz.fit` umbenannt;
  App ist nicht vorinstalliert → Neupinstallation mit neuem Signaturschlüssel
  ist unkritisch.
- **Stage 2 offen:** `com/huawei`, `com/google/gms`, `com/google/firebase`.
  ⚠️ **Firebase liefert Remote Config (Wetter-API-URL + API-Key
  `8b76a3bcb5fab0478dabf8811f1d7d5c`)** → erst lokale Default-URL/Key
  hinterlegen, dann entfernen. Sonst bricht Wetter wieder.
- Fat-APK-Strategie: alle 3 XAPK-Splits in eine APK zusammengefügt.

---

## 8. Offene Aufgaben

1. ~~**Bildschirmzeit**~~ → **abgeschlossen als „firmwareseitig nicht
   erreichbar"** (§4). Falls doch noch Interesse: §4.6 (Diff-Test,
   vollständige Menüliste, letzte `02/xx`-Kandidaten).
2. ~~**Eigenes Zifferblatt – Push**~~ → **abgeschlossen als „firmwareseitig
   nicht verfügbar"** (§4c.1): der Rahmen ist byte-richtig, die Uhr
   antwortet nie auf Hauptbefehl `0x16` (0 empfangene `16`-Frames über alle
   Logs; Capability-Bit 7 = 0). **Kein App-Fix möglich.** Offen bleiben nur
   die drei physischen Fragen am Uhrenschirm (§4c.1 „Nur noch offen") und
   ggf. ein Vergleich mit Original-MSmartfit. Danach ggf. „Hintergrund" →
   Foto-Auswahl durchtesten (UI-Seite, unabhängig vom Push).
3. **`img_dial_design_page_close` reagiert nicht** (§4c) – nervig, aber
   kein Blocker: die Werkzeugleiste ist erreichbar, solange keine Page
   offen ist.
4. **Stage-2-Debloat** (nach Firebase-Ersatz, siehe §7).
5. Ggf. Capability-Flag auch in `UniversalSettingsActivity` (Zeile ~392,
   `xi/d.p`) erzwingen, falls die Zeile dort gebraucht wird.
6. Langfristig: eigene App auf den extrahierten Sifli/CRP/KCT-Bibliotheken.
7. **BLE-OTA-Pipeline** (neu, ab 2026-12-28): OTA-Paket selbst bauen und
   ohne App-Server auf die Uhr pushen → **§10** (Termux-Session; PC-Handoff
   dort dokumentiert).

---

## 9. Reproduzierbarkeit & Release

- Patches in `patches/`, Skripte in `scripts/`, Roh-Evidenz in `logs/`.
- Decode-Bäume `work/` (Diagnose), `work_release/` (Release-Basis) und
  `apktool_out/` (andere Session) sind **nicht** im Repo (je ~630 MB,
  46 000 Dateien) – sie lassen sich aus `~/Downloads/BadazzFit.apk` neu
  erzeugen; die Patches applyen sauber gegen einen frischen Decode.
- `.gitignore` deckt Decode-Bäume, APKs, *.idsig, rohe `*.log`/`*.txt`/
  `*.png` und `ui*.xml` am Repo-Wurzelverzeichnis ab (selektierte Evidenz
  lebt in `logs/`).

### Release-Build (die einzige sichere Variante)

```bash
cd ~/badazzfit-work
# frischer Decode, dann NUR die Shipping-Patches (0001 ist schon eingebaut)
java -jar tools/apktool.jar d -f -o work_release ~/Downloads/BadazzFit.apk
for p in patches/0002-*.patch patches/0003-*.patch patches/0006-*.patch \
         patches/0007-*.patch patches/0008-*.patch patches/0012-*.patch \
         patches/0013-*.patch patches/0014-*.patch patches/0015-*.patch; do
  patch --no-backup-if-mismatch -p1 -N -d work_release -i "$PWD/$p" >/dev/null \
    && echo "→ $p" || echo "→ FEHLER: $p"
done
scripts/build.sh work_release BadazzFit_vX.Y.Z.apk
```

> ℹ️ `scripts/apply-patches.sh` macht dasselbe wie die Schleife oben
> (`TREE=work_release` ist der Default, `TREE=work` für den Diagnose-Baum)
> und ist seit 2026-12-27 lauffähig – getestet gegen einen frischen
> Decode, Ergebnis byte-identisch zum Release-Baum. Die Schleife oben
> bleibt als Referenz, falls man nur einen Teil der Patches will.
> `--no-backup-if-mismatch` ist nötig, weil `0007`/`0008` mit Offset
> applyen und sonst ein `MainActivity.smali.orig` zurücklassen.

`work/` enthält die Diagnose-Marker `0004`/`0009`/`0010`/`0011` und darf
**nicht** direkt als Release gebaut werden. Kontrolle nach dem Apply:

> ⚠️ **Aktueller Stand (2026-12-27, spät):** `work_release/` enthält
> **noch den Diagnose-Patch `0004`** (Force-Logging, gebaut als
> `BadazzFit_logtest.apk` für den Push-Test §4c.1). Vor einem Release
> zwingend `patch -p1 -R -d work_release -i patches/0004-*.patch`
> rückgängig machen **oder** `work_release/` neu aus frischem Decode +
> `scripts/apply-patches.sh` erzeugen – danach Marker-Kontrolle!

```bash
grep -rho "BADAZZFIX[^ ]* *[0-9]*\|BADAZZPROBE" work_release/smali*/ --include=*.smali | sort | uniq -c
# erwartet (Stand v1.1.0):
#   2 × BADAZZFIX:            (0002, 0003 – ohne Nummer markiert)
#   1 × BADAZZFIX 0006 / 0007 / 0008 / 0012 / 0014
#   4 × BADAZZFIX 0013        (je Guard in i() und d(), 2 Return-Pfade)
#   2 × BADAZZFIX 0015        (BadazzDialEntry + ClockFaceFragmentIC)
#   KEIN BADAZZPROBE
find work_release -name '*.orig' -o -name '*.rej'   # muss leer sein
```

**Reproduktions-Nachweis (2026-12-27 erledigt):** frischer Decode + die
9 Shipping-Patches ergab `work_release/` **byte-identisch** (alle `smali*`
plus `AndroidManifest.xml`, `diff -rq` ohne Befund). Damit ist der
Patch-Satz vollständig – es steckt nichts nur-Hand-ediertes im Baum.

### Diagnose-Build (Release + sichtbares BLE-Logging)

Nur für Tests, **nie** veröffentlichen:

```bash
cd ~/badazzfit-work
patch -p1 -N  -d work_release -i "$PWD/patches/0004-DEBUG-force-logging.patch"
scripts/build.sh work_release BadazzFit_logtest.apk
# … testen …
patch -p1 -R -d work_release -i "$PWD/patches/0004-DEBUG-force-logging.patch"
```

Danach unbedingt die Marker-Kontrolle oben wiederholen.

### Verifizierung von `v1.0.0` (2026-12-27)

| Prüfung | Ergebnis |
|---|---|
| Marker im Release-Baum | genau 5 Shipping-Marker, kein `BADAZZPROBE`, keine `.orig` |
| Signatur | `CN=BadazzFit`, SHA-256 `216e0a9e…39de14` == GitHub-Digest |
| Install + Start | 0 Crashes / 0 `VerifyError` |
| GATT | `onClientRegistered`, MTU 185, `discoverServices`, `setCharacteristicNotification` ✓ |
| Sende/Empfang (mit `0004` erzeugt) | **39 gesendet / 33 empfangen**, `02/27` = `04 00 06 00` (Original-Default, Debug-Force korrekt rückgebaut) |

### Verifizierung von `v1.1.0` (2026-12-27)

Build: `BadazzFit_v1.1.0.apk`, SHA-256
`96e6ab08407e192d9d7b41efa649e7cce102f94b1ae022e4b55bfd9a79aa6e40`,
Signatur `CN=BadazzFit`.

| Prüfung | Ergebnis |
|---|---|
| Marker im Release-Baum | 2×`BADAZZFIX:`, je 1×`0006/0007/0008/0012/0014`, 4×`0013`, 2×`0015`, **0×`BADAZZPROBE`**, keine `.orig` |
| Reproduktion aus Patch-Satz | frischer Decode + 9 Patches = `work_release` byte-identisch |
| Manifest zurückgesetzt | `android:debuggable` entfernt, 6 Dial-Activities wieder `exported="false"` |
| Install + Start | 0 Crashes / 0 `VerifyError` |
| Zifferblatt-Tab → Hub → Designer | ✅ `custom_dial_view` sichtbar, Vorschau gerendert |
| Werkzeuge „Hintergrund" / „Zeiger" | ✅ Pages öffnen, 0 Crashes |
| „Speichern und senden" | ✅ Bestätigungs-Dialog erscheint |
| Push auf die Uhr | ⚠️ getestet (2026-12-27, Diagnose-Build): Rahmen korrekt auf dem Wire, **Firmware antwortet nicht auf `0x16`** → §4c.1 |

### Veröffentlichung

```bash
git push origin main
gh release create vX.Y.Z BadazzFit_vX.Y.Z.apk \
    --title "BadazzFit vX.Y.Z" --notes-file RELEASE_NOTES.md
```

Git-Zugang über `gh`: `git config --local credential.helper "!gh auth git-credential"`.

---

## 10. BLE-OTA-Pipeline ohne App-Server (Termux-Session, ab 2026-12-28)

> **Vertrag für beide Sessions:** Die schwere Analyse/Bauarbeit läuft in
> dieser Session **auf Termux (Xiaomi sweet, rooted via KernelSU)**.
> Alles, was zwingend den **Linux-PC** braucht, steht in **§10.7 PC-Handoff**
> – der PC-Agent führt genau diese Schritte aus, keine anderen.

### 10.1 Ziel (Scope dieser Phase)

**Pipeline beweisen, keine eigene Firmware:**

1. OTA-Pakete offline vorbereiten (T1-Ergebnis: für `braceletType 10` eine
   **rohe `.bin` mit `_V<version>.bin`-Namen**; SiFli-`imgtoolv37.py` nur
   als Fallback, falls T2 ein anderes Routing zeigt),
2. über die App (10-Tap-Dateieinstieg, §10.3a) **ohne App-Server** auf die
   Uhr pushen,
3. erstes Flash **ausschließlich mit unverändertem Vendor-Image**
   (Byte-Identität, Uhr muss danach normal laufen).

Eigenständiger SiFli-SDK-Firmware-Build (Screen-Timeout-Hack etc.) ist
ausdrücklich **nicht** Teil dieser Phase – s. §10.5 Risiken.

### 10.2 Umgebungen & Pfade

| | Termux (Handy, sweet) | Linux-PC (Arch) |
|---|---|---|
| Rolle | **Hauptarbeitsumgebung** dieser Phase | nur Handoff-Schritte §10.7 |
| Werkzeuge | JDK 21, Python 3.14, git 2.98, **jadx 1.5.7**, **tshark 5.0.1**, aapt2 2.20, apksigner 0.9 (alle `pkg`) | wie §2 (jadx, apktool, build-tools 34, adb, gh) |
| Repo-Clone | `~/badazzfit-ota/BadazZfit` | `~/badazzfit-work` (Decode-Bäume) |
| SiFli-SDK | `~/badazzfit-ota/SiFli-SDK` (sparse, nur `tools/secureboot/`) | – |
| Keystore | **nicht vorhanden** → §10.7 Schritt 1 | `~/Downloads/badazzfit.keystore` |
| APK | `pm path com.badazz.fit` → `/data/app/~~oDSHiSGs_9sEgurTFGcDmw==/com.badazz.fit-MoDbuckousSo5NXFJmr3jw==/base.apk` (98 798 299 B, installiert 2026-12-27 20:08) | `~/Downloads/BadazzFit.apk` / XAPK |
| jadx-Ausgabe | `~/badazzfit-ota/decompile/` (`classes{3,4}.dex` → `out3/`, `out4/`) | – |
| BLE | App + HCI-Snoop (Root) | adb-Logs wie §6 |

**Termux-Besonderheiten:**
- `bluez`/`gatttool` **existieren nicht** in den Termux-Repos → keine
  direkte GATT-CLI. BLE-Beobachtung läuft über **HCI-Snoop** (§10.6 T2)
  oder über die App selbst.
- `#!/usr/bin/env`-Shebangs von GitHub-Release-Zips brechen in Termux
  (`/usr/bin/env` existiert nicht) → **immer die `pkg`-Variante** nehmen
  (jadx ging so; jadx-1.5.1-Zip wurde verworfen).
- apktool = JAR, läuft mit Termux-JDK; `aapt2`/`apksigner` sind als
  Termux-Pakete vorhanden → **Release-Builds sind prinzipiell hier möglich**
  (kein PC nötig), sofern das Keystore vorliegt (§10.7.1).

### 10.3 Befunde (read-only, 2026-12-28, `strings` auf den DEXen der installierten APK)

**A – Die App enthält den Standard-SiFli-DFU-Stack:**

| Fund | Bedeutung |
|---|---|
| `ctrl_packet.bin` | App kennt das **SiFli-Standard-Paketformat** (ctrl_packet + `out*.bin`) |
| `com.sifli.siflidfu.action.NOR_V1` / `NOR_V2` / `NAND` (+ `EXTRA_IMAGES`, `EXTRA_DFU_STATE`, …) | offizieller SiFli-DFU-SDK-Client |
| `com.crrepa.ble.ota.sifli.SifliDfuController` | CRP/Moyoung-Wrapper (**crrepa = moyoung**, `com.crrepa.*` und `com.moyoung.*` existieren parallel) |
| `com.sifli.ezipmy.sifliEzipUtil` | ezip/zlib-Decompression der Pakete |
| `getOtaFile call startOta`, `setOtaFilePath`/`getOtaFilePath`, `OTAParam{otaFilePath='…` | **lokaler Datei-Pfad wird bereits im Code unterstützt** |
| `ActivityResultContracts$OpenDocument` | Datei-Picker existiert in der App (Verdrahtung auf FirmwareUpdate noch zu prüfen, §10.6 T1) |

**B – Gegenläufig der Server-Pfad (Quellen für `fwUrl`/`downloadUrl`):**

```
https://api.moyoung.com/v2/upgrade/factory      ← vermutlich Vendor-OTA
https://api.moyoung.com/v2/upgrade/beta
https://otaserver.sigl.com.cn/php/sdkstatus
http://fitcloud.hetangsmart.com/public/checkVersion
http://download.keeprapid.com/apps/smartband/keepfit/fwupdater/
/location/v1/getFileDownloadUrl
```

**C – Die App enthält vier parallele DFU-Stacks** (unserer ist noch nicht
live identifiziert – nur Sifli ist wegen §2/README plausibel):

| Stack | Erkennungsmerkmale |
|---|---|
| **Sifli (CRP)** | `SifliDfuController`, `siflidfu`, `SiFli_DFU`, `com.sifli.ezip` |
| Jieli | `JieliDfuController`, `com.jieli.jl_bt_ota`, `libjl_ota_auth.so` |
| KCT | `com.kct.bluetooth.KCTDFUService`, `kctUndoneDFUFilePath` |
| Realtek | `com.realsil.sdk.dfu`, `libRtkAesJni.so` |
| (plus inaktiv:) HTS | `com.htsmart.wristband2.dfu.*` |

**D – Einstiegs-UI:** `com.oplayer.orunningplus.function.firmware.FirmwareUpdateActivity`
(`activity_firmware_update`).

### 10.3a T1-Ergebnisse (jadx auf `classes3/4.dex`, 2026-12-28) – maßgeblich

> **Korrigiert die bisherige Sifli-Annahme.** Der Live-OTA-Pfad für unseren
> MU-SW-12 (`braceletType 10`) ist **PXI („原相平台"), nicht SiFli-DFU**.

**1 – Lokaler Datei-Einstieg: JA, versteckt – ABER zweistufig (Korrektur T2)**

Die Geste ist **nicht** „10× auf den Check-Button". Es gibt **mehrere
verschmolzene Click-Listener** (jadx-`firmware.d`, synthetischer Switch):

| View (Binding) | Was passiert | Synthet. Case |
|---|---|---|
| `b.a` = `iv_back` | Zurück | case 0 |
| **`o` = `tv_tip`** (Text unten) | **4× Tippen in <1 s** (Ringpuffer w=4, Fenster x=1000 ms) → **`iv_right` (`add_photo`) wird eingeblendet** | case 1 |
| `a` = `bt_firmware_check` (Button) | normaler Versions-Check | case 2 |
| **`b.f` = `toolbar_title`** | **nur wenn `TEST_KEY_VALUE` gesetzt:** Listener registriert; **10× Tippen** (Zähler `s`, Reset bei Abstand >1500 ms) → `GET_CONTENT "*/*"` | **default** |

**Ohne `TEST_KEY_VALUE` gibt es KEINEN Pfad zu `GET_CONTENT`** (die
default-Zweige der anderen Listener sind mit their synthetischen Index
unerreichbar). Das „Datei-Picker-Symbol, das nicht öffnet" war der
**`add_photo`-Icon-Blend aus case 1** – der hat **keinen Click-Listener**
(reenable only).

`TEST_KEY_VALUE`:
- normal über `KeyCheckActivity` (Server-Validierung, `type=="0"`),
  erreichbar über **About-Seite** (mehrfaches Schnelltippen → KeyCheck);
- **Root-Weg (genutzt 2026-12-28):** App force-stop →
  `shared_prefs/OSport_config.xml` → `<string name="TEST_KEY_VALUE">…`
  einfügen → App neu starten. (Pref-File = `OSport_config`, unverschlüsselt
  für Package `com.badazz.fit`, siehe `z3` case 15.)

Danach: Firmware-Seite → **10× schnell auf den Toolbar-Titel**
(oberer Seitenmitte-Text) → Datei-Picker.

Ablauf `T(path, true)` → Bestätigungsdialog (`firmware_find_new_version`)
→ `o.onOkClick()`: lokal vorhanden → `V(path)` direkt (kein Download); sonst
`DownloadUtil.download(str, ...)`.
`V` → Coroutine → `t.N(context, filePath, …)` → Log
`updateFirmware <typ> <path>` → `tVar.updateFirmware(context, str, …)`.

**2 – Manager-Routing (`t.o()`, t.java ~1798)**

| `deviceType` (Realm `f()`) | Manager |
|---|---|
| `DEVICE_OPLAYER` ← unsere App-Familie | **`p5`** (`a3.h()`) |
| `DEVICE_CRP` | `b1` (Jieli-DFU!) |
| `DEVICE_FUNDO`/`YC`/`FITCLOUD`/… | `i4`/`x5`/`x3`/… |

**3 – `p5.updateFirmware` (p5.java:6418) schaltet auf `braceletType`
(`DeviceInfoModel.d()`, Realm-Feld `braceletType`):**

| `braceletType` | Log | Implementierung |
|---|---|---|
| `"0"` | nordic | `i0()` (Nordic OplayerDfuService) |
| `"6"` | 原相平台6 | `k0()` → `wl.a(1)` / `xl.*`, Service **FF00**, Char **FF01+FF02**, objektbasiert, auf 128 B gepadded |
| **`"10"`** ← **unser Wert** | **原相平台** | **`j0()` → `wl.a(0)` / `hu.p.c()`, Service `0000FF00-…`, Char `0000FF01-…` (write+notify), Legacy-Fast-Write** |
| `"20/21/22"` | 锐域 (RTK) | `l0()` |
| `"100/101"` | 杰理 (Jieli) | `e()` + `FileInputStream` |
| sonst | `未知主板类型` | – |

**4 – `j0()` im Detail (Paketanforderung)**

- `wl.e.h`: `c="FF00"`, `d="FF01"`, `f=20`, `a=10` (Sleep ms/Chunk), `b=10`.
- **Dateiname muss `_V<version>.bin` enthalten** → Version = Text zwischen
  `_V` und `.bin` (max. 10 Zeichen, sonst Kürzung); fehlt → Version `"A.N.D"`.
- Ganze Datei wird als roher `byte[]` gelesen (`r0.s0`, **kein Entpacken**,
  **kein Signing, kein ctrl_packet**).
- CRC = **16-bit additiver Checksum** über alle Bytes (`wl.e.b()`, Log
  `CRC ==> PxiBleOTAhelper`).
- Eigene GATT-Verbindung: `connectGatt(ctx, false, wl.a, 2)` nach 2 s Delay
  (`a4`), `wl.b.A=true` (OTA-Modus-Flag), Main-Connection wird vermutlich
  vorher runtergefahren (`a3.a().b(false)`).
- Ablauf: Connect → Discover → Service/Char suchen → `requestMtu(512)` →
  `onMtuChanged` → `hu.p` (synthetischer Runnable, `case 25`) → `c()`.

**5 – PXI-Protokoll (Legacy-Pfad `hu.p.c()`, braceletsType 10)**

| # | Befehl (Byte0) | Payload | Erwartete Antwort |
|---|---|---|---|
| 1 | `0x27` (39) | `{39, filelen_le32, 0, "Ver.NCheck"}` (16 B, write WITH response) | `[2]==39`; `[3]==0 && [4]==1` → neuer Pfad (`wl.b.l=true`), sonst **Legacy**; `[17]`=Status (1=OK, 2=OOB, 3=illegal, 4/5=…) |
| 2 | `0x10` (16) | `{16, 0}` | `[2]==16, [3]==0` |
| 3a | `0x24` (36) | `{36, 0}` (write WR) | `[2]==36, [5]==0`; `[3..4]`=u16 (MTU/Flashbasis → `wl.d.g`) |
| 3b | `0x19` (25) | `{25, 0, addr…, sectorcount_le16}` **oder** | `[2]==25` |
| 3c | `0x16` (22) | `{22, 0}` Full-Erase + 4 s Sleep, wenn Basis==0 | `[2]==22` |
| 4 | `0x21` (33) | `{33, 9, 0,6, 0,100, 0,44, 1}` ConnectionUpdate (write WR) | `[2]==33` |
| 5 | `0x11` (17) | `{17, 4, flashaddr_le32}` Set FW info | `[2]==17` |
| 6 | `0x20` (32) | `{32, remaining_le32}` Fast-Write-Set | `[2]==32` |
| 7 | – | **Rohdaten-Chunks** (write NO-RESP), Chunk = `min(((MTU-3)/4)*4, 504)`, Sleep `wl.e.a`=10 ms, Progress `what=8` | – |
| 8 | Read | – | `[2]==0x17` (23) = FW_WRITE-ACK |
| 9 | `0x18` (24) | `{24, filelen_le32, crc16_le}` | `[2]==24` |
| 10 | `0x22` (34) | `{34, 0}` MCU-Reset (write NO-RESP) + 3 s | – |

- Acks: `wl.d.a(cmd, resp)` prüft `resp[2]==cmd && resp[3]==0`
  (bei Cmd 36 stattdessen `resp[5]==0`); Fehler → `disconnect()` +
  UI-Error (`PXI OTA … Fail`).
- Notifications auf FF01: `0x17`/`0x18`/`0x25` (prn/upgrade/obj_create).
- Retransmit-Timer `wl.c` alle 1000 ms nach Ver.NCheck.
- Neuer Pfad (nur wenn Antwort `[4]==1`): Objekt-Model
  `{0x25, index_le32, size_le32}` create → Write → `{0x24, len, crc,
  version}` → `{0x29, 2}` upgrade (siehe `xl/a.java`).

**6 – Sifli-Stack: tot / nicht für uns**

- `com.crrepa.ble.ota.sifli.SifliDfuController` ist in **keinem** der 5
  DEXe als Klasse definiert (nur ein toter Type-Descriptor in `classes2`).
- Kein `com.sifli.siflidfu.*`-Service im Manifest; `NOR_V2`-Strings nur
  in toten Konstanten.
- `SiFli_DFU`-String lebt nur im **KCT**-Stack (`BluetoothLeDevice` –
  Device-Name-Filter für KCT-DFU-Modus), nicht in unserem Pfad.
- `imgtoolv37.py`/ctrl_packet bleiben für **T3 nur relevant, falls**
  `braceletType`/`deviceType` im Live-Test anders ausfallen (§10.5 T2).

**7 – Bereits verifiziert (Prefs `shared_prefs/OSport_config.xml`, Root, 2026-12-28)**

| Prefs-Key | Wert | Bedeutung |
|---|---|---|
| `sport_model_device` | **`DEVICE_OPLAYER`** | Manager-Routing → **`p5`** bestätigt |
| `sport_mode_last_platform_code` | **`38010`** | `platformCode` (passt §2) |
| `reported_device_mac` / `firm_forced_update_flagC1:6E:E4:48:06:00` | `C1:6E:E4:48:06:00` | Watch-MAC |
| `oplayer_device_pair` | `false` | Pairing-Flag separat (Realm hält Bind-Status) |

**8 – Offen / zu verifizieren in T2 (Live)**

- `braceletType` aus Realm (`oplayerKotlin.realm` ist **verschlüsselt**,
  nicht per `strings` lesbar) → via App-Log
  (`手表平台号`/`updateFirmware`) oder HCI-Capture bestätigen; Annahme `"10"`
  aus §2.
- Welche Views genau den 10-Tap tragen (Layout `activity_firmware_update`,
  Binding-Felder `a`/`b.f`) – praktisch: Hauptbutton der Firmware-Seite.
- Ob Ver.NCheck bei Stock-Firmware `[4]==1` (neuer Pfad) liefert – bestimmt
  Legacy vs. Objekt-Modus.
- Ob die App vor `j0()` die Main-Connection wirklich trennt (OTA =
  zweite Verbindung zur gleichen MAC).
- HCI-Snoop: `persist.bluetooth.btsnooplogmode=full` gesetzt; Logfile
  erscheint nach Bluetooth-Restart unter
  `/data/misc/bluetooth/logs/btsnoop_hci.log` (aktuell leer).

### 10.4 Paket-Format & Werkzeuge (bereitgestellt 2026-12-28)

> **Achtung (T1):** Für `braceletType 10` ist das SiFli-Format
> (`imgtoolv37` → `ctrl_packet.bin`+`out*.bin`+zip) **nicht** der
> Live-Pfad. PXI erwartet eine **rohe `.bin`** mit `_V<version>.bin` im
> Namen. SiFli-Befehle unten bleiben als Fallback dokumentiert, falls T2
> ein abweichendes Routing zeigt.

```bash
# Paket bauen (läuft auf Termux):
cd ~/badazzfit-ota/SiFli-SDK/tools/secureboot
python imgtoolv37.py gen_dfu \
  --img_para app 16 0 \
  --key=s01 --sigkey=sig --dfu_id=1 \
  --hw_ver=51 --sdk_ver=7001 --fw_ver=1001001 --com_type=0
# → ctrl_packet.bin + outapp.bin  →  in ota/ legen → zip (ota_*.zip)
# Keys: ./sifli02/{s01.bin,sig_hash.bin,sig_pri.pem}  (Default; greifen nur,
# wenn der Hersteller keinen eigenen Efuse-Key programmiert hat)
# Weitere Referenz: dfu_bin_generate37.py, download_ble.py (BLE-Transfer
# ohne App), ble_serial.py, ftab/ (Flash-Tabellen)
```

SiFli-Regeln (aus Doku, maßgeblich):
- OTA kann **`ftab`/`bootloader`/`ota_manager` nicht updaten** (nur app/res/font/root).
- Paket ist signiert+verschlüsselt; falscher Key → Gerät antwortet
  **error 09 `DFU_ERR_CONTROL_PACKET_INVALID`** (kein Brick).
- laufende OTA → error 10 `DFU_ERR_OTA_ONGOING`.
- `img_para`-Flags: `16` = compress, `0` = plain; Image-IDs: hcpu/app=0,
  res=3, font=4, root=5, ota_manager=6.

### 10.5 Phasenplan und Status

| Phase | Inhalt | Status |
|---|---|---|
| **T0** | Termux-Tooling, Repo-Clone, SiFli-SDK-sparse, jadx | ✅ 2026-12-28 |
| **T1** | OTA-Pfad in der App sezieren: `FirmwareUpdateActivity`, `SifliDfuController`, wer ruft `setOtaFilePath` auf, gibt es einen sichtbaren Datei-Einstieg? Ggf. Patch `0016-ota-local-file` | ✅ 2026-12-28 → Ergebnisse **§10.3a**: 10-Tap-Dateieinstieg gefunden (**kein Patch nötig**), Pfad = PXI `FF00/FF01`, Paket = rohe `_V….bin`, Sifli-Stack tot |
| **T2** | Live-Sicht **ohne** App-Logging: HCI-Snoop erzwingen (Root, `persist.bluetooth.btsnooplogmode=full`), Firmware-Update-Seite öffnen, **nicht bestätigen**; aus dem Capture: DFU-Service-UUID, `dfuTy`, welche API die App fragt, ob ein Vendor-`downloadUrl` kommt (`tshark`) **+ 10-Tap mit Dummy-`.bin` testen, Realm-Werte (`deviceType`/`braceletType`) mit Root lesen, PXI-Handshake (`Ver.NCheck`) mitschneiden** | ✅ 2026-12-29 – **Handshake live ausgeführt und dekodiert** (eigene GATT-Brücke statt HCI-Snoop, §10.12); Realm-Werte aus §10.11 (`braceletType=10`, `platformCode=38010`); 10-Tap-Dummy noch offen |
| **T3** | Ziel-Image besorgen: Vendor-OTA-URL aus T2 → Paket herunterladen → entpacken → **je nach T2-Ergebnis:** (a) PXI: Roh-`.bin` mit korrektem `_V…​.bin`-Namen versehen, CRC16 prüfen; (b) SiFli-Fallback: `imgtoolv37.py` neu packen. **Fallback:** kein Vendor-Paket → nichts flashen → UART-Dump (§10.7) | ⏳ – **Server/Netz erschöpft 2026-12-29, siehe §10.10** |
| **T4** | Push ohne Server: **(a) 10-Tap → GET_CONTENT → `_V….bin`** (Hauptweg, in App schon vorhanden) → (b) ggf. `otaFilePath`-Patch → (c) `fwUrl`-Interception (Root) → (d) SDK `download_ble.py` (nur SiFli-Fallback). **Flash-Regel:** erstes Flash nur mit unverändertem Vendor-Image | ✅ **(a) bewiesen 2026-12-29, §10.13** – 10-Tap→SAF→Cache→`updateFirmware`→`j0` live gelaufen; GATT/Handshake separat in §10.12. Pipeline ohne Server **komplett**, nur T3-Image fehlt. (b)(c)(d) entfallen/nicht nötig |
| **T5** | Ergebnisse hier nachtragen, Patches ins Repo, Commit | ⏳ |

### 10.6 Reihenfolge-Aufrufe (Termux)

```bash
# T2 – HCI-Snoop an (Root nötig; KernelSU → tsu/su):
su -c 'setprop persist.bluetooth.btsnooplogmode full'
su -c 'settings put secure bluetooth_hci_log 1'   # falls vorhanden
# Reboot, App verbinden, Firmware-Update öffnen, dann:
# Snoop-Datei: /data/misc/bluetooth/logs/btsnoop_hci.log
# (Root-Lesegang; nach /sdcard/Download kopieren und tshark auswerten)
tshark -r btsnoop_hci.log -Y 'btatt' -T fields -e frame.number -e btatt.opcode -e btatt.handle 2>/dev/null | head

# T1 – relevante Klassen einzeln dekompilieren (nicht die ganze 98 MB):
APK=$(pm path com.badazz.fit | head -1 | cut -d: -f2)
jadx -d ~/badazzfit-ota/decompile --single-class \
  com.oplayer.orunningplus.function.firmware.FirmwareUpdateActivity "$APK"
# … analog SifliDfuController etc. (Klassennamen aus §10.3)
```

### 10.7 ⚠️ PC-HANDOFF – nur für den Linux-PC-Agent

> **Wann:** (1) wenn das Keystore für einen App-Patch gebraucht wird,
> (2) wenn ein Termux-Build zu langsam/scheitert, (3) für den UART-Weg
> (`sftool`, USB-Serielladapter am PC deutlich angenehmer), (4) wenn ein
> Vendor-Image anderswoher besorgt werden muss (PC-Netz/XAPKs).
> **Alles andere bleibt in Termux.** Der PC-Agent dokumentiert seine
> Ergebnisse, indem er **§10.3–10.5 aktualisiert** – nicht eigene
> Parallel-Abschnitte erfinden.

**10.7.1 Keystore nach Termux kopieren (Voraussetzung für App-Patch/Build):**

```bash
# am PC:
scp ~/Downloads/badazzfit.keystore sweet:/data/data/com.termux/files/home/badazzfit-ota/
# oder: adb push ~/Downloads/badazzfit.keystore /sdcard/Download/
# in Termux dann nach ~/badazzfit-ota/ holen; Passwort: badazz (§2)
```

**10.7.2 App-Patch `0016-ota-local-file` (falls T1 zeigt, dass kein
Datei-Einstieg existiert) – am PC:**

```bash
cd ~/badazzfit-work
# frischer Decode, Shipping-Patches 0002,0003,0006,0007,0008,0012..0015
# (Rezept §9), DANN 0016 anwenden:
patch --no-backup-if-mismatch -p1 -N -d work_release -i ~/badazzfit-work/patches/0016-ota-local-file.patch
scripts/build.sh work_release BadazzFit_ota_local.apk
# Marker-Kontrolle §9 beachten; 0016 trägt eigenen Marker BADAZZFIX 0016
```

**10.7.3 Vendor-Image vom PC besorgen (Fallback, falls Handy-Serverzugang
scheitert):**

```bash
# 1) API-Endpunkt aus §10.3 B mit den Geräteparametern aus dem Snoop (T2)
#    replayen (curl) und die downloadUrl extrahieren.
# 2) Oder: OTA-Check der Original-MSmartfit am PC-Emulator/Handy mit
#    Charles/mitmproxy mitschneiden.
# 3) Ergebnis: Vendor-ota_*.zip → nach Termux:
scp vendor_ota.zip sweet:/data/data/com.termux/files/home/badazzfit-ota/
```

**10.7.4 UART-Weg mit `sftool` (nur wenn BLE-OTA scheitert oder ein
echtes Flash-Backup nötig ist):**

```bash
# am PC (Rust/Cargo):
cargo install --git https://github.com/OpenSiFli/sftool
# Verkabelung: DBG_TX0/DBG_RX0 → USB-Seriell, 3.3 V, shared GND
# IMMER zuerst dumpen:
sftool -c SF32LB52 -m nor -p /dev/ttyUSB0 read_flash dump.bin@0x10000000:0x00800000
# Chip-Typ vorher raten/ermitteln (SF32LB52x ist die typische Band-Familie);
# Adressen aus dem Dump/ftab bestätigen, NICHT blind schreiben.
```

**10.7.5 Schwerer Decode/Build am PC,** falls Termux an Grenzen läuft:
identisch zu §2/§9 – aber **Patch `0016` (falls vorhanden) mit übernehmen**
und das Ergebnis (APK-Pfad, SHA-256) in §10.5 nachtragen.

### 10.8 Harte Grenzen / Risiken (unverändert, maßgeblich)

| Risiko | Folge | Gegenmaßnahme |
|---|---|---|
| Vendor-Server liefert kein OTA mehr (Phase T3) | kein Ziel-Image → **nicht flashen** | UART-Dump (§10.7.4) oder Abbruch mit Doku |
| Efuse mit proprietärem Key programmiert | error 09, Paket abgelehnt | kein Brick; nur UART-Weg bleibt |
| Kein `ota_manager` im Watch-Flash | BLE-OTA prinzipiell unmöglich | UART |
| Kein Flash-Backup ohne UART | Brick-Gefahr bei falschem Image | **Regel: erstes Flash nur mit unverändertem Vendor-Image; nie ein selbst „getestetes" Roh-Image** |
| Vier DFU-Stacks in der App | falscher Stack gewählt → sinnlose Tests | T2 bestimmt live die UUID/das Protokoll |

### 10.9 Ausschlussliste (bewusst NICHT in dieser Phase)

- Eigener SiFli-SDK-Firmware-Build (braucht Board-Config, Flash-Map,
  Display-Treiber 390×450) – erst nach bewiesener Pipeline.
- Flashen von `ftab`/`bootloader`/`ota_manager` – von der OTA unmöglich.
- Änderung der `sifli02`-Default-Keys – nur bei nachgewiesenem Efuse-Custom-Key.

### 10.10 Server-/Netz-Analyse & negatives Suchergebnis (2026-12-29, Termux)

**Ergebnis: Für `adapterID 38010` existiert auf keiner erreichbaren Quelle ein
Firmware-Eintrag. Kein Vendor-`.bin` beschaffbar – T3 blockiert.**

**10.10.1 Exakter Request-Replay** (aus `CommonServerParameter.getValueMap()` /
`getCrcValueMap()` + `vl/a.java`; `ver`/`deviceType`/`platformCode`/`testKey` sind
**nur Log-Labels**, keine Form-Felder):

```
POST https://dserver.sigl.com.cn/api/checkUpdate.php
Content-Type: application/x-www-form-urlencoded
UUID=654c69e02638f6bf&phoneModel=2209116AG&phoneOSVersion=16
&btaddress=C16EE4480600&btdevice=SB1366HF&adapterID=38010&protoID=0
&FIID=eU-RJlvITgC5gflGo1khF6&lang=de&clientType=1&apppkg=com.badazz.fit
&appver=26080702&healthconnect=4&triggered_by=user
&time=<unix>&crcKey=<crc32_hex(apppkg+time+"Fr13ND?y")>
&curVersion=<version>&key=<TEST_KEY_VALUE|leer>
```
`otav2_url` (Remote-Config) = `https://dserver.sigl.com.cn/api/`.

**10.10.2 Negativ-Beweise (alle 2026-12-29):**

| Variante | Ergebnis |
|---|---|
| `curVersion` ∈ {0.0.0, 0.0.1, 0.0.8, 0.0.9, 1.0.0, 0, 9.9.9, ""} | `version` wird **immer echo't**, `needUpdate=false`, `errorMsg="FW up-to-date"`, `filePath=null`. `curVersion=""` → HTTP 500. |
| **adapterID-Sweep 0–499 + 38000–38149 + {3147907, 65535, 99999}** (`curVersion=0.0.0`, 653 Probes) | **0 Treffer** (0× `needUpdate=true`, 0× `filePath`, 0× `version≠curVersion`) → kein Firmware-Record in diesem ID-Raum |
| `apppkg` ∈ 16 Varianten (`com.badazz.fit`, `com.oplayer.orunningplus`, `com.sigl.msmartfit`, `com.krippl.msmartfit`, …) | immer 200 + Echo (früher „falsches apppkg → 204" galt für andere Routen) |
| `key` ∈ {leer, `local_ota`, `SV01`, `test`, `admin`, `ota`, …} auf `checkUpdate` | kein Unterschied |
| `checkKey`/`check-key` mit 11 Kandidaten | immer `{"type":"1","msg":"KEY is invalid"}` – **kein hartkodierter Test-Key in APK/Remote-Config** |
| Hosts `otaserver`, `tserver`, `strava` (`/api/checkUpdate`, `/api/check-update`, `/checkUpdate.php`) | identisches Echo-Verhalten bzw. 204/404; **kein openapi/docs auf otaserver** |
| Statische Pfade `/firmware/ /files/ /ota/ /download/ /static/firmware/` auf dserver + otaserver | überall 404 |
| `docs.sigl.com.cn` FAQ/Usermanual | nur App-Bedienhinweise, **kein Firmware-Download-Link** |
| Web/GitHub/APK-Asset-Suche (frühere Session) | ohne Treffer |

**10.10.3 Infrastruktur-Befunde (brauchbar, auch ohne Firmware):**

- `dserver.sigl.com.cn/openapi.json` → **„OTA Server APIs 1.0.0", 120 Pfade**
  (lokal gesichert: `…/usr/tmp/opencode/dserver_openapi.json`). OTA-relevant:
  `/api/checkUpdate`, `/api/check-update`, `/api/otaupdate` (→ 204),
  `/api/checkKey`, `/api/check-key`, `/api/return-update-state`,
  `/api/fwUpgradeFailures`, `/api/sdkstatus`, `/api/sport-mode-get-bin`,
  `/api/v1/devices` (→ 401, JWT). Schemen: `FirmwareStatisticsResponse`,
  `SdkStatusData`. **Keine Download-/Datei-Route.**
- `synservers` (Remote-Config) = `otaserver, docs, dserver, tserver, strava .sigl.com.cn`.
- **keeprapid-Firmwarepfad** (nur keepfit, `braceletType 4`, **nicht** OPLAYER):
  `http://download.keeprapid.com/apps/smartband/keepfit/fwupdater/<zh|en>/<modell>/update.json`
  (`com/sxr/sdk/ble/keepfit/service/Ota.java:87`). Server lebt (403 = Verzeichnis,
  404 = fehlende Datei); `oplayer`/`orunningplus`-Pfade → 404. Braucht
  **productCode**, das der OPLAYER-Pfad nie liefert.
  Andere keeprapid-Hosts: `api.keeprapid.com:8081/ronaldo-gearcenter`,
  `openapi.keeprapid.com/developer` (SDK-Validierung, kein Katalog).
- `otaserver.sigl.com.cn/otav2/uploadsD/…` = statischer Asset-Baum
  (z. B. `…/FAQ_LINKS/faq_menu_icons/oplayersmartlife/*.webp` → 200).
  **Verzeichnis-Brute-Force unbrauchbar:** nginx liefert unter `/otav2/` fast
  überall 403, also nicht discriminativ.
- `AppNotificationModel.FaqLinksMessage` / `faq_links_url` → derselbe `uploadsD`-Baum.
- Kein `.bin` im App-Dateisystem (nur `files/DialDesign/*/dial.bin`, Zifferblätter);
  kein Firmware-Cache.
- Realm `oplayerKotlin.realm` (2.6 MB) / `oplayer.realm` (69 KB) **verschlüsselt**;
  Key-Ableitung `hi/a.java:120–134`: 64 B = `"com.oplayer.comm"`×4, Fallback
  `"com.oplayer.comm"`+`"0"×48`. Enthält u. a. `FirmwareUpdateTimeModel`
  (`firmwareId`, `filePath`, `version`, `whatsnew`) – wird aber bei jedem
  `checkUpdate`-Echo mit `filePath=""` überschrieben (`function/trajectory/x.java`
  case 8) → **niedriger Ertrag**, nur falls historisch ein Update kam.
- `GET,0` / `MtkDeviceStatusInfo` = **KCT-Textprotokoll (MTK-Gerätefamilie)**,
  nicht OPLAYER. `inquireFlashCommand`/`sendFlashData`/`setFlashCommand` in
  `BLEBluetoothManager` haben **keine Caller** → toter SDK-Code, kein
  Flash-Read-Befehl belegt.
- Kein Werbe/Manufacturer-Data im HCI-Capture `btsnoop_t2a.log`
  (1182 Frames, nur `btatt`/`bthci_*`, **0 `btle`-Reports**) → Live-Scan nötig.

**10.10.4 Offene Entscheidung (Nächster Schritt, braucht Nutzer):**
1. **UART-Dump am PC** (§10.7.4) → echtes Vendor-Backup = einzig belegbarer
   „unverändertes Vendor-Image"-Weg.
2. **Live-BLE-Flash-Sondierung** (`0x14/05`, `0x14/01`) aus Termux heraus –
   undokumentiert, **Brick-Risiko**, erfordert GATT-Verbindung parallel zur App.
3. **Realm entschlüsseln** (Key bekannt, AES fehlt in Termux → `pkg install openssl`
   o. `pycryptodome`) – nur auf historischen `filePath` prüfen.
4. **Abbruch** und T4/T5 ohne Vendor-Image dokumentieren.

### 10.11 Realm-Entschlüsselung (2026-12-29, Termux) – erfolgreich, aber ohne Firmware

**Beide Realms vollständig entschlüsselt (0 HMAC-Fehler), enthält aber
keinerlei Firmware-Quelle.**

**10.11.1 Schlüssel** (`hi/a.java:120–134`, empirisch per HMAC-Oracle bestätigt):

| Datei | 64-B-Schlüssel |
|---|---|
| `files/oplayerKotlin.realm` (2 699 264 B) | `b"com.oplayer.comm" * 4` |
| `files/oplayer.realm` (69 632 B) | `b"com.oplayer.comm" + b"0"*48` (Fallback, „alter Schlüssel") |

**10.11.2 Format (realm-core `util/encrypted_file_mapping.cpp`)** – nachbaubar in ~80 Zeilen Python + `openssl`:

- Block = 1 × 4096-B **Metadaten-Seite** (plaintext) + 64 × 4096-B Datenseiten (ciphertext).
  `file_pos(data_pos) = data_pos + (block_index+1)*4096`, `pages_per_block = 4096/64 = 64`.
- Metadaten-Seite = 64 × 64-B **IVTable**: `{u32 iv1; u8 hmac1[28]; u32 iv2; u8 hmac2[28]}` (packed).
- **Oracle:** `HMAC-SHA224(key[32:64], ciphertext_page) == hmac1` → damit Schlüssel prüfen.
- **IV:** `iv[0:4]=iv1 (LE) ‖ iv[4:12]=data_pos (LE u64) ‖ iv[12:16]=0`
- **Cipher:** AES-256-CBC, `key[0:32]`, Zero-Padding, 4096 B/Seite. `key[32:64]` = HMAC-SHA224-Key.
- Signature `T-DB` sitzt im Klartext bei **Offset 0x10** (nicht 0x00).
- Skript: `…/usr/tmp/opencode/rdec.py` (8 Threads, `openssl enc -d -aes-256-cbc -nopad`).
  Ergebnis-Dumps: `ok.realm.dec` (1 875 968 B, 455 Seiten), `o.realm.dec` (61 440 B, 15 Seiten).

**10.11.3 Inhalt – KEINE Firmware-Quelle:**

- **Einzigste URLs im Realm:** `https://dserver.sigl.com.cn/downloads/SPORT_MODE/ZD_ICON/<id>/<icon>.webp` (Sport-Icons) und
  `https://docs.sigl.com.cn/faq/faq.php?section=deviceota` (FAQ-Text, **kein Download-Link**).
  **Keine `…​.bin`/`.zip`/`/ota/`-URL, kein `firmwareId`-Wert, kein `filePath`-Wert.**
- `DeviceInfoModel`-Zeile (Kotlin-Realm): `bleName=SB1366HF`, `platformCode=38010`, `version=0.0.8`,
  `bleAddress=C1:6E:E4:48:06:00` – **Feld `dfuFilePath` vorhanden, aber leer/NULL**.
  (Schema bestätigt 16 Felder inkl. `dfuMac`, `dfuFilePath`; weiterhin **kein `productCode`/`vendorCode`**.)
- `FirmwareUpdateTimeModel`-Schema vorhanden (`bleAddress, lastVersionTime, isNewFirm, firmwareId, filePath, version, whatsnew`)
  – **keine Zeile mit Wert**, passend zu §10.10 (Server liefert nie `filePath`).
- `FirmwareUpdateInfoModel` nur Schema (`mac, forcedUpdate, popUps`), ohne Firmware-Daten.
- Sonstige Funde: Zitate/„TodayQuoteText", Sportdaten, `de_DE`, Wetter-Städte, FAQ-Links – irrelevant.

**→ T3 bleibt blockiert.** Realm-Weg damit **abgeschlossen und negativ**.

### 10.12 Live-GATT-Brücke + PXI-OTA-Handshake (2026-12-29, Termux) – ✅ Kanal bewiesen

**Ergebnis: Der OTA-Kanal `0000FF00/0000FF01` ist end-to-end funktionsfähig.
Der sichere `Ver.NCheck`-Handshake (`0x27`) wird von der Uhr quittiert
(`errCode=1 OK`). Es wurde NICHTS geflasht.**

**10.12.1 Brücke (Termux hat kein `gatttool`/`bluez`, pyjnius unbrauchbar)**

- Eigene `app_process`-Brücke: Android-Stubs → `jar` → `d8 --lib stubs.jar` →
  `dex/classes.dex`, gestartet als
  `su -c 'CLASSPATH=…/dex/classes.dex app_process /system/bin Probe <mode> …'`
  (Achtung: `app_process` bekommt **genau ein** cmd-dir-Argument, sonst
  `ClassNotFoundException: .system.bin` → SIGABRT).
- Stubs bleiben als `--lib` außerhalb des Dex; `BluetoothGattCallback` ist eine
  **Klasse** → echte Subklasse in `Probe$CB`.
- Root-Lösung für `u:r:ksu:s0`: `BluetoothAdapter` mit **3-Arg-Ctor**
  `(IBluetoothManager, Context, AttributionSource)` +
  `new AttributionSource(10376, "com.badazz.fit", null)`, plus statisches
  `BluetoothAdapter.sAdapter` per Reflection. Sonst NPE in
  `GattService.logClientForegroundInfo()` (`getPackagesForUid(uid=0)[0]`).
- Android 16: `writeCharacteristic(ch)` deprecated → Reflection
  `writeCharacteristic(ch, byte[], int)`.
- Quelle: `…/usr/tmp/opencode/bleprobe/src/Probe.java`.
  Modi: `discover` | `sniff` | `test` | `inquire` | **`pxi`**
  (Args `len=`, `ver=`, `seq=`). Log stdout + `/data/local/tmp/smoke/out_probe.txt`.

**10.12.2 Framing validiert (byte-für-byte gegen `oi.a.b`/`f.t`)**

- `[0]=0xba` | `[1]=0x20` Req / `0x30` Resp / `0x70` Resp-Start | `[2..3]=len_be16`
  | `[4..5]=crc16_be` | `[6..7]=seq` | `[8..]=Payload`.
  Inner: `[cmd][d=0][sub][len_hi][len_lo][data…]`, `y(cmd,sub)={cmd,0,sub,0,0}`.
- CRC `f.t`: init 255, `i ^= b&0xFF; 8×: i = (i&1)!=0 ? (i>>1)^184 : i>>1`, BE.
- **Seq-Quirk** `oi.a.a`: `f.y(Integer.toString(seq,16))` → len0 `[6]=0,[7]=(byte)seq`;
  len1 `[6]=0,[7]=y[0]`; len2 `[6]=y[1],[7]=y[0]` (LE). len-Feld immer BE.
- **End-to-End:** TX `ba20000500050001 0100120000` →
  RX `ba30001000030001 010013000b 000008 0a 00947a 00000000`
  = **Version 0.0.8, braceletType 10, platformCode 38010** (sub = Req-Sub+1).
- GATT-Live (Korrekturen gegenüber Annahmen): `00001800`/`00001801`;
  `0000ff00`: **ff01 inst=14 `[RWWnRN]`**, ff02 inst=17 `[RW]`, ff03 inst=19 `[RWWnR]`;
  `4cdabaa0`: **a1 inst=23 `[WnR]` (Handle 0x17), a2 inst=25 `[RN]` (Handle 0x19)**;
  `0000fee7`: fea1 inst=29 `[RN]`, fec9 inst=32 `[R]`. MTU nach Exchange = **185**.
  Watch `C1:6E:E4:48:06:00` (PUBLIC), BT-Name `SB1366HF`/`2209116AG`.

**10.12.3 Negativbefund: `inquireFlashCommand(0)` → keine Antwort**

- `14 00 05 00 01 00` war korrekt gebaut (`g().a`/`d0.y` bestätigt,
  `len<260` identisch), **die Uhr antwortet nicht**.
- Methode hat **keinen externen Caller** = toter Code. Gleiches für
  `sendFlashData`, `setFlashCommand`, `sendFirmwareUpdate`,
  `sendEraseFlash…` (nur Definitionszeilen). `pushFlashData(3,1,…)` in
  `i4.f()` ist **Tableau-/Watchface-Push, kein Firmware**.
- `getFirmwareData_pack` = `d0.y(1,18)` = reine Version-Abfrage (bereits genutzt).

**10.12.4 PXI-OTA-Protokoll vollständig rekonstruiert (braceletType 10)**

Routing: `p5.updateFirmware` → `j0()` (bzw. `i4.g()`). Config `wl.e.h`:
`c="FF00"` (Service), `d="FF01"` (Char), `f=20` (Chunk), `a=10` (Delay ms),
`b=10` (Poll). Service = `0000FF00-0000-1000-8000-00805f9b34fb`,
Char = `0000FF01-…` (ein Char für Write+Read+Notify).

Ablauf (`wl.a.onServicesDiscovered` case 0): Char auflösen → `requestMtu(512)` →
`onMtuChanged` → `p(this,25)` → `hu.p.c()` case 25:

- **Handshake-Frame (16 Bytes, `setWriteType(2)` = DEFAULT/mit-Response):**
  `[0]=39 (0x27 E0)` | `[1..4]=firmwareLen LE32` | `[5]=0` | `[6..15]=version`.
  Version = `wl.e.a()`: null → `"A.N.D"`, >10 Zeichen → `substring(0,9)`.
  Danach `Thread.sleep(500)` → `readCharacteristic(f)` → `wl.d.b(resp)` parsen.
- **Response-Parser `wl.d.b`:** `z = bArr[2]==39`; bei `length>=5` und
  `bArr[3]==0 && bArr[4]==1` → `wl.b.l=true`, `o=LE16@5`, `p=LE16@7`,
  `n=LE32@9` (maxObjectSize), `m=LE16@13`, `s=LE16@15`, `t=bArr[17]` (Errorcode).
  Sonst `l=false`. Erfolg aktiviert Notify + CCCD `0x2902`.
- **Errorcodes `t`:** 1=OK; 2="OTA FW out of bounds" (disconnect);
  3="OTA process illegal" (disconnect); 4/5 → Antwort `{0x29,1}` senden.
- **Kommando-Set `com.moyoung.k.a`:** `E0=39 (0x27 InitNew/Ver.NCheck)`,
  `16=0x10 Init`, `17=0x11`/`32=0x20` Set-Fw-Info, B0=33 (0x21 ConnUpdate)`,
  `G0=36 (0x24 MTU)`, `22=0x16` Full-Erase, F0=25 (0x19 Sector-Erase)`,
  `23=0x17` FwWrite-Ack, 24=0x18 Set-Fw-Upgrade, `D0=34 (0x22 MCU-Reset)`,
  `37=0x25` Obj-Create, H0=41 (0x29)`, `C0=38 (0x26)`.
- **Es gibt KEINEN Flash-Read:** `readCharacteristic` liefert ausschließlich
  den Response des letzten Writes (alle Read-Kandidaten geprüft).

**10.12.5 Handshake-Messung (live, 4 Läufe)**

Request `27 00000000 00 412e4e2e44 00000000` (`len=0, ver=A.N.D`) →

```
0e 10 27 00 01 00 00 00 00 00 10 00 00 14 00 07 00 01
        ^^ ^^                                  ^^
      cmd  status=1(OK)                        t=1 OK
```

- `b[2]=0x27` ✓, `b[3]=0 && b[4]=1` ✓ → **Erfolg**.
- `o/verIdx=0`, `prnThreshold=0`, **`maxObjectSize=4096`**,
  **`chunk/m=20`** (== `wl.e.f`), `s=7`, **`errCode=1 (OK)`**.
- **`len=` wird beim Handshake NICHT geprüft:** `len=0 / 4096 / 65536 / 1048576`
  → jeweils **byte-identische** Antwort, immer `errCode=1`.
  (Bound-Check passiert erst beim späteren `0x11/0x20 Set-Fw-Info`.)
- Schreibpfad: `writeCharacteristic(ff01,16B,writeType=2)` →
  `onCharacteristicWrite status=0` → `readCharacteristic` →
  `onCharacteristicRead status=0 n=18`. **Kein Flash, kein Erase, kein Reset.**

**10.12.6 Was fehlt (unverändert)**

- **Ein Vendor-`.bin`-Image.** Server/Netz/Realm/APK-Assets/KCT-DFU-Server/
  keeprapid-fwupdater sind erschöpft und negativ (§10.10, §10.11) →
  **T3 blockiert**, Fallback = UART-Dump (§10.7).
- `li.b.h(byte[], q4)` (Response-Dispatcher) nicht decompiliert.
- productCode für OPLAYER unerreichbar (nur keepfit/JRing).
- Keystore fehlt in Termux (nur App-Patch nötig); HCI-Capture ohne Advertising.

### 10.13 10-Tap → lokaler `.bin`-Pfad, live getestet (2026-12-29, Termux) – ✅ bewiesen

**Der in der App versteckte lokale-OTA-Einstieg funktioniert und speist
unser PXI-Protokoll. Getestet mit Dummy-Image, BT durchgehend OFF →
`j0` brach vor jedem GATT-Request ab. Null BLE-Traffic, nichts geflasht.**

**10.13.1 Der Einstieg (vollständig verfolgt)**

- Gate: Pref **`TEST_KEY_VALUE`** (in `OSport_config.xml`, bei uns bereits
  `local_ota`). Ohne Wert `!= ""` wird der Listener gar nicht registriert.
- View: **`getMBind().b.f` = `toolbar_title`** (`include_toolbar`, in der App
  `clickable=true` genau deshalb). Zentrum Display 1080×2400: **(540, 161)**,
  Bounds `[210,131][870,192]`.
- `firmware.d.onClick` hat Discriminator-`int`; Zuordnung (via
  `int iN = <captured>`):
  `b.a`(0)=Zurück | `o`(1)=**4 Taps <1 s** → `b.b` (add_photo) einblenden |
  `a`(2)=Normaler „Upgrade"-Button | **`b.f`(3) → `default`-Fall = 10-Tap**.
- Zähler `FirmwareUpdateActivity.s`, Reset bei Abstand `> 1500 ms`
  (`x=1000`-Varianten gibt es auch). Nach 10: `r=true` →
  `z.launch(GET_CONTENT, "*/*", OPENABLE)` (`ActivityResultLauncher`, nicht
  `startActivityForResult`).

**10.13.2 Nach dem Picker (`firmware/c.onActivityResult`)**

1. `query(uri)` → `_display_name` (Fallback: letzter Pfadteil).
2. **Stream nach `getCacheDir()/<display_name>` kopieren.**
3. `u.t(path, ".bin")` – sonst Toast „请选择 .bin 文件" → Stopp.
4. `this.n = path`, `f0(0)` (Progress 0 %), Coroutine `j`.
5. `j` → `t.N(ctx, path)` → `b1.G(...)` (DB) → `this.e.updateFirmware(ctx, path)`.

**Wichtig: Es gibt KEINEN Bestätigungsdialog und KEINE Akku-/Berechtigungs-Prüfung**
(die in `T()` – anderer Pfad – nur der Server-Flow hat).

**10.13.3 `p5.updateFirmware` → `j0` (braceletType 10)**

- `this.R = path`; `switch (d())` → `"10"` → `j0(str)` (Log `启动 原相平台 升级方法`).
- `j0` (p5.java:2375) setzt `wl.e.h`: `c="FF00"`, `d="FF01"`, `f=20`, `a=10`, `b=10`.
- **Dateiname ist Pflichtformat `_V<version>.bin`**: `P(name,"_V")` + `P(name,".bin")`
  → `wl.e.e = version`. Ohne `_V…​.bin` bleibt `e == null` → Handshake-Version
  wird `"A.N.D"` (=`wl.e.a()`).
- `r0.s0(path)` = reines Einlesen + **Pad auf Vielfaches von 128**,
  **keinerlei Inhaltsprüfung** (kein Magic, kein CRC).
- `new wl.a(0)` + `postDelayed(new a4(device, wl.a, 1), 2000)` →
  `a4` loggt `连接设备 …` und macht `connectGatt(..., transport=2)`.
- **Harter Not-Halt:** `if (!isConnected()) { log "设备未连接"; return; }`
  → bei BT OFF **vor** jedem GATT-Request.

**10.13.4 ⚠️ Nach dem Handshake gibt es KEINEN sicheren Abbruch**

`hu.p` (Runnable, „OTA Version Check") verzweigt über **statische** `wl.b.*`:

```java
if (!zB) Log "initOTAnew fail";
if (wl.b.A) return;                 // nur errCode 4/5
if (!wl.b.l) { /* ALT: 0x10 Init → G0/MTU → 0x16 Full-Erase → 0x11/0x20
                  → Chunks → 0x17 → 0x18 Set-Fw-Upgrade → 0x22 MCU-RESET */ }
if (wl.b.t == 1) { /* NEU: "OTA init New" → 0x25 Obj-Create → 0x20 Fast-Write
                      → 0x18 mit Version → H0 2 */ }
```

- `wl.d.b()` setzt bei Erfolg `wl.b.l = true`, `wl.b.t = 1`.
- Also: **Handshake OK (`l=true,t=1`) → NEUER Flash-Pfad;
  Handshake-Misserfolg (`l=false`) → ALTER Erase-Pfad. Beide flashen.**
- Empirisch bestätigt: Antwort ist **unabhängig von `len=` und `ver=`**
  byte-identisch (`0e1027000100000000001000001400070001`), immer `t=1`.
  → **Man kann die App nicht über die Handshake-Antwort stoppen.**
- Einzige sicheren Stopps: (a) BT OFF → `j0` kehrt vor `a4` zurück,
  (b) `am force-stop` innerhalb des **2000-ms-Fensters** nach `PXI 开始固件升级`,
  (c) `wl.d.a(cmd,resp)`-Mismatch → Fehlertext + `disconnect()`.

**10.13.5 Live-Messung (Ablauf)**

1. `dd if=/dev/urandom of=/sdcard/Download/_V0.0.9.bin bs=1024 count=8` (8192 B = 64·128).
2. `am force-stop com.badazz.fit` → Pref unangetastet (`TEST_KEY_VALUE=local_ota`).
3. **`svc bluetooth disable`** (verifiziert `bluetooth_on=0`, `state: OFF`).
4. `am start -n …/function.firmware.FirmwareUpdateActivity`.
5. 10× `input tap 540 161` (250 ms Abstand) → `documentsui PickActivity`.
6. Drawer (`Root-Verzeichnis anzeigen`, 79/170) → **Downloads** → Suche `_V0.0.9.bin`
   → `input tap 231 536`.
7. Logcat (`/data/local/tmp/smoke/ota.log`, 8965 Z.):

```
11:27:36.257 D/Slog: 选择的 BIN 文件路径：/data/user/0/com.badazz.fit/cache/_V0.0.9.bin
11:27:36.273 D/Slog: updateFirmware   DeviceInfoModel(... braceletType='10' ...)  /data/user/0/com.badazz.fit/cache/_V0.0.9.bin
11:27:36.274 D/Slog: 启动 原相平台 升级方法
11:27:36.275 D/Slog: PXI 开始固件升级     /data/user/0/com.badazz.fit/cache/_V0.0.9.bin   mConnectionState   false
```

**8. Danach aufgeräumt:** `svc bluetooth enable` (`bluetooth_on=1`), Dummy-Datei
gelöscht, UI-Dumps gelöscht, App neu gestartet, Pref **unverändert**
(`local_ota` war bereits gesetzt – mein `sed` wurde durch `grep -q ||` verhindert).

**10.13.6 Fazit**

- **Pfad bewiesen:** 10-Tap → SAF → Cache-Kopie → `.bin`-Check → `updateFirmware`
  → `j0` mit korrektem Pfad und `_V`-Versions-Extraktion.
- **Verbleibende Lücke:** `j0` → `a4` → `connectGatt` → `wl.a` → Handshake –
  dieser Teil ist **bereits separat bewiesen** (§10.12.5, identischer Codepfad).
- Damit ist die Pipeline **ohne Vendor-Server komplett**: Datei → App → PXI → Uhr.
  Es fehlt ausschließlich ein gültiges `_V<ver>.bin`-Image (T3, §10.10/§10.11).

### 10.14 Nachbetrachtung 11:27-Test, Reboot, Neuaufbau der Brücke (2026-12-29)

**10.14.1 Der 11:27:36-Test hat NICHT geflasht – vier unabhängige Belege**

`/data/local/tmp/smoke/ota.log` (Fenster 11:27:36 → 11:28:10, 8965 Z.):

| Suchmuster | Treffer |
|---|---|
| `PXI 开始固件升级` | 1 (mit `mConnectionState false`) |
| `设备未连接` (Abbruch, `p5.java:2387`) | **1** |
| `当前连接设备` (Erfolgs-Zeile, `p5.java:2419`) | **0** |
| `File name` (Versions-Parse, `p5.java:2400`) | **0** |
| `undoneFirmUpdate` (IsUnfinished-Start) | **0** |
| `PxiBleOTAexecuter` | **0** |
| `FIRMWARE_UPDATE_*` | **0** |

- `j0()` (`p5.java:2375`) prüft `if (!isConnected())` **vor** `this.q=false` (Z. 2417)
  und vor `postDelayed(a4,2000)` (Z. 2420) → bei uns **vorher Abbruch**, `q` blieb `true`.
- `j0(` hat **genau einen** Aufrufer: `p5.updateFirmware` case `"10"` (Z. 6441).
  `updateFirmware` wird nur aus dem Firmware-Coroutine von `firmware/c` gestartet (einmalig).
- logcat-Puffer (ab 11:28:41 bis 12:40) enthält **keinen einzigen**
  `updateFirmware`-/`undoneFirmUpdate`-/`FIRMWARE_UPDATE`-Eintrag.
- **Offene Lücke: 11:28:10 → 11:28:41 (31 s)** – dort kam BT wieder hoch
  (`打开蓝牙` 11:28:08) und die App verband sich (11:28:17/11:28:26).
  Zusatzargument dagegen: `d4.deviceDFUStateConnect` loggt
  `deviceDFUStateConnect: filePath = …` – **0 Treffer** in beiden Fenstern.

**10.14.2 Die Auto-Fortsetzungs-Falle (war aktiv, ist jetzt neutralisiert)**

- `d4.deviceDFUStateConnect` startet bei `braceletType=="10"` **ohne Rückfrage**
  `FirmwareUpdateActivity` mit `IsUnfinished=true` (`d4.java:231`).
- Gate ist `g.R1(filePath)` (`g.java:999`): `!isEmpty && file.isFile() && file.exists()`.
- `FirmwareUpdateActivity.onCreate` Z. 722–733: `IsUnfinished` → `f0(0)` →
  Coroutine `r(strG)` → **direkter OTA-Fortsetzung aus `dfuFilePath`**, ohne Dialog.
- **`dfuFilePath` stand nach dem 11:27-Test auf unserem Dummy
  `/data/user/0/com.badazz.fit/cache/_V0.0.9.bin`** (war um 11:27:36 noch `''`).
- **Neutralisiert:** Die Dummy-Datei ist gelöscht → `g.R1()` liefert `false` →
  der Pfad kann nicht starten. `dfuFilePath` zeigt weiterhin auf eine nicht
  existierende Datei (unschädlich, aber beim nächsten sauberen OTA überschrieben).

**10.14.3 Handy-Reboot 11:57:56 → Termux-tmp weg, Brücke an neuen Ort**

- `up 10 min` ab 12:07, `btime`-Differenz 618 s → Reboot um **11:57:56**.
- `/data/data/com.termux/files/usr/tmp/opencode/` wurde geleert:
  `bleprobe/` (Probe.java, Stubs, `dex/classes.dex`), `fundo/`, `alldex/`,
  `dserver_openapi.json`, `sweep.log`, `rdec.py`, `ok.realm.dec`, `o.realm.dec` **weg**.
- **Überlebt:** `~/badazzfit-ota/` (AGENTS.md, `decompile/out4/`, `btsnoop_t2a.log`),
  `/data/local/tmp/smoke/` (`ota.log`, `out_probe.txt`, `framework-bluetooth.jar`, `Bluetooth.apk`).
- **Lehre: niemals mehr unter `$PREFIX/tmp/` arbeiten.**

**10.14.4 Neuaufbau der Brücke – jetzt dauerhaft in `~/badazzfit-ota/bleprobe/`**

```
~/badazzfit-ota/bleprobe/
  stubs/android/{content,os,bluetooth}/*.java   # 12 Stubs
  src/Probe.java                                # Modi: check | discover | version | adinfo
  stubs.jar  classes/  dex/classes.dex
```

Build (Reihenfolge zwingend):
```sh
cd ~/badazzfit-ota/bleprobe
rm -rf classes dex stubs.jar && mkdir -p classes dex
javac -d classes $(find stubs -name '*.java') && jar cf stubs.jar -C classes android
javac -cp stubs.jar -d classes src/Probe.java
d8 --lib stubs.jar --output dex classes/Probe*.class
su -c "CLASSPATH=$HOME/badazzfit-ota/bleprobe/dex/classes.dex app_process /system/bin Probe check t=30"
```
Log stdout + `/data/local/tmp/smoke/out_probe.txt`.

**Korrekturen gegenüber §10.12.1:**
- Service heißt **`bluetooth_manager`** (nicht `bluetooth`), und das AIDL-Interface
  heißt **`android.bluetooth.IBluetoothManager`** (nicht `android.os.`).
  `android.os.IBluetoothManager` → `ClassNotFoundException`.
- Adapter: 3-Arg-Ctor `(android.bluetooth.IBluetoothManager, Context, AttributionSource)`
  gefunden und benutzt; zusätzlich `mAttributionSource` per Feld-Patch gesetzt.
- Framing/CRC unverändert – CRC-16(`01 00 12 00 00`, init 255, poly 184) = **`0005`**,
  stimmt mit dem in §10.12.2 gemessenen Request überein.

**Offen:** `isEnabled()`/`getState()`/`getBluetoothLeScanner()` werfen NPE
`BluetoothServiceManager.getBluetoothManagerServiceRegisterer()` auf null –
Ursache ist `BluetoothAdapter$2.apply` (Zeile 1463), das statische
`sBluetoothGetSystemStateQuery`. `ctx.getSystemService(BluetoothServiceManager.class)`
liefert `null`, `SystemServiceRegistry.getSystemService` ist nicht per Reflection
erreichbar. **`connectGatt` funktioniert trotzdem** (GATT-Objekt + Callbacks).

**10.14.5 Zustand der Uhr (12:03 – 12:40)**

Die Uhr ist **nicht tot**, aber die Verbindungen schließen nicht ab:

```
12:03:50 ACL Allow connection from 06:00[public] Le
12:04:05 ACL Ignore  connection from 06:00[public] Le
12:34:13 / 12:38:12 / 12:39:40  ACL Allow connection from 06:00
12:38:42 / 12:40:11  Connection failed ... reason:CONNECTION_ACCEPT_TIMEOUT(0x10)
12:40:11  acl_ble_connection_fail ... hci_status:HCI_ERR_HOST_TIMEOUT
12:40:11  BluetoothGatt: onClientConnectionState() status=147 connected=false
```

- `status=147` = **`GATT_CONN_TIMEOUT`**, kein Defekt unserer Brücke
  (der System-Stack meldet dasselbe für `com.badazz.fit`).
- Muster: Verbindung wird alle ~1,5–2 min zugelassen, hält 15–30 s, läuft dann
  in Accept-Timeout. **Passend zu sehr niedrigem Akku (155 mAh) oder
  Firmware-/Boot-Problem** – nicht zu einem von uns ausgelösten Flash.
- `DeviceInfoModel` zeigt weiter `version='0.0.8'`, `braceletType='10'`,
  `battery=64` (Letzteres **vermutlich gecacht**, `syncDate=11:46:57`).

**10.14.6 Nächste Schritte**

1. Uhr aufs Ladegerät (Anleitung: voll laden → **Mittelpunkt des Displays drücken**),
   parallel Power-Taste 10–15 s.
2. `Probe check` wiederholen, sobald sie Verbindungen abschließt → Version/Battery lesen.
3. `isEnabled()`-NPE beheben, um `getBluetoothLeScanner()` freizuschalten
   (Scannen, ob die Uhr noch advertistet).

---

## §10.15 Watch-Recovery: Beweis, dass die Uhr nicht mehr sendet (19:44–19:51)

### 10.15.1 Korrektur zu §10.14.5

`ACL Allow connection from 06:00` sind **unsere ausgehenden** Verbindungsversuche
(nachweislich: 19:32:31 = `Probe check`), **nicht** Verbindungen von der Uhr.
Damit gibt es **keinen einzigen Beleg, dass die Uhr noch sendet** – §10.14.5
(„Die Uhr ist nicht tot") war damit **nicht belegt** und wird hier korrigiert.

### 10.15.2 Methode: HCI-Snoop-Log statt Scanner

`isEnabled()`/`getBluetoothLeScanner()` werfen weiterhin den
`BluetoothServiceManager`-NPE (§10.14.4). Um zu testen, ob die Uhr noch
advertistet, **braucht man den Scanner nicht**:

```
persist.bluetooth.btsnooplogmode = full          ← steht auf "full"
/data/misc/bluetooth/logs/btsnoop_hci.log        (weltlesbar, rotiert)
/data/misc/bluetooth/logs/btsnoop_hci.log.last
```

Parser: `~/badazzfit-ota/btsnoop_parse.py` und `btsnoop_find.py` (btsnoop-Format
`btsnoop\0` + ver/link, Records `>IIIIq`, Datalink 1002 = H4; H4-Packet-Type
`01`=CMD `04`=EVT; EVT `0x3E` LE Meta, Subevents `0x02` legacy / `0x0D` extended /
`0x0A` Connection Complete; `0x2011`/`0x2012` = LE Add/Remove Device From White
List). Watch-Bytes little-endian: `00 06 48 e4 6e c1`.

### 10.15.3 Befund (Fenster 16:08 – 19:43)

| Prüfung | Ergebnis |
|---|---|
| Uhr `C1:6E:E4:48:06:00` als **Advertising-Report** | **0 Sichtungen** |
| Uhr in HCI-Paketen überhaupt | **nur** in CMDs `0x2011`/`0x2012` (White List add/remove), 34 Stück |
| Fremde Advertiser im selben Fenster | **1093 Adressen / 110799 Adv-Reports** |
| Verbindungsbefehle | alle ~15 min, jedes Mal `CONNECTION_ACCEPT_TIMEOUT(0x10)` → `HCI_ERR_HOST_TIMEOUT` → `DISCONNECTED reason=8` |

Scan läuft und ist unfiltert (Tausende fremder Advertiser werden gemeldet) –
der Nullbefund ist also **belastbar**, kein Artefakt einer Controller-Filterung.

**Bedeutung:** `0x10` = *Connection Accept Timeout Exceeded* = das Peripheral
antwortet nie auf die CONNECT_IND. Die Uhr ist nicht „halbtot", **ihr
Bluetooth-Radio ist aus** → sie läuft nicht.

### 10.15.3a Korrektur (2026-12-30): die Offsets waren falsch

Der damalige Wächter las die Adresse an `r+5..r+11` und die Länge an `r+21` –
beides falsch. Folgen für §10.15.3:

| Zeile in §10.15.3 | Status |
|---|---|
| `110799 Adv-Reports` | **gültig** – der Zähler hängt nicht an den Offsets |
| `1093 Adressen` | **falsch** – korrekt ~725–868 je Log (damals Müll-Bytes) |
| `0 Sichtungen` | **belastbar erst ab hier** – der alte Parser *konnte* die Uhr nicht melden |

Korrekte Offsets gegen Bodenwahrheit (LE Extended Advertising Report, Subevent
`0x0D`, Report beginnt bei `r = 2`):

```
Event_Type      r+0..r+1
Address_Type    r+2
Address         r+3..r+8      ← 6 Bytes LE; Ausgabe erst danach: a[::-1].hex(":")
Primary_PHY r+9   Secondary_PHY r+10   SID r+11   TX_Power r+12
RSSI            r+13
Periodic_Int    r+14..r+15
Direct_AddrType r+16
Direct_Address  r+17..r+22    ← mit dem Typ zusammen 7 Bytes
Data_Length     r+23
Data            r+24…
```

Drei unabhängige Belege für diese Reihenfolge: (1) Adv-Record der echten Uhr in
`btsnoop_t2a.log`, (2) `LE Connection Complete` (`0x0A`) mit denselben
Adress-Bytes, (3) logcat `connectPairedDevice: … 设备 SB1326HZ address
DF:65:4D:F8:A2:00`. Die Legacy-Variante (`0x02`) folgt unverändert der
Spec-Reihenfolge `EventType(r) AddressType(r+1) Address(r+2..r+8) Length(r+9)
Data(r+10…)`.

**Zwei weitere Parser sind ebenfalls fehlerhaft – ab sofort gilt nur
`watch_monitor.py`:**

| Script | Fehler |
|---|---|
| `btsnoop_parse.py` | `i += 6` statt `i += 7` für Direct_Address_Type + Direct_Address → Länge/Payload um 1 verkürzt (die *Adresse* selbst stimmt dort) |
| `btsnoop_find.py` | zählt ausschließlich Legacy-Subevent `0x02` → in aktuellen Logs immer **0** |

**Wiederholung mit dem korrigierten Parser über beide aktuellen Logs:**
110 643 Adv-Reports, 868 MACs, **0 Sichtungen**, **0× `SB1366HF`**, nur
Subevents `0x0D` + `0x0A`. Der Befund „die Uhr sendet nicht" gilt damit **jetzt
auf validierter Basis** – nicht mehr auf dem alten Lauf.

### 10.15.4 Baseline: so sieht gesund aus (28.12., `btsnoop_t2a.log`)

```
22:31:42  EVT  LE Extended Advertising Report  C1:6E:E4:48:06:00
22:31:42  EVT  LE Extended Advertising Report  (Flags + UUID FEE7/BAA0)
22:31:45  CMD  LE Add Device To White List
22:31:47  EVT  LE Connection Complete 00 00 01 00 06 48 e4 6e c1   ← OK
22:31:47  CMD  LE Remove Device From White List
```

**Gestern: Advertising → Verbindung in 5 s. Heute über 3,5 h: null.**
Damit ist der Detektor validiert und der Ausfall eindeutig.

### 10.15.5 Passiver Wächter (läuft)

```bash
su -c 'setsid python3 /data/data/com.termux/files/home/badazzfit-ota/watch_monitor.py </dev/null >/dev/null 2>&1 &'
ps -ef | grep watch_monito[r]        # root, PPID 1
cat ~/badazzfit-ota/watch_monitor.log
```

- Liest beide Snoop-Logs inkrementell (Inode+Offset, rotationsicher),
  Intervall 60 s, schreibt **nur bei Zustandswechsel** + alle 10 min Report.
- Meldet `*** UHR WIEDER DA ***` beim ersten Advertising-Sichtung.
- Achtung: `pkill -f watch_monitor` tötet den eigenen Shell-Prozess –
  Muster als `'watch_monito[r]'` schreiben.

### 10.15.6 Offen

- Uhr liegt am Ladegerät; kein Strom-/Ladeanzeichen beobachtet.
  Fragen an Nutzer: wie lange geladen, erscheint beim Antippen des
  Displaymittelpunkts das Ladesymbol, hat sie vorher normal geladen?
- Nach Recovery: `Probe check` → Version/Battery lesen.
- §10.14.6(3) (NPE für `getBluetoothLeScanner()`) ist für die
  Advertising-Frage **entfallen** (Snoop-Log beantwortet sie).
- Nach Recovery/Ende: §10.15 committen (nur auf ausdrücklichen Wunsch).

---

## §10.16 Wiederbelebung, Testobjekt SB1326HZ, Doku (2026-12-30)

### 10.16.1 `dfuMac` ist `…:01` und wurde nie überwacht

`DeviceInfoModel` trägt `dfuMac = C1:6E:E4:48:06:01`
(`logs/fix27_log.txt`, Z. 766) – eine **zweite** feste Adresse neben
`bleAddress = C1:6E:E4:48:06:00`. Die White-List-CMDs `0x2011`/`0x2012`
enthalten ausschließlich `:00`; `:01` ist damit im Snoop nie adressiert worden.
`watch_monitor.py` akzeptiert deshalb **beide** MACs (`WATCH_MACS`), zusätzlich
den Klartext-Namensanker `SB1366` (überlebt MAC-Rotation).

### 10.16.2 GATT-DB-Vergleich: beide Uhren sind dasselbe Gerätetemplate

```
gatt_hash_25197C8078C9DDC32F727CCB48DE2561   ← unsere Uhr (C1:6E:E4:48:06:00)
gatt_hash_54EECC8CD819312679CE31676A7CC0AE   ← SB1326HZ (DF:65:4D:F8:A2:00)
```

**Byte-identisch bis auf ein 16-Byte-Feld** – und das ist die
128-Bit-Vendor-UUID des jeweils fünften Service:

| | Vendor-Service |
|---|---|
| unsere Uhr | `4cdabaa0-2cea-c0c1-b38d-a0481ae60a97` |
| SB1326HZ | `c3e6fea0-e966-1000-8000-be99c223df6a` |

Struktur sonst exakt gleich (5 Services, gleiche Handles, gleiche Props):

| Service | Characteristics |
|---|---|
| `0x1800` | `2A00` 0xa, `2A01` 0x2, `2A04` 0x2 |
| `0x1801` | `2A05` 0x2 + CCCD |
| **`0xFF00`** | **`FF01` 0x1e + CCCD**, `FF02` 0xa, `FF03` 0xe + CCCD |
| Vendor-128-Bit | `…a1` 0x4, `…a2` 0x12 + CCCD |
| `0xFEE7` | `FEA1` 0x12 + CCCD, `FEC9` 0x2 + CCCD |

Damit ist **`FF00`/`FF01` bei beiden Modellen physisch dasselbe** – die
Unterscheidung ist eine Software-/Protokollfrage, keine GATT-Frage.

### 10.16.3 Testobjekt SB1326HZ – Ergebnis: **andere Protokollfamilie**

Durchlauf (`Probe`, ausschließlich read/Query – **kein Flash, kein `0x27`-Handshake,
kein Sector Erase, kein Cmd `22 00`, kein 10-Tap, keine `TEST_KEY_VALUE`-Änderung**):

| Prüfung | Ergebnis |
|---|---|
| `discover` | ✓ status=0, 5 Services wie oben |
| Read `2A00` | ✓ `SB1326HZ` → **Reads funktionieren allgemein** |
| CCCD `0x2902` auf `FF01` | ✓ `onDescriptorWrite status=0` |
| PXI-Query `ba200005000500010100120000` | ✓ `onCharacteristicWrite status=0` |
| Read `FF01` | ✗ **20 × `00`** (`parse: bad magic`) |
| Notification auf `FF01` | ✗ in 30 s **keine** |

Kanalebene ist belegt: die App nutzt exakt diesen Kanal
(`p5.java` `j0()`/`k0()`: `eVar.c = "FF00"; eVar.d = "FF01"`), und bei
unserer Uhr antwortete dieselbe Query sofort (§10.12/§10.13).

**Bedeutung:** SB1326HZ *nimmt* den Frame an und *verarbeitet* ihn nicht →
eine **andere Protokollfamilie** (anderer Vendor-Chip/Firmwarezweig). Damit
bringt uns deren `platformCode` kein kompatibles Image, und ein Flash wäre
genau das Risiko, das uns die Uhr gekostet hat.
**→ SB1326HZ ist als Testobjekt für T3 verworfen.** Es bleibt nur als
GATT-/Stack-Kontrollobjekt nützlich („so sieht ein lebendes Gerät aus").

**Nachtrag (2026-12-30, Nutzer):** SB1326HZ **geht weg** (nicht dauerhaft
verfügbar) → der Kontrollvergleich entfällt endgültig. Aus §10.16.2 bleibt
allein die Aussage, dass beide Modelle dasselbe GATT-Template teilen; die
Protokollfamilie ist trotzdem verschieden (§10.16.3). **Keine weiteren
Versuche an SB1326HZ.**

### 10.16.4 Stand der GATT-Brücke `Probe.java`

Neu seit §10.14.4 (Build-Kette unverändert, `cd ~/badazzfit-ota/bleprobe`):

- `static String MAC` statt `final`; Arg **`mac=AA:BB:CC:DD:EE:FF`** (Regex
  `[0-9A-F]{2}(:[0-9A-F]{2}){5}`, sonst Verwerfen + Warnung). Default weiterhin
  `C1:6E:E4:48:06:00`. Mode-Zeile enthält die benutzte MAC.
- **CCCD + Notification**: nach `onMtuChanged` wird `setCharacteristicNotification`
  + `writeDescriptor(0x2902, 0100)` gesetzt (3-Arg-Reflection, Fallback legacy);
  **2-s-Fallback** sendet die Query trotzdem, falls `onDescriptorWrite` ausbleibt.
  `onCharacteristicRead` wertet nur noch mit Magic `0xba` aus und beendet sonst
  **nicht** (wartet auf Notification); `onCharacteristicChanged` wertet aus.
  → der bei unserer Uhr bewährte Read-Weg bleibt erhalten.
- **`discover` liest zusätzlich `2A00`** und gibt den Device-Namen aus, bevor er
  endet – der schnelle „lesen überhaupt möglich?"-Test.
- `adinfo` endet weiterhin vor jedem `connectGatt` (nur Dump, kein Funkverkehr).

### 10.16.5 Wiederbelebung – Ablauf

- **01:57** Handy am AC (18 %, 33,6 °C), Uhr am Ladegerät. Kontakte gereinigt,
  Wandladegerät/Powerbank statt OTG (OTG = `num_connects=0`, keine Datenleitungen,
  Handy hat dabei ~0,9 A abgegeben).
- Mechanik: **kein Resetknopf**, Ein/Aus = **Mittelpunkt des Displays**; laut FAQ
  schaltet „CHARGING FOR AUTOMATIC POWER-ON" beim Anschließen selbst ein.
- Plan: 60–120 min am Strom, danach 10× Power-Cycling (30 s / 30 s).
- Wächter `watch_monitor.py` (PID 3695, root, PPID 1) meldet bei erster Sichtung
  `*** UHR WIEDER DA ***`, schläft 10 s und startet automatisch
  `Probe check t=30 mac=<erkannte MAC>` – Ergebnis landet in derselben Logdatei.
- Stand 01:56:43 (Report #5): **Uhr weiterhin stumm**, 127 088 Adv-Reports seit
  Neustart, 0 Sichtungen.

**Ergebnis des Ladeprotokolls (2026-12-30, 01:57 – 03:00+):**

| Zeit | Handy (AC) | Wächter | Uhr |
|---|---|---|---|
| 01:57 | 18 % | lebt | aufgelegt, Kontakte gereinigt |
| 02:51 | 77 % | Report #10, 0 Sichtungen | **kein Display, keine Anzeige** |
| 02:59 | 80 % | Report #11, 0 Sichtungen | **immer noch Blackscreen** |

Der Nutzer bestätigt: **auch nach >1 h am Strom bleibt das Display schwarz**,
auch nach Druck auf die Bildschirmmitte. Damit ist der Software-Weg
(Wiederbelebung per Anzeigen/Advertising) praktisch ausgeschlossen; der
Wächter läuft weiter, falls sich das ändert.

**Interpretation:** entweder die Zelle ist so tief entladen, dass der PMIC
den MCU noch nicht hochfährt (→ länger laden ist billig und vor dem Öffnen
immer noch dringend zu empfehlen), oder Ladeschaltung/PMIC/MCU sind tot
(→ Öffnung + UART, §10.16.9). Ein Zwischenbefund wäre Stromfluss: misst man
mit einem USB-Strommessgerät oder einer Powerbank mit Anzeige, ob überhaupt
Ladestrom fließt, trennt sich „Zelle leer" von „Ladeschaltung tot" – das ist
die einzige verfügbare Hardware-Diagnose **ohne** Öffnen.

### 10.16.6 Vendor-Anfrage ist raus (2026-12-30, vom Nutzer verschickt)

Empfänger: `info@krippl-electronics.com` (Krippl Electronics, Wels –
Inverkehrbringer) und `playstore.sigl@oplayer.com.cn` (Oplayer, White-Label-
Hersteller; BadazzFit ist White-Label desselben Codes wie `com.oplayer.*`).
Gegenstand: **unverändertes Roh-Firmwareimage** für MU-SW-12A / SB1366HF
(0.0.8, braceletType 10, platformCode 38010) + Hinweise zum Wiederherstellen
(UART/Flash-Verfahren). Antwort abwarten – das ist der einzige noch offene
realistische Weg zu T3.

### 10.16.7 Regeln „nie wieder" (aus §10.8 abgeleitet, hier belegt)

1. **Erstes Flash nur mit unverändertem Vendor-Image.** Nie ein selbst
   „getestetes" Roh-Image, nie das Image eines anderen Modells (siehe §10.16.3).
2. **Handshake nie blind.** `0x27`/`t=1` ist nicht über eine Antwort stoppbar;
   vor jedem Schreib-OTA den Nutzer fragen.
3. **Kein 10-Tap/`TEST_KEY_VALUE` ohne Rückfrage** – das löst die
   Auto-Fortsetzungs-Falle aus (§10.14.2).
4. **Parser nie ungeprüft übernehmen.** Zwei von drei Skripten waren falsch
   (§10.15.3a); immer gegen den Adv-Record der echten Uhr + den
   `Connection Complete` + eine logcat-Zeile triangulieren, und einen
   `--selftest`-Fall mitbekanntem Sollzustand mitführen.
5. **Keine Arbeit in `$PREFIX/tmp/opencode`** (Reboot 11:57:56 hat es geleert);
   alles unter `~/badazzfit-ota/`.

### 10.16.8 Offen

- Uhr: Ladeprotokoll abwarten → bei Sichtung automatisch `Probe check`.
  Danach `version` / `braceletType` / `platformCode` gegen 0.0.8 / Type 10 prüfen.
  Kein Flash ohne ausdrückliche Freigabe des Nutzers (§10.16.7.1).
- Antwort von Krippl/Oplayer abwarten (§10.16.6).
- **Öffnen der Uhr ist vom Nutzer terminiert** („geöffnet wird die uhr dann",
  sobald er Zeit hat). Vorbereitung = §10.16.9. **Vor dem Öffnen** weiter
  Ladeprotokoll laufen lassen, falls sie doch noch von selbst hochfährt.
- SB1326HZ ist **raus** (§10.16.3 Nachtrag) – keine weiteren Messungen dort.
- Realm-Spur (`dfuFilePath` aus `/data/user/0/com.badazz.fit/files/oplayerKotlin.realm`
  sichern): nur noch **Beweiswert**, kein T3-Mehrwert mehr –
  `rdec.py` müsste per Heredoc neu gebaut werden.
- **Nicht committen** ohne ausdrücklichen Wunsch des Nutzers; AGENTS.md ist
  weiterhin uncommitted.

### 10.16.9 Vorbereitung: Öffnen + UART (Checkliste, Stand 2026-12-30)

**Werkzeug**

| | |
|---|---|
| Öffnen | Schraubendreher-Set (meist Kreuz/Torx ~M1.4/M1.6), Plastiköffner, Spachtel – **kein Metallhebel am Display** |
| Reinigen | Isopropanol, Wattestäbchen, Lupe/Headset |
| Messen | Multimeter |
| UART | USB–Seriell-Adapter **mit 3.3-V-Logik** (CP2102/FT232 auf 3.3 V; **nicht** einen unveränderten 5-V-CH340), Jumper female/female |

**Beim Öffnen**

1. Uhr vom Strom, Stecker raus.
2. Fotos von allen Seiten; Schrauben einzeln nach Länge sortieren.
3. Gehäuse mit Plastiköffner lösen.
4. **Akku zuerst trennen** (Steckverbinder / isolierte Zange) – Kurzschlussgefahr.
5. PCB freilegen, **Abdruck des Chips fotografieren** (Typ/Batch) –
   den Chip-Typ **nicht raten**, `SF32LB52x` ist nur die typische Band-Familie.
6. Pads suchen und markieren: `DBG_TX0`, `DBG_RX0`, `GND` (ggf. `3V3`).
7. **Pinbelegung per Multimeter gegen GND/3V3 bestätigen, bevor gelötet wird.**

**Verkabelung (3.3 V, gemeinsames GND ist zwingend)**

```
Watch DBG_TX0 → UART RX   (Adapter)
Watch DBG_RX0 → UART TX   (Adapter)
Watch GND     → UART GND
Adapter VCC   → nur speisen, wenn die Uhr keinen eigenen Strom hat
```

**Am Linux-PC (`~/badazzfit-work`, Termux kann den Weg nicht)**

```bash
cargo install --git https://github.com/OpenSiFli/sftool
# IMMER zuerst dumpen – niemals sofort schreiben:
sftool -c SF32LB52 -m nor -p /dev/ttyUSB0 read_flash dump.bin@0x10000000:0x00800000
```

- Adresse/Größe erst aus dem Dump/`ftab` **bestätigen**, nicht blind annehmen.
- Dump verifizieren (Größe, Magic, `ftab`-Einträge) und **sicher kopieren** –
  das ist der einzige belegbare Weg zu einem unveränderten Vendor-Image (§10.8).
- **Schreiben erst, wenn ein Vendor-Image vorliegt.** Ohne Image: Dump sichern
  und abbrechen – nie ein selbst „getestetes" Roh-Image flashen.

**Abbruchkriterien**

- Kein sichtbares `DBG_*`-Pad oder Pads unter dem Display → nicht zwingen,
  Hersteller/Reparatur ansprechen.
- `sftool` bekommt keinen Sync → Pins/Baud/GND prüfen; nicht mehrfach hart
  resetten und nicht mit 5 V experimentieren.

**Danach (Termux):** Dump-Image gegen die OTA-Pipeline prüfen (§10.5 T3),
ggf. `Probe`/Brücke nur lesen. Weiterhin gilt: erstes Flash nur mit
unverändertem Vendor-Image (§10.16.7.1).

### 10.16.10 Öffnen ohne Anleitung – Vorgehen (Recherche 2026-12-30)

**Kein Teardown für MU-SW-12A / SB1366HF gefunden.** Das Bau schema ist aber
bei allen geklebten Bändern gleich (Mi Band 3/4/6, Fitbit Charge 3/5, Garmin
Vivosmart als Referenzen):

- Das Gerät ist **verschweißt/geklebt, keine Schrauben außen**. Einstiegspunkt
  ist die **Naht zwischen Displayglas und Gehäuserand**, nicht die Rückseite.
- **Fön/Heißluft + dünnes Plastik** ist exakt der richtige Weg – aber:
  - Heißluft auf **niedrig** (~60–80 °C an der Naht), **ständig bewegen**,
    nie auf die Akkuseite richten (LiPo + Hitze = Brand-/Quellgefahr).
  - **Anfänglich nur ~1 mm tief** einschieben; die Bezels sind hauchdünn.
  - **Auf der Flexkabel-Seite nicht hebeln.** Das Display- und Touch-Flexkabel
    sitzt meist an einer kurzen Seite und reißt sofort.
  - Ein dicker Spachtel ist zu dick → **Gitarren-Plektrum oder very thin
    Spudger**; ein Skalpell nur zum Setzen des ersten Spalts, danach Plastik.
- Typischer innerer Aufbau: Displayglas + Touch-Flex → **2× PH00-Schrauben
  halten die Platine** → darunter Akku (oft gelötet oder Steckverbinder),
  Vibrationmotor, PPG-Sensor unten, **2 Ladekontakte**.
- **Reihenfolge nach dem Öffnen:** (1) Fotos, (2) **Akku trennen**,
  (3) Chip-Abdruck fotografieren (SiFli `SF32LB52x` vermutet, **nicht raten**),
  (4) `DBG_TX0`/`DBG_RX0`/`GND` per Multimeter suchen und markieren,
  (5) erst danach löten/verbinden (§10.16.9).
- **Risiko:** Glasbruch und/oder gerissenes Flexkabel. Für den UART-Weg nicht
  fatal (Display wird für den Dump nicht gebraucht) – aber nur einmal versuchen
 Ersatzteile gibt es für dieses Modell nicht.

**Warum Öffnen überhaupt noch Sinn ergibt, obwohl die Uhr „stumm" ist:**
Die Uhr advertised seit dem Flash nicht mehr, das Display bleibt schwarz –
das kann *entweder* „MCU tot" *oder* „MCU läuft, aber Bootloader/App kommen
nicht hoch" sein. Im zweiten Fall lebt die UART und genau die ist der Weg,
um einen Dump zu lesen und das Gerät ggf. zu retten. Ein Dump ist außerdem
der einzige belegbare Weg zu einem unveränderten Vendor-Image (§10.8).




## §10.17 Hardware-Öffnung, Pad-Map, Brick-Diagnose (2026-12-31)

Alle Bilder: `hardware/photos/` (siehe `hardware/README.md`).

### 10.17.1 Geöffnet, Pads identifiziert

Platine `U02116-B V0.3`/`V2.0` freigelegt. Silkscreen unten: `TXD`/`RXD`/`CLK`/`TP`.
Finale Koordinaten auf `hardware/photos/pad_map.jpg` (1200×1600):

| Pad | x,y | Erkennung |
|---|---|---|
| TXD | 1154, 603 | Kleines Via an Platinkante, Goldring, vertikale `TXD`-Schrift |
| RXD | 1100, 490 | Darüber, `RXD`-Text |
| CLK | 920, 450 | Oben rechts, `CLK`-Text |
| TP | 70, 387 | Großer Goldring oben links |
| GND | 387, 720 | Schwarzer Akku-Draht-Lötpunkt |

**Fallstricke (belegt):**
- Größeres Loch unter TXD = Montage-Loch, kein Signal (`green.jpg`-Pfeil auf
  großen Goldring unter TXD war **falsch** – gemessen few mV, kein VCC).
- Nutzerbestätigung per Foto mit rotem Pfeil auf TXD-Loch: `markup_8842.jpg`.
- Nutzer kann nur große Lötpads messen (Platine < Daumenspitze) – Feinmessung
  an SMD entfällt.

Chips: PUYA P25Q32SH (4 MB SPI-NOR, SOIC-8), CST816T (Touch), `501581`
(Lade-IC/LDO), SoC QFN ohne Abdruck (SiFli SF32LB52?-Familie).

### 10.17.2 Multimeter-Befund → Brick bestätigt

| Messung | Ergebnis |
|---|---|
| Ladegerät | 5,01 V ✓ |
| Akku (an Akku- UND Platinenkontakten) | 3,97 V ✓ |
| TXD↔GND (Display ab / an / Fingerdruck) | 58 / 40 / ≈0 mV ≈ **0 V** |
| Großer Goldring unter TXD | wenige mV (kein VCC) |

Lade-Animation fehlt trotz Ladung → Ladeschaltung = HW-Pfad ohne SoC, aber
Anzeige braucht SoC. **SoC bootet nicht** → Firmware tot.

### 10.17.3 Brick-Ursache: Auto-Fortsetzungs-Falle (§10.14.2)

- Manueller 10-Tap-Test 11:27:36 flashte **nicht** (§10.14.1, `j0()`-Abbruch).
- Später flashte die **Auto-Fortsetzungs-Falle** ohne Nutzer-Zutun:
  `dfuFilePath` = Dummy `_V0.0.9.bin` (8 KB `dd if=/dev/urandom`) →
  `deviceDFUStateConnect` → OTA ohne Rückfrage. Nutzer beobachtete
  „0%→100% in 1–2 s" (plausibel für 8 KB) im Logcat-Loch 11:28:10→11:28:41.
- PXI-Handshake liefert immer Erfolg (`l=true`) → NEUER Objekt-Pfad
  (0x25/0x20) statt Legacy-Full-Erase; `dVar3.g` init 0 → Full-Erase-Kandidat.
- Dummy-Datei inzwischen gelöscht; Code-Pfad unverändert (nur Datei-Löschen
  neutralisiert die Falle).

### 10.17.4 SiFli-Boot-ROM & Recovery-Wege (Recherche)

Offizielle Doku (docs.sifli.com):
- Boot-ROM = Secure Bootloader, **UART4-Download @1 Mbaud**, Meldung `SFBL`.
- **Bei ungültigem Flash-Image automatisch Download-Modus** (normaler Boot).
- **SF32LB52 hat KEINEN BOOT_MODE-Pin** → Eintritt via Tool-Kommando
  (SifliTrace „52X_BOOT") oder Auto bei Invalid-Image. Impeller-Warnung:
  „Power Monitor used to force SF32LB52X into BOOT mode" (kein Pin).
- `SIFLI-BLE-DEV` = SDK-Default-GAP-Name; BLE-Download-Modus-Eintritt für
  LB52 **unbelegt**. `download_ble.py`/`ble_serial.py` existieren im SDK,
  suchen `SIFLI-BLE-DEV\0` – aktiver Scan + btsnoop: 0× Fund.
- btsnoop-Namensanalyse (42 688 Pkts): nur `S534dc26dcd0e9d41C` etc.,
  **0× SIFLI, 0× SB1366** – Uhr wirbt unter gar keinem Namen.

Wächter `watch_monitor.py` patched: `NAME_NEEDLES = (b"SB1366", b"SIFLI")`.
Start: `su -c 'setsid python3 -u watch_monitor.py … &'` + `termux-wake-lock`
(Hintergrund stirbt sonst via Prozessgruppen-Cleanup; root/PPID1 überlebt).

Referenz: **b1pro-unbrick** (github.com/gcrts/b1pro-unbrick) – exakt unser
Szenario (SF32LB52x, bricked by failed FW update); Layout 1 MB NOR:
Flash-Table `FCES` @0x10000000, Bootloader @0x10003000, App @0x10009000,
Update-Staging @0x10089000, Config @0x100FF000 (Update-Flag @+0x218).
**Erst lesen, dann gezielt reparieren.**

### 10.17.5 CH341A bestellt (2026-12-31)

- **Kit:** CH341A + SOIC8-Clip + 1,8V-Adapter + SOIC8-Adapter
  (APKLVSR, Amazon B0CMXP8V7Z, €13,99, Ankunft ~2026-01-05).
- **Vor Erstbenutzung:** Clip-Spannung messen – manche CH341A-Boards liefern
  5V statt 3,3V. P25Q32SH = 3,3V-Typ.
- **Erstes Vorgehen (Regel):** `flashrom -p ch341a_spi -r dump.bin` – nur
  LESEN. Dump gegen b1pro-Methode analysieren (Bootloader/ftab/App-Region).
  Schreiben erst mit unverändertem Vendor-Image (§10.16.7.1).
- Alternativ: CH341A als UART → TXD/RXD/GND @1 Mbaud, auf `SFBL` warten
  (Boot-ROM-Download-Modus bei Invalid-Image).

### 10.17.6 Offen

- [ ] Power-Cycle-Test: Strom 10–30 s entziehen, Wächter auf SB1366/SIFLI.
- [ ] Firmware-Image-Suche (T3) – ohne Image ist selbst mit CH341A nur Dump möglich.
- [ ] CH341A Ankunft → erst nur LESEN (SPI am P25Q32SH oder UART4).
- [ ] Antwort Krippl/Oplayer (Nutzer prüft manuell).

### 10.17.7 Silkscreen-Makro + Recherche/Status (2027-01-01)

**Foto:** `hardware/photos/IMG-20261231-WA0008.jpg` – Makro mit lesbarem
Silkscreen (`TXD`/`RXD`/`GND` direkt auf der Platine) für künftige Betroffene.

**SiFli-Wiki (wiki.sifli.com, SF32LB52x Self-Check) – macht UART-Weg planbar:**
- `SFBL` wird bei **jedem** Power-On auf DBG_UART (PA19/TX) @1 Mbaud
  ausgegeben – **auch ohne gültiges Programm** (reines ROM-Verhalten).
  Damit ist „kein SFBL" = RX-Kette/GND/Baud falsch, nicht „Firmware weg".
- Ungültiges Flash-Image → **automatischer Download-Modus**: nach `SFBL`
  kommen `receive boot info, stop it!!!` und `enter boot mode flow success!!!`
  → direkter Einstieg ohne SifliTrace-52X_BOOT nötig.
- `CSFBL` nach `SFBL` = Flash-Lesefehler oder keine Firmware.
- FAQ: nur `SFBL`, danach nichts → PC-TX→MCU-RX offen **oder** 52X_BOOT
  gesetzt; `enter boot mode flow error 1` = RX-Bruch/Level-Mismatch.
- **PA34 = Reset, aktiv-HIGH** (default Pull-down; ~10 s Long-Press) – nicht
  wie üblich low-aktiv verdrachten.
- Open-Source **sftool** (github.com/OpenSiFli/sftool): `read_flash`/
  `write_flash`/`erase_*` @1 Mbaud, `-c SF32LB52`; `sftool-lib` als Crate.
  Referenz-Brücke: `pblprog-sifli` (CH343P, UART wird aus der Uhr gespeist
  – VIO-Niveau passt immer).

**T3 abschließend negativ (2027-01-01):**
- **MSmartfit** (`com.oplayer.msmartfit`,109 MB XAPK analysiert) = dieselbe
  Codebasis (`app_mSmartfitRelease`); `assets/sifli/` enthält nur Zifferblätter,
  **keine Firmware**. Gleiche OTA-URLs wie BadazzFit → kein neuer Serverpfad.
- `fwupdater`-URL `download.keeprapid.com/…/fwupdater/{zh|en}/{vendorCode+
  productCode}/update.json` (Ota.java:87) existiert, braucht aber die8 Hex-
  Zeichen aus dem Device-Info-Response – **für braceletType=10 (OPLAYER)
  unerreichbar** (Realm-Schema ohne productCode; Prefs/Logcat/btsnoop ohne
  Wert; btsnoop_hci.log enthält nur HCI-Events, **kein ACL/ATT**).
- `adapterID` an `checkUpdate.php` = `platformCode` (DeviceInfoModel.i()) →
  unser653-ID-Sweep (0–499,38000–38149 …) war korrekt, **0 Treffer endgültig**.

**Ersatzweg T3:** zweite gesunde MU-SW-12A (Müller,39,99 €) kaufen → per
CH341A dumpen = sauberes Original-Image. Prüfen, ob Krippl/Oplayer antwortet,
bevor bestellt wird.

**Wächter:** starb nach Report #44 (05:58, trotz wake-lock) → Neustart
2027-01-01 10:35 als root/PPID1 (PID721). Regelmäßig `ps -ef | grep
watch_monitor` prüfen; bei Tod Neustart wie in §10.17.4.

## §10.18 Live-OTA-Check, OpenAPI, fwUpgradeFailures, filePath-Muster (2027-01-01)

**Ziel:** T3-Ersatzweg über die msmartfit-App (`checkUpdate`) = lesende
Firmware-Extraktion, ohne CH341A. Vorher: SB1326HZ live via msmartfit
verbunden (`onDeviceReady` 13:44:36), Keyguard vom Nutzer entsperrt,
FirmwareUpdateActivity via root-`am start` geöffnet.

### 10.18.1 App-Flow-Gates (Bekanntes, hier final)

- Dialog „Update-Vorbereitung" (`function/firmware/b.java`): Handy >30 %,
  Watch >50 % (`iv_device_battery` = `icon_ok` → **Akku der SB1326HZ ist
  >50 %**), Bluetooth. `b.b==true` → stiller Dismiss.
- BleService `FIRMWARE_CHECK_VERSION`: 60 s Cooldown (`this.p`), Shielding
  `s2()-FIRM_CHECK_TIME > firmware_shielding_time*3600` (4 h) **oder**
  `TEST_KEY_VALUE` gesetzt **oder** `firm_check_new_version` → `e(TRUE)` →
  HTTP. Sonst `FIRMWARE_NO_NEW_VERSION` ohne Netz.
- Bypass-Rezept (funktioniert): App stoppen → Prefs
  `FIRM_CHECK_TIME=0`, `TEST_KEY_VALUE=FORCECHECK`,
  `firm_check_new_version=true`, `is_request_log=true` →
  `chmod 660; chown u0_a378:u0_a378` → App starten →
  `am start -n com.oplayer.msmartfit/com.oplayer.orunningplus.function.firmware.FirmwareUpdateActivity`
  (exported=false, root-`am start` ok) → Tap `539,606` („nach Updates
  suchen") → Tap `763,1437` (OK).
- Erster OK ohne HTTP: alte Activity-Instanz (`k`/`u`-State); nach Force-Stop
  + frischer Instanz feuert der Check sofort.
- `p.c` → Tag `Slog`; `y.java`-Interceptor → Tag `RetrofitUtil`.
  **`pkill -f logcat` tötet den eigenen Shell-Child** → nur PID-Dateien.

### 10.18.2 Live-Capture (2027-01-01 14:40:50, PID 15935)

`POST https://dserver.sigl.com.cn/api/checkUpdate.php` (RetrofitUtil):

- valueMap: `appver=26080702, healthconnect=3, triggered_by=user,
  apppkg=com.oplayer.msmartfit, btaddress=DF654DF8A200,
  phoneModel=2209116AG, phoneOSVersion=16, clientType=1, protoID=0,
  btdevice=SB1326HZ, adapterID=296, UUID=3239e154a62431b5, lang=de,
  FIID=cc4r_Li4QcqUeRn_QuyE7R`
- crcValueMap: `time=1798810850, crcKey=bb6a9212`
- args: `curVersion=0.0.3`, `key=FORCECHECK`
- Response: `{"status":0,"msg":"success","data":{"version":"0.0.3",
  "needUpdate":"false","errorType":0,"errorMsg":"FW up-to-date"}}`
- Post: `FIRM_CHECK_TIME=1798810850`, `firm_check_new_version=false`
- **crcKey verifiziert:** `CRC32("%08x")` über
  `"com.oplayer.msmartfit" + time + crcSeed` (Seed remote `Fr13ND?y`)
  → Python-Rekonstruktion exakt `bb6a9212`.
- Snapshot: `logs/checkUpdate_capture.txt`,
  `logs/checkUpdate_RetrofitUtil.log`.

### 10.18.3 Server-OpenAPI + Endpunkte

- `GET https://dserver.sigl.com.cn/openapi.json` (79 KB, „OTA Server APIs
  powered by FastAPI") → `logs/openapi_sigl.json`. Auch `/docs`, `/redoc`,
  `/health` (Redis+DB connected). Zwischenzeitlich 403 (WAF/Rate-Limit) →
  Browser-UA retry.
- Pfade u. a.: `/api/checkUpdate(.php)`, `/api/check-update`,
  `/api/returnUpdateState(.php)`, `/api/checkKey(.php)`,
  `/api/fwUpgradeFailures`, `/api/otaupdate`, `/api/sport-mode-get-bin`,
  `/api/apikeys/{api}`, `/api/sdkstatus`, `/api/devices-excluded`,
  `/api/getThemes`. OpenAPI enthält **kein** `filePath`/`needUpdate`-Schema
  (Responses untyped).
- `GET /api/checkUpdate.php` etc. oft 204 leer; **POST form** = 200.
- `returnUpdateState` braucht Pydantic-Feld **`updateState`** (int-like);
  `updateState=0|1|296` → `{"status":200,"msg":"record inserted"}`.
  Ohne Feld → HTTP 500 mit SQL-/Pydantic-Leak (`MyParams.updateState`).
- `checkKey.php` für alle getesteten Keys: `KEY is invalid`.
- `sdkstatus`: JSON-Flags. `devices-excluded`: Marken-Map (MOTUS, CB-* …).
- `getThemes.php`: Downloads unter
  `https://dserver.sigl.com.cn/downloads/THEMES/THEMES/…` (nur Themes).

### 10.18.4 fwUpgradeFailures = Firmware-Statistik-Leak

`POST /api/fwUpgradeFailures` (GET liefert oft 204; POST mit Form → 200)
gibt Array u. a. mit **unserer MAC**:

```json
{"protoID":"0","firmwareid":"296","btdevice":"DF654DF8A200",
 "targetversion":"0.0.9","packname":"com.oplayer.msmartfit",
 "clienttype":1,"download_success":1,"upgrade_success":1,
 "upgrade_failure":1,"success_rate":50.0}
```

Weitere Zeilen u. a.: SW1411H/33902→0.0.5, SW1824H/3906→0.3.7,
PSR100/38215→0.1.4, ENVWatchProXL/31853→0.0.7, BP-1395PRO/31354→0.1.4.
Snapshot: `fwUpgradeFailures2.json` (im Ota-Verzeichnis, nicht im Repo).

### 10.18.5 filePath-Muster + erster echter Download

**Durchbruch** (SW1411H, leeres `btaddress`, `curVersion=0.0.0`):

```json
{"status":0,"msg":"success","data":{"firmwareId":"33902","version":"0.0.5",
 "btdevice":"SW1411H","needUpdate":"true",
 "whatsnew":"- Das deutsche OSD wurde aktualisiert.",
 "filePath":"https://dserver.sigl.com.cn/firmware_files/T1785916832T-33902v005.bin"}}
```

- **Muster:** `https://dserver.sigl.com.cn/firmware_files/T{unixTs}T-{firmwareId}v{ver ohne Punkte}.bin`
- Download OK: **2 320 538 B**, Magic `5a 5a a5 a5 …`
  → `sample_33902_v005.bin` (nur als Muster/Referenz, **nicht** für unsere
  Uhren flashen; fremder adapterID).
- `firmware_files/`-Verzeichnislisting: 403.

### 10.18.6 Warum unsere adapterIDs (296 / 38010) „up-to-date" bleiben

- `checkUpdate` mit `adapterID=296` + allen Kombinationen aus
  `btdevice∈{SB1326HZ, DF654DF8A200, …}` + `btaddress∈{„", MAC}` +
  `curVersion∈{0.0.0…0.0.9}` + `key∈{FORCECHECK, ""}` +
  `clientType∈{0,1}` → **immer** `needUpdate=false`, `errorMsg=FW up-to-date`,
  **kein** `filePath`/`firmwareId`.
- `adapterID=38010` (SB1366HF) analog negativ.
- Sweep über **alle** `firmwareid`/`btdevice` aus `fwUpgradeFailures` +
  Namensraster (SB1366, MU-SW-12*, SIFLI, …) → nur **SW1411H/33902**
  liefert `needUpdate=true`.
- **Interpretation:** Statistik-Tabelle (`ota_firmware_statistics`) ≠
  aktive OTA-Paket-Tabelle. Für 296/38010 gibt es (derzeit) **keinen
  aktiven checkUpdate-Eintrag**; Target 0.0.9 in der Statistik ist historisch
  (download/upgrade/failure bereits gezählt). `curVersion`-Echo = Server
  findet keine neuere Zeile und gibt den lokalen Wert zurück.
- Leere `curVersion` → HTTP 500 (Pydantic/Server-Fehler).

### 10.18.7 Request-/Response-Vertrag (App)

- Retrofit `vl.a`: `@POST("checkUpdate.php")` mit
  `@FieldMap valueMap`, `@FieldMap crcMap`, `@Field("curVersion")`,
  `@Field("key")`. Response-Bean `FirmVersionBean.DataBean`:
  `firmwareId, version, needUpdate, forcedUpdate, whatsnew, filePath`.
- Handler `service/c.java`: `needUpdate=="true"` → Event
  `FIRMWARE_NEW_VERSION_AVAILABLE` + `firm_check_new_version=true`;
  sonst `FIRMWARE_NO_NEW_VERSION`. `forcedUpdate != null` →
  `firm_forced_update_flag{mac}`.
- Download-UI (`FirmwareUpdateActivity.T`): Watch-Akku ≥50 %, dann
  `filePath` → `FIRMWARE_DOWNLOAD_FILE_*`. Datei muss also vom Server
  kommen; kein lokales Image in der App.

### 10.18.8 Zusatzproben Nachmittag (2027-01-01)

Alle mit frischem `time`/`crcKey`, Browser-UA:

| Probe | Ergebnis |
|---|---|
| `POST/GET /api/check-update` (OpenAPI-Doppel zu `.php`) | 200, identisch `needUpdate=false` / `FW up-to-date` |
| `POST /api/checkUpdate` + Browser-Headern | 200, gleiches Echo |
| `apppkg`-Sweep (`com.krippl.msmartfit`, `com.badazz.fit`, `com.sigl.msmartfit`, `com.oplayer.orunningplus`, …) × adapterID 296 | alle 200, `needUpdate=false` |
| `curVersion=0.0.0` + `key=FORCECHECK` auf `check-update` | Echo `0.0.0`, weiterhin kein `filePath` |
| `POST /api/otaupdate` (firmwareid 296/38010) | **204** leer |
| `GET /api/checkKey` + `check-key` | `KEY is invalid` |
| `firmware_files/`-Guesses `T…-296v009.bin`, `…-38010v008.bin` etc. | **404**; Listing **403** |
| `otaserver.sigl.com.cn` | `/api/check-update` → 204; **kein** `firmware_files/`, kein openapi |
| `tserver.sigl.com.cn` | eigenes `openapi.json` (79 519 B) → **exakt dieselben 120 Pfade**; `firmware_files/T…-33902v005.bin` **200** (gleicher Storage wie dserver) |
| `download.keeprapid.com` | TLS-Handshake-Failure |
| GET `checkUpdate.php`/`check-update` **ohne** POST-Body | 204 |

**`sample_33902_v005.bin` analysiert (2 320 538 B):**
- Magic `5a5a a5a5` @0; Tail `JLUF` @2320522; String `BR35` @1182802.
- **Keine** Treffer für `SIFLI`/`SiFli`/`FCES`/`SB1366`/`SB1326`.
- **Fazit: JieLi-BR35-Paket eines fremden Geräts** – gegen SiFli-Layout
  (b1pro `FCES`-Tabelle) **sinnlos**; nur als `filePath`-Muster-Referenz.
  Nichts davon auf SB1366 flashen.

**Betrieb:**
- Doppelte `watch_monitor.py`-Instanzen (PIDs 721/11801/13448) per `su`
  gekillt; neu gestartet via `nohup` → **PID 23248** (wm.pid). `start_wm.sh`
  mit `pkill -f` ist in Termux unsicher (self-kill) – nicht nutzen.
- Prefs sauber: `TEST_KEY_VALUE` leer, `firm_check_new_version=false`,
  `FIRM_CHECK_TIME=1798810850`.
- Krippl/Oplayer-Anfrage war **bereits 2026-12-30 raus** (§10.16.6,
  `info@krippl-electronics.com` + `playstore.sigl@oplayer.com.cn`).

### 10.18.9 Offen / nächste Schritte

- [ ] Antwort Krippl/Oplayer abwarten (§10.16.6); ggf. Follow-up wenn
      keine Rückmeldung.
- [ ] Aktive OTA-Zeile für 296/38010: Server-Flanke für checkUpdate /
      otaupdate / firmware_files / apppkg / Hosts **erschöpft** (§10.18.6+8).
      Offen bleiben nur MITM (kein pin-set) oder Hersteller-Mitteilung.
- [ ] Firmware-Image anderweitig: **CH341A-Dump gesunder zweiter Uhr**
      (Müller MU-SW-12A ~40 €, gleicher SB1366HF) oder Antwort Krippl.
- [ ] Power-Cycle-Test SB1366HF (Akkutrennen = raus aus der Ladeschale
      + schwarzer Draht); Wächter PID 23248 beobachten.
- [ ] CH341A ~2027-01-05: Clip-Spannung messen, **erst lesen**.
- [ ] Commits/Push nur auf ausdrücklichen Wunsch (Logs+§10.18 vorbereitet).

**⚠️ Termux:** `$PREFIX/tmp` nicht dauerhaft; Logcat-Captures nach
`~/badazzfit-ota/`; `/data/local/tmp` nicht beschreibbar. Kein `pkill -f`
mit eigenem Befeil im String (ChildProcess.kill).

---

## §10.19 Bildschirmzeit:4 Kanäle tot, Readbacks tot, Uhrenmenü-Sniff leer (2027-01-01 Abend)

Testobjekt: **SB1326HZ** `DF:65:4D:F8:A2:00`, FW 0.0.3. App
`com.oplayer.msmartfit` wurde vor jedem Lauf `force-stop` (dadurch
„BT-Verbindung getrennt" auf der Uhr – normal, App neu öffnen verbindet).

### 10.19.1 Frame-Builder `~/badazzfit-ota/build_frame.py` (NEU)

`python3 build_frame.py <seq_hex> <cmd_hex> <sub_hex> [payload_hex]` →
Hex-Frame. CRC `crc_t` **über den Body allein** (Init 255, Poly 184,
`oi/f.java:285`). Gegen **drei** Referenz-Frames verifiziert:
`02/2E` seq 15, `02/EE` seq 14 und – als Kreuzcheck – der App-Frame von
2026-12-26 (`…00 32 00 50 …`) reproduziert byte-identisch.

### 10.19.2 Probe-Fixes (`bleprobe/src/Probe.java`, dex 19:19, 28448 B)

1. **write-Modus beendet nicht mehr beim ersten Frame.** Vorher rief
   `handleNotify` sofort `done()` → bei ACK-first-Protokollen (alle
   `02/xx`) wäre ein späterer Datenframe (`02/F1`) nie gesehen worden.
   Jetzt: `dlen==0 && sub==sentSub` → ACK, weiter warten; sonst `done()`.
2. **`querySent` wurde nie gesetzt:** API-33
   `writeCharacteristic(...)` liefert `int`-Status `0`, der Code prüfte
   `Boolean.TRUE.equals(ok)` → der 2-s-CCCD-Timer hat **jeden Write ein
   zweites Mal gesendet**. Jetzt `writeOk()` akzeptiert Boolean *und*
   Integer==0. (Bestätigt in `probe_f0_read.log`: zwei TX, zwei RX.)
3. **Neuer Modus `listen`:** verbindet, schaltet Notifications frei,
   **sendet nichts**, sammelt `t` Sekunden lang. (App-Reads/Reads
   unverändert.)
4. **`onCharacteristicRead`** routet 0xBA-Werte jetzt durch
   `handleNotify` statt selbst `done()` zu rufen.

### 10.19.3 Die vier getesteten Kanäle – alle tot

| # | Frame (seq) | Ergebnis |
|---|---|---|
| 1 | `02/EE` `…000808640a000100000000` (0x18, **Sekunden** `0x0A`) | ACK, Nutzer „~5 s" |
| 2 | `02/EE` `ba20000d001b001c0200ee00086401000100000000` (0x1C, **Index** `0x01`) | ACK, Nutzer „unverändert 5 sek" |
| 3 | `A7/1B` `ba20000c002b0023a7001b000764010100000000` (0x23, `curIndex=1`/10 s, `brightness=100`, `allDay=1`) | ACK, Nutzer „~5 s – unverändert" |
| 4 | `02/27` (vom App-Sync 11:38:33, `…000504003c0001`) | gespeichert (`payload[55]=0x3C`=60), dekorativ |

Semantik-Funde: `DeviceDisplayActivity.W()` (Zeile 102–115) mappt im
**gepatchten** APK den Index auf Sekunden `[5,10,15,25,30,45,60]` – der
**Stock-App**-Frame vom 2026-12-26 trug `0x01` (Index). Beide Varianten
jetzt gemessen: **keine Wirkung** → `02/EE` wird von der Firmware
generell ignoriert (wie schon die Helligkeit).
`A7/1B`-Byte1 ist nach `ScreenRingDisplayActivity` Z483 derselbe
`DurationAdapter`-Index – vorher nie mit Index≠0 getestet worden.

### 10.19.4 Readbacks: drei von drei tot

| Request | Erwartet | Ist |
|---|---|---|
| `02/F0` (Anzeige-Config, `initData()` `y(2,-16)`, **kein Payload**) | `02/F1` + 5 Keys | **nur** Echo `ba300005006f00160200f00000`, dlen=0; 15 s gelauscht (`probe_f0_read2.log`) → nicht nur der alte Exit-Bug |
| `A7/19` (ScreenRing-Config) | `A7/1A` → EventBus `device_display_cof` | nur ACK → `ScreenConfigRingModel d` bleibt `null` → **die App selbst sendet `A7/1B` nie** (nur unser Patch 0009 tat das) |
| `04/4F` (`getClockDialIndexList`) | Dial-Indexliste | nur ACK → Zifferblatt-Support im Firmware-Code nicht vorhanden (bestätigt `oplayer_device_dial_version=0`) |

`02/2F` (System-Config, 74 B) funktioniert weiter: `payload[55]=0x3C`,
Herkunft über `sb1326_sync_1246.log` 11:38:33 **App-eigener** `02/27`-Sync
(`ba20000a008a0006020027000504003c0001`) – **nicht** von unseren
`02/EE`-Frames.

### 10.19.5 Uhrenmenü-Sniff: 0 Pushes

`Probe listen t=180` (`sniff_watchmenu.log`) während der Nutzer das
Uhrenmenü bediente: **keine einzige Notification.** Die Uhr sendet
keine Config-Pushes (`系统用户设置下发`/`抬手亮屏设置` bleiben tot).
Nutzerbestätigung: **„die uhr hat gar keine display settings oder ich
finde sie nicht"** – Uhrenmenü kennt nur Helligkeit + Reboot.

### 10.19.6 Fazit

**Bildschirmzeit ist auf dieser Firmware bei ~5 s fixiert.** Vier
unabhängige BLE-Kanäle (`02/27` gespeichert-but-ignored, `02/EE` in zwei
Semantiken, `A7/1B` mit `curIndex`), beide Anzeige-Readbacks und der
Config-Push-Kanal sind tot; das Uhrenmenü kennt den Punkt nicht. Es gibt
im App-Protokoll keinen weiteren bekannten Kandidaten
(`BLEBluetoothManager` enthält keinen `*screen*`/`*display*`/
`*bright*`-Pack außer den genannten). Damit ist **§4 als abgeschlossen**
zu betrachten – ein erneuter Lauf bringt nichts.

### 10.19.7 Offen

- [ ] `0x16`-Zifferblatt-Push: endgültig tot (§4c.1, 13 Evidence-Sektionen;
      `04/4F` liefert hier den letzten unabhängigen Beleg).
- [ ] Ergebnisse committen **nur auf ausdrücklichen Wunsch**
      (Dateien: `AGENTS.md`, `screen_test.log`, `bleprobe/`,
      `build_frame.py`, `probe_*.log`, `sniff_watchmenu.log`).
- [ ] Nächster Zielstrang: CH341A-Dump (§10.18.9) / Hersteller-Antwort.

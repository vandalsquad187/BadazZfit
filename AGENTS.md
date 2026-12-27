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
| 4 | Eigenes Zifferblatt (Watchface) designt bekommen | **Designer läuft** (Patches `0012`–`0015`, siehe §4c); **Push an die Uhr offen** – physischer Test nötig |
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
| **`02/EE`** (`W()`, 8 Bytes) `[luminance][lightUpTime][dashboard][raise][startHi][startLo][endHi][endLo]` | ACK mit leerem Payload | **ignoriert.** Helligkeit 25↔100 → sichtbar keine Änderung (Nutzer: „bildschirm wirkt auf max helligkeit") |
| **`A7/1B`** (`ScreenRingDisplayActivity.W()`, 7 Bytes) `[brightness][curIndex][allDay][open][close]` | ACK | **ignoriert.** `brightness=25` → keine Änderung, Dauer weiter ~5 s |
| **`02/27`** (`p5.n0()`, 4 Bytes) `[language][12h][**screen**][pair]` | ACK **und dauerhaft gespeichert** | **gespeichert, aber nie angewandt** |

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
Speicher-/Sende-Dialog erscheint. Offen ist nur noch der tatsächliche Push
auf die Uhr (physischer Test) und die Foto-Auswahl unter „Hintergrund".**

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

**Noch nicht verifiziert:** ob „OK" ein Zifferblatt wirklich auf die Uhr
schreibt (dazu braucht es die physisch verbundene Uhr – im Test lief kein
GATT-Handshake). Außerdem reagiert das Schließen-Icon
`img_dial_design_page_close` auf Tap nicht; der Werkzeug-Rücksprung gelingt
nur über die Werkzeugleiste **bevor** eine Page geöffnet wurde.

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
2. **Eigenes Zifferblatt – Restschritt:** physischer Test, ob
   „Speichern und senden" → `OK` ein Zifferblatt wirklich auf die Uhr
   schreibt (§4c). Dazu braucht es die verbundene Uhr; im Test lief kein
   GATT-Handshake. Danach ggf. „Hintergrund" → Foto-Auswahl durchtesten.
3. **`img_dial_design_page_close` reagiert nicht** (§4c) – nervig, aber
   kein Blocker: die Werkzeugleiste ist erreichbar, solange keine Page
   offen ist.
4. **Stage-2-Debloat** (nach Firebase-Ersatz, siehe §7).
5. Ggf. Capability-Flag auch in `UniversalSettingsActivity` (Zeile ~392,
   `xi/d.p`) erzwingen, falls die Zeile dort gebraucht wird.
6. Langfristig: eigene App auf den extrahierten Sifli/CRP/KCT-Bibliotheken.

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
| Push auf die Uhr | ⏳ nicht getestet (kein GATT-Handshake im Testlauf) |

### Veröffentlichung

```bash
git push origin main
gh release create vX.Y.Z BadazzFit_vX.Y.Z.apk \
    --title "BadazzFit vX.Y.Z" --notes-file RELEASE_NOTES.md
```

Git-Zugang über `gh`: `git config --local credential.helper "!gh auth git-credential"`.

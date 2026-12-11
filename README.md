# MJ / Studio · Game Manager

Portable Windows-Desktop-Anwendung für Spiele, Waffen, Recoilmuster und ADS-Kalibrierung.

## Download und Einrichtung

Lade das aktuelle ZIP unter [GitHub Releases](https://github.com/thespecialonemj-cmd/MJ-Studio/releases/latest) herunter, entpacke es in einen beschreibbaren Ordner und starte GameManager.exe. Beim ersten Start ist die Profilliste leer. Persönliche Einstellungen und Dateien werden lokal im Ordner data neben der EXE gespeichert.

Game Manager prüft beim Start auf neuere GitHub-Releases. Vor der Installation zeigt die Anwendung die verfügbare Version an und fragt nach einer Bestätigung. Bei Abbrechen bleibt Game Manager geöffnet. Über das Changelog kannst du die Update-Suche erneut starten. Der Updater sichert die vorhandene Installation vor dem Austausch der Programmdateien unter UpdateBackups und ergänzt fehlende Einstellungen. Bei einer älteren Installation ohne automatische Updates kannst du einmalig Updater.exe aus dem separat entpackten ZIP verwenden.

Unter **Hotkeys → Globale Hotkeys** lassen sich Mausausgabe, globale Haltungstasten, Mini-Overlay und Recoil-Overlay per Taste oder Maustaste umschalten. Die Hotkeys steuern die jeweiligen Kontrollkästchen direkt. Sie wirken im Vordergrundprozess des ausgewählten Spiels, wenn dort Recoil aktiviert ist.

## Versionierung und Changelog

Ein Klick auf das MJ-Logo links oben öffnet das Changelog mit installierter Version, Veröffentlichungsdatum und Änderungen. Über **Updates** lässt sich dort auch manuell nach Updates suchen. Das Logo lässt sich auch mit Tab und Enter bedienen.

Die gemeinsame Quelle ist `src/ReleaseNotes.json`: `Version` enthält die aktuelle Versionsnummer im Format `Hauptversion.Nebenversion.Korrektur` (Start: 1.0.0). Für eine neue Veröffentlichung die Nummer erhöhen und einen Eintrag mit derselben Version, Datum und Änderungen oben in `Releases` ergänzen. Frühere Einträge bleiben erhalten. Korrekturen erhöhen die letzte Nummer, neue Funktionen die mittlere Nummer, inkompatible Änderungen die erste Nummer. Ein erneuter Build allein erhöht die Version nicht.

Der Windows-Build erzeugt das ZIP in output. Das öffentliche Paket enthält die Laufzeitdateien und das Update-Schema. Daten aus lokalen Installationen bleiben auf dem jeweiligen Rechner.

Voraussetzungen sind Windows 10 oder 11 x64, Windows PowerShell 5.1 und .NET Framework 4.x.

## Oberfläche

Die WPF-Oberfläche verwendet eine gemeinsame Fluent-orientierte Gestaltung aus `src/Fluent.xaml`: dunkle Steuerelemente und Dialoge, blaue Akzente, abgerundete Eingaben und Auswahlfelder sowie sichtbare Auswahl- und Fokuszustände. Die linke Navigation wechselt zwischen Spiele, Hotkeys, Analog und Crosshair. Der Profilbereich scrollt als Ganzes, sodass Waffenkarte und Recoiltabelle auch in kleineren Fenstern erreichbar bleiben. Das Mausrad funktioniert auch über den Kurven, Eingabefeldern und Buttons unterhalb der Waffenkarte. Tabellen mit eigenem Scrollbereich scrollen zuerst selbst und geben am Rand an die gesamte Seite weiter. Die Titelleisten verwenden auf unterstützten Windows-Versionen den dunklen Modus. Es werden keine zusätzlichen UI-Laufzeiten oder externen Bibliotheken benötigt.

Alle Aktionsbuttons kombinieren ihre Textbeschriftung mit einem skalierbaren Vektoricon. Die Icons werden zentral in `src/Fluent.xaml` definiert und über `CommandParameter` ausgewählt: gleiche Aktionen wie Löschen/Entfernen verwenden überall dasselbe Symbol, auch in Dialogen und im Updater.

## Spiele und Waffen

- Unter **Spiele** ein Spiel anlegen und Namen sowie optional ein Icon hochladen (PNG, JPG oder BMP). Icons werden in `data/icons` kopiert; die Originaldatei wird danach nicht benötigt.
- **Spiel bearbeiten** ändert Name und Icon. Beim Anlegen und Bearbeiten zeigt **Gespeichertes Icon auswählen** alle bereits hochgeladenen Icons mit Vorschau. Das aktuelle Icon ist vorausgewählt. Auch derzeit ungenutzte Icons können erneut verwendet werden; dabei wird keine zusätzliche Datei angelegt. **Kein Icon** entfernt die Zuordnung. **Neues Icon hochladen …** bleibt für neue Bilder verfügbar. Änderungen werden erst mit **Speichern** übernommen.
- **Empfindlichkeit Hüfte** und **Empfindlichkeit ADS** sind optionale Textfelder in „Spiel bearbeiten“. Sie speichern InGame-Einstellwerte ausschließlich zur Information und beeinflussen weder Recoil noch Kalibrierung. Beide Werte erscheinen unter der aktiven Waffe in gleicher Schriftgröße; die Spieleliste links zeigt sie nicht an. Leere Angaben werden mit „—“ dargestellt.
- Jedes Spiel besitzt beliebig viele Waffen. **+ Waffe** öffnet das zunächst ausgeblendete Namensfeld. Einen Namen eingeben und **Waffe erstellen** oder Enter wählen. **Abbrechen** oder Escape schließt das Feld; ein Spielwechsel verwirft eine noch nicht angelegte Waffe.
- Die Auswahl im Waffen-Dropdown aktiviert sofort diese Waffe und deaktiviert die bisherige. Projektweit existiert nur eine aktive Waffen-ID. Ein Spiel ohne Waffen deaktiviert die bisherige Waffe.
- Die Anzeige **Aktiv: Spiel / Waffe** zeigt die aktuelle Auswahl. Ein Wechsel stoppt eine laufende Mausausgabe; vor erneutem Start muss eine Maustaste losgelassen werden.
- Jede Waffe besitzt getrennte Recoilmuster für **Stehen** und **Knien**. Die bearbeitete Haltung ist unabhängig von der aktiven Haltung rechts oben.

**Spiel löschen** entfernt das Spiel und sämtliche zugehörigen Waffen einschließlich Recoilmustern, RPM-Werten, Attachment-Zuordnungen, Empfindlichkeitsangaben und Mapping aus den Konfigurationsdateien. Nicht mehr referenzierte Kalibrierungen und Waffenbilder werden bereinigt. Gemeinsam genutzte Kalibrierungen und Waffenbilder bleiben erhalten. Alle Spiel-Icons bleiben dauerhaft in der wiederverwendbaren Icon-Bibliothek; ebenso bleibt die gemeinsame Attachment-Bibliothek erhalten. Erst nach erfolgreichem Speichern werden ungenutzte Waffenbilddateien entfernt. Mindestens ein Spiel bleibt erhalten. Der Build entfernt außerdem veraltete Bilddateien aus dem Release, damit gelöschte Dateien dort nicht erneut mitgeliefert werden.

**Aktuelle Eingaben** oben in der Mitte zeigt systemweit die gerade gehaltenen Tastatur- und Maustasten, getrennt durch `+`. Losgelassene Tasten verschwinden. Links/Rechts/Mitte sowie die beiden seitlichen Maustasten werden unterstützt. Es wird kein Eingabeprotokoll gespeichert.

## Waffenübersicht

Die Waffenkarte der ausgewählten Waffe verwendet die Werkbank-Ansicht: Waffenbild und Feuerrate links, rechts die nummerierte Attachmentliste mit Bild, Name und Aktionen. Die Karte wächst mit der Attachmentanzahl und zeigt alle Einträge ohne eigenen Scrollbereich. Bei schmaler Kartenbreite stehen diese beiden Bereiche untereinander. Bei ausreichend Fensterbreite steht sie neben der Spielprofilbeschreibung, bei schmaleren Fenstern darunter. Beim Anlegen und Bearbeiten des Spielprofils steuert **Waffenkarte anzeigen**, ob die Karte sichtbar ist. Die Einstellung wird pro Spiel gespeichert. Neue und bisherige Profile zeigen die Karte standardmäßig an. Ausblenden gibt den belegten Platz frei und erhält Waffenbild, Attachments und Feuerrate unverändert. **Bild …** öffnet die Waffenbildauswahl des aktiven Spiels. **Eigenes Bild importieren …** kopiert ein eigenes Bild (PNG, JPG oder BMP) in `data/<Spielprofil>/weapons`, wo es ebenfalls wiederverwendbar ist. **+ Attachment** öffnet eine durchsuchbare Übersicht ausschließlich der Attachments im Ordner des aktiven Spielprofils mit Bildvorschau; mit Strg ist Mehrfachauswahl möglich. Attachments können unabhängig von Typ oder Waffenkompatibilität in beliebiger Reihenfolge hinzugefügt werden. Ein Attachment in der Karte auswählen und mit **Nach oben** / **Nach unten** verschieben oder mit **×** entfernen. Auswahl, Reihenfolge und Waffenbild werden automatisch pro Waffe gespeichert und gelten für beide Haltungen. Die Übersicht ist rein visuell und verändert weder Recoilmuster noch Kalibrierung, Mapping oder Feuerrate. Die PNG-Vorschauen unter `data/<Spielprofil>/attachments/previews` ermöglichen die Anzeige ohne zusätzliche WebP-Decoder.

## Gemeinsame Kalibrierung pro Spiel

Der Button **Kalibrierung** sitzt direkt unter **Spiel bearbeiten**. Die Werte gehören zum ausgewählten Spiel und gelten automatisch für alle seine Waffen. Eine Zuordnung pro Waffe entfällt.

Beide Buttons zeigen zusätzlich ein Icon. Solange eine gültige horizontale oder vertikale Messung fehlt, steht oben mittig auf der Spielseite der Hinweis **Bitte zuerst kalibrieren**. Er verschwindet nach vollständiger Kalibrierung und erscheint nach einer DPI-Änderung erneut.

1. Maus-DPI eingeben und übernehmen. Eine DPI-Änderung löscht beide Achsenmessungen dieses Spiels.
2. Während der gesamten Messung im ADS bleiben, also durch das verwendete Visier zielen.
3. **Horizontal · 180°** auswählen. Im Spiel eine Ausgangsrichtung anvisieren, F8 drücken, genau 180° drehen und erneut F8 drücken.
4. **Vertikal · 180°** auswählen. Genau nach unten zielen, F8 drücken, bis genau nach oben schwenken und erneut F8 drücken. Der tatsächliche Blickbereich muss 180° ermöglichen; an der Blickgrenze stoppen.
5. **Zurück zu Recoil** wählen. Alle Waffen des Spiels verwenden die gespeicherten Messwerte.

F8 misst nur im geöffneten Kalibrierungsbereich, auch nach dem Wechsel ins Spiel. Spiel-, Waffen- und Achsenwechsel, Änderung der DPI, Abbrechen und Verlassen des Kalibrierungsbereichs stoppen eine laufende Messung. Historische Messwinkel bleiben erhalten. Bei geänderter Empfindlichkeit oder Zoom neu kalibrieren. Andere Spiele behalten ihre eigene Kalibrierung.

## Recoilmuster

Stehen und Knien erscheinen gleichzeitig nebeneinander mit kleinem Abstand. Jeder Bereich enthält seine eigene Kurve und Recoiltabelle mit automatischem Speichern sowie eigenen Buttons für Punkte, Kopieren und Einfügen. Es gibt keine Umschaltbuttons mehr. Die aktive Haltung bleibt von der Bearbeitung unabhängig und wird weiterhin über die globalen Hotkeys bestimmt.

| Eingabespalte | Bedeutung |
| --- | --- |
| Geschwindigkeit (°/s) | Winkelgeschwindigkeit. 0 erzeugt eine Pause. |
| Richtung (°) | 0° oben, 90° rechts, 180° unten, 270° links. |
| Dauer (ms) | Dauer dieser Bewegung vor der nächsten Zeile. |

Beispiel: `10 °/s · 180° · 500 ms` bewegt über eine halbe Sekunde insgesamt 5° nach unten. Dezimalpunkt und Dezimalkomma werden akzeptiert. Mit **+ Punkt** und **Punkt entfernen** Zeilen bearbeiten. Mindestens ein Punkt bleibt erhalten. Werte werden automatisch übernommen und gespeichert, sobald die Eingabe mit Enter, Tab oder durch Verlassen des Feldes abgeschlossen wird. Hinzugefügte und entfernte Punkte werden ebenfalls sofort gespeichert. Die Änderung betrifft nur die bearbeitete Haltung der jeweiligen Waffe. Der Kurvenverlauf aktualisiert sich automatisch.

Die Kurvenansicht zeigt genau einen räumlichen Bewegungspfad mit gleicher Skalierung beider Achsen: horizontal in Grad (°), positiv nach rechts, und vertikal in Grad (°), positiv nach unten. Die Tabellenwerte Geschwindigkeit (°/s), Richtung (°) und Dauer (ms) ergeben die Bewegung jedes Abschnitts. Die Kurve beginnt bei 0°/0° ohne separate Startpunktmarkierung; die nummerierten grünen Endpunkte entsprechen den Tabellenzeilen. Die Kurve dient ausschließlich als Anzeige. Änderungen erfolgen in der Tabelle und aktualisieren die Kurve automatisch.

Bei sichtbarer Waffenkarte befinden sich **Feuerrate (RPM)** und **Zeit pro Kugel (ms)** unten rechts in der Karte. Ist die Waffenkarte ausgeblendet, erscheint derselbe Bereich wieder unter den Buttons und der Beschreibung der Recoiltabelle. Die Eingabe **Rounds per minute (RPM)** wird pro Waffe automatisch gespeichert und gilt für beide Haltungen. **Zeit pro Kugel (ms)** zeigt 60.000 / RPM, gerundet auf ganze Millisekunden ohne Nachkommastellen (z. B. 900 RPM → 67 ms). Dezimalpunkt und Dezimalkomma sind erlaubt. Leeren entfernt die Angabe; ungültige Werte überschreiben den gespeicherten Wert nicht. Die Feuerrate dient zur Berechnung der Anzeige und verändert das Recoilmuster nicht.

**Kopieren** und **Einfügen** stehen neben **Punkt entfernen**. Kopieren überträgt die gesamte Tabelle der bearbeiteten Haltung als Text mit drei tabulatorgetrennten Spalten (Geschwindigkeit, Richtung, Dauer) in die Zwischenablage. Einfügen ersetzt die Tabelle der bearbeiteten Haltung und speichert sie automatisch; andere Haltungen und Waffen bleiben erhalten. Ungültige oder leere Inhalte werden mit einem Hinweis unter der Tabelle abgelehnt, ohne die vorhandene Tabelle zu ersetzen.

Die Tabelle zeigt drei gleich breite Spalten mit abgerundeten Wertefeldern. Ein Doppelklick oder F2 öffnet ein Feld zur Bearbeitung; Tab wechselt zum nächsten Feld. Die Tabellenhöhe passt sich der Anzahl der Punkte an. Ungültige Eingaben zeigen einen Hinweis direkt unter der Tabelle und überschreiben keine gespeicherten Werte; bis zur Korrektur ist die Mausausgabe pausiert. Alle Anwendungsbuttons sind abgerundet. Der Kalibrierungshinweis liegt innerhalb des Spielprofilbereichs und bleibt zur gesamten Fensterbreite zentriert.

Für die Mausausgabe den Recoilbereich geöffnet lassen, ins Spiel wechseln und linke und rechte Maustaste halten. Die gespeicherte Kurve der aktiven Haltung läuft einmal. Loslassen stoppt. Fehlende Achsenmessungen blockieren die jeweilige Bewegung. Kalibrierung und Hotkeys blockieren die Ausgabe. Die Ausgabe nutzt Windows SendInput; Spiele und Windows-Einstellungen können die sichtbare Bewegung beeinflussen.

## Mapping pro Spiel

Spielspezifische Mappings werden am Spielprofil gespeichert und gelten unabhängig von der Waffenauswahl für alle Waffenprofile dieses Spiels. Normale Tastenausgaben verwenden Scancodes; für das Loslassen bleibt der Scancode des Tastendrucks erhalten.

Die Auswahl für Eingabe und Ausgabe enthält auch Sonderzeichen wie `$` und `/`. Sonderzeichen-Ausgaben werden direkt als Unicode-Zeichen ausgegeben, ohne Shift-/Alt-Kombinationen zu simulieren. Für Spielaktionen sind physische Tasten vorgesehen: beispielsweise `Divide` für die einzelne Nummernblock-/-Taste. Direkte Unicode-Texteingabe wird von einer Spielsteuerung nicht zwangsläufig als Taste erkannt. Die Erkennung eines physischen Sonderzeichen-Eingangs berücksichtigt weiterhin das Tastaturlayout. Sonderzeichen lassen sich direkt aus den Auswahlfeldern wählen; die Aufnahme einzelner Tastatur- und Maustasten bleibt erhalten.

Die Checkbox **Wartezeit** wird pro Mapping-Zeile aktiviert. Ohne Häkchen wird sofort gemappt; mit Häkchen gilt die einmal pro Spielprofil eingestellte gemeinsame Haltezeit. Standard für neue Zuordnungen: ausgeschaltet und 300 ms; einstellbar sind ganze Werte von 1 bis 60000 ms. Während des Wartens wird die Originaltaste unterdrückt. Loslassen vor Ablauf gibt die Originaltaste einmal aus und hält sie mindestens 50 ms, damit die Ausgabe nicht im selben Moment wieder losgelassen wird. Ab Erreichen der Haltezeit wird die zugeordnete Taste einmal für 50 ms gedrückt und automatisch wieder losgelassen. Längeres Halten und Tastaturwiederholung lösen keinen weiteren Impuls aus; erst nach Loslassen und erneutem Drücken kann ein neuer Impuls folgen. Mappings ohne Wartezeit bleiben bis zum Loslassen der Quelltaste aktiv. Beispiel: C → H mit 300 ms ergibt bei kurzem Drücken einen nachgeholten C-Tastendruck, bei längerem Halten einen einzelnen H-Impuls von 50 ms. Jede gleichzeitig gedrückte Taste hat einen eigenen Zeitgeber. Die Einstellung gilt für alle Waffen dieses Spiels; andere Spiele behalten eigene Einstellungen.

Fenster- oder Profilwechsel und Deaktivieren verwerfen ausstehende Eingaben. Vorhandene Profile verwenden standardmäßig weiterhin sofortiges Mapping. Eine zuvor global eingeschaltete Wartezeit wird auf vorhandene Zeilen übertragen, ohne explizite Einzelentscheidungen oder die gemeinsame Dauer zu überschreiben. Änderungen werden automatisch gespeichert.

Der Button **Mapping** mit einem Tastentausch-Icon sitzt unter **Kalibrierung**. Die Tabelle enthält **Aktiv**, **Eingabe** und **Ausgabe**. Mit **+ Zuordnung** eine Zeile hinzufügen und z. B. **G → H** auswählen. Änderungen, Deaktivieren und Entfernen werden automatisch gespeichert. Die Zuordnungen gelten für alle Waffen des ausgewählten Spiels.

Eine aktive Zuordnung unterdrückt die Originaltaste und gibt stattdessen die Zieltaste aus, einschließlich Loslassen und Wiederholung beim Halten. Gleichzeitige Zuordnungen und gemeinsame Ausgabetasten werden berücksichtigt. Eingespeiste Ausgaben lösen keine weiteren Zuordnungen aus. F8 ist reserviert; doppelte aktive Eingaben und identische Ein-/Ausgaben werden abgelehnt.

Spielspezifisches Mapping wirkt in anderen Anwendungen, solange der Hauptbereich **Spiele** geöffnet ist und Recoil oder Mapping angezeigt wird. Es ist nicht an eine bestimmte Spiel-EXE gebunden. In Game Manager einschließlich seiner Dialoge sowie in Kalibrierung und Hotkeys pausiert es. Beim Fensterwechsel, Spielwechsel, Ändern einer Zuordnung und Beenden werden gehaltene Ausgabetasten freigegeben. Manche Anwendungen akzeptieren simulierte Tasteneingaben nicht. Die Umsetzung verwendet den [Windows-Tastaturhook](https://learn.microsoft.com/en-us/windows/win32/winmsg/lowlevelkeyboardproc) und SendInput.

## Globale Mappings

Unter **Hotkeys → Globale Mappings** lassen sich Zuordnungen für alle Spielprofile und Waffen einrichten. Eingabe und Ausgabe aus der Liste wählen oder mit **Aufnehmen** eine Tastatur- bzw. Maustaste erfassen. Änderungen werden automatisch im Profil-Dokument unter `GlobalMappings` gespeichert. Die globalen Regeln sind unabhängig von den Spiel-Mappings; ein Spiel- oder Waffenwechsel verändert sie nicht.

**Gemeinsame Haltezeit** gilt nur für globale Zeilen mit aktivierter Checkbox **Wartezeit**. Die Dauer ist von der Haltezeit des Spielprofils getrennt (Standard 300 ms, 1–60000 ms). Ohne Häkchen erfolgt sofortiges Mapping. Mit Häkchen gibt kurzes Drücken die Originaltaste beim Loslassen als 50-ms-Impuls aus; nach Erreichen der Haltezeit wird die zugeordnete Taste einmal für 50 ms ausgegeben. Tastaturwiederholung löst keinen zusätzlichen Impuls aus.

Bei gleicher Eingabe hat eine aktive globale Zuordnung Vorrang. Das Spiel-Mapping bleibt gespeichert und wird wieder wirksam, sobald die globale Zeile deaktiviert oder gelöscht wird. Doppelte aktive Eingaben innerhalb derselben Tabelle werden abgewiesen. Direkte Unicode-Sonderzeichen und physische Tasten verhalten sich wie im Spiel-Mapping.

Globale Mappings wirken nur im zugeordneten Vordergrundprozess des ausgewählten Spiels, auch bei geöffnetem Bereich Hotkeys. Spielspezifische Regeln wirken nur im Bereich Spiele. Während Kalibrierung und Tastenaufnahme sowie in der Anwendung selbst wird keine Eingabe ersetzt. Beim Wechsel zwischen den Bereichen werden ausstehende Ausgaben sicher beendet.

## Hotkeys

Die Zuordnungen für Stehen und Knien gelten global für alle Spiele und Waffen und werden über **Tasten speichern** übernommen. Mehrere Tasten durch Kommas trennen, z. B. `Space, D1, Shift`. F8 ist für Kalibrierung reserviert. Jede Taste wählt ihre Haltung direkt und wird an das Spiel weitergegeben. Während der Texteingabe in Game Manager ist die Haltungserkennung pausiert. Die tatsächliche Haltung im Spiel wird nicht ausgelesen.

Sonderregel für `Shift`: Beide Shift-Tasten dürfen Stehen oder Knien nur auswählen, wenn die rechte Maustaste nicht gedrückt ist. Ein währenddessen ignorierter Shift-Druck wird beim Loslassen der rechten Maustaste nicht nachgeholt; Shift muss erneut gedrückt werden. Andere Haltungstasten bleiben auch bei gedrückter rechter Maustaste aktiv. Diese Regel betrifft ausschließlich die Haltungsauswahl, nicht die eigentliche Shift-Ausgabe oder Mappings.

## Speicherung und Migration

Profile und Kalibrierungen werden über eindeutige temporäre Dateien im selben Ordner gespeichert und atomar ersetzt. Die vorherige gültige Fassung bleibt als `.json.bak` erhalten. Kurze Dateisperren werden erneut versucht. Eine dauerhafte Sperre entfernt die bestehende Datei nicht; vollständige temporäre Schreibdateien bleiben zur Wiederherstellung erhalten. Unveränderte Kalibrierungen werden beim Profilwechsel nicht erneut geschrieben. Ein zweiter Start für denselben Datenordner wird verhindert.

Fehlt beim Start eine Konfigurationsdatei, prüft die Anwendung zuerst die alte `.json.tmp`, danach eindeutige temporäre Schreibdateien und die `.json.bak`. Eine gültige Datei wird kopierend wiederhergestellt; die Quelle bleibt erhalten. Bestehende Hauptdateien haben Vorrang. Liegen nur ungültige Wiederherstellungsdateien vor, wird der Start abgebrochen, statt leere Standarddaten zu speichern. Bei einer unterbrochenen Speicherung auf einem anderen PC zuerst die Anwendung schließen und den gesamten `data`-Ordner einschließlich temporärer Dateien sichern, dann aktualisieren und erneut starten. Temporäre Dateien vorher nicht löschen.

`data/profiles.json` enthält Formatversion 4 mit Spielen, Waffen und genau einer aktiven Waffen-ID. Jede Waffe verweist auf ihr Spiel; Spielkalibrierungen liegen in `data/calibrations.json`. Die Kalibrierungsreferenz der Waffe bleibt aus Gründen der Migration erhalten; die Ausgabe verwendet die Kalibrierung des Spiels.

Vorhandene Formate 1–3 werden automatisch übernommen. Waffen mit derselben Kalibrierung werden einem Spiel zugeordnet, dessen Name von der Kalibrierung stammt. Nicht zugeordnete Waffen kommen in „Importierte Waffen“. Die Originaldatei wird vor der Umstellung als `data/profiles.json.before-games.bak` gesichert. Frühere Kurven- und Kalibrierungsmigrationen einschließlich ihrer Backups bleiben erhalten. Noch nicht umrechenbare Kurven behalten ihre ursprünglichen Daten bis zur passenden Achsenmessung.

## Bildbibliotheken pro Spiel

Jedes Spielprofil besitzt einen nach ihm benannten Ordner unter `data`, z. B. `data/Wardogs`, mit den Unterordnern `attachments`, `weapons` und `icon`. Die Ordner entstehen beim Anlegen und beim Laden bestehender Profile automatisch. Beim Umbenennen des Spielprofils zieht der Ordner mit um; Bildzuordnungen werden aktualisiert. Ungültige Zeichen im Spielnamen werden für den Ordner durch Unterstriche ersetzt. Jede Bildauswahl bleibt auf das aktive Spiel beschränkt. Neue Profile erhalten leere Bibliotheken. Bildbibliotheken und Spiel-Icons bleiben beim Löschen des Profils zur Wiederverwendung erhalten. Eigene PNG-, JPG- oder BMP-Dateien können direkt in die jeweiligen Bibliotheksordner gelegt werden. WebP-Originale aus den Downloads besitzen PNG-Vorschauen für die portable Anzeige. Die frühere globale Attachment-Bibliothek wird beim Laden von Wardogs in dessen Spielordner übernommen.

`data/Wardogs/weapons` enthält alle 38 Waffenbilder aus https://metaforge.app/wardogs/database/weapons/page/1, einschließlich PNG-Vorschauen und `sources.json` mit Namen, Bildadressen, Detailseiten und SHA-256-Prüfsummen.

## Attachmentbilder

`data/Wardogs/attachments` enthält die Bilder aller 138 auf den vier Attachment-Seiten von https://metaforge.app/wardogs/database/attachments/page/1 aufgeführten Wardogs-Attachments als WebP-Dateien. Die Dateinamen entsprechen den Attachment-Namen in URL-Schreibweise. Sieben Einträge verwenden Bilder, die auch bei anderen Attachments vorkommen (131 unterschiedliche Bildquellen). `sources.json` ordnet jede Datei ihrer Bildadresse und Detailseite zu und enthält ihre SHA-256-Prüfsumme. Die Bilder werden im portablen Release mitgeliefert. Spielassets verbleiben im Eigentum ihrer jeweiligen Rechteinhaber.

## Bestehende Installation aktualisieren

1. Die neue Version in einen separaten Ordner entpacken, der weder identisch mit dem bisherigen Installationsordner ist noch darin liegt.
2. Game Manager in der bisherigen Installation schließen.
3. **Updater.exe im vollständigen neuen Release-Ordner** starten und den bisherigen Installationsordner auswählen.
4. **Update installieren** wählen. Anschließend GameManager.exe im bisherigen Ordner starten.

Der Updater prüft die Programmdateien gegen die SHA-256-Werte des Pakets und aktualisiert EXE, Laufzeitdateien, Oberfläche und Startanleitung. Er übernimmt **keine Profile, Kalibrierungen, Einstellungen, Icons oder anderen persönlichen Dateien aus dem neuen Paket**. Der vorhandene `data`-Ordner und seine Bilder bleiben erhalten; der alte globale Ordner `data/icons` und dessen bisherige Zuordnungen werden ab 1.5.3 ausdrücklich gelöscht. Neue, im Release mitgelieferte Bildbibliotheken werden dabei ebenfalls nicht automatisch importiert.

`UpdateSchema.json` enthält ausschließlich neutrale Standardwerte. Der Updater ergänzt daraus fehlende Felder in den vorhandenen JSON-Konfigurationen, auch innerhalb bestehender Spiel- und Waffenobjekte. Vorhandene Werte einschließlich `false`, `0`, leerer Zeichenketten und `null` sowie vorhandene Arrays und unbekannte Zusatzfelder werden nicht überschrieben. Bereits vollständige Konfigurationsdateien bleiben bytegenau unverändert. Formatmigrationen älterer Profilversionen führt wie bisher die Anwendung beim nächsten Start durch.

Vor jeder Installation entsteht unter `UpdateBackups/<Zeitstempel-ID>` eine vollständige Kopie des bisherigen `data`-Ordners sowie eine Sicherung aller zu ersetzenden Dateien unter `original`. Bei einem Fehler während des Ersetzens werden bereits ersetzte Dateien zurückgesetzt. Beschädigte Pakete, ungültiges JSON, eine laufende Zielanwendung und gleichzeitig laufende Updates werden abgewiesen. Nach einem erfolgreichen Update auf 1.7.10 oder höher entfernt der Updater ältere von ihm angelegte Sicherungen und behält die gerade erstellte Sicherung. Bei einem fehlgeschlagenen Update bleiben vorhandene Sicherungen erhalten. Für eine manuelle Wiederherstellung die Anwendung schließen und die gesicherten Daten bzw. Dateien aus `original` an ihre ursprünglichen relativen Pfade zurückkopieren.

Für zukünftige Konfigurationsänderungen muss `UpdateSchema.json` erweitert werden: `Defaults` ergänzt ausschließlich fehlende Eigenschaften, `Collections` wendet weitere Standards auf vorhandene Array-Einträge an. Neue Konfigurationsdateien dürfen nur mit `CreateIfMissing: true` und vollständigen neutralen Standards angelegt werden. Die Schemas verwenden niemals Entwicklerprofile als Vorlage.

## Entwicklung und Release

Nach jeder abgeschlossenen Änderung Tests und Build ausführen; diese Vorgabe steht zusätzlich in `AGENTS.md`.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tests/CurveEditor.Tests.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tests/Recoil.Tests.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tests/Randomization.Tests.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tests/Mapping.Tests.ps1
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File tests/Calibration.Tests.ps1
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File tests/RawInput.Tests.ps1
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File tests/Smoke.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File Build.ps1 -Version 1.2.2
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tests/Release.Tests.ps1
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File tests/Updater.Tests.ps1
```

Der Build kompiliert den Starter und den separaten Updater und aktualisiert `Release` sowie `Release-<Version>.zip` mit allen Laufzeitdateien, aktuellen Daten, Icons und einer Startanleitung. Tests, Backups und Entwicklungsdateien werden nicht mitgeliefert. `Release/manifest.json` enthält Dateinamen und SHA-256-Prüfsummen. Der Starter unterstützt `--check` für eine Prüfung des portablen Starts ohne Fenster und Mausausgabe. Die WPF-Integrationstests arbeiten in isolierten Ordnern und zeichnen Testbewegungen auf, ohne echte Mausbewegungen auszugeben.

## Zufallsbereiche der Recoiltabelle

Oberhalb der beiden Haltungsbereiche stehen die gemeinsamen Zufallsbereiche ± für Geschwindigkeit (°/s), Richtung (°) und Dauer (ms). Die Werte gelten für beide Tabellen pro Waffe. Standard: 0,1 °/s, 0,1° und 10 ms. Alle drei Felder müssen mindestens 0,1 enthalten. Bei jeder Ausführung wird pro Tabellenzeile und Spalte ein neuer, unabhängiger Wert aus dem Bereich gewählt. Beispiel: 5 °/s mit ±3 ergibt 2 bis 8 °/s. Kleinere Werte werden abgelehnt und überschreiben keine gespeicherten Einstellungen. Änderungen werden automatisch gespeichert; ungültige Eingaben sperren die Mausausgabe bis zur Korrektur.

Die Tabelle und die angezeigte Kurve behalten ihre Basiswerte. Geschwindigkeit bleibt zwischen 0 und 3600 °/s. Die Dauer bleibt positiv (mindestens 1 ms, bei kleineren Basiswerten mindestens der Basiswert), pro Punkt höchstens 600000 ms und insgesamt höchstens 1000000 ms. Zufallsbereiche werden an diesen Grenzen eingeschränkt. Winkel werden über 0°/360° weitergeführt. Während eines Durchlaufs bleibt die gewählte Kurve konstant; es wird nicht bei jedem Timer-Tick neu gewürfelt.

Für ein Release muss der Tag vX.Y.Z mit src/ReleaseNotes.json übereinstimmen. Das lokal geprüfte ZIP wird zusammen mit den Versionshinweisen direkt unter GitHub Releases veröffentlicht. Der Tag stößt auf GitHub eine zusätzliche Build- und Paketprüfung an.

Beim Umstieg von getrennten Bereichen pro Haltung wird je Spalte der größere gültige Wert übernommen. Fehlen gültige Werte, gelten die neuen Standards. Die getrennten Einstellungen werden aus der Konfiguration entfernt.

## Tasten und Maustasten aufnehmen

Unter Hotkeys bei Stehen oder Knien auf + Hotkey hinzufügen klicken. Alle Tasten loslassen, dann die gewünschte Taste drücken oder in den Aufnahmebereich klicken. Unterstützt sind linke, rechte, mittlere und beide seitlichen Maustasten. Eine gültige Eingabe wird unmittelbar übernommen und gespeichert; das Aufnahmefenster schließt automatisch. Eine weitere Bestätigung ist nicht nötig. Abbrechen lässt die Konfiguration unverändert.

In der Mappingtabelle gibt es bei Eingabe und Ausgabe jeweils Aufnehmen. Auch Tastatur-zu-Maus-, Maus-zu-Tastatur- und Maus-zu-Maus-Zuordnungen werden unterstützt. Drücken und Loslassen werden entsprechend umgesetzt. Tastaturwiederholung erzeugt bei einer Mausausgabe keine zusätzlichen Klicks. Die bisherigen Auswahlfelder und die manuelle Eingabe der Haltungstasten bleiben verfügbar. Maustasten heißen dabei MouseLeft, MouseRight, MouseMiddle, MouseX1 und MouseX2.

Umschalt, Strg und Alt gelten unabhängig von der Tastaturseite. F8 ist für Kalibrierung reserviert. Während der Aufnahme werden keine Haltung, Kalibrierung oder automatischen Eingabeausgaben ausgelöst. Bereits belegte Haltungstasten, gleiche Mapping-Ein-/Ausgaben und doppelte aktive Mapping-Eingaben werden zurückgewiesen. Globale Hotkeys werden direkt beim Tastendruck oder Mausklick gespeichert. Bei Konflikten, dem reservierten F8 oder Speicherfehlern bleibt die Aufnahme mit einem Hinweis offen. Ein Mapping wird gespeichert, sobald Eingabe und Ausgabe vollständig zugewiesen sind. Im Spielprofil kannst du unter **Ausgabe → Aufnehmen** auch eine Tastenkombination aufnehmen. Halte Strg, Umschalt oder Alt einzeln oder zusammen und drücke die gewünschte Taste oder klicke mit der gewünschten Maustaste in das Aufnahmefenster. Möglich sind zum Beispiel Strg + H und Strg + linke Maustaste.

## Recoil je Spiel ein- und ausschalten

Beim Anlegen und Bearbeiten eines Spiels steht unter „Waffenkarte anzeigen“ die Checkbox „Recoil verwenden“. Sie ist standardmäßig aktiviert und wird pro Spiel gespeichert. Ohne Recoil werden Waffenauswahl, Kurven, Tabellen und Kalibrierung vollständig ausgeblendet. Es erscheint keine Kalibrierungswarnung und es werden weder Recoilbewegungen noch Kalibrierungsmessungen ausgelöst. Spiel-Mappings bleiben verfügbar. Die Waffenkarte besitzt weiterhin ihre eigene Anzeigeoption.

Beim Abschalten werden vorhandene Waffenprofile, Recoiltabellen und Kalibrierwerte erhalten. Nach erneutem Aktivieren sind sie wieder verfügbar. Updates ergänzen bei älteren Spielen den Standard „Recoil verwenden = aktiviert“ und erhalten eine bereits gespeicherte Deaktivierung.

## Update auf 1.5.2

Die Controllerumsetzung und die Gerätesperre sind vollständig entfernt. Beim Start und beim Update werden die zugehörigen Einstellungen entfernt, und der Updater löscht die beiden alten Laufzeitmodule aus bestehenden Installationen. Spielprofile, Waffen, Kalibrierungen, Hotkeys und Mappings bleiben erhalten.

Falls in Version 1.5.1 eine Controllersperre gesetzt wurde, vor dem Update dort „Sperre aufheben“ wählen oder die Sperre im separat installierten HidHide lösen. Der externe Treiber und seine Windows-Einstellungen werden durch dieses Update nicht automatisch entfernt.
## Prozessbindung und Spiel-Icon ab 1.5.3

Beim Anlegen oder Bearbeiten eines Spiels den tatsächlichen laufenden Spielprozess auswählen. „Prozesse aktualisieren“ erneuert die Liste. Der vollständige EXE-Pfad wird gespeichert; Launcher und tatsächliches Spiel sind gegebenenfalls unterschiedliche Prozesse. Ein gespeicherter, gerade nicht laufender Prozess bleibt in der Auswahl sichtbar. Ändert sich sein Installationspfad, muss die Zuordnung aktualisiert werden.

Alle Haltungstasten, globalen und spielbezogenen Mappings, Recoil und F8-Kalibrierung sind an den Vordergrundprozess des aktuell ausgewählten Spielprofils gebunden. Ohne Zuordnung, bei nicht lesbarem Prozess oder außerhalb dieses Spiels bleiben sie gesperrt. Globale Zuordnungen gelten weiterhin für alle Spielprofile, ihre Ausführung ist aber ebenfalls an den jeweils zugeordneten Prozess gebunden. Es findet kein automatischer Wechsel des Spielprofils statt. In der eigenen Anwendung können weiterhin Einstellungen bearbeitet und Hotkeys aufgenommen werden; hierbei werden keine Spieleingaben erzeugt.

Bei Fensterwechseln werden laufende Mappings freigegeben, ausstehende Zuordnungen verworfen und Recoil sowie Messungen beendet. Im Hintergrund gedrückte Haltungstasten werden nicht nachgeholt. Die Prozessprüfung wird bei gemappten Tastatur- und Mausereignissen direkt im Eingabehandler ausgeführt, zusätzlich zur regelmäßigen Prüfung für Recoil und Haltung.

Das Icon des ausgewählten Prozesses wird einmalig beim Speichern als PNG unter `data/<Spielname>/icon/icon.png` abgelegt. Es bleibt bei geschlossenem Spiel verfügbar. Eine neue Prozessauswahl oder ein manueller Upload ersetzt dieselbe Datei; es entstehen keine zusätzlichen Iconversionen. Beim Umbenennen zieht die Datei mit dem Spielordner um. Andere Spiele können dieses gespeicherte Icon nicht aus der Auswahl übernehmen.

Die bisher zugeordneten globalen Icons werden auf Wunsch gelöscht und nicht übernommen. Die Anwendung und der Updater entfernen `data/icons` samt Inhalt und löschen alte `icons/...`-Verweise. Vor dem Update wird weiterhin eine Sicherung angelegt. Bei fehlgeschlagenem Update werden die Konfiguration und Icons erhalten beziehungsweise wiederhergestellt. Neue, bereits in Spielordnern gespeicherte Icons bleiben beim Update erhalten.
## Schärfere Prozess-Icons ab 1.5.5

Beim Übernehmen eines Prozess-Icons wird die größte Originalvariante der primären Icongruppe direkt aus den EXE-Ressourcen gelesen, bevorzugt die übliche Größe 256 × 256 Pixel. Es wird kein kleineres Icon künstlich auf 256 Pixel vergrößert. Enthält die EXE nur kleinere Ressourcen, bleibt deren Originalgröße erhalten. PNG- und klassische DIB-Ressourcen sowie Transparenz werden unterstützt. Die EXE wird ausschließlich zum Lesen von Ressourcen geladen, ohne ihren Programmcode auszuführen. Falls keine eingebettete Icongruppe vorhanden ist, bleibt die bisherige Windows-Auslesung als Rückfall erhalten.

Bereits gespeicherte Icons werden zum Schutz manueller Bilder nicht automatisch verändert. Unter „Spiel bearbeiten → Prozess-Icon neu laden → Speichern“ kann die größere Variante gezielt übernommen werden. Der gespeicherte Prozesspfad genügt dafür; das Spiel muss zum erneuten Lesen seines Icons nicht laufen. Weiterhin wird nur `data/<Spielname>/icon/icon.png` verwendet und beim Austausch ersetzt.

`tests/ProcessIcon.Tests.ps1` erstellt temporäre EXE-Dateien mit mehreren unterschiedlich gefärbten Icongrößen und prüft die echte 256-Pixel-Auswahl, Transparenz, DIB-Unterstützung und wiederholtes Lesen. Die Test-EXEs werden nicht ausgeführt.
## Prozessliste und kleine Listen-Icons ab 1.5.6

„Prozesse aktualisieren“ im Spieledialog ist gegen den unterschiedlichen PowerShell-Sichtbarkeitskontext späterer Button-Ereignisse abgesichert. Die Aktualisierung behält einen bereits zugeordneten Prozess auch dann bei, wenn er gerade nicht mehr läuft. Eine ausstehende Iconauswahl wird dabei nicht verworfen. Schlägt das Einlesen der Prozessliste vorübergehend fehl, bleibt die bisherige Liste erhalten und der Dialog zeigt einen Hinweis; erneutes Aktualisieren ist möglich.

Die 32 × 32 DIP großen Icons der Spieleliste werden im Arbeitsspeicher passend zur tatsächlichen Bildschirmskalierung dekodiert, beispielsweise mit 32 Pixeln bei 100 % oder 64 Pixeln bei 200 %. Hochwertige Skalierung und Pixelrasterausrichtung vermeiden unnötige zusätzliche Skalierungsunschärfe. Laden und DPI-Wechsel aktualisieren die kleine Darstellung. Es wird weiterhin nur `data/<Spielname>/icon/icon.png` gespeichert; große Ansichten verwenden die ursprüngliche Auflösung. Ein Fehler beim Nachladen erhält das vorherige Listenbild.

## Crosshair

Beim Anlegen oder Bearbeiten eines Spielprofils **Crosshair anzeigen** aktivieren. Das Fadenkreuz erscheint nur im Vordergrundprozess des unter Spiele ausgewählten Spiels und funktioniert unabhängig von Recoil. Im Hauptbereich Crosshair werden Form, Größe, Linienstärke, Farbe und Pixelversatz zur automatisch ermittelten Bildschirmmitte bearbeitet. Ein frei wählbarer Tastatur- oder Maus-Hotkey blendet das Fadenkreuz während des Haltens aus oder schaltet es pro Tastendruck um. Standard ist die rechte Maustaste im Halten-Modus.

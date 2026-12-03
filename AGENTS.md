# Projektarbeit und Veröffentlichungen

- Entwicklung im Projektstamm. Vor Änderungen Git-Status prüfen und den aktuellen Stand holen. Lokale Daten und Änderungen erhalten.
- Persönliche Daten liegen in data und Sicherungen unter UpdateBackups. Diese Ordner, lokale EXEs, ZIPs, Zugangsdaten und Diagnoseausgaben bleiben außerhalb von Git.
- Für ein beauftragtes Release die bestätigte Versionsnummer in src/ReleaseNotes.json eintragen, das Paket lokal bauen und prüfen. Commit und Tag vX.Y.Z pushen und das geprüfte ZIP danach direkt als Anhang in GitHub Releases veröffentlichen. Die Changelog-Notizen übernehmen. Prüfen, dass der öffentliche Release-Eintrag genau das richtige ZIP samt SHA-256-Prüfsumme anbietet. Ein Tag startet zusätzlich GitHub-Prüfungen. Normale Commits und Entwicklungsbuilds veröffentlichen kein Release.
- Nachdem das Release-ZIP auf GitHub veröffentlicht und der öffentliche Download samt SHA-256-Prüfsumme verifiziert wurde, den gesamten Inhalt von output im Projektstamm löschen. Den Ordner output selbst behalten und vor dem Löschen den absoluten Zielpfad prüfen.
- Build.ps1 erzeugt Pakete ausschließlich aus den ausdrücklich erlaubten Programmdateien. Prüfen, dass ein leeres Profilverzeichnis beim Start funktioniert und dass der Updater vorhandene persönliche Daten beibehält.
- Abgeschlossene Änderungen nach den passenden Tests gezielt committen und auf origin/main pushen. Schutz der Daten und bestehende Repositoriumsregeln beachten.
- Für einen lokalen Entwicklungsbuild Build.ps1 mit der aktuellen Versionsnummer und -Dev starten.

# Projektarbeit und Veröffentlichungen

- Entwicklung im Projektstamm. Vor Änderungen Git-Status prüfen und den aktuellen Stand holen. Lokale Daten und Änderungen erhalten.
- Persönliche Daten liegen in data und Sicherungen unter UpdateBackups. Diese Ordner, lokale EXEs, ZIPs, Zugangsdaten und Diagnoseausgaben bleiben außerhalb von Git.
- Für ein beauftragtes Release die bestätigte Versionsnummer in src/ReleaseNotes.json eintragen, das Paket lokal bauen und prüfen. Den Release-Commit auf origin/main und den Tag vX.Y.Z pushen und das geprüfte ZIP danach direkt als Anhang in GitHub Releases veröffentlichen. Die Changelog-Notizen übernehmen. Prüfen, dass der öffentliche Release-Eintrag genau das richtige ZIP samt SHA-256-Prüfsumme anbietet. Ein Tag startet zusätzlich GitHub-Prüfungen.
- Nachdem das Release-ZIP auf GitHub veröffentlicht und der öffentliche Download samt SHA-256-Prüfsumme verifiziert wurde, den gesamten Inhalt von output im Projektstamm löschen. Den Ordner output selbst behalten und vor dem Löschen den absoluten Zielpfad prüfen.
- Build.ps1 erzeugt Pakete ausschließlich aus den ausdrücklich erlaubten Programmdateien. Prüfen, dass ein leeres Profilverzeichnis beim Start funktioniert und dass der Updater vorhandene persönliche Daten beibehält.
- Abgeschlossene Änderungen nach den passenden Tests gezielt lokal committen. Entwicklungsstände und Testversionen bleiben auf diesem Rechner. Ein Push zu GitHub erfolgt ausschließlich im Rahmen eines ausdrücklich beauftragten Releases. Schutz der Daten und bestehende Repositoriumsregeln beachten.
- Für einen lokalen Entwicklungsbuild Build.ps1 mit der aktuellen Versionsnummer und -Dev starten.

# Projektarbeit und Veröffentlichungen

- Entwicklung im Projektstamm. Vor Änderungen Git-Status prüfen und den aktuellen Stand holen. Lokale Daten und Änderungen erhalten.
- Persönliche Daten liegen in data und Sicherungen unter UpdateBackups. Diese Ordner, lokale EXEs, ZIPs, Zugangsdaten und Diagnoseausgaben bleiben außerhalb von Git.
- Für ein Release eine bestätigte Versionsnummer in src/ReleaseNotes.json eintragen. Das geprüfte Paket kommt ausschließlich als ZIP-Anhang in GitHub Releases. Ein Tag vX.Y.Z startet den Workflow. Normale Commits und lokale Builds veröffentlichen kein Release.
- Build.ps1 erzeugt Pakete ausschließlich aus den ausdrücklich erlaubten Programmdateien. Prüfen, dass ein leeres Profilverzeichnis beim Start funktioniert und dass der Updater vorhandene persönliche Daten beibehält.
- Abgeschlossene Änderungen nach den passenden Tests gezielt committen und auf origin/main pushen. Schutz der Daten und bestehende Repositoriumsregeln beachten.
- Für einen lokalen Entwicklungsbuild Build.ps1 mit der aktuellen Versionsnummer und -Dev starten.

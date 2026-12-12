# discourse-self-anonymize

Version 0.2.0 · [MIT](LICENSE) · Deutsch und Englisch

Mitglieder können unter **Einstellungen → Konto → Konto anonymisieren** ihr Konto
unwiderruflich anonymisieren. Das native Discourse-Fenster verlangt die genaue
Eingabe von `ANONYMISIEREN`, auch bei englischer Oberfläche. Die Schaltflächen
und das Fenster verwenden die Farben des aktiven hellen oder dunklen Designs.

## Installation

Für die Standardinstallation mit Discourse Docker nach dem Zusammenführen des
Pull Requests in `/var/discourse/containers/app.yml` unter dem vorhandenen
`hooks → after_code → exec` den Klonbefehl an die Liste `cmd` anhängen.
Bestehende Einträge beibehalten.

```yaml
hooks:
  after_code:
    - exec:
        cd: $home/plugins
        cmd:
          - git clone https://github.com/Buggenbrood/discourse-self-anonymize.git
```

Vor dem Merge auf einer Testinstanz für den Klonbefehl
`git clone -b feature/self-anonymize https://github.com/Buggenbrood/discourse-self-anonymize.git`
verwenden. Vor dem Neuaufbau ein Backup erstellen.

```sh
cd /var/discourse
./launcher rebuild app
```

In der Administration nach `self_anonymize_enabled` suchen und die standardmäßig
deaktivierte Option einschalten. Eine Deaktivierung verhindert weitere Aktionen.
Sie macht abgeschlossene Anonymisierungen nicht rückgängig.

## Sicherheit und Datenschutz

Nur die angemeldete Person kann das eigene Konto ändern. Administratoren,
Moderatoren, gesperrte und stummgeschaltete Nutzer sowie inaktive, vorgemerkte
und anonyme Zweitkonten sind ausgeschlossen. API-Schlüssel und Identitätswechsel
sind ausgeschlossen. Der POST-Endpunkt übernimmt den CSRF-Schutz von
ApplicationController. Er prüft die Eingabe im Request-Body und die Berechtigung
unter der Discourse-Kontosperre. Wer eine gültige Sitzung kontrolliert, kann
die Aktion ausführen. Die Texteingabe ersetzt keine erneute Anmeldung.

UserAnonymizer ändert die Identität und erhält Beiträge und Themen. Die
Ersatz-IP ist 0.0.0.0. Der native Hintergrundjob bereinigt weitere IP-Felder,
daher muss Sidekiq laufen. Das Plugin widerruft auch weitere Sitzungen des
Kontos und seiner anonymen Zweitkonten.

Texte, Zitate, Anhänge, Backups, externe Logs und fremde Plugin-Daten können
personenbezogene Angaben enthalten. Prüfe insbesondere die Discourse-Option
`log_anonymizer_details`, die frühere Kontodaten im Protokoll festhalten kann.

## Kompatibilität und Tests

Quellcodeabgleich mit Discourse 2026.12.0-latest (main). Verwendet unter anderem
[UserAnonymizer](https://github.com/discourse/discourse/blob/main/app/services/user_anonymizer.rb),
[User](https://github.com/discourse/discourse/blob/main/app/models/user.rb) und
den Outlet user-preferences-account. Ältere Versionen können abweichende
Schnittstellen haben. Vor Produktiveinsatz die CI und eine Testinstanz prüfen.

Im Discourse-Checkout mit installiertem Plugin und eingerichteter Testdatenbank:

```sh
RAILS_ENV=test bin/rspec plugins/discourse-self-anonymize/spec
bin/qunit --filter='Self-anonymization'
bin/qunit --filter='Ineligible account'
```

Auf einer Testinstanz ein entbehrliches Konto mit Thema und Antwort verwenden.
In beiden Farbschemata Abbrechen und Falscheingaben prüfen. Nach Bestätigung
die Abmeldung in zwei Browsern, den Erhalt der Inhalte und nach Abschluss des
Jobs die IP-Felder prüfen. Für ein Staff-Konto darf die Aktion nicht erscheinen.

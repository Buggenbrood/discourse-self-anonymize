# discourse-self-anonymize

> [!WARNING]
> **For testing only. Do not use in production.** Anonymization is irreversible.
> Use an isolated Discourse instance with disposable accounts and synthetic data.

Version 0.3.1 · [MIT](LICENSE) · English and German

Members can anonymize their own accounts under **Preferences → Account**.
The orange **Anonymize account** button appears directly below the delete
button, or below the save controls when account deletion is unavailable.
The confirmation dialog asks members to type their current username exactly
as shown, including capitalization.

## Install on a test instance

1. Back up your instance. For a standard Discourse Docker installation, open
   `/var/discourse/containers/app.yml`. Add the clone command below to the
   existing `hooks → after_code → exec → cmd` list. Keep the existing entries.
   This command installs the test branch from [pull request #1](https://github.com/Buggenbrood/discourse-self-anonymize/pull/1).

   ```yaml
   hooks:
     after_code:
       - exec:
           cd: $home/plugins
           cmd:
             - git clone -b feature/self-anonymize https://github.com/Buggenbrood/discourse-self-anonymize.git
   ```

2. Rebuild the container.

   ```sh
   cd /var/discourse
   ./launcher rebuild app
   ```

3. In the admin settings, search for `self_anonymize_enabled` and enable it.
   The plugin is disabled by default. Disabling it prevents future requests
   but cannot restore anonymized accounts.

## What happens to the account?

Discourse’s native [UserAnonymizer](https://github.com/discourse/discourse/blob/main/app/services/user_anonymizer.rb)
replaces the account identity and keeps posts and topics under a random username.
The plugin revokes sessions for the account and its anonymous profiles.
It supplies `0.0.0.0` as the replacement IP address. Keep Sidekiq running
so Discourse can finish cleaning up IP records in the background.

Personal information may remain in posts, quotes, attachments, backups,
external logs and third-party plugin data. Review `log_anonymizer_details`
because it can retain previous account details in the staff log.

## Access and confirmation

Administrators, moderators, suspended or silenced members, inactive accounts,
staged users and anonymous profiles cannot use this feature. The server rejects
API keys and impersonated sessions. The POST endpoint uses Discourse’s CSRF
protection and checks eligibility and the submitted username while holding
the account lock. Anyone who controls a valid session can confirm the action.
Typing a username does not reauthenticate the member.

## Compatibility and testing

The plugin targets Discourse `2026.12.0-latest` and uses the
`user-preferences-account` outlet. Older versions may have different APIs.

Run these commands from a Discourse checkout with the plugin installed and
the test database configured.

```sh
RAILS_ENV=test bin/rspec plugins/discourse-self-anonymize/spec
bin/qunit --filter='Self-anonymization'
bin/qunit --filter='Ineligible account'
```

For a manual check, sign in to a disposable account in two browsers. Create
a topic and a reply. Check the button placement, cancellation and incorrect
input in both light and dark themes. After confirmation, verify that both
sessions end and the topic and reply remain. Check IP records once Sidekiq
finishes. Verify that staff accounts cannot see the button.

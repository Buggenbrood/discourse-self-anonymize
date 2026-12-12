# discourse-self-anonymize

> [!WARNING]
> **Use this plugin at your own risk.** Account anonymization is irreversible.
> Back up your instance and test the plugin with a disposable account before
> enabling it in production.

This plugin was developed using AI and successfully tested in a Discourse
test environment.

Version 0.4.0 · [MIT](LICENSE) · English and German

This plugin lets members permanently anonymize their own Discourse account
without asking a moderator. Their topics and replies stay in the conversation
under a randomly generated username. The member loses access to the account.

## How members use it

1. Open **Preferences → Account** and scroll to the bottom.
2. Select the orange **Anonymize account** button below the delete button.
   If account deletion is unavailable, look below the save controls.
3. Enter your current local Discourse password in the masked field.
   Never enter a password from an external identity provider.
4. Choose **Cancel** to keep your account unchanged or **Permanently anonymize**
   to confirm. Once the operation succeeds, Discourse signs you out on all
   devices and redirects the current browser to the forum home page.

## Install from main with Discourse Docker

1. Back up your instance. For a standard Discourse Docker installation, open
   `/var/discourse/containers/app.yml`. Add the clone command below to the
   existing `hooks → after_code → exec → cmd` list. Keep the existing entries.
   If you already installed the test branch, replace its clone command with
   the one below. Keep only one entry for this plugin.

   ```yaml
   hooks:
     after_code:
       - exec:
           cd: $home/plugins
           cmd:
             - git clone --branch main https://github.com/Buggenbrood/discourse-self-anonymize.git
   ```

2. On the Discourse host, rebuild the container. Expect downtime during the rebuild.

   ```sh
   cd /var/discourse
   ./launcher rebuild app
   ```

3. In the admin settings, search for `self_anonymize_enabled` and enable it.
   The plugin is disabled by default. Disabling it prevents future requests
   but cannot restore anonymized accounts.

4. Sign in with an ordinary test account and open **Preferences → Account**.
   Verify that **Anonymize account** appears. Administrators and moderators
   cannot see this button on their own accounts.

## What happens to the account?

Discourse’s native [UserAnonymizer](https://github.com/discourse/discourse/blob/main/app/services/user_anonymizer.rb)
changes the username, replaces the email address with an invalid address,
resets the password and clears profile details such as the bio and avatar.
The account record remains linked to its posts and topics.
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
protection. While holding the account lock, the server checks eligibility
and verifies the current password using Discourse's native password checker.
An incorrect password leaves the account unchanged. Each account can make
five attempts in ten minutes.

The button requires an active local password. It is unavailable for accounts
with no password or an expired password, when local logins are disabled, or
when DiscourseConnect is enabled. There is no username fallback.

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

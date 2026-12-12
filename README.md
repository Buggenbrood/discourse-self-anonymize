# discourse-self-anonymize

> [!WARNING]
> **Use this plugin at your own risk.** Account anonymization is irreversible.
> Back up your instance and test the plugin with a disposable account before
> enabling it in production.

This plugin was developed using AI and successfully tested in a Discourse
test environment.

Version 0.5.0 · [MIT](LICENSE) · English and German

This plugin lets members permanently anonymize their own Discourse account
without asking a moderator. Their topics and replies stay in the conversation
under a randomly generated username. The member loses access to the account.

## How members use it

1. Open **Preferences → Account** and scroll to the bottom.
2. Select the orange **Anonymize account** button below the delete button.
   If account deletion is unavailable, look below the save controls.
3. Follow the confirmation prompt configured by your administrator. For email,
   select **Request security code**, then enter the six digits from your inbox
   in the same browser session. Requesting a code does not change your account.
   For password confirmation, use only your local Discourse password.
   For username confirmation, match the displayed name exactly.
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

3. In the admin settings, search for `self_anonymize`, select a method as
   described below, then turn on `self_anonymize_enabled`.
   The plugin is disabled by default. Disabling it prevents future requests
   but cannot restore anonymized accounts.

4. Sign in with an ordinary test account and open **Preferences → Account**.
   Verify that **Anonymize account** appears. Administrators and moderators
   cannot see this button on their own accounts.

## Choose a confirmation method

The `self_anonymize_method` setting applies to the whole site. Email is the
default, including when upgrading an enabled installation. Check outgoing
mail before upgrading. No method automatically falls back to another.

| Method | DiscourseConnect / SSO | What the member must do |
| --- | --- | --- |
| `email` (recommended) | Supported with a confirmed primary email and working mail delivery | Enter a single-use code sent to that address. |
| `username` | Supported | Type the exact username. This helps prevent mistakes but does not verify identity. |
| `password` | Unavailable with DiscourseConnect or disabled local logins | Enter a valid, unexpired local Discourse password. Never use an identity provider password. |

If the account cannot use the chosen method, the button is hidden and the server
rejects the request. Anonymization only affects Discourse. The external account
remains active and the identity provider may create a new Discourse account
at the next sign-in.

| Email setting | Default | Allowed range |
| --- | --- | --- |
| `self_anonymize_code_minutes` | 10 minutes | 1–30 |
| `self_anonymize_code_attempts` | 5 failures per code | 1–10 |
| `self_anonymize_resend_seconds` | 60 seconds | 30–300 |

Each account can request up to six codes per hour. A new code replaces the
previous one. The plugin stores a keyed digest in Redis, bound to the account,
browser session and email address. A successful check consumes the code.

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
and checks the configured method before anonymizing the account. In password
mode, Discourse verifies the password with a limit of five attempts per
account in ten minutes.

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

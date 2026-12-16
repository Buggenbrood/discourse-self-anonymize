# discourse-self-anonymize

Version 0.7.0 · [MIT](LICENSE) · English and German

This plugin lets members permanently anonymize their own Discourse account
without asking a moderator. Their topics and replies stay in the conversation
under a randomly generated username. The member loses access to the account.

## How members use it

1. Open **Preferences → Account** and scroll to the bottom.
2. Find the orange **Anonymize account** button below the delete button
   or, if deletion is unavailable, below the save controls. Select the **ⓘ**
   next to it to learn what changes and whether a waiting period applies.
   Opening this explanation does not start a request. To continue, close
   the explanation and select **Anonymize account**.

   ![Orange Anonymize account button](docs/images/Bildschirmfoto_20261214_164541.png)

3. Read the warning and enter your current username exactly as displayed,
   including capitalization. For example, if the dialog shows `PeterPan`,
   enter `PeterPan` without an `@` prefix.

   ![Confirmation dialog asking for the exact username and showing a one-hour waiting period](docs/images/Bildschirmfoto_20261214_164557.png)

4. If the dialog says **Anonymize now**, confirming immediately anonymizes your
   account and signs you out. There is no cancellation window. Otherwise,
   select **Schedule anonymization**. Discourse queues an informational email. You stay signed in and can keep using your account.
5. To withdraw your request, open **Preferences → Account** and select
   **Cancel anonymization**. The page shows the scheduled time in your local
   time zone and the hours, minutes and seconds remaining. Opening the link
   in the email does not cancel anything.

   ![Countdown and Cancel anonymization button in account preferences](docs/images/Bildschirmfoto_20261214_164615.png)

## Waiting period and notification

The waiting period is enabled by default. Turn off `self_anonymize_delay_enabled`
for immediate anonymization of new requests. Existing requests keep their
deadlines and cancellation controls. In both modes Discourse attempts to send
a final email to the original address immediately before anonymization starts.
Delivery may occur later. Email failures do not prevent anonymization.

With the waiting period enabled, set `self_anonymize_delay_hours` in the admin settings. The default is 24 hours
and the allowed range is 1–720 hours. Changes apply only to new requests.
The email includes the deadline in UTC and a link to the account page.
**The request stays active even if email is disabled, delayed or fails.**
A persistent banner below the forum header shows the remaining time to
the signed-in member. It cannot be dismissed or muted. Select **Cancel
anonymization** there or in the account settings to withdraw the request.
Each account can make three new requests per hour.

![Persistent forum banner showing the time remaining and the option to cancel](docs/images/Bildschirmfoto_20261214_164638.png)

Keep Sidekiq running. Anonymization runs at or after the deadline and signs
the member out on all devices. A cancellation that reaches the server before
execution starts prevents the job from acting. The job checks the account, request ID and deadline before proceeding. Once anonymized, the account cannot be restored by this plugin.

## Pending anonymizations

Open **Admin → Plugins → Discourse Self Anonymize** to see the number of
accounts with a pending request in the page header. On mobile, open the
header actions menu. The count refreshes every 30 seconds while displayed.
Select it to refresh immediately.

![Plugin settings with the pending count at the top right and a one-hour waiting period configured](docs/images/Bildschirmfoto_20261214_163510.png)

Only administrators can access this total. Each account counts once until
cancellation or execution, including requests waiting for Sidekiq after the
deadline. Turning off new requests does not hide the count.

## Staff visibility and cancellation

Administrators and moderators can see the scheduled date, time and time zone
in two places. The notice is read-only and hidden from visitors and ordinary
members. Reload either page to see the latest status.

On the **member’s profile**, the notice appears above the name.

![Scheduled anonymization notice above PeterPan’s profile](docs/images/Bildschirmfoto_20261214_164727.png)

In **Admin → Users**, open the member’s account to see the notice below the name.

![Scheduled anonymization notice below the Name field in the admin user details](docs/images/Bildschirmfoto_20261214_164753.png)

Only the member can cancel from their own signed-in session. Staff cannot
cancel through impersonation or an API key. A subsequent suspension, silence,
role change or change to the plugin settings does not invalidate a confirmed
request. A suspended member may be unable to sign in to cancel. The original
deadline still applies. The plugin and Sidekiq must remain installed and running.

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

3. In **Admin → Plugins**, turn on **Self anonymize**. This switch controls
   the same `self_anonymize_enabled` setting as the plugin settings page.
   New requests are disabled by default. The plugin stays loaded when this
   setting is off so members can still see the countdown and cancel pending
   requests. Staff can still see the deadline on the member’s profile and admin page.
   To stop accepting requests, turn off this setting and leave the plugin installed.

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
staged users and anonymous profiles cannot submit new requests. The server rejects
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
input in both light and dark themes. Cancel one request and check that the
account stays active past the deadline.
For a second request, wait until the scheduled job runs and verify that both
sessions end and the topic and reply remain. Check IP records once Sidekiq
finishes. Verify that staff accounts cannot see the button.

---

This plugin was developed using AI and successfully tested in a Discourse
test environment.

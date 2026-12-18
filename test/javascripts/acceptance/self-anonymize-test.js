import { click, fillIn, visit } from "@ember/test-helpers";
import { test } from "qunit";
import { cloneJSON } from "discourse/lib/object";
import { fixturesByUrl } from "discourse/tests/helpers/create-pretender";
import { acceptance } from "discourse/tests/helpers/qunit-helpers";

const account = "/u/eviltrout/preferences/account";

acceptance("Self-anonymization", function (needs) {
  needs.user({ can_self_anonymize: true });
  needs.settings({
    self_anonymize_enabled: true,
    self_anonymize_delay_enabled: true,
    self_anonymize_delay_hours: 24,
  });

  needs.pretender((server, helper) => {
    let deadline = null;
    server.get("/self-anonymize.json", () =>
      helper.response({ deadline, now: 1000 })
    );
    server.post("/self-anonymize.json", () => {
      deadline = 87400;
      return helper.response({ deadline, now: 1000 });
    });
    server.delete("/self-anonymize.json", () => {
      deadline = null;
      return helper.response({ deadline, now: 1001 });
    });
  });

  test("explains the consequences without starting a request", async function (assert) {
    await visit(account);
    assert
      .dom(".self-anonymize-open + .self-anonymize-info")
      .hasAttribute("aria-label");
    await click(".self-anonymize-info");
    const modal = ".self-anonymize-info-modal";
    assert.dom(`${modal} strong`).includesText("permanently");
    assert.dom(modal).includesText("posts and topics");
    assert.dom(modal).doesNotIncludeText("waiting period");
    assert.dom("#self-anonymize-confirmation").doesNotExist();
    assert.dom(".self-anonymize-submit").doesNotExist();
    await click(".self-anonymize-info-close");
    assert.dom(".self-anonymize-info-modal").doesNotExist();
    assert.dom(".self-anonymize-open").exists();
    assert.dom(".self-anonymize-banner").doesNotExist();
  });

  test("shows the countdown and allows cancellation", async function (assert) {
    await visit(account);
    await click(".self-anonymize-open");
    await fillIn("#self-anonymize-confirmation", "eviltrout");
    await click(".self-anonymize-submit");
    assert.dom(".self-anonymize-open").doesNotExist();
    assert.dom(".self-anonymize-info").doesNotExist();
    assert.dom(".self-anonymize-account [role=timer]").exists();
    assert.dom(".self-anonymize-banner [role=timer]").exists();
    assert.dom(".self-anonymize-banner button").exists({ count: 1 });
    await click(".self-anonymize-stop");
    assert.dom(".self-anonymize-banner").doesNotExist();
    assert.dom(".self-anonymize-account [role=status]").exists();
    assert.dom(".self-anonymize-stop").doesNotExist();
    assert.dom(".self-anonymize-open").exists();
  });

  test("keeps the warning across navigation until the request is canceled", async function (assert) {
    await visit(account);
    await click(".self-anonymize-open");
    await fillIn("#self-anonymize-confirmation", "eviltrout");
    await click(".self-anonymize-submit");
    await visit("/latest");
    assert.dom(".self-anonymize-banner").exists();
    await click(".self-anonymize-banner-stop");
    assert.dom(".self-anonymize-banner").doesNotExist();
  });

  test("requires an exact match and clears confirmation on cancel", async function (assert) {
    await visit(account);
    assert
      .dom("form > .self-anonymize-account:last-child .self-anonymize-open")
      .exists();
    await click(".self-anonymize-open");
    assert
      .dom('label[for="self-anonymize-confirmation"]')
      .includesText("eviltrout");
    const input = "#self-anonymize-confirmation";
    const submit = ".self-anonymize-submit";
    assert.dom(submit).isDisabled();
    await fillIn(input, "Eviltrout");
    assert.dom(submit).isDisabled();
    await fillIn(input, "eviltrout");
    assert.dom(submit).isEnabled();
    await click(".self-anonymize-cancel");
    await click(".self-anonymize-open");
    assert.dom(input).hasValue("");
    assert.dom(submit).isDisabled();
  });
});

acceptance("Ineligible account", function (needs) {
  needs.user({ can_self_anonymize: false });
  needs.settings({
    self_anonymize_enabled: true,
    self_anonymize_delay_hours: 24,
  });

  test("hides the action", async function (assert) {
    await visit(account);
    assert.dom(".self-anonymize-open").doesNotExist();
    assert.dom(".self-anonymize-info").doesNotExist();
  });
});

acceptance("Self-anonymization without delay", function (needs) {
  needs.user({ can_self_anonymize: true });
  needs.settings({
    self_anonymize_enabled: true,
    self_anonymize_delay_enabled: false,
  });
  needs.pretender((server, helper) => {
    server.get("/self-anonymize.json", () =>
      helper.response({ deadline: null, now: 1000 })
    );
  });

  test("shows the same information with delay disabled", async function (assert) {
    await visit(account);
    await click(".self-anonymize-info");
    assert.dom(".self-anonymize-info-modal").includesText("posts and topics");
    assert.dom(".self-anonymize-info-modal").doesNotIncludeText("immediately");
    assert.dom(".self-anonymize-submit").doesNotExist();
  });

  test("warns about immediate loss of access and still requires the username", async function (assert) {
    await visit(account);
    await click(".self-anonymize-open");
    assert.dom(".self-anonymize-immediate").exists();
    assert.dom(".self-anonymize-submit").isDisabled();
    await fillIn("#self-anonymize-confirmation", "eviltrout");
    assert.dom(".self-anonymize-submit").isEnabled();
    await click(".self-anonymize-cancel");
    assert.dom(".self-anonymize-banner").doesNotExist();
  });
});

for (const staff of [true, false]) {
  acceptance(`Self-anonymization profile (staff: ${staff})`, function (needs) {
    needs.user({ admin: false, moderator: staff });
    needs.settings({ self_anonymize_enabled: false });
    needs.pretender((server, helper) => {
      server.get("/u/charlie.json", () => {
        const json = cloneJSON(fixturesByUrl["/u/charlie.json"]);
        json.user.self_anonymization_deadline = 1893456000;
        return helper.response(json);
      });
    });

    test("restricts the read-only profile notice to staff", async function (assert) {
      await visit("/u/charlie/summary");
      if (staff) {
        assert
          .dom(".user-main > div > .self-anonymize-profile time")
          .hasAttribute("datetime", "2030-01-01T00:00:00.000Z");
        assert.dom(".self-anonymize-profile button").doesNotExist();
      } else {
        assert.dom(".self-anonymize-profile").doesNotExist();
      }
    });
  });
}

acceptance("Self-anonymization with new requests disabled", function (needs) {
  needs.settings({ self_anonymize_enabled: false });
  needs.user({
    can_self_anonymize: false,
    self_anonymization_pending: { deadline: 87400, now: 1000 },
  });

  needs.pretender((server, helper) => {
    let deadline = 87400;
    server.get("/self-anonymize.json", () =>
      helper.response({ deadline, now: 1000 })
    );
    server.delete("/self-anonymize.json", () => {
      deadline = null;
      return helper.response({ deadline, now: 1001 });
    });
  });

  test("restores the banner and allows cancellation without enabling new requests", async function (assert) {
    await visit("/latest");
    assert.dom(".self-anonymize-banner-stop").exists();
    await visit(account);
    assert.dom(".self-anonymize-account [role=timer]").exists();
    await click(".self-anonymize-stop");
    assert.dom(".self-anonymize-banner").doesNotExist();
    assert.dom(".self-anonymize-open").doesNotExist();
    assert.dom(".self-anonymize-info").doesNotExist();
    assert.dom(".self-anonymize-stop").doesNotExist();
  });
});

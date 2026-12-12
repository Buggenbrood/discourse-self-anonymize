import { click, fillIn, visit } from "@ember/test-helpers";
import { test } from "qunit";
import { acceptance } from "discourse/tests/helpers/qunit-helpers";

const account = "/u/eviltrout/preferences/account";

acceptance("Self-anonymization", function (needs) {
  needs.user({ can_self_anonymize: true });
  needs.settings({
    self_anonymize_enabled: true,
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

  test("shows the countdown and allows cancellation", async function (assert) {
    await visit(account);
    await click(".self-anonymize-open");
    await fillIn("#self-anonymize-confirmation", "eviltrout");
    await click(".self-anonymize-submit");
    assert.dom(".self-anonymize-open").doesNotExist();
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

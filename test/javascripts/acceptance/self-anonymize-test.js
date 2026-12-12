import { click, fillIn, visit } from "@ember/test-helpers";
import { test } from "qunit";
import { acceptance } from "discourse/tests/helpers/qunit-helpers";

const account = "/u/eviltrout/preferences/account";

acceptance("Self-anonymization", function (needs) {
  needs.user({ can_self_anonymize: true });
  needs.settings({
    self_anonymize_enabled: true,
    self_anonymize_method: "password",
  });

  needs.pretender((server, helper) => {
    server.post("/self-anonymize.json", () =>
      helper.response(422, { success: false })
    );
  });

  test("clears a rejected password and keeps the dialog open", async function (assert) {
    await visit(account);
    await click(".self-anonymize-open");
    await fillIn("#self-anonymize-password", "wrong-password");
    await click(".self-anonymize-submit");
    assert.dom("#self-anonymize-password").hasValue("");
    assert.dom(".self-anonymize-submit").isDisabled();
    assert.dom(".self-anonymize-modal [role=alert]").exists();
  });

  test("masks the password and clears it on cancel", async function (assert) {
    await visit(account);
    assert
      .dom("form > .self-anonymize-account:last-child .self-anonymize-open")
      .exists();
    await click(".self-anonymize-open");
    const input = "#self-anonymize-password";
    const submit = ".self-anonymize-submit";
    assert.dom(input).hasAttribute("type", "password");
    assert.dom(input).hasAttribute("autocomplete", "current-password");
    assert.dom(submit).isDisabled();
    await fillIn(input, "test-secret");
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
    self_anonymize_method: "password",
  });

  test("hides the action", async function (assert) {
    await visit(account);
    assert.dom(".self-anonymize-open").doesNotExist();
  });
});

acceptance("Self-anonymization with email", function (needs) {
  needs.user({ can_self_anonymize: true });
  needs.settings({
    self_anonymize_enabled: true,
    self_anonymize_method: "email",
  });
  needs.pretender((server, helper) => {
    server.post("/self-anonymize/code.json", () =>
      helper.response({ success: true })
    );
  });

  test("requests an email without submitting the account action", async function (assert) {
    await visit(account);
    await click(".self-anonymize-open");
    assert.dom("#self-anonymize-password").doesNotExist();
    await click(".self-anonymize-send");
    assert.dom(".self-anonymize-modal [role=status]").exists();
    await fillIn("#self-anonymize-code", "12345");
    assert.dom(".self-anonymize-submit").isDisabled();
    await fillIn("#self-anonymize-code", "012345");
    assert.dom(".self-anonymize-submit").isEnabled();
  });
});

acceptance("Self-anonymization with username", function (needs) {
  needs.user({ can_self_anonymize: true });
  needs.settings({
    self_anonymize_enabled: true,
    self_anonymize_method: "username",
  });
  test("requires the exact username", async function (assert) {
    await visit(account);
    await click(".self-anonymize-open");
    await fillIn("#self-anonymize-username", "Eviltrout");
    assert.dom(".self-anonymize-submit").isDisabled();
    await fillIn("#self-anonymize-username", "eviltrout");
    assert.dom(".self-anonymize-submit").isEnabled();
  });
});

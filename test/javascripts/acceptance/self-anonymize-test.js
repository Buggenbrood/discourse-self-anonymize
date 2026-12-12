import { click, fillIn, visit } from "@ember/test-helpers";
import { test } from "qunit";
import { acceptance } from "discourse/tests/helpers/qunit-helpers";

const account = "/u/eviltrout/preferences/account";

acceptance("Self-anonymization", function (needs) {
  needs.user({ can_self_anonymize: true });
  needs.settings({ self_anonymize_enabled: true });

  test("requires an exact match and clears confirmation on cancel", async function (assert) {
    await visit(account);
    await click(".self-anonymize-open");
    const input = "#self-anonymize-confirmation";
    const submit = ".self-anonymize-submit";
    assert.dom(submit).isDisabled();
    await fillIn(input, "anonymisieren");
    assert.dom(submit).isDisabled();
    await fillIn(input, "ANONYMISIEREN");
    assert.dom(submit).isEnabled();
    await click(".self-anonymize-modal .modal-footer button:last-child");
    await click(".self-anonymize-open");
    assert.dom(input).hasValue("");
    assert.dom(submit).isDisabled();
  });
});

acceptance("Ineligible account", function (needs) {
  needs.user({ can_self_anonymize: false });
  needs.settings({ self_anonymize_enabled: true });

  test("hides the action", async function (assert) {
    await visit(account);
    assert.dom(".self-anonymize-open").doesNotExist();
  });
});

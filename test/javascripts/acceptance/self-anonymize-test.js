import { click, fillIn, visit } from "@ember/test-helpers";
import { test } from "qunit";
import { acceptance } from "discourse/tests/helpers/qunit-helpers";

const account = "/u/eviltrout/preferences/account";

acceptance("Self-anonymization", function (needs) {
  needs.user({ can_self_anonymize: true });
  needs.settings({ self_anonymize_enabled: true });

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
  needs.settings({ self_anonymize_enabled: true });

  test("hides the action", async function (assert) {
    await visit(account);
    assert.dom(".self-anonymize-open").doesNotExist();
  });
});

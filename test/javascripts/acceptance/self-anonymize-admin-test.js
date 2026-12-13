import { click, visit } from "@ember/test-helpers";
import { test } from "qunit";
import { acceptance } from "discourse/tests/helpers/qunit-helpers";

const name = "discourse-self-anonymize";

acceptance("Self-anonymization admin count", function (needs) {
  needs.user({ admin: true });
  needs.settings({ self_anonymize_enabled: false });
  needs.pretender((server, helper) => {
    const plugin = {
      id: name,
      name,
      humanized_name: "Discourse Self Anonymize",
      has_settings: true,
      enabled: true,
    };
    server.get("/admin/plugins", () => helper.response({ plugins: [plugin] }));
    server.get(`/admin/plugins/${name}.json`, () => helper.response(plugin));
    server.get("/admin/config/site_settings.json", () =>
      helper.response({ site_settings: [] })
    );
    let count = 2;
    server.get("/admin/self-anonymize/pending-count.json", () => {
      const result = helper.response({ count });
      count = 0;
      return result;
    });
  });

  test("displays the current count and refreshes down to zero", async function (assert) {
    await visit(`/admin/plugins/${name}/settings`);
    assert.dom(".self-anonymize-count").includesText("2");
    await click(".self-anonymize-count");
    assert.dom(".self-anonymize-count").includesText("0");
  });
});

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
      authors: "Buggenbrood",
      about: "Let members anonymize their own account.",
      version: "0.6.1",
      url: "https://github.com/Buggenbrood/discourse-self-anonymize",
      has_settings: true,
      enabled: false,
      enabled_setting: "self_anonymize_enabled",
    };
    server.get("/admin/plugins", () => helper.response({ plugins: [plugin] }));
    server.get(`/admin/plugins/${name}.json`, () => helper.response(plugin));
    server.get("/admin/config/site_settings.json", () =>
      helper.response({ site_settings: [] })
    );
    server.put("/admin/site_settings/self_anonymize_enabled", () =>
      helper.response(200, {})
    );
    let count = 2;
    server.get("/admin/self-anonymize/pending-count.json", () => {
      const result = helper.response({ count });
      count = 0;
      return result;
    });
  });

  test("the plugin list can enable and disable new requests", async function (assert) {
    await visit("/admin/plugins");
    const toggle = `[data-plugin-name="${name}"] .admin-plugins-list__enabled button`;
    assert.dom(toggle).isEnabled().hasAria("checked", "false");
    await click(toggle);
    assert.dom(toggle).hasAria("checked", "true");
    await click(toggle);
    assert.dom(toggle).hasAria("checked", "false");
  });

  test("displays the current count and refreshes down to zero", async function (assert) {
    await visit(`/admin/plugins/${name}/settings`);
    assert.dom(".self-anonymize-count").includesText("2");
    await click(".self-anonymize-count");
    assert.dom(".self-anonymize-count").includesText("0");
  });
});

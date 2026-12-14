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
      version: "0.7.0",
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

acceptance("Self-anonymization on admin user details", function (needs) {
  needs.user({ admin: true });
  needs.settings({ self_anonymize_enabled: false });
  needs.pretender((server, helper) => {
    server.get("/admin/users/3.json", () =>
      helper.response({
        id: 3,
        username: "user1",
        active: true,
        avatar_template: "/letter_avatar_proxy/v4/letter/b/f0a364/{size}.png",
        self_anonymization_deadline: 1893456000,
      })
    );
  });

  test("shows a read-only deadline while new requests are disabled", async function (assert) {
    await visit("/admin/users/3/user1");
    assert
      .dom(".self-anonymize-profile time")
      .hasAttribute("datetime", "2030-01-01T00:00:00.000Z");
    assert.dom(".self-anonymize-profile button").doesNotExist();
  });

  test("omits the notice without a pending request", async function (assert) {
    await visit("/admin/users/1/eviltrout");
    assert.dom(".self-anonymize-profile").doesNotExist();
  });
});

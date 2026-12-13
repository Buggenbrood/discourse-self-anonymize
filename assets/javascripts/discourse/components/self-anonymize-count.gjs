import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { modifier } from "ember-modifier";
import { ajax } from "discourse/lib/ajax";
import { i18n } from "discourse-i18n";

export default class SelfAnonymizeCount extends Component {
  @service currentUser;

  @tracked count;
  @tracked failed = false;
  loading = false;

  watch = modifier(() => {
    this.refresh();
    const timer = window.setInterval(this.refresh, 30000);
    return () => window.clearInterval(timer);
  });

  get label() {
    if (this.failed) {
      return i18n("self_anonymize.count_error");
    }
    return i18n("self_anonymize.pending_count", { total: this.count ?? "…" });
  }

  @action
  async refresh() {
    if (this.loading) {
      return;
    }
    this.loading = true;
    try {
      const result = await ajax("/admin/self-anonymize/pending-count.json");
      this.count = result.count;
      this.failed = false;
    } catch {
      this.failed = true;
    } finally {
      this.loading = false;
    }
  }

  <template>
    {{#if this.currentUser.admin}}
      <@actions.Default
        class="self-anonymize-count"
        @action={{this.refresh}}
        @title="self_anonymize.refresh_count"
        @translatedLabel={{this.label}}
        {{this.watch}}
      />
    {{/if}}
  </template>
}

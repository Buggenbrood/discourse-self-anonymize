import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import getURL from "discourse/lib/get-url";
import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";
import { i18n } from "discourse-i18n";

export default class SelfAnonymizeModal extends Component {
  @service currentUser;
  @service siteSettings;

  @tracked confirmation = "";

  @tracked busy = false;
  @tracked failed = false;
  delayed = this.siteSettings.self_anonymize_delay_enabled !== false;

  get disabled() {
    return this.busy || this.confirmation !== this.currentUser.username;
  }

  @action
  update(event) {
    this.confirmation = event.target.value;
  }

  @action
  async submit() {
    if (this.disabled) {
      return;
    }
    this.busy = true;
    this.failed = false;
    try {
      const result = await ajax("/self-anonymize.json", {
        type: "POST",
        data: {
          confirmation: this.confirmation,
          mode: this.delayed ? "delayed" : "immediate",
        },
      });
      if (result.anonymized) {
        window.location.replace(getURL("/"));
        return;
      }
      this.args.model.scheduled(result);
      this.args.closeModal();
    } catch {
      this.failed = true;
      this.busy = false;
    }
  }

  <template>
    <DModal
      class="self-anonymize-modal"
      @closeModal={{@closeModal}}
      @submitOnEnter={{false}}
      @title={{i18n "self_anonymize.title"}}
    >
      <:body>
        {{#if this.delayed}}
          <p><strong>{{i18n
                "self_anonymize.warning"
                hours=this.siteSettings.self_anonymize_delay_hours
              }}</strong></p>
        {{else}}
          <p class="self-anonymize-immediate"><strong>{{i18n
                "self_anonymize.immediate_warning"
              }}</strong></p>
        {{/if}}
        <p>{{i18n "self_anonymize.content"}}</p>
        <label for="self-anonymize-confirmation">
          {{i18n "self_anonymize.prompt"}}
          <strong><bdi>{{this.currentUser.username}}</bdi></strong>
        </label>
        <input
          autocapitalize="off"
          autocomplete="off"
          disabled={{this.busy}}
          id="self-anonymize-confirmation"
          spellcheck="false"
          type="text"
          {{on "input" this.update}}
        />
        {{#if this.failed}}
          <p role="alert">{{i18n "self_anonymize.error"}}</p>
        {{/if}}
      </:body>
      <:footer>
        <DButton
          class="btn-danger self-anonymize-submit"
          @action={{this.submit}}
          @disabled={{this.disabled}}
          @label={{if
            this.delayed
            "self_anonymize.submit"
            "self_anonymize.immediate_submit"
          }}
        />
        <DButton
          class="self-anonymize-cancel"
          @action={{@closeModal}}
          @disabled={{this.busy}}
          @label="cancel"
        />
      </:footer>
    </DModal>
  </template>
}

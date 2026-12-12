import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { ajax } from "discourse/lib/ajax";
import getURL from "discourse/lib/get-url";
import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";
import { i18n } from "discourse-i18n";

export default class SelfAnonymizeModal extends Component {
  @tracked password = "";
  @tracked busy = false;
  @tracked error = null;

  get disabled() {
    return this.busy || !this.password;
  }

  @action
  update(event) {
    this.password = event.target.value;
  }

  @action
  async submit() {
    if (this.disabled) {
      return;
    }
    this.busy = true;
    this.error = null;
    try {
      await ajax("/self-anonymize.json", {
        type: "POST",
        data: { password: this.password },
      });
      window.location.replace(getURL("/"));
    } catch (error) {
      this.password = "";
      if (error.status === 422) {
        this.error = "self_anonymize.invalid_password";
      } else if (error.status === 429) {
        this.error = "self_anonymize.rate_limited";
      } else {
        this.error = "self_anonymize.error";
      }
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
        <p><strong>{{i18n "self_anonymize.warning"}}</strong></p>
        <p>{{i18n "self_anonymize.content"}}</p>
        <label for="self-anonymize-password">
          {{i18n "self_anonymize.prompt"}}
        </label>
        <input
          autocapitalize="off"
          autocomplete="current-password"
          disabled={{this.busy}}
          id="self-anonymize-password"
          spellcheck="false"
          type="password"
          value={{this.password}}
          {{on "input" this.update}}
        />
        {{#if this.error}}
          <p role="alert">{{i18n this.error}}</p>
        {{/if}}
      </:body>
      <:footer>
        <DButton
          class="btn-danger self-anonymize-submit"
          @action={{this.submit}}
          @disabled={{this.disabled}}
          @label="self_anonymize.submit"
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

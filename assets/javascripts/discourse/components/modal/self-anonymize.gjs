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
  @service siteSettings;
  @service currentUser;

  @tracked sent = false;
  @tracked value = "";
  @tracked busy = false;
  @tracked error = null;

  method = this.siteSettings.self_anonymize_method;

  get email() {
    return this.method === "email";
  }

  get username() {
    return this.method === "username";
  }

  get disabled() {
    if (this.busy || !this.value) {
      return true;
    }
    if (this.email) {
      return !/^\d{6}$/.test(this.value);
    }
    if (this.username) {
      return this.value !== this.currentUser.username;
    }
    return this.method !== "password";
  }

  @action
  async sendCode() {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.error = null;
    this.sent = false;
    this.value = "";
    try {
      await ajax("/self-anonymize/code.json", { type: "POST" });
      this.sent = true;
    } catch (error) {
      this.error =
        error.status === 429
          ? "self_anonymize.rate_limited"
          : "self_anonymize.send_error";
    } finally {
      this.busy = false;
    }
  }

  @action
  update(event) {
    this.value = event.target.value;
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
        data: { [this.email ? "verification_code" : this.method]: this.value },
      });
      window.location.replace(getURL("/"));
    } catch (error) {
      this.value = "";
      if (error.status === 422) {
        this.error = `self_anonymize.invalid_${this.method}`;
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
        {{#if this.email}}
          <DButton
            class="btn-default self-anonymize-send"
            @action={{this.sendCode}}
            @disabled={{this.busy}}
            @label="self_anonymize.send"
          />
          {{#if this.sent}}
            <p role="status">{{i18n "self_anonymize.sent"}}</p>
          {{/if}}
          <label for="self-anonymize-code">{{i18n
              "self_anonymize.code"
            }}</label>
          <input
            autocomplete="one-time-code"
            disabled={{this.busy}}
            id="self-anonymize-code"
            inputmode="numeric"
            maxlength="6"
            type="text"
            value={{this.value}}
            {{on "input" this.update}}
          />
        {{else if this.username}}
          <label for="self-anonymize-username">{{i18n
              "self_anonymize.username"
            }}
            <strong><bdi>{{this.currentUser.username}}</bdi></strong></label>
          <input
            autocapitalize="off"
            autocomplete="off"
            disabled={{this.busy}}
            id="self-anonymize-username"
            spellcheck="false"
            type="text"
            value={{this.value}}
            {{on "input" this.update}}
          />
        {{else}}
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
            value={{this.value}}
            {{on "input" this.update}}
          />
        {{/if}}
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

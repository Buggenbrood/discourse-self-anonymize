import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { modifier } from "ember-modifier";
import { ajax } from "discourse/lib/ajax";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";
import SelfAnonymizeModal from "../../components/modal/self-anonymize.gjs";

export default class SelfAnonymize extends Component {
  @service currentUser;
  @service modal;
  @service siteSettings;

  @tracked accountForm;
  @tracked deadline;
  @tracked seconds;
  @tracked busy = false;
  @tracked failed = false;
  @tracked canceled = false;
  revision = 0;
  endTime = 0;

  countdown = modifier(() => {
    const timer = window.setInterval(() => this.tick(), 1000);
    return () => window.clearInterval(timer);
  });

  // The account outlet precedes Save and Delete. Append after both controls.
  findAccountForm = modifier((element) => {
    this.accountForm = element.closest("form");
    const reload = () => this.refresh();
    reload();
    window.addEventListener("focus", reload);
    return () => {
      this.revision++;
      window.removeEventListener("focus", reload);
    };
  });

  get remaining() {
    const s = this.seconds;
    return [Math.floor(s / 3600), Math.floor(s / 60) % 60, s % 60]
      .map((part) => String(part).padStart(2, "0"))
      .join(":");
  }

  get localDeadline() {
    return new Date(this.deadline * 1000).toLocaleString();
  }

  get visible() {
    return (
      this.siteSettings.self_anonymize_enabled &&
      (this.currentUser?.can_self_anonymize ||
        this.currentUser?.self_anonymization_pending) &&
      this.currentUser.id === this.args.outletArgs.model.id
    );
  }

  @action
  scheduled({ deadline, now }) {
    this.revision++;
    this.failed = false;
    this.canceled = false;
    this.deadline = deadline;
    this.endTime = Date.now() + (deadline - now) * 1000;
    this.tick();
  }

  tick() {
    this.seconds = Math.max(0, Math.ceil((this.endTime - Date.now()) / 1000));
  }

  async refresh() {
    const revision = ++this.revision;
    try {
      const result = await ajax("/self-anonymize.json");
      if (revision === this.revision) {
        this.scheduled(result);
      }
    } catch {
      if (revision === this.revision) {
        this.failed = true;
      }
    }
  }

  @action
  async cancelRequest() {
    this.busy = true;
    this.revision++;
    try {
      this.scheduled(await ajax("/self-anonymize.json", { type: "DELETE" }));
      this.canceled = true;
    } catch {
      this.failed = true;
    } finally {
      this.busy = false;
    }
  }

  @action
  open() {
    this.modal.show(SelfAnonymizeModal, {
      model: { scheduled: this.scheduled },
    });
  }

  <template>
    {{#if this.visible}}
      <span hidden {{this.findAccountForm}}></span>
      {{#if this.accountForm}}
        {{#in-element this.accountForm insertBefore=null}}
          <div class="control-group self-anonymize-account">
            <div class="controls">
              {{#if this.canceled}}
                <p role="status">{{i18n "self_anonymize.canceled"}}</p>
              {{/if}}
              {{#if this.failed}}
                <p role="alert">{{i18n "self_anonymize.error"}}</p>
              {{/if}}
              {{#if this.deadline}}
                <div {{this.countdown}}>
                  <p>{{i18n
                      "self_anonymize.deadline"
                      date=this.localDeadline
                    }}</p>
                  {{#if this.seconds}}
                    <p role="timer">{{i18n
                        "self_anonymize.remaining"
                        time=this.remaining
                      }}</p>
                  {{else}}
                    <p>{{i18n "self_anonymize.due"}}</p>
                  {{/if}}
                  <DButton
                    class="btn-primary self-anonymize-stop"
                    @action={{this.cancelRequest}}
                    @disabled={{this.busy}}
                    @label="self_anonymize.stop"
                  />
                </div>
              {{else if this.currentUser.can_self_anonymize}}
                <DButton
                  class="self-anonymize-open"
                  @action={{this.open}}
                  @icon="user-secret"
                  @label="self_anonymize.title"
                />
              {{/if}}
            </div>
          </div>
        {{/in-element}}
      {{/if}}
    {{/if}}
  </template>
}

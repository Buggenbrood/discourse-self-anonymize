import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { modifier } from "ember-modifier";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";
import SelfAnonymizeModal from "../../components/modal/self-anonymize.gjs";
import SelfAnonymizeInfo from "../../components/modal/self-anonymize-info.gjs";

export default class SelfAnonymize extends Component {
  @service currentUser;
  @service modal;
  @service siteSettings;
  @service selfAnonymization;

  @tracked accountForm;
  // The account outlet precedes Save and Delete. Append after both controls.
  findAccountForm = modifier((element) => {
    this.accountForm = element.closest("form");
    this.selfAnonymization.refresh();
  });

  get canRequest() {
    return (
      this.siteSettings.self_anonymize_enabled &&
      this.currentUser?.can_self_anonymize
    );
  }

  get visible() {
    return (
      (this.canRequest ||
        this.currentUser?.self_anonymization_pending ||
        this.selfAnonymization.deadline) &&
      this.currentUser.id === this.args.outletArgs.model.id
    );
  }

  @action
  showInfo() {
    this.modal.show(SelfAnonymizeInfo);
  }

  @action
  open() {
    this.modal.show(SelfAnonymizeModal, {
      model: { scheduled: this.selfAnonymization.scheduled },
    });
  }

  <template>
    {{#if this.visible}}
      <span hidden {{this.findAccountForm}}></span>
      {{#if this.accountForm}}
        {{#in-element this.accountForm insertBefore=null}}
          <div class="control-group self-anonymize-account">
            <div class="controls">
              {{#if this.selfAnonymization.canceled}}
                <p role="status">{{i18n "self_anonymize.canceled"}}</p>
              {{/if}}
              {{#if this.selfAnonymization.failed}}
                <p role="alert">{{i18n "self_anonymize.error"}}</p>
              {{/if}}
              {{#if this.selfAnonymization.deadline}}
                <div>
                  <p>{{i18n
                      "self_anonymize.deadline"
                      date=this.selfAnonymization.localDeadline
                    }}</p>
                  {{#if this.selfAnonymization.seconds}}
                    <p role="timer">{{i18n
                        "self_anonymize.remaining"
                        time=this.selfAnonymization.remaining
                      }}</p>
                  {{else}}
                    <p>{{i18n "self_anonymize.due"}}</p>
                  {{/if}}
                  <DButton
                    class="btn-primary self-anonymize-stop"
                    @action={{this.selfAnonymization.cancelRequest}}
                    @disabled={{this.selfAnonymization.busy}}
                    @label="self_anonymize.stop"
                  />
                </div>
              {{else if this.canRequest}}
                <div class="self-anonymize-actions">
                  <DButton
                    class="self-anonymize-open"
                    @action={{this.open}}
                    @icon="user-secret"
                    @label="self_anonymize.title"
                  />
                  <DButton
                    class="self-anonymize-info"
                    @action={{this.showInfo}}
                    @ariaLabel="self_anonymize.info_title"
                    @icon="circle-info"
                    @title="self_anonymize.info_title"
                  />
                </div>
              {{/if}}
            </div>
          </div>
        {{/in-element}}
      {{/if}}
    {{/if}}
  </template>
}

import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { modifier } from "ember-modifier";
import DButton from "discourse/ui-kit/d-button";
import SelfAnonymizeModal from "../../components/modal/self-anonymize.gjs";

export default class SelfAnonymize extends Component {
  @service currentUser;
  @service modal;
  @service siteSettings;

  @tracked accountForm;

  // The account outlet precedes Save and Delete. Append after both controls.
  findAccountForm = modifier((element) => {
    this.accountForm = element.closest("form");
  });

  get visible() {
    return (
      this.siteSettings.self_anonymize_enabled &&
      this.currentUser?.can_self_anonymize &&
      this.currentUser.id === this.args.outletArgs.model.id
    );
  }

  @action
  open() {
    this.modal.show(SelfAnonymizeModal);
  }

  <template>
    {{#if this.visible}}
      <span hidden {{this.findAccountForm}}></span>
      {{#if this.accountForm}}
        {{#in-element this.accountForm insertBefore=null}}
          <div class="control-group self-anonymize-account">
            <br />
            <div class="controls">
              <DButton
                class="btn-danger self-anonymize-open"
                @action={{this.open}}
                @icon="user-secret"
                @label="self_anonymize.title"
              />
            </div>
          </div>
        {{/in-element}}
      {{/if}}
    {{/if}}
  </template>
}

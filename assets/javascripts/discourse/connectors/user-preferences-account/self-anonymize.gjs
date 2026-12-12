import Component from "@glimmer/component";
import { action } from "@ember/object";
import { service } from "@ember/service";
import DButton from "discourse/ui-kit/d-button";
import SelfAnonymizeModal from "../../components/modal/self-anonymize.gjs";

export default class SelfAnonymize extends Component {
  @service currentUser;
  @service modal;
  @service siteSettings;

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
      <DButton
        class="btn-danger self-anonymize-open"
        @action={{this.open}}
        @label="self_anonymize.title"
      />
    {{/if}}
  </template>
}

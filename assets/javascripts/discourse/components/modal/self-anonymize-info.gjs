import Component from "@glimmer/component";
import { service } from "@ember/service";
import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";
import { i18n } from "discourse-i18n";

export default class SelfAnonymizeInfo extends Component {
  @service siteSettings;

  <template>
    <DModal
      class="self-anonymize-info-modal"
      @closeModal={{@closeModal}}
      @title={{i18n "self_anonymize.info_title"}}
    >
      <:body>
        <p>{{i18n "self_anonymize.info_account"}}</p>
        <p>{{i18n "self_anonymize.content"}}</p>
        {{#if this.siteSettings.self_anonymize_delay_enabled}}
          <p class="self-anonymize-info-delay">{{i18n
              "self_anonymize.info_delay"
              count=this.siteSettings.self_anonymize_delay_hours
            }}</p>
        {{else}}
          <p>{{i18n "self_anonymize.info_immediate"}}</p>
        {{/if}}
      </:body>
      <:footer>
        <DButton
          class="btn-primary self-anonymize-info-close"
          @action={{@closeModal}}
          @label="close"
        />
      </:footer>
    </DModal>
  </template>
}

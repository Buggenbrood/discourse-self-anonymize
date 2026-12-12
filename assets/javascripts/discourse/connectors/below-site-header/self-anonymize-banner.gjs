import Component from "@glimmer/component";
import { service } from "@ember/service";
import { modifier } from "ember-modifier";
import DButton from "discourse/ui-kit/d-button";
import { i18n } from "discourse-i18n";

export default class SelfAnonymizeBanner extends Component {
  @service currentUser;
  @service siteSettings;
  @service selfAnonymization;

  watch = modifier(() => this.selfAnonymization.watch());

  countdown = modifier(() => {
    const timer = window.setInterval(() => this.selfAnonymization.tick(), 1000);
    return () => window.clearInterval(timer);
  });

  get active() {
    return (
      (this.siteSettings.self_anonymize_enabled &&
        this.currentUser?.can_self_anonymize) ||
      this.currentUser?.self_anonymization_pending ||
      this.selfAnonymization.deadline
    );
  }

  <template>
    {{#if this.active}}
      <span hidden {{this.watch}}></span>
      {{#if this.selfAnonymization.deadline}}
        <aside class="self-anonymize-banner" {{this.countdown}}>
          <strong>{{i18n "self_anonymize.banner"}}</strong>
          {{#if this.selfAnonymization.seconds}}
            <span role="timer">{{i18n
                "self_anonymize.remaining"
                time=this.selfAnonymization.remaining
              }}</span>
          {{else}}
            <span>{{i18n "self_anonymize.due"}}</span>
          {{/if}}
          <DButton
            class="btn-default self-anonymize-banner-stop"
            @action={{this.selfAnonymization.cancelRequest}}
            @disabled={{this.selfAnonymization.busy}}
            @label="self_anonymize.stop"
          />
          {{#if this.selfAnonymization.failed}}
            <span role="alert">{{i18n "self_anonymize.error"}}</span>
          {{/if}}
        </aside>
      {{/if}}
    {{/if}}
  </template>
}

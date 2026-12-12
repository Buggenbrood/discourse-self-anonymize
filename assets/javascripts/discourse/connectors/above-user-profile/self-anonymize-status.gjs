import Component from "@glimmer/component";
import { service } from "@ember/service";
import { i18n } from "discourse-i18n";

export default class SelfAnonymizeStatus extends Component {
  @service currentUser;

  get deadline() {
    const timestamp = this.args.outletArgs.model.self_anonymization_deadline;
    if (this.currentUser?.staff && timestamp) {
      return new Date(timestamp * 1000);
    }
  }

  get localTime() {
    return this.deadline.toLocaleString(undefined, {
      dateStyle: "long",
      timeStyle: "long",
    });
  }

  get isoTime() {
    return this.deadline.toISOString();
  }

  <template>
    {{#if this.deadline}}
      <aside class="self-anonymize-profile alert alert-info">
        <strong>{{i18n "self_anonymize.staff_status"}}</strong>
        <time datetime={{this.isoTime}}>{{this.localTime}}</time>
        <div>{{i18n "self_anonymize.staff_note"}}</div>
      </aside>
    {{/if}}
  </template>
}

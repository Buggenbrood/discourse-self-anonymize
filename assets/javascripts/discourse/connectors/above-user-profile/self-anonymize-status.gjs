import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { service } from "@ember/service";
import { modifier } from "ember-modifier";
import { i18n } from "discourse-i18n";

export default class SelfAnonymizeStatus extends Component {
  @service currentUser;

  @tracked target;

  // The outlet is outside the profile container. Mount inside its width
  // without changing the avatar/name row or other plugins' notices.
  placeNotice = modifier((marker) => {
    const profile = marker.closest("#main-outlet")?.querySelector(".user-main");
    const slot = marker.ownerDocument.createElement("div");
    if (profile) {
      const skipLink = profile.querySelector(":scope > .skip-link__user-nav");
      profile.insertBefore(slot, skipLink?.nextSibling ?? profile.firstChild);
    } else {
      marker.after(slot);
    }
    this.target = slot;
    return () => slot.remove();
  });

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
      <span hidden {{this.placeNotice}}></span>
      {{#if this.target}}
        {{#in-element this.target}}
          <aside class="self-anonymize-profile alert alert-info">
            <strong>{{i18n "self_anonymize.staff_status"}}</strong>
            <time datetime={{this.isoTime}}>{{this.localTime}}</time>
            <div>{{i18n "self_anonymize.staff_note"}}</div>
          </aside>
        {{/in-element}}
      {{/if}}
    {{/if}}
  </template>
}

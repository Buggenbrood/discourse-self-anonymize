import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { modifier } from "ember-modifier";
import SelfAnonymizeNotice from "../../components/self-anonymize-status.gjs";

export default class SelfAnonymizeStatus extends Component {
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

  <template>
    {{#if @outletArgs.model.self_anonymization_deadline}}
      <span hidden {{this.placeNotice}}></span>
      {{#if this.target}}
        {{#in-element this.target}}
          <SelfAnonymizeNotice
            @timestamp={{@outletArgs.model.self_anonymization_deadline}}
          />
        {{/in-element}}
      {{/if}}
    {{/if}}
  </template>
}

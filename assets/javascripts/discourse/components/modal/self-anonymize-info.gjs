import DButton from "discourse/ui-kit/d-button";
import DModal from "discourse/ui-kit/d-modal";
import { i18n } from "discourse-i18n";

export default <template>
  <DModal
    class="self-anonymize-info-modal"
    @closeModal={{@closeModal}}
    @title={{i18n "self_anonymize.info_title"}}
  >
    <:body>
      <p><span aria-hidden="true">🔒</span>
        <strong>{{i18n "self_anonymize.info_access"}}</strong></p>
      <p><span aria-hidden="true">👤</span>
        {{i18n "self_anonymize.info_account"}}</p>
      <p><span aria-hidden="true">💬</span>
        {{i18n "self_anonymize.info_posts"}}</p>
      <p><span aria-hidden="true">⚠️</span>
        {{i18n "self_anonymize.info_privacy"}}</p>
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

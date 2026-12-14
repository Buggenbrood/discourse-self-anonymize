import SelfAnonymizeNotice from "../../components/self-anonymize-status.gjs";

export default <template>
  <SelfAnonymizeNotice
    @timestamp={{@outletArgs.user.self_anonymization_deadline}}
  />
</template>

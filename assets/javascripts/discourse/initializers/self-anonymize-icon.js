import { apiInitializer } from "discourse/lib/api";
import SelfAnonymizeCount from "../components/self-anonymize-count.gjs";

export default apiInitializer((api) => {
  api.registerPluginHeaderActionComponent(
    "discourse-self-anonymize",
    SelfAnonymizeCount
  );
  api.setAdminPluginIcon("discourse-self-anonymize", "user-secret");
});

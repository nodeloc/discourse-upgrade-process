import { withPluginApi } from "discourse/lib/plugin-api";
import { apiInitializer } from "discourse/lib/api";
import UpgradeProgressPanel from "../components/upgrade-progress-panel";

export default apiInitializer("0.11.1", (api) => {
  if (api.registerUserMenuTab) {
    api.registerUserMenuTab((UserMenuTab) => {
      return class extends UserMenuTab {
        get id() {
          return "upgrade-progress";
        }
        get title() {
          // Use i18n helper directly
          return I18n.t("upgrade_process.title");
        }
        get panelComponent() {
          return UpgradeProgressPanel;
        }
        get icon() {
          return "arrow-up";
        }
      };
    });
  }
});


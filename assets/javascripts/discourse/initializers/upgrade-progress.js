import { apiInitializer } from "discourse/lib/api";
import { i18n } from "discourse-i18n";
import UpgradeProgressPanel from "../components/upgrade-progress-panel";

export default apiInitializer((api) => {
  api.registerUserMenuTab((UserMenuTab) => {
    return class extends UserMenuTab {
      id = "upgrade-progress";
      icon = "arrow-up";
      panelComponent = UpgradeProgressPanel;

      get title() {
        return i18n("upgrade_process.title");
      }

      get shouldDisplay() {
        return this.siteSettings.upgrade_process_enabled;
      }
    };
  });
});

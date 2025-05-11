import Component from "@glimmer/component";
import { inject as service } from "@ember/service";
import { tracked } from "@glimmer/tracking";
import { ajax } from "discourse/lib/ajax";
import { computed } from "@ember/object";

export default class UpgradeProgressPanel extends Component {
  @service currentUser;
  @tracked progress = null;
  @tracked loading = true;

  constructor() {
    super(...arguments);
    this.loadProgress();
  }

  async loadProgress() {
    this.loading = true;
    try {
      this.progress = await ajax(`/u/${this.currentUser.username}/upgrade-progress.json`);
    } catch (error) {
      console.error("Error loading upgrade progress:", error);
    } finally {
      this.loading = false;
    }
  }

  get progressPercentage() {
    if (!this.progress) return 0;
    
    const totalConditions = 
      (this.progress.met_conditions?.length || 0) + 
      (this.progress.unmet_conditions?.length || 0);
    
    if (totalConditions === 0) return 100;
    
    const metCount = this.progress.met_conditions?.length || 0;
    return Math.round((metCount / totalConditions) * 100);
  }
}

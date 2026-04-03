import Component from "@glimmer/component";
import { service } from "@ember/service";
import { tracked } from "@glimmer/tracking";
import loadingSpinner from "discourse/helpers/loading-spinner";
import { ajax } from "discourse/lib/ajax";
import { i18n } from "discourse-i18n";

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
      this.progress = await ajax(
        `/u/${this.currentUser.username}/upgrade-progress.json`
      );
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

  <template>
    <div class="upgrade-progress-panel">
      {{#if this.loading}}
        <div class="loading-spinner">
          {{loadingSpinner size="medium"}}
        </div>
      {{else}}
        {{#if this.progress.max_level_reached}}
          <h3>{{i18n "upgrade_process.max_level_reached"}}</h3>

          <div class="upgrade-progress-bar">
            <div class="progress" style="width: 100%;"></div>
          </div>

          <p class="all-met">{{this.progress.message}}</p>
        {{else if this.progress.leader_upgrade_needed}}
          <h3>{{i18n
              "upgrade_process.next_level"
              level_name=this.progress.next_level_name
            }}</h3>

          <div class="upgrade-progress-bar">
            <div class="progress" style="width: 100%;"></div>
          </div>

          <p class="leader-upgrade-message">{{i18n
              "upgrade_process.leader_upgrade_message"
            }}</p>
        {{else}}
          <h3>{{i18n
              "upgrade_process.next_level"
              level_name=this.progress.next_level_name
            }}</h3>

          <div class="upgrade-progress-bar">
            <div
              class="progress"
              style="width: {{this.progressPercentage}}%;"
            ></div>
          </div>

          {{#if this.progress.unmet_conditions.length}}
            <h4>{{i18n "upgrade_process.unmet_conditions"}}</h4>
            <ul>
              {{#each this.progress.unmet_conditions as |cond|}}
                <li>{{cond}}</li>
              {{/each}}
            </ul>
          {{else}}
            <p class="all-met">{{i18n "upgrade_process.all_met"}}</p>
          {{/if}}

          {{#if this.progress.met_conditions.length}}
            <h4>{{i18n "upgrade_process.met_conditions"}}</h4>
            <ul>
              {{#each this.progress.met_conditions as |cond|}}
                <li>{{cond}}</li>
              {{/each}}
            </ul>
          {{/if}}
        {{/if}}
      {{/if}}
    </div>
  </template>
}

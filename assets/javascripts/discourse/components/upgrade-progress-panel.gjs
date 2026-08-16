import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { service } from "@ember/service";
import { trustHTML } from "@ember/template";
import { ajax } from "discourse/lib/ajax";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";

export default class UpgradeProgressPanel extends Component {
  @service currentUser;

  @tracked report = null;
  @tracked loading = true;
  @tracked errored = false;

  constructor() {
    super(...arguments);
    this.loadReport();
  }

  async loadReport() {
    this.loading = true;
    this.errored = false;

    try {
      this.report = await ajax(
        `/u/${this.currentUser.username}/upgrade-progress.json`
      );
    } catch {
      this.errored = true;
    } finally {
      this.loading = false;
    }
  }

  get progressPercentage() {
    if (!this.report?.total_conditions) {
      return 0;
    }
    return Math.round((this.report.met_count / this.report.total_conditions) * 100);
  }

  get fillStyle() {
    return trustHTML(`width: ${this.progressPercentage}%;`);
  }

  <template>
    <div class="upgrade-progress-panel" ...attributes>
      {{#if this.loading}}
        <div class="upgrade-progress-panel__loading">
          <div class="spinner medium"></div>
        </div>
      {{else if this.errored}}
        <p class="upgrade-progress-panel__error">
          {{i18n "upgrade_process.load_error"}}
        </p>
      {{else if this.report.max_level_reached}}
        <div
          class="upgrade-progress-panel__bar"
          role="progressbar"
          aria-valuenow="100"
          aria-valuemin="0"
          aria-valuemax="100"
        >
          <div class="upgrade-progress-panel__fill" style="width: 100%;"></div>
        </div>
        <p class="upgrade-progress-panel__notice --success">
          {{this.report.message}}
        </p>
      {{else if this.report.leader_upgrade_needed}}
        <h3 class="upgrade-progress-panel__title">
          {{i18n
            "upgrade_process.next_level"
            level_name=this.report.next_level_name
          }}
        </h3>
        <div
          class="upgrade-progress-panel__bar"
          role="progressbar"
          aria-valuenow="100"
          aria-valuemin="0"
          aria-valuemax="100"
        >
          <div class="upgrade-progress-panel__fill" style="width: 100%;"></div>
        </div>
        <p class="upgrade-progress-panel__notice --leader">
          {{this.report.message}}
        </p>
      {{else}}
        <h3 class="upgrade-progress-panel__title">
          {{i18n
            "upgrade_process.next_level"
            level_name=this.report.next_level_name
          }}
        </h3>

        <div
          class="upgrade-progress-panel__bar"
          role="progressbar"
          aria-valuenow={{this.progressPercentage}}
          aria-valuemin="0"
          aria-valuemax="100"
        >
          <div class="upgrade-progress-panel__fill" style={{this.fillStyle}}></div>
        </div>

        {{#if this.report.unmet_conditions.length}}
          <section class="upgrade-progress-panel__section --unmet">
            <h4 class="upgrade-progress-panel__heading">
              {{dIcon "xmark"}}
              {{i18n "upgrade_process.unmet_conditions"}}
            </h4>
            <ul class="upgrade-progress-panel__list">
              {{#each this.report.unmet_conditions as |condition|}}
                <li>{{condition}}</li>
              {{/each}}
            </ul>
          </section>
        {{else}}
          <p class="upgrade-progress-panel__notice --success">
            {{i18n "upgrade_process.all_met"}}
          </p>
        {{/if}}

        {{#if this.report.met_conditions.length}}
          <section class="upgrade-progress-panel__section --met">
            <h4 class="upgrade-progress-panel__heading">
              {{dIcon "check"}}
              {{i18n "upgrade_process.met_conditions"}}
            </h4>
            <ul class="upgrade-progress-panel__list">
              {{#each this.report.met_conditions as |condition|}}
                <li>{{condition}}</li>
              {{/each}}
            </ul>
          </section>
        {{/if}}
      {{/if}}
    </div>
  </template>
}

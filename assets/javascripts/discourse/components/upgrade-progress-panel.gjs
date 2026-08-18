import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { trustHTML } from "@ember/template";
import { ajax } from "discourse/lib/ajax";
import DButton from "discourse/ui-kit/d-button";
import dConcatClass from "discourse/ui-kit/helpers/d-concat-class";
import dIcon from "discourse/ui-kit/helpers/d-icon";
import { i18n } from "discourse-i18n";

const RING_RADIUS = 52;
const RING_CIRCUMFERENCE = 2 * Math.PI * RING_RADIUS;
const GROUP_ORDER = ["standing", "activity", "recent", "all_time", "general"];
const DEFAULT_EVALUATION_PERIOD = 100;

export default class UpgradeProgressPanel extends Component {
  @service currentUser;

  @tracked report = null;
  @tracked loading = true;
  @tracked errored = false;

  constructor() {
    super(...arguments);
    this.loadReport();
  }

  @action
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

  get metCount() {
    return this.report?.met_count ?? 0;
  }

  get totalCount() {
    return this.report?.total_conditions ?? 0;
  }

  get remainingCount() {
    return Math.max(this.totalCount - this.metCount, 0);
  }

  get allMet() {
    return this.totalCount > 0 && this.remainingCount === 0;
  }

  // TL3/TL4 members have no upgrade checklist, the dashboard tracks the
  // requirements for keeping their level instead.
  get isRetention() {
    return !!this.report?.retention;
  }

  get showDashboard() {
    return this.conditions.length > 0;
  }

  get showNextLevel() {
    return !this.isRetention && !!this.report?.next_level_name;
  }

  get showAllMetNotice() {
    return this.allMet && !this.isRetention;
  }

  get dashboardTitle() {
    return i18n(
      this.report?.max_level_reached
        ? "upgrade_process.current_stats_title"
        : "upgrade_process.retention_title",
      { level_name: this.report?.current_level_name }
    );
  }

  get gaugeCaption() {
    return i18n(
      this.isRetention ? "upgrade_process.on_target" : "upgrade_process.overall"
    );
  }

  // Leaders are not demoted and a locked trust level cannot drop either, so
  // neither of them gets the "you may be demoted" warning.
  get retentionNotice() {
    if (this.report?.max_level_reached) {
      return {
        icon: "circle-info",
        modifier: "--info",
        text: i18n("upgrade_process.retention_reference", {
          period: this.report?.evaluation_period ?? DEFAULT_EVALUATION_PERIOD,
        }),
      };
    }

    if (this.report?.trust_level_locked) {
      return {
        icon: "lock",
        modifier: "--info",
        text: i18n("upgrade_process.retention_locked"),
      };
    }

    if (this.remainingCount > 0) {
      return {
        icon: "triangle-exclamation",
        modifier: "--warning",
        text: i18n("upgrade_process.retention_at_risk", {
          count: this.remainingCount,
        }),
      };
    }

    return {
      icon: "circle-check",
      modifier: "--success",
      text: i18n("upgrade_process.retention_all_met", {
        level_name: this.report?.current_level_name,
      }),
    };
  }

  get progressPercentage() {
    if (!this.totalCount) {
      return 0;
    }
    return Math.round((this.metCount / this.totalCount) * 100);
  }

  get summaryText() {
    return i18n("upgrade_process.requirements_met", {
      met: this.metCount,
      total: this.totalCount,
    });
  }

  get ringStyle() {
    const offset = RING_CIRCUMFERENCE * (1 - this.progressPercentage / 100);

    return trustHTML(
      `stroke-dasharray: ${RING_CIRCUMFERENCE.toFixed(2)}; stroke-dashoffset: ${offset.toFixed(2)};`
    );
  }

  get fillStyle() {
    return trustHTML(`width: ${this.progressPercentage}%;`);
  }

  // Sections are rendered in GROUP_ORDER, with unmet requirements first inside
  // each one so the remaining work is never below the fold.
  get sections() {
    const grouped = new Map();

    for (const condition of this.conditions) {
      const decorated = this.decorate(condition);

      if (!grouped.has(decorated.group)) {
        grouped.set(decorated.group, {
          key: decorated.group,
          title: this.groupTitle(decorated.group),
          statuses: [],
          metrics: [],
        });
      }

      const group = grouped.get(decorated.group);
      const bucket = decorated.isStatus ? group.statuses : group.metrics;
      bucket.push(decorated);
    }

    for (const group of grouped.values()) {
      group.statuses.sort(sortUnmetFirst);
      group.metrics.sort(sortUnmetFirst);
    }

    return [...grouped.values()].sort(
      (a, b) => groupWeight(a.key) - groupWeight(b.key)
    );
  }

  get conditions() {
    if (this.report?.conditions?.length) {
      return this.report.conditions;
    }

    // Older server payloads only shipped pre-translated sentences.
    return [
      ...(this.report?.unmet_conditions ?? []).map((text) =>
        legacyCondition(text, false)
      ),
      ...(this.report?.met_conditions ?? []).map((text) =>
        legacyCondition(text, true)
      ),
    ];
  }

  decorate(condition) {
    const isStatus = condition.comparison === "boolean";
    const isLimit = condition.comparison === "max";
    const value = condition.value ?? 0;
    const target = condition.target ?? 0;
    const percentage = target > 0 ? Math.min(Math.round((value / target) * 100), 100) : 100;
    const gap = isLimit ? value - target : target - value;

    return {
      ...condition,
      isStatus,
      isLimit,
      percentage,
      barStyle: trustHTML(`width: ${percentage}%;`),
      targetLabel: i18n(isLimit ? "upgrade_process.limit" : "upgrade_process.goal", {
        target,
      }),
      hint: this.hintFor(condition, isLimit, gap),
    };
  }

  hintFor(condition, isLimit, gap) {
    if (condition.met) {
      return i18n(
        isLimit ? "upgrade_process.within_limit" : "upgrade_process.requirement_met"
      );
    }

    return i18n(isLimit ? "upgrade_process.over_limit" : "upgrade_process.to_go", {
      count: gap,
    });
  }

  groupTitle(key) {
    return i18n(`upgrade_process.groups.${key}`, {
      period: this.report?.evaluation_period ?? DEFAULT_EVALUATION_PERIOD,
    });
  }

  <template>
    <div class="upgrade-progress-panel" ...attributes>
      {{#if this.loading}}
        <div class="upgrade-progress-panel__loading">
          <div class="spinner medium"></div>
        </div>
      {{else if this.errored}}
        <div class="upgrade-progress-panel__error">
          <p>{{i18n "upgrade_process.load_error"}}</p>
          <DButton
            class="btn-default"
            @action={{this.loadReport}}
            @icon="arrows-rotate"
            @label="upgrade_process.retry"
          />
        </div>
      {{else}}
        {{#if this.report.max_level_reached}}
          <div class="upgrade-progress-panel__notice --success">
            {{dIcon "certificate"}}
            <p>{{this.report.message}}</p>
          </div>
        {{else if this.report.leader_upgrade_needed}}
          <h3 class="upgrade-progress-panel__title">
            {{i18n
              "upgrade_process.next_level"
              level_name=this.report.next_level_name
            }}
          </h3>
          <div class="upgrade-progress-panel__notice --leader">
            {{dIcon "award"}}
            <p>{{this.report.message}}</p>
          </div>
        {{/if}}

        {{#if this.showDashboard}}
          {{#if this.isRetention}}
            <h3 class="upgrade-progress-panel__title">{{this.dashboardTitle}}</h3>
            <div
              class={{dConcatClass
                "upgrade-progress-panel__notice"
                this.retentionNotice.modifier
              }}
            >
              {{dIcon this.retentionNotice.icon}}
              <p>{{this.retentionNotice.text}}</p>
            </div>
          {{/if}}

          <header class="upgrade-progress-panel__header">
            <div
              class="upgrade-progress-panel__gauge"
              role="progressbar"
              aria-valuenow={{this.progressPercentage}}
              aria-valuemin="0"
              aria-valuemax="100"
              aria-label={{this.summaryText}}
            >
              <svg
                class="upgrade-progress-panel__ring"
                viewBox="0 0 120 120"
                aria-hidden="true"
              >
                <circle
                  class="upgrade-progress-panel__ring-track"
                  cx="60"
                  cy="60"
                  r="52"
                />
                <circle
                  class="upgrade-progress-panel__ring-value"
                  cx="60"
                  cy="60"
                  r="52"
                  style={{this.ringStyle}}
                />
              </svg>
              <div class="upgrade-progress-panel__gauge-readout">
                <span class="upgrade-progress-panel__gauge-value">
                  {{this.progressPercentage}}<small>%</small>
                </span>
                <span class="upgrade-progress-panel__gauge-caption">
                  {{this.gaugeCaption}}
                </span>
              </div>
            </div>

            <div class="upgrade-progress-panel__summary">
              <div class="upgrade-progress-panel__levels">
                <span class="upgrade-progress-panel__level --current">
                  {{this.report.current_level_name}}
                </span>
                {{#if this.showNextLevel}}
                  {{dIcon
                    "arrow-right"
                    class="upgrade-progress-panel__level-arrow"
                  }}
                  <span class="upgrade-progress-panel__level --next">
                    {{this.report.next_level_name}}
                  </span>
                {{/if}}
              </div>

              <div class="upgrade-progress-panel__counters">
                <div class="upgrade-progress-panel__counter --met">
                  <span class="upgrade-progress-panel__counter-value">
                    {{this.metCount}}
                  </span>
                  <span class="upgrade-progress-panel__counter-label">
                    {{i18n "upgrade_process.met_conditions"}}
                  </span>
                </div>
                <div class="upgrade-progress-panel__counter --unmet">
                  <span class="upgrade-progress-panel__counter-value">
                    {{this.remainingCount}}
                  </span>
                  <span class="upgrade-progress-panel__counter-label">
                    {{i18n "upgrade_process.unmet_conditions"}}
                  </span>
                </div>
              </div>
            </div>
          </header>

          {{#if this.showAllMetNotice}}
            <div class="upgrade-progress-panel__notice --success">
              {{dIcon "circle-check"}}
              <p>{{i18n "upgrade_process.all_met"}}</p>
            </div>
          {{/if}}

          {{#each this.sections as |group|}}
            <section class="upgrade-progress-panel__section">
              <h4 class="upgrade-progress-panel__section-title">{{group.title}}</h4>

              {{#if group.statuses.length}}
                {{! Not a ul/li: the user menu styles every ul inside
                    .quick-access-panel as a vertical flex list and forces
                    width: 100% onto its li elements, which stacks the rows }}
                <div class="upgrade-progress-panel__statuses" role="list">
                  {{#each group.statuses as |status|}}
                    <div
                      class={{dConcatClass
                        "upgrade-progress-panel__status"
                        (if status.met "--met" "--unmet")
                      }}
                      role="listitem"
                      title={{status.text}}
                    >
                      <span class="upgrade-progress-panel__status-icon">
                        {{dIcon (if status.met "check" "xmark")}}
                      </span>
                      <span class="upgrade-progress-panel__status-body">
                        <span class="upgrade-progress-panel__status-label">
                          {{status.label}}
                        </span>
                        {{#if status.scope}}
                          <span class="upgrade-progress-panel__status-detail">
                            {{status.scope}}
                          </span>
                        {{/if}}
                      </span>
                    </div>
                  {{/each}}
                </div>
              {{/if}}

              {{#if group.metrics.length}}
                <div class="upgrade-progress-panel__grid">
                  {{#each group.metrics as |metric|}}
                    <div
                      class={{dConcatClass
                        "upgrade-progress-panel__card"
                        (if metric.met "--met" "--unmet")
                        (if metric.isLimit "--limit")
                      }}
                      title={{metric.text}}
                    >
                      <div class="upgrade-progress-panel__card-head">
                        <span class="upgrade-progress-panel__card-label">
                          {{metric.label}}
                        </span>
                        {{dIcon
                          (if metric.met "check" "xmark")
                          class="upgrade-progress-panel__card-status"
                        }}
                      </div>

                      <div class="upgrade-progress-panel__card-figures">
                        <span class="upgrade-progress-panel__card-value">
                          {{metric.value}}
                        </span>
                        <span class="upgrade-progress-panel__card-target">
                          {{metric.targetLabel}}
                        </span>
                      </div>

                      <div
                        class="upgrade-progress-panel__bar"
                        role="progressbar"
                        aria-valuenow={{metric.percentage}}
                        aria-valuemin="0"
                        aria-valuemax="100"
                        aria-label={{metric.text}}
                      >
                        <div
                          class="upgrade-progress-panel__fill"
                          style={{metric.barStyle}}
                        ></div>
                      </div>

                      <div class="upgrade-progress-panel__card-foot">
                        <span class="upgrade-progress-panel__card-hint">
                          {{metric.hint}}
                        </span>
                        <span class="upgrade-progress-panel__card-percent">
                          {{metric.percentage}}%
                        </span>
                      </div>
                    </div>
                  {{/each}}
                </div>
              {{/if}}
            </section>
          {{/each}}
        {{/if}}

        <footer class="upgrade-progress-panel__footer">
          <DButton
            class="btn-flat upgrade-progress-panel__refresh"
            @action={{this.loadReport}}
            @icon="arrows-rotate"
            @label="upgrade_process.refresh"
          />
        </footer>
      {{/if}}
    </div>
  </template>
}

function sortUnmetFirst(a, b) {
  return Number(a.met) - Number(b.met);
}

function groupWeight(key) {
  const index = GROUP_ORDER.indexOf(key);
  return index === -1 ? GROUP_ORDER.length : index;
}

function legacyCondition(text, met) {
  return { key: text, label: text, text, met, comparison: "boolean", group: "general" };
}

# frozen_string_literal: true

module DiscourseUpgradeProcess
  # Builds a report describing how close a user is to reaching the next trust level.
  #
  # The JSON contract (used by the upgrade-progress user menu tab):
  #
  #   {
  #     current_level: Integer,
  #     current_level_name: String,
  #     next_level: Integer | nil,
  #     next_level_name: String | nil,
  #     evaluation_period: Integer | nil,
  #     conditions: Array<{
  #       key: String,
  #       label: String,        # short label for the dashboard card
  #       text: String,         # full sentence, also used in met/unmet_conditions
  #       group: String,        # standing | activity | recent | all_time
  #       comparison: String,   # min | max | boolean
  #       value: Integer | nil,
  #       target: Integer | nil,
  #       met: Boolean,
  #     }>,
  #     met_conditions: Array<String>,
  #     unmet_conditions: Array<String>,
  #     total_conditions: Integer,
  #     met_count: Integer,
  #     max_level_reached: Boolean,
  #     leader_upgrade_needed: Boolean,
  #     retention: Boolean,          # conditions describe keeping the current level
  #     trust_level_locked: Boolean,
  #     message: String (only for the two special cases),
  #   }
  class ProgressReport
    LEVEL_NAMES = %w[newuser basic member regular leader].freeze

    # Groups the dashboard renders as separate sections.
    STANDING_GROUP = "standing"
    ACTIVITY_GROUP = "activity"
    RECENT_GROUP = "recent"
    ALL_TIME_GROUP = "all_time"

    # TL1 and TL2 requirements are simple comparisons of a UserStat column
    # against a site setting.
    #
    # `stat` may be a Symbol (method on UserStat) or a lambda (for derived
    # values like minutes read).
    TL1_REQUIREMENTS = [
      { stat: :topics_entered, setting: :tl1_requires_topics_entered, key: "topics_entered" },
      { stat: :posts_read_count, setting: :tl1_requires_read_posts, key: "posts_read" },
      {
        stat: ->(stat) { stat.time_read / 60 },
        setting: :tl1_requires_time_spent_mins,
        key: "time_read",
      },
    ].freeze

    TL2_REQUIREMENTS = [
      { stat: :topics_entered, setting: :tl2_requires_topics_entered, key: "topics_entered" },
      { stat: :posts_read_count, setting: :tl2_requires_read_posts, key: "posts_read" },
      {
        stat: ->(stat) { stat.time_read / 60 },
        setting: :tl2_requires_time_spent_mins,
        key: "time_read",
      },
      { stat: :days_visited, setting: :tl2_requires_days_visited, key: "days_visited" },
      { stat: :likes_received, setting: :tl2_requires_likes_received, key: "likes_received" },
      { stat: :likes_given, setting: :tl2_requires_likes_given, key: "likes_given" },
      {
        stat: ->(stat) { stat.calc_topic_reply_count! },
        setting: :tl2_requires_topic_reply_count,
        key: "topic_reply_count",
      },
    ].freeze

    # TL3 requirements map to the TrustLevel3Requirements calculator.
    # `current`/`required` are method names on TrustLevel3Requirements.
    TL3_MINIMUMS = [
      { current: :days_visited, required: :min_days_visited, key: "days_visited_100_days" },
      {
        current: :num_topics_replied_to,
        required: :min_topics_replied_to,
        key: "topics_replied_to_100_days",
      },
      { current: :topics_viewed, required: :min_topics_viewed, key: "topics_viewed_100_days" },
      { current: :posts_read, required: :min_posts_read, key: "posts_read_100_days" },
      { current: :num_likes_given, required: :min_likes_given, key: "likes_given_100_days" },
      {
        current: :num_likes_received,
        required: :min_likes_received,
        key: "likes_received_100_days",
      },
      {
        current: :num_likes_received_users,
        required: :min_likes_received_users,
        key: "likes_received_users_100_days",
      },
      {
        current: :num_likes_received_days,
        required: :min_likes_received_days,
        key: "likes_received_days_100_days",
      },
      {
        current: :topics_viewed_all_time,
        required: :min_topics_viewed_all_time,
        key: "topics_viewed_all_time",
      },
      {
        current: :posts_read_all_time,
        required: :min_posts_read_all_time,
        key: "posts_read_all_time",
      },
    ].freeze

    # TL3 limits are inverted: the current value must stay at or below the max.
    TL3_LIMITS = [
      { current: :num_flagged_posts, required: :max_flagged_posts, key: "max_flagged_posts" },
      {
        current: :num_flagged_by_users,
        required: :max_flagged_by_users,
        key: "max_flagged_by_users",
      },
    ].freeze

    def initialize(user)
      @user = user
      @conditions = []
      @met = []
      @unmet = []
      @evaluation_period = nil
    end

    def as_json(*)
      if max_level_reached?
        check_retention_requirements

        return(
          base_payload.merge(
            max_level_reached: true,
            retention: true,
            message: I18n.t("upgrade_process.max_level_reached", level: current_level),
            **conditions_payload,
          )
        )
      end

      if leader_upgrade_needed?
        check_retention_requirements

        return(
          base_payload.merge(
            next_level: next_level,
            next_level_name: level_name(next_level),
            leader_upgrade_needed: true,
            retention: true,
            message: I18n.t("upgrade_process.leader_upgrade_message"),
            **conditions_payload,
          )
        )
      end

      check_requirements

      base_payload.merge(
        next_level: next_level,
        next_level_name: level_name(next_level),
        **conditions_payload,
      )
    end

    private

    attr_reader :user

    def current_level
      @current_level ||= user.trust_level
    end

    def next_level
      current_level + 1
    end

    def max_level_reached?
      next_level > TrustLevel.valid_range.max
    end

    # Leader (TL4) is granted manually via community vote, so there is no
    # upgrade checklist to show.
    def leader_upgrade_needed?
      current_level == 3
    end

    def trust_level_locked?
      !user.manual_locked_trust_level.nil?
    end

    def level_name(level)
      I18n.t("upgrade_process.names.#{LEVEL_NAMES[level] || "unknown"}")
    end

    def base_payload
      {
        current_level: current_level,
        current_level_name: level_name(current_level),
        next_level: nil,
        next_level_name: nil,
        evaluation_period: nil,
        conditions: [],
        met_conditions: [],
        unmet_conditions: [],
        total_conditions: 0,
        met_count: 0,
        max_level_reached: false,
        leader_upgrade_needed: false,
        retention: false,
        trust_level_locked: trust_level_locked?,
      }
    end

    def conditions_payload
      {
        evaluation_period: @evaluation_period,
        conditions: @conditions,
        met_conditions: @met,
        unmet_conditions: @unmet,
        total_conditions: @met.size + @unmet.size,
        met_count: @met.size,
      }
    end

    def check_requirements
      check_account_status

      case next_level
      when 1
        check_stat_requirements(TL1_REQUIREMENTS)
      when 2
        check_stat_requirements(TL2_REQUIREMENTS)
      when 3
        check_tl3_requirements
      end
    end

    # Regular (TL3) members are demoted once their activity drops, so they keep
    # the dashboard: it is measured against the thresholds core demotes on, not
    # the higher promotion ones. Leaders are never demoted automatically, the
    # same numbers are shown to them as a reference.
    def check_retention_requirements
      check_account_status
      check_tl3_requirements(retention: true)
    end

    # Silenced and suspended are reported as one requirement: they share a label
    # and a time frame, and the key names which of the two is failing.
    def check_account_status
      silenced = user.silenced?
      suspended = user.suspended?

      key =
        if silenced && suspended
          "account_status_silenced_and_suspended"
        elsif silenced
          "account_status_silenced"
        elsif suspended
          "account_status_suspended"
        else
          "account_status_ok"
        end

      record(
        !silenced && !suspended,
        key,
        group: STANDING_GROUP,
        label_key: "account_status",
        scope: "current",
      )
    end

    def check_stat_requirements(definitions)
      stat = user.user_stat

      definitions.each do |definition|
        current =
          (
            if definition[:stat].is_a?(Proc)
              definition[:stat].call(stat)
            else
              stat.public_send(definition[:stat])
            end
          )
        required = SiteSetting.public_send(definition[:setting])
        record(
          current >= required,
          definition[:key],
          group: ACTIVITY_GROUP,
          value: current,
          target: required,
          comparison: "min",
          count: current,
          required: required,
        )
      end
    end

    def check_tl3_requirements(retention: false)
      requirements = TrustLevel3Requirements.new(user)
      @evaluation_period = requirements.time_period

      check_penalties(requirements)

      TL3_MINIMUMS.each do |definition|
        current = requirements.public_send(definition[:current])
        required = requirements.public_send(definition[:required])
        group = definition[:key].end_with?("_all_time") ? ALL_TIME_GROUP : RECENT_GROUP

        # Core allows a windowed stat to fall to 90% of the promotion threshold
        # before demoting; all-time totals and the limits below get no margin.
        if retention && group == RECENT_GROUP
          required = (required * TrustLevel3Requirements::LOW_WATER_MARK).ceil
        end

        record(
          current >= required,
          definition[:key],
          group: group,
          value: current,
          target: required,
          comparison: "min",
          count: current,
          required: required,
          period: requirements.time_period,
        )
      end

      TL3_LIMITS.each do |definition|
        current = requirements.public_send(definition[:current])
        required = requirements.public_send(definition[:required])
        record(
          current <= required,
          definition[:key],
          group: STANDING_GROUP,
          value: current,
          target: required,
          comparison: "max",
          count: current,
          required: required,
        )
      end
    end

    def check_penalties(requirements)
      penalty_counts = requirements.penalty_counts

      if penalty_counts.total == 0
        record(
          true,
          "no_penalties",
          group: STANDING_GROUP,
          label_key: "account_status",
          scope: "forgiveness_period",
        )
        return
      end

      days_remaining = penalty_days_remaining
      variables = { silenced: penalty_counts.silenced, suspended: penalty_counts.suspended }

      if days_remaining&.positive?
        record(
          false,
          "has_penalties_with_time",
          group: STANDING_GROUP,
          label_key: "account_status",
          scope: "forgiveness_period",
          **variables,
          days: days_remaining,
        )
      else
        record(
          false,
          "has_penalties",
          group: STANDING_GROUP,
          label_key: "account_status",
          scope: "forgiveness_period",
          **variables,
        )
      end
    end

    # Days until the most recent silence/suspension (within the forgiveness
    # period) stops counting against the user.
    def penalty_days_remaining
      result =
        DB.query_single(
          <<~SQL,
          SELECT MAX(created_at)
          FROM user_histories
          WHERE target_user_id = :user_id
            AND action IN (:silence_user, :suspend_user)
            AND created_at > :since
        SQL
          user_id: user.id,
          silence_user: UserHistory.actions[:silence_user],
          suspend_user: UserHistory.actions[:suspend_user],
          since: TrustLevel3Requirements::FORGIVENESS_PERIOD.ago,
        ).first

      return if result.blank?

      ((result + TrustLevel3Requirements::FORGIVENESS_PERIOD - Time.zone.now) / 1.day).ceil
    end

    # Records a requirement both as a sentence (backwards compatible
    # met/unmet_conditions arrays) and as structured data for the dashboard.
    def record(
      condition_met,
      key,
      group:,
      value: nil,
      target: nil,
      comparison: nil,
      label_key: nil,
      scope: nil,
      **variables
    )
      text = I18n.t("upgrade_process.#{key}", **variables)

      @conditions << {
        key: key,
        label: I18n.t("upgrade_process.labels.#{label_key || key}", default: text),
        text: text,
        scope: scope && I18n.t("upgrade_process.scopes.#{scope}"),
        group: group,
        comparison: comparison || "boolean",
        value: value,
        target: target,
        met: condition_met,
      }

      (condition_met ? @met : @unmet) << text
    end
  end
end

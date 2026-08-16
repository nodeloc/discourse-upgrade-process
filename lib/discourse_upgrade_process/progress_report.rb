# frozen_string_literal: true

module DiscourseUpgradeProcess
  # Builds a report describing how close a user is to reaching the next trust level.
  #
  # The JSON contract (used by the upgrade-progress user menu tab):
  #
  #   {
  #     next_level: Integer | nil,
  #     next_level_name: String | nil,
  #     met_conditions: Array<String>,
  #     unmet_conditions: Array<String>,
  #     total_conditions: Integer,
  #     met_count: Integer,
  #     max_level_reached: Boolean,
  #     leader_upgrade_needed: Boolean,
  #     message: String (only for the two special cases),
  #   }
  class ProgressReport
    LEVEL_NAMES = %w[newuser basic member regular leader].freeze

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
      {
        current: :topics_viewed,
        required: :min_topics_viewed,
        key: "topics_viewed_100_days",
      },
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
      @met = []
      @unmet = []
    end

    def as_json(*)
      if max_level_reached?
        return base_payload.merge(
                 max_level_reached: true,
                 message: I18n.t("upgrade_process.max_level_reached", level: current_level),
               )
      end

      if leader_upgrade_needed?
        return base_payload.merge(
                 next_level: next_level,
                 next_level_name: level_name(next_level),
                 leader_upgrade_needed: true,
                 message: I18n.t("upgrade_process.leader_upgrade_message"),
               )
      end

      check_requirements

      base_payload.merge(
        next_level: next_level,
        next_level_name: level_name(next_level),
        met_conditions: @met,
        unmet_conditions: @unmet,
        total_conditions: @met.size + @unmet.size,
        met_count: @met.size,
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
    # checklist to show.
    def leader_upgrade_needed?
      current_level == 3
    end

    def level_name(level)
      I18n.t("upgrade_process.names.#{LEVEL_NAMES[level] || 'unknown'}")
    end

    def base_payload
      {
        next_level: nil,
        next_level_name: nil,
        met_conditions: [],
        unmet_conditions: [],
        total_conditions: 0,
        met_count: 0,
        max_level_reached: false,
        leader_upgrade_needed: false,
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

    def check_account_status
      record(!user.silenced?, "not_silenced")
      record(!user.suspended?, "not_suspended")
    end

    def check_stat_requirements(definitions)
      stat = user.user_stat

      definitions.each do |definition|
        current =
          definition[:stat].is_a?(Proc) ? definition[:stat].call(stat) : stat.public_send(definition[:stat])
        required = SiteSetting.public_send(definition[:setting])
        record(current >= required, definition[:key], count: current, required: required)
      end
    end

    def check_tl3_requirements
      requirements = TrustLevel3Requirements.new(user)

      check_penalties(requirements)

      TL3_MINIMUMS.each do |definition|
        current = requirements.public_send(definition[:current])
        required = requirements.public_send(definition[:required])
        record(
          current >= required,
          definition[:key],
          count: current,
          required: required,
          period: requirements.time_period,
        )
      end

      TL3_LIMITS.each do |definition|
        current = requirements.public_send(definition[:current])
        required = requirements.public_send(definition[:required])
        record(current <= required, definition[:key], count: current, required: required)
      end
    end

    def check_penalties(requirements)
      penalty_counts = requirements.penalty_counts

      if penalty_counts.total == 0
        record(true, "no_penalties")
        return
      end

      days_remaining = penalty_days_remaining
      variables = { silenced: penalty_counts.silenced, suspended: penalty_counts.suspended }

      if days_remaining&.positive?
        record(false, "has_penalties_with_time", **variables, days: days_remaining)
      else
        record(false, "has_penalties", **variables)
      end
    end

    # Days until the most recent silence/suspension (within the forgiveness
    # period) stops counting against the user.
    def penalty_days_remaining
      result = DB.query_single(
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

    def record(condition_met, key, **variables)
      text = I18n.t("upgrade_process.#{key}", **variables)
      (condition_met ? @met : @unmet) << text
    end
  end
end

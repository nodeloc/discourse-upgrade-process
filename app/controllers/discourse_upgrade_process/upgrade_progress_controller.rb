# frozen_string_literal: true

module DiscourseUpgradeProcess
  class UpgradeProgressController < ::ApplicationController
    requires_plugin DiscourseUpgradeProcess::PLUGIN_NAME

    skip_before_action :check_xhr
    before_action :ensure_logged_in

    def index
      user = User.find_by_username(params[:username])
      raise Discourse::NotFound unless user
      guardian.ensure_can_see_profile!(user)

      current_level = user.trust_level
      next_level = current_level + 1
      max_level = TrustLevel.valid_range.max

      # Special case for Regular (TL3) users trying to upgrade to Leader (TL4)
      if current_level == 3 && next_level == 4
        render json: {
                 next_level: next_level,
                 next_level_name: I18n.t("upgrade_process.names.leader"),
                 met_conditions: [],
                 unmet_conditions: [],
                 total_conditions: 0,
                 met_count: 0,
                 max_level_reached: false,
                 leader_upgrade_needed: true,
                 message: I18n.t("upgrade_process.leader_upgrade_message"),
               }
        return
      end

      if next_level > max_level
        render json: {
                 next_level: nil,
                 next_level_name: nil,
                 met_conditions: [],
                 unmet_conditions: [],
                 total_conditions: 0,
                 met_count: 0,
                 max_level_reached: true,
                 message: I18n.t("upgrade_process.max_level_reached", level: current_level),
               }
        return
      end

      # 将数字等级转换为字符串标识符
      level_key =
        case next_level
        when 0
          "newuser"
        when 1
          "basic"
        when 2
          "member"
        when 3
          "regular"
        when 4
          "leader"
        else
          "unknown"
        end

      next_level_name = I18n.t("upgrade_process.names.#{level_key}")

      requirements = upgrade_requirements(user, current_level, next_level)
      render json: requirements.merge(next_level_name: next_level_name)
    end

    private

    def get_penalty_time_remaining(user)
      # Query for the most recent penalty record within the past 6 months
      forgiveness_period = 6.months

      sql = <<~SQL
        SELECT MAX(created_at) as most_recent_penalty
        FROM user_histories
        WHERE target_user_id = :user_id
          AND action IN (:silence_user, :suspend_user)
          AND created_at > :since
      SQL

      result = DB.query_single(
        sql,
        user_id: user.id,
        silence_user: UserHistory.actions[:silence_user],
        suspend_user: UserHistory.actions[:suspend_user],
        since: forgiveness_period.ago,
      ).first

      return nil unless result

      # Calculate remaining days until the penalty record expires (6 months from the penalty date)
      penalty_expiry_date = result + forgiveness_period
      remaining_time = penalty_expiry_date - Time.zone.now

      # Return remaining days (rounded up)
      (remaining_time / 1.day).ceil
    end

    def upgrade_requirements(user, current_level, next_level)
      met = []
      unmet = []

      case next_level
      when 1
        stat = user.user_stat
        
        # Check silenced status
        if user.silenced?
          unmet << I18n.t("upgrade_process.not_silenced")
        else
          met << I18n.t("upgrade_process.not_silenced")
        end

        # Check suspended status
        if user.suspended?
          unmet << I18n.t("upgrade_process.not_suspended")
        else
          met << I18n.t("upgrade_process.not_suspended")
        end
        
        if stat.topics_entered >= SiteSetting.tl1_requires_topics_entered
          met << I18n.t(
            "upgrade_process.topics_entered",
            count: stat.topics_entered,
            required: SiteSetting.tl1_requires_topics_entered,
          )
        else
          unmet << I18n.t(
            "upgrade_process.topics_entered",
            count: stat.topics_entered,
            required: SiteSetting.tl1_requires_topics_entered,
          )
        end

        if stat.posts_read_count >= SiteSetting.tl1_requires_read_posts
          met << I18n.t(
            "upgrade_process.posts_read",
            count: stat.posts_read_count,
            required: SiteSetting.tl1_requires_read_posts,
          )
        else
          unmet << I18n.t(
            "upgrade_process.posts_read",
            count: stat.posts_read_count,
            required: SiteSetting.tl1_requires_read_posts,
          )
        end

        if (stat.time_read / 60) >= SiteSetting.tl1_requires_time_spent_mins
          met << I18n.t(
            "upgrade_process.time_read",
            count: (stat.time_read / 60),
            required: SiteSetting.tl1_requires_time_spent_mins,
          )
        else
          unmet << I18n.t(
            "upgrade_process.time_read",
            count: (stat.time_read / 60),
            required: SiteSetting.tl1_requires_time_spent_mins,
          )
        end
      when 2
        stat = user.user_stat
        
        # Check silenced status
        if user.silenced?
          unmet << I18n.t("upgrade_process.not_silenced")
        else
          met << I18n.t("upgrade_process.not_silenced")
        end

        # Check suspended status
        if user.suspended?
          unmet << I18n.t("upgrade_process.not_suspended")
        else
          met << I18n.t("upgrade_process.not_suspended")
        end
        
        if stat.topics_entered >= SiteSetting.tl2_requires_topics_entered
          met << I18n.t(
            "upgrade_process.topics_entered",
            count: stat.topics_entered,
            required: SiteSetting.tl2_requires_topics_entered,
          )
        else
          unmet << I18n.t(
            "upgrade_process.topics_entered",
            count: stat.topics_entered,
            required: SiteSetting.tl2_requires_topics_entered,
          )
        end

        if stat.posts_read_count >= SiteSetting.tl2_requires_read_posts
          met << I18n.t(
            "upgrade_process.posts_read",
            count: stat.posts_read_count,
            required: SiteSetting.tl2_requires_read_posts,
          )
        else
          unmet << I18n.t(
            "upgrade_process.posts_read",
            count: stat.posts_read_count,
            required: SiteSetting.tl2_requires_read_posts,
          )
        end

        if (stat.time_read / 60) >= SiteSetting.tl2_requires_time_spent_mins
          met << I18n.t(
            "upgrade_process.time_read",
            count: (stat.time_read / 60),
            required: SiteSetting.tl2_requires_time_spent_mins,
          )
        else
          unmet << I18n.t(
            "upgrade_process.time_read",
            count: (stat.time_read / 60),
            required: SiteSetting.tl2_requires_time_spent_mins,
          )
        end

        if stat.days_visited >= SiteSetting.tl2_requires_days_visited
          met << I18n.t(
            "upgrade_process.days_visited",
            count: stat.days_visited,
            required: SiteSetting.tl2_requires_days_visited,
          )
        else
          unmet << I18n.t(
            "upgrade_process.days_visited",
            count: stat.days_visited,
            required: SiteSetting.tl2_requires_days_visited,
          )
        end

        if stat.likes_received >= SiteSetting.tl2_requires_likes_received
          met << I18n.t(
            "upgrade_process.likes_received",
            count: stat.likes_received,
            required: SiteSetting.tl2_requires_likes_received,
          )
        else
          unmet << I18n.t(
            "upgrade_process.likes_received",
            count: stat.likes_received,
            required: SiteSetting.tl2_requires_likes_received,
          )
        end

        if stat.likes_given >= SiteSetting.tl2_requires_likes_given
          met << I18n.t(
            "upgrade_process.likes_given",
            count: stat.likes_given,
            required: SiteSetting.tl2_requires_likes_given,
          )
        else
          unmet << I18n.t(
            "upgrade_process.likes_given",
            count: stat.likes_given,
            required: SiteSetting.tl2_requires_likes_given,
          )
        end

        if stat.calc_topic_reply_count! >= SiteSetting.tl2_requires_topic_reply_count
          met << I18n.t(
            "upgrade_process.topic_reply_count",
            count: stat.calc_topic_reply_count!,
            required: SiteSetting.tl2_requires_topic_reply_count,
          )
        else
          unmet << I18n.t(
            "upgrade_process.topic_reply_count",
            count: stat.calc_topic_reply_count!,
            required: SiteSetting.tl2_requires_topic_reply_count,
          )
        end
      when 3
        req = TrustLevel3Requirements.new(user)

        # Check silenced status
        if user.silenced?
          unmet << I18n.t("upgrade_process.not_silenced")
        else
          met << I18n.t("upgrade_process.not_silenced")
        end

        # Check suspended status
        if user.suspended?
          unmet << I18n.t("upgrade_process.not_suspended")
        else
          met << I18n.t("upgrade_process.not_suspended")
        end

        # Check penalty history (no silences/suspensions in the last 6 months)
        penalty_counts = req.penalty_counts
        if penalty_counts.total == 0
          met << I18n.t("upgrade_process.no_penalties")
        else
          time_remaining = get_penalty_time_remaining(user)
          if time_remaining && time_remaining > 0
            unmet << I18n.t(
              "upgrade_process.has_penalties_with_time",
              silenced: penalty_counts.silenced,
              suspended: penalty_counts.suspended,
              days: time_remaining,
            )
          else
            unmet << I18n.t(
              "upgrade_process.has_penalties",
              silenced: penalty_counts.silenced,
              suspended: penalty_counts.suspended,
            )
          end
        end

        # Days visited (in last 100 days)
        if req.days_visited >= req.min_days_visited
          met << I18n.t(
            "upgrade_process.days_visited_100_days",
            count: req.days_visited,
            required: req.min_days_visited,
          )
        else
          unmet << I18n.t(
            "upgrade_process.days_visited_100_days",
            count: req.days_visited,
            required: req.min_days_visited,
          )
        end

        # Topics replied to (in last 100 days)
        if req.num_topics_replied_to >= req.min_topics_replied_to
          met << I18n.t(
            "upgrade_process.topics_replied_to_100_days",
            count: req.num_topics_replied_to,
            required: req.min_topics_replied_to,
          )
        else
          unmet << I18n.t(
            "upgrade_process.topics_replied_to_100_days",
            count: req.num_topics_replied_to,
            required: req.min_topics_replied_to,
          )
        end

        # Topics viewed (in last 100 days)
        if req.topics_viewed >= req.min_topics_viewed
          met << I18n.t(
            "upgrade_process.topics_viewed_100_days",
            count: req.topics_viewed,
            required: req.min_topics_viewed,
          )
        else
          unmet << I18n.t(
            "upgrade_process.topics_viewed_100_days",
            count: req.topics_viewed,
            required: req.min_topics_viewed,
          )
        end

        # Posts read (in last 100 days)
        if req.posts_read >= req.min_posts_read
          met << I18n.t(
            "upgrade_process.posts_read_100_days",
            count: req.posts_read,
            required: req.min_posts_read,
          )
        else
          unmet << I18n.t(
            "upgrade_process.posts_read_100_days",
            count: req.posts_read,
            required: req.min_posts_read,
          )
        end

        # Likes given (in last 100 days)
        if req.num_likes_given >= req.min_likes_given
          met << I18n.t(
            "upgrade_process.likes_given_100_days",
            count: req.num_likes_given,
            required: req.min_likes_given,
          )
        else
          unmet << I18n.t(
            "upgrade_process.likes_given_100_days",
            count: req.num_likes_given,
            required: req.min_likes_given,
          )
        end

        # Likes received (in last 100 days)
        if req.num_likes_received >= req.min_likes_received
          met << I18n.t(
            "upgrade_process.likes_received_100_days",
            count: req.num_likes_received,
            required: req.min_likes_received,
          )
        else
          unmet << I18n.t(
            "upgrade_process.likes_received_100_days",
            count: req.num_likes_received,
            required: req.min_likes_received,
          )
        end

        # Topics viewed all time
        if req.topics_viewed_all_time >= req.min_topics_viewed_all_time
          met << I18n.t(
            "upgrade_process.topics_viewed_all_time",
            count: req.topics_viewed_all_time,
            required: req.min_topics_viewed_all_time,
          )
        else
          unmet << I18n.t(
            "upgrade_process.topics_viewed_all_time",
            count: req.topics_viewed_all_time,
            required: req.min_topics_viewed_all_time,
          )
        end

        # Posts read all time
        if req.posts_read_all_time >= req.min_posts_read_all_time
          met << I18n.t(
            "upgrade_process.posts_read_all_time",
            count: req.posts_read_all_time,
            required: req.min_posts_read_all_time,
          )
        else
          unmet << I18n.t(
            "upgrade_process.posts_read_all_time",
            count: req.posts_read_all_time,
            required: req.min_posts_read_all_time,
          )
        end

        # Flagged posts
        if req.num_flagged_posts <= req.max_flagged_posts
          met << I18n.t(
            "upgrade_process.max_flagged_posts",
            count: req.num_flagged_posts,
            required: req.max_flagged_posts,
          )
        else
          unmet << I18n.t(
            "upgrade_process.max_flagged_posts",
            count: req.num_flagged_posts,
            required: req.max_flagged_posts,
          )
        end

        # Flagged by users
        if req.num_flagged_by_users <= req.max_flagged_by_users
          met << I18n.t(
            "upgrade_process.max_flagged_by_users",
            count: req.num_flagged_by_users,
            required: req.max_flagged_by_users,
          )
        else
          unmet << I18n.t(
            "upgrade_process.max_flagged_by_users",
            count: req.num_flagged_by_users,
            required: req.max_flagged_by_users,
          )
        end

        # Likes received from unique users (in last 100 days)
        if req.num_likes_received_users >= req.min_likes_received_users
          met << I18n.t(
            "upgrade_process.likes_received_users_100_days",
            count: req.num_likes_received_users,
            required: req.min_likes_received_users,
          )
        else
          unmet << I18n.t(
            "upgrade_process.likes_received_users_100_days",
            count: req.num_likes_received_users,
            required: req.min_likes_received_users,
          )
        end

        # Likes received on different days (in last 100 days)
        if req.num_likes_received_days >= req.min_likes_received_days
          met << I18n.t(
            "upgrade_process.likes_received_days_100_days",
            count: req.num_likes_received_days,
            required: req.min_likes_received_days,
          )
        else
          unmet << I18n.t(
            "upgrade_process.likes_received_days_100_days",
            count: req.num_likes_received_days,
            required: req.min_likes_received_days,
          )
        end
      end

      total_conditions = met.size + unmet.size
      {
        next_level: next_level,
        met_conditions: met,
        unmet_conditions: unmet,
        total_conditions: total_conditions,
        met_count: met.size,
      }
    end
  end
end

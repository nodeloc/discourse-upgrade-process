# frozen_string_literal: true

RSpec.describe DiscourseUpgradeProcess::UpgradeProgressController do
  fab!(:user) { Fabricate(:user, trust_level: TrustLevel[0]) }

  describe "#index" do
    context "when logged out" do
      it "returns 403" do
        get "/u/#{user.username}/upgrade-progress.json"
        expect(response.status).to eq(403)
      end
    end

    context "when logged in" do
      before { sign_in(user) }

      it "returns 404 for an unknown username" do
        get "/u/does-not-exist-12345/upgrade-progress.json"
        expect(response.status).to eq(404)
      end

      it "returns progress towards TL1 for a new user" do
        get "/u/#{user.username}/upgrade-progress.json"

        expect(response.status).to eq(200)
        expect(response.parsed_body["next_level"]).to eq(1)
        expect(response.parsed_body["next_level_name"]).to eq(I18n.t("upgrade_process.names.basic"))
        expect(response.parsed_body["max_level_reached"]).to eq(false)
        expect(response.parsed_body["leader_upgrade_needed"]).to eq(false)
        expect(response.parsed_body["total_conditions"]).to eq(
          response.parsed_body["met_count"] + response.parsed_body["unmet_conditions"].size,
        )
        expect(response.parsed_body["met_count"]).to eq(response.parsed_body["met_conditions"].size)
      end

      it "returns structured conditions matching the sentence lists" do
        get "/u/#{user.username}/upgrade-progress.json"

        conditions = response.parsed_body["conditions"]

        expect(response.parsed_body["current_level"]).to eq(0)
        expect(response.parsed_body["current_level_name"]).to eq(
          I18n.t("upgrade_process.names.newuser"),
        )
        expect(conditions.size).to eq(response.parsed_body["total_conditions"])
        expect(conditions.select { |c| c["met"] }.map { |c| c["text"] }).to eq(
          response.parsed_body["met_conditions"],
        )
        expect(conditions.reject { |c| c["met"] }.map { |c| c["text"] }).to eq(
          response.parsed_body["unmet_conditions"],
        )

        status_condition = conditions.find { |c| c["key"] == "account_status_ok" }
        expect(status_condition).to include(
          "group" => "standing",
          "comparison" => "boolean",
          "value" => nil,
          "target" => nil,
          "label" => I18n.t("upgrade_process.labels.account_status"),
          "scope" => I18n.t("upgrade_process.scopes.current"),
        )

        metric = conditions.find { |c| c["key"] == "topics_entered" }
        expect(metric).to include(
          "group" => "activity",
          "comparison" => "min",
          "value" => 0,
          "target" => SiteSetting.tl1_requires_topics_entered,
          "label" => I18n.t("upgrade_process.labels.topics_entered"),
        )
      end

      it "reflects met TL1 requirements" do
        user.user_stat.update!(topics_entered: SiteSetting.tl1_requires_topics_entered)

        get "/u/#{user.username}/upgrade-progress.json"

        expect(response.status).to eq(200)
        expect(response.parsed_body["met_conditions"].join).to include(
          I18n.t(
            "upgrade_process.topics_entered",
            count: SiteSetting.tl1_requires_topics_entered,
            required: SiteSetting.tl1_requires_topics_entered,
          ),
        )
      end

      it "lists silenced status as unmet for a silenced user" do
        user.update!(silenced_till: 10.years.from_now)

        get "/u/#{user.username}/upgrade-progress.json"

        expect(response.status).to eq(200)
        expect(response.parsed_body["unmet_conditions"]).to include(
          I18n.t("upgrade_process.account_status_silenced"),
        )
        expect(response.parsed_body["conditions"].map { |c| c["key"] }).to include(
          "account_status_silenced",
        )
      end

      it "reports silenced and suspended as a single requirement" do
        # A suspended user is signed out, so the report is read by an admin
        sign_in(Fabricate(:admin))
        user.update!(
          silenced_till: 10.years.from_now,
          suspended_till: 10.years.from_now,
          suspended_at: Time.zone.now,
        )

        get "/u/#{user.username}/upgrade-progress.json"

        expect(response.status).to eq(200)

        standing = response.parsed_body["conditions"].select { |c| c["group"] == "standing" }
        expect(standing.size).to eq(1)
        expect(standing.first["key"]).to eq("account_status_silenced_and_suspended")
        expect(standing.first["met"]).to eq(false)
      end

      it "returns progress towards TL3 for a TL2 user" do
        user.update!(trust_level: 2)

        get "/u/#{user.username}/upgrade-progress.json"

        expect(response.status).to eq(200)
        expect(response.parsed_body["next_level"]).to eq(3)
        expect(response.parsed_body["next_level_name"]).to eq(
          I18n.t("upgrade_process.names.regular"),
        )
        expect(response.parsed_body["total_conditions"]).to be > 0
        expect(response.parsed_body["evaluation_period"]).to eq(SiteSetting.tl3_time_period)

        conditions = response.parsed_body["conditions"]
        expect(conditions.map { |c| c["group"] }.uniq).to contain_exactly(
          "standing",
          "recent",
          "all_time",
        )
        expect(conditions.find { |c| c["key"] == "max_flagged_posts" }).to include(
          "group" => "standing",
          "comparison" => "max",
        )
        expect(conditions.find { |c| c["key"] == "posts_read_all_time" }).to include(
          "group" => "all_time",
          "comparison" => "min",
        )
      end

      it "returns the leader upgrade message for a TL3 user" do
        user.update!(trust_level: 3)

        get "/u/#{user.username}/upgrade-progress.json"

        expect(response.status).to eq(200)
        expect(response.parsed_body["leader_upgrade_needed"]).to eq(true)
        expect(response.parsed_body["next_level"]).to eq(4)
        expect(response.parsed_body["message"]).to eq(
          I18n.t("upgrade_process.leader_upgrade_message"),
        )
      end

      it "keeps reporting the TL3 requirements for a TL3 user" do
        SiteSetting.tl3_requires_days_visited = 50
        user.update!(trust_level: 3)

        get "/u/#{user.username}/upgrade-progress.json"

        expect(response.status).to eq(200)
        expect(response.parsed_body["retention"]).to eq(true)
        expect(response.parsed_body["trust_level_locked"]).to eq(false)
        expect(response.parsed_body["evaluation_period"]).to eq(SiteSetting.tl3_time_period)
        expect(response.parsed_body["total_conditions"]).to be > 0

        conditions = response.parsed_body["conditions"]
        expect(conditions.map { |c| c["group"] }.uniq).to contain_exactly(
          "standing",
          "recent",
          "all_time",
        )

        # Demotion only kicks in below 90% of the promotion threshold
        expect(conditions.find { |c| c["key"] == "days_visited_100_days" }["target"]).to eq(45)
      end

      it "reports a locked trust level" do
        user.update!(trust_level: 3, manual_locked_trust_level: 3)

        get "/u/#{user.username}/upgrade-progress.json"

        expect(response.status).to eq(200)
        expect(response.parsed_body["trust_level_locked"]).to eq(true)
      end

      it "returns max_level_reached for a TL4 user" do
        user.update!(trust_level: 4)

        get "/u/#{user.username}/upgrade-progress.json"

        expect(response.status).to eq(200)
        expect(response.parsed_body["max_level_reached"]).to eq(true)
        expect(response.parsed_body["message"]).to be_present
      end

      it "still reports activity for a TL4 user" do
        user.update!(trust_level: 4)

        get "/u/#{user.username}/upgrade-progress.json"

        expect(response.status).to eq(200)
        expect(response.parsed_body["retention"]).to eq(true)
        expect(response.parsed_body["next_level"]).to be_nil
        expect(response.parsed_body["evaluation_period"]).to eq(SiteSetting.tl3_time_period)
        expect(response.parsed_body["total_conditions"]).to be > 0
      end
    end

    context "when the plugin is disabled" do
      before do
        SiteSetting.upgrade_process_enabled = false
        sign_in(user)
      end

      it "returns 404" do
        get "/u/#{user.username}/upgrade-progress.json"
        expect(response.status).to eq(404)
      end
    end
  end
end

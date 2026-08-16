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
        expect(response.parsed_body["next_level_name"]).to eq(
          I18n.t("upgrade_process.names.basic"),
        )
        expect(response.parsed_body["max_level_reached"]).to eq(false)
        expect(response.parsed_body["leader_upgrade_needed"]).to eq(false)
        expect(response.parsed_body["total_conditions"]).to eq(
          response.parsed_body["met_count"] + response.parsed_body["unmet_conditions"].size,
        )
        expect(response.parsed_body["met_count"]).to eq(
          response.parsed_body["met_conditions"].size,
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
          I18n.t("upgrade_process.not_silenced"),
        )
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

      it "returns max_level_reached for a TL4 user" do
        user.update!(trust_level: 4)

        get "/u/#{user.username}/upgrade-progress.json"

        expect(response.status).to eq(200)
        expect(response.parsed_body["max_level_reached"]).to eq(true)
        expect(response.parsed_body["message"]).to be_present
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

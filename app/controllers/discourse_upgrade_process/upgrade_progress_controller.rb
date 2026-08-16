# frozen_string_literal: true

module DiscourseUpgradeProcess
  class UpgradeProgressController < ::ApplicationController
    requires_plugin DiscourseUpgradeProcess::PLUGIN_NAME

    before_action :ensure_logged_in

    def index
      user = User.find_by_username(params[:username])
      raise Discourse::NotFound unless user
      raise Discourse::NotFound unless guardian.can_see_profile?(user)

      render json: ProgressReport.new(user).as_json
    end
  end
end

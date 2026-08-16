# frozen_string_literal: true

Discourse::Application.routes.append do
  get "/u/:username/upgrade-progress" => "discourse_upgrade_process/upgrade_progress#index",
      :constraints => {
        username: RouteFormat.username,
      },
      :defaults => {
        format: :json,
      }
end

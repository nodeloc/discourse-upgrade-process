# name: discourse-upgrade-process
# about: 在用户个人界面增加一个页面，显示用户距离下一个信任等级的升级进度
# version: 1.0.0
# authors: James
# url: https://github.com/nodeloc/discourse-upgrade-process

enabled_site_setting :upgrade_process_enabled

register_asset "stylesheets/upgrade-process.scss"

after_initialize do
  module ::DiscourseUpgradeProcess
    PLUGIN_NAME = "discourse_upgrade_process".freeze

    class Engine < ::Rails::Engine
      engine_name PLUGIN_NAME
      isolate_namespace DiscourseUpgradeProcess
    end
  end

  # Load controllers, models, etc.
  Dir[File.expand_path("../app/**/*.rb", __FILE__)].each { |file| load file }

  # Add our plugin route in the Discourse::Application routes
  Discourse::Application.routes.append do
    get "/u/:username/upgrade-progress" => "discourse_upgrade_process/upgrade_progress#index",
        :constraints => {
          username: RouteFormat.username,
        },
        :defaults => {
          format: :json,
        }
  end
end

# frozen_string_literal: true

module ::DiscourseUpgradeProcess
  class Engine < ::Rails::Engine
    engine_name PLUGIN_NAME
    isolate_namespace DiscourseUpgradeProcess
    config.autoload_paths << File.join(config.root, "lib")
  end
end

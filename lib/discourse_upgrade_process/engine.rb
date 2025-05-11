# frozen_string_literal: true

module ::DiscourseUpgradeProcess
  class Engine < ::Rails::Engine
    engine_name DiscourseUpgradeProcess::PLUGIN_NAME
    isolate_namespace DiscourseUpgradeProcess
  end
end

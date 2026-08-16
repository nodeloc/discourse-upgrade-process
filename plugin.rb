# frozen_string_literal: true

# name: discourse-upgrade-process
# about: Adds a user menu tab that shows progress towards the next trust level
# version: 2.0.0
# authors: James
# url: https://github.com/nodeloc/discourse-upgrade-process

enabled_site_setting :upgrade_process_enabled

register_asset "stylesheets/upgrade-process.scss"
register_svg_icon "award"

module ::DiscourseUpgradeProcess
  PLUGIN_NAME = "discourse-upgrade-process"
end

require_relative "lib/discourse_upgrade_process/engine"

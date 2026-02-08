# Discourse Upgrade Process Plugin

A Discourse plugin that displays user progress towards the next trust level in a dedicated user menu tab.

## Overview

The Discourse Upgrade Process plugin provides users with transparent visibility into their trust level advancement requirements. Instead of guessing what they need to do to level up, users can see exactly which conditions they've met and which ones remain, along with a visual progress indicator.

## Features

### User Menu Integration
- **Dedicated tab**: Adds an "Upgrade Progress" tab to the user menu (accessible via the avatar menu)
- **Visual progress bar**: Shows percentage completion towards the next trust level
- **Real-time tracking**: Displays current progress against all requirements

### Comprehensive Requirements Tracking

The plugin tracks all standard Discourse trust level requirements:

#### Trust Level 1 (Basic User)
- Account status (not silenced or suspended)
- Topics entered
- Posts read
- Time spent reading (in minutes)

#### Trust Level 2 (Member)
- Account status (not silenced or suspended)
- Topics entered
- Posts read
- Time spent reading
- Days visited
- Likes received
- Likes given
- Topics replied to

#### Trust Level 3 (Regular)
- Account status (not silenced or suspended)
- **Penalty history**: No silences or suspensions in the last 6 months (with countdown timer)
- **Recent activity** (last 100 days):
  - Days visited
  - Topics replied to
  - Topics viewed
  - Posts read
  - Likes given
  - Likes received
  - Likes from unique users
  - Days received likes
- **All time statistics**:
  - Topics viewed (cumulative)
  - Posts read (cumulative)
  - Maximum flagged posts (must stay below limit)
  - Maximum users who flagged you (must stay below limit)

#### Trust Level 4 (Leader)
- Special message explaining that Leader status requires community vote
- Requires approval from 2/3 of current Leaders
- Manual promotion only

### Smart Status Messaging
- **Max level reached**: Congratulatory message for users at the highest trust level
- **Leader upgrade path**: Custom explanation for TL3 users about the voting process
- **Penalty tracking**: Shows remaining days until penalty records expire (6-month forgiveness period)
- **All conditions met**: Special message when user is ready for automatic promotion

### Localization
- English (`en`)
- Simplified Chinese (`zh_CN`)

## Installation

### Standard Installation

1. Add the plugin to your `app.yml` file:

```yaml
hooks:
  after_code:
    - exec:
        cd: $home/plugins
        cmd:
          - git clone https://github.com/nodeloc/discourse-upgrade-process.git
```

2. Rebuild your container:

```bash
cd /var/discourse
./launcher rebuild app
```

### Development Installation

```bash
cd plugins
git clone https://github.com/nodeloc/discourse-upgrade-process.git
```

## Configuration

After installation, configure the plugin in Admin → Settings → Plugins → discourse-upgrade-process:

| Setting | Default | Description |
|---------|---------|-------------|
| `upgrade_process_enabled` | `true` | Enable/disable the upgrade progress tab in the user menu |

## Usage

### For Users

1. **Access upgrade progress**:
   - Click your avatar in the top right
   - Select the "Upgrade Progress" tab (arrow-up icon)

2. **Review your progress**:
   - View the progress bar showing overall completion percentage
   - Check "Unmet Conditions" to see what you still need to accomplish
   - Review "Met Conditions" to see what you've already achieved

3. **Track specific requirements**:
   - Each condition shows current value vs. required value (e.g., "Topics entered: 15/20")
   - For penalty-related conditions, see countdown timers until records expire
   - Understand time-based requirements (last 100 days vs. all time)

### For Administrators

The plugin respects all standard Discourse trust level settings configured in:
- **Admin → Settings → Trust**

Key settings that affect the plugin:
- `tl1_requires_topics_entered`
- `tl1_requires_read_posts`
- `tl1_requires_time_spent_mins`
- `tl2_requires_topics_entered`
- `tl2_requires_read_posts`
- `tl2_requires_time_spent_mins`
- `tl2_requires_days_visited`
- `tl2_requires_likes_received`
- `tl2_requires_likes_given`
- `tl2_requires_topic_reply_count`
- All TL3 requirements (configured via Discourse core settings)

The plugin automatically reads these settings and displays them to users.

## API Endpoint

### Get Upgrade Progress

```
GET /u/:username/upgrade-progress.json
```

**Authorization**: Requires user to be logged in and have permission to view the profile

**Response Structure**:

```json
{
  "next_level": 2,
  "next_level_name": "Member",
  "met_conditions": [
    "Topics entered: 25/20",
    "Posts read: 150/100"
  ],
  "unmet_conditions": [
    "Days visited: 10/15",
    "Likes received: 5/10"
  ],
  "total_conditions": 9,
  "met_count": 5,
  "max_level_reached": false,
  "leader_upgrade_needed": false
}
```

**Special Cases**:

1. Max level reached (TL4):
```json
{
  "max_level_reached": true,
  "message": "Congratulations! You have reached the maximum trust level (4)."
}
```

2. Leader upgrade needed (TL3 → TL4):
```json
{
  "next_level": 4,
  "next_level_name": "Leader",
  "leader_upgrade_needed": true,
  "message": "You have reached the Regular trust level! To become a Leader, you need to actively participate in community discussions and demonstrate leadership qualities. Leader status requires approval from 2/3 of current Leaders through a community vote."
}
```

## Technical Details

### Architecture

The plugin consists of:

1. **Backend Controller** (`UpgradeProgressController`)
   - Fetches user statistics and trust level requirements
   - Compares current progress against required thresholds
   - Calculates penalty expiration times
   - Returns structured JSON data

2. **Frontend Component** (`upgrade-progress-panel`)
   - Glimmer component with tracked state
   - Loads progress data via AJAX
   - Calculates progress percentage
   - Renders progress bar and condition lists

3. **User Menu Integration** (`upgrade-progress` initializer)
   - Registers custom tab in the user menu
   - Uses Discourse's `registerUserMenuTab` API
   - Displays arrow-up icon

### Trust Level Requirements Detection

The plugin uses Discourse's built-in classes:
- **TL1 & TL2**: Reads `user.user_stat` and compares against `SiteSetting` values
- **TL3**: Uses `TrustLevel3Requirements` class for complex 100-day calculations
- **TL4**: Special handling (manual promotion only)

### Penalty Tracking

For Trust Level 3, the plugin checks:
- User history for `silence_user` and `suspend_user` actions
- Only counts penalties from the last 6 months
- Calculates remaining days until penalty records expire
- Displays countdown timer to users

### Progress Calculation

```javascript
progressPercentage = (met_conditions.length / total_conditions) * 100
```

## Customization

### Adding Custom Requirements

To extend the plugin with custom trust level requirements:

1. **Modify the controller** (`upgrade_progress_controller.rb`):
   - Add your custom checks in the `upgrade_requirements` method
   - Use the `met` and `unmet` arrays to categorize conditions

2. **Add translations** (`config/locales/`):
   - Add client translations in `client.en.yml`
   - Add server translations in `server.en.yml`
   - Include placeholders for dynamic values (`:count`, `:required`, etc.)

### Styling

The plugin includes SCSS styles in `assets/stylesheets/upgrade-process.scss`. You can override these in your theme:

```scss
.upgrade-progress-panel {
  // Custom styles
}

.upgrade-progress-bar {
  // Progress bar customization
}
```

## Localization

The plugin supports multiple languages with translations for:
- Trust level names (New User, Basic User, Member, Regular, Leader)
- All requirement descriptions
- Status messages
- Special cases (max level, leader upgrade)

To add a new language:

1. Create `config/locales/client.{locale}.yml`
2. Create `config/locales/server.{locale}.yml`
3. Follow the structure of existing locale files

## Troubleshooting

### Tab Not Appearing

1. Check that `upgrade_process_enabled` is set to `true`
2. Ensure user is logged in
3. Clear browser cache and reload
4. Check browser console for JavaScript errors

### Incorrect Requirements Shown

1. Verify trust level settings in Admin → Settings → Trust
2. Check that Discourse core is up to date
3. Ensure site settings match expected values

### Progress Not Updating

1. User statistics update on a schedule (not real-time)
2. Some TL3 requirements are calculated daily
3. Refresh the tab to fetch latest data

## Development

### Running Tests

```bash
bundle exec rspec plugins/discourse-upgrade-process/spec
```

### Code Structure

```
discourse-upgrade-process/
├── app/
│   └── controllers/
│       └── discourse_upgrade_process/
│           └── upgrade_progress_controller.rb    # Backend API
├── assets/
│   ├── javascripts/
│   │   └── discourse/
│   │       ├── components/
│   │       │   ├── upgrade-progress-panel.js     # Component logic
│   │       │   └── upgrade-progress-panel.hbs    # Component template
│   │       └── initializers/
│   │           └── upgrade-progress.js           # User menu integration
│   └── stylesheets/
│       └── upgrade-process.scss                  # Styles
├── config/
│   ├── locales/                                  # Translations
│   ├── routes.rb                                 # Route definitions
│   └── settings.yml                              # Plugin settings
├── lib/
│   └── discourse_upgrade_process/
│       └── engine.rb                             # Rails engine
└── plugin.rb                                     # Plugin initialization
```

### Debugging

Enable verbose logging in the browser console:

```javascript
// In browser console
localStorage.setItem('discourse_debug_ajax', true);
```

Then check the `/u/:username/upgrade-progress.json` response.

## Compatibility

- **Discourse Version**: Requires Discourse 2.9+ (uses modern user menu API)
- **API Version**: Uses plugin API 0.11.1+
- **Browser Support**: Modern browsers with ES6+ support

## Credits

- **Author**: James
- **Repository**: https://github.com/nodeloc/discourse-upgrade-process
- **Version**: 1.0.0

## License

This plugin follows the same license as Discourse.

## Contributing

Contributions are welcome! Please:
1. Fork the repository
2. Create a feature branch
3. Make your changes with tests
4. Submit a pull request

## Support

For issues, feature requests, or questions:
- Open an issue on [GitHub](https://github.com/nodeloc/discourse-upgrade-process/issues)
- Discuss on [NodeLoc](https://www.nodeloc.com)

## Related Resources

- [Discourse Trust Levels Guide](https://blog.discourse.org/2018/06/understanding-discourse-trust-levels/)
- [Trust Level 3 Requirements](https://meta.discourse.org/t/what-does-it-take-to-become-user-trust-level-3-regular/37078)
- [Discourse Plugin Development](https://meta.discourse.org/c/dev/plugin/31)

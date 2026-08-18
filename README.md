# Discourse Upgrade Process Plugin

A Discourse plugin that displays user progress towards the next trust level in a dedicated user menu tab.

## Overview

The Discourse Upgrade Process plugin gives users transparent visibility into their trust level advancement requirements. Instead of guessing what they need to do to level up, users can see exactly which conditions they've met and which ones remain, along with a visual progress indicator.

## Features

### User Menu Integration
- **Dedicated tab**: Adds an "Upgrade Progress" tab to the user menu (accessible via the avatar menu)
- **Dashboard layout**: A radial gauge for the overall completion, the current → next trust level path, and met/remaining counters
- **Per-requirement charts**: Every numeric requirement is a card with its current value, target, progress bar and remaining amount; pass/fail requirements render as rounded rows with the requirement and its time frame
- **Grouped sections**: Account standing, activity, recent activity (evaluation window) and all-time activity, with unmet requirements listed first
- **Accessible**: `progressbar` semantics for the gauge and every card, status conveyed by icon and text as well as color
- **Real-time tracking**: Refresh button to reload the report, with a clear error state if it fails to load

### Comprehensive Requirements Tracking

The plugin tracks all standard Discourse trust level requirements:

#### Trust Level 1 (Basic User)
- Account status (silenced or suspended, reported as one requirement)
- Topics entered
- Posts read
- Time spent reading (in minutes)

#### Trust Level 2 (Member)
- Account status (silenced or suspended, reported as one requirement)
- Topics entered
- Posts read
- Time spent reading
- Days visited
- Likes received
- Likes given
- Topics replied to

#### Trust Level 3 (Regular)
- Account status (silenced or suspended, reported as one requirement)
- **Penalty history**: No silences or suspensions in the last 6 months (with countdown timer)
- **Recent activity** (within the `tl3_time_period` evaluation window):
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
  - Flagged posts (must stay below the limit)
  - Users who flagged you (must stay below the limit)

#### Trust Level 4 (Leader)
- Special message explaining that Leader status requires community vote
- Requires approval from 2/3 of current Leaders
- Manual promotion only

#### Keeping Trust Level 3 (Regular and Leader)
Regulars and Leaders have no upgrade checklist, but they keep the dashboard: it switches to the requirements for **keeping** the level, so a Regular can see at a glance whether their recent activity is about to cost them the level.

- Measured against the thresholds Discourse actually demotes on: a windowed statistic may fall to 90% of the promotion threshold before it counts as lost, while all-time totals, flag limits and penalties get no margin
- Warns when one or more requirements have dropped below those thresholds
- Users whose trust level is locked are told they cannot be demoted automatically
- Leaders are never demoted automatically, so the same numbers are shown to them as a reference

### Smart Status Messaging
- **Max level reached**: Congratulatory message for users at the highest trust level, above their current activity
- **Leader upgrade path**: Custom explanation for TL3 users about the voting process, above their retention dashboard
- **Penalty tracking**: Shows remaining days until penalty records expire (6-month forgiveness period)
- **All conditions met**: Special message when the user is ready for automatic promotion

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
   - The gauge shows overall completion, next to the current → next trust level path
   - The counters show how many requirements are met and how many are left

3. **Track specific requirements**:
   - Each requirement card shows the current value, the goal (or limit), a progress bar and how much is left
   - Account status and penalty history render as rounded rows naming the requirement and the time frame it covers; hovering shows the full wording, including countdown timers until penalty records expire
   - Sections separate the evaluation window ("last N days") from all-time totals

### For Administrators

The plugin respects all standard Discourse trust level settings configured in **Admin → Settings → Trust**, including:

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
- All TL3 requirements (`tl3_requires_*` and `tl3_time_period`)

The plugin automatically reads these settings and displays them to users.

## API Endpoint

### Get Upgrade Progress

```
GET /u/:username/upgrade-progress.json
```

**Authorization**: Requires the user to be logged in and have permission to view the profile. Returns `404` when the plugin is disabled.

**Response Structure**:

```json
{
  "current_level": 1,
  "current_level_name": "Basic User",
  "next_level": 2,
  "next_level_name": "Member",
  "evaluation_period": null,
  "conditions": [
    {
      "key": "account_status_ok",
      "label": "Not silenced or suspended",
      "text": "Not currently silenced or suspended",
      "scope": "Currently",
      "group": "standing",
      "comparison": "boolean",
      "value": null,
      "target": null,
      "met": true
    },
    {
      "key": "days_visited",
      "label": "Days visited",
      "text": "Days visited: 10/15",
      "scope": null,
      "group": "activity",
      "comparison": "min",
      "value": 10,
      "target": 15,
      "met": false
    }
  ],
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
  "leader_upgrade_needed": false,
  "retention": false,
  "trust_level_locked": false
}
```

`conditions` drives the dashboard:

| Field | Meaning |
|-------|---------|
| `label` | Short label for the card (the section heading carries the time frame) |
| `text` | Full sentence, identical to the entry in `met_conditions` / `unmet_conditions` |
| `scope` | Short time frame shown under the label ("Currently", "In the last 6 months"), `null` when the group heading already covers it |
| `group` | `standing`, `activity`, `recent` or `all_time` |
| `comparison` | `min` (reach the target), `max` (stay at or below it) or `boolean` (pass/fail) |
| `value` / `target` | Numbers behind the progress bar, `null` for `boolean` requirements |

`evaluation_period` is the TL3 evaluation window in days (`tl3_time_period`), `null` for other levels.

`retention` is `true` when `conditions` describe the requirements for keeping the current trust level instead of reaching the next one (TL3 and TL4). `trust_level_locked` is `true` when the trust level was set manually, which rules out an automatic demotion.

**Special Cases**:

1. Max level reached (TL4) — the congratulatory message ships with the TL3 statistics as a reference:
```json
{
  "next_level": null,
  "next_level_name": null,
  "evaluation_period": 100,
  "conditions": ["..."],
  "max_level_reached": true,
  "leader_upgrade_needed": false,
  "retention": true,
  "message": "Congratulations! You have reached the maximum trust level (4)."
}
```

2. Leader upgrade needed (TL3 → TL4) — the vote explanation ships with the requirements for keeping TL3:
```json
{
  "next_level": 4,
  "next_level_name": "Leader",
  "evaluation_period": 100,
  "conditions": ["..."],
  "max_level_reached": false,
  "leader_upgrade_needed": true,
  "retention": true,
  "message": "You have reached the Regular trust level! ..."
}
```

## Technical Details

### Architecture

1. **Controller** (`UpgradeProgressController`)
   - Authenticates the request and checks profile visibility
   - Delegates all calculation to the report object

2. **Report object** (`DiscourseUpgradeProcess::ProgressReport`)
   - Data-driven requirement definitions per trust level
   - TL1/TL2: compares `UserStat` columns against `SiteSetting` thresholds
   - TL3: delegates to Discourse core's `TrustLevel3Requirements` calculator
   - TL3/TL4 members: same calculator, with the recent-activity thresholds lowered to core's demotion water mark (`LOW_WATER_MARK`)
   - Renders localized condition strings server-side and structured `conditions` for the dashboard

3. **Frontend** (`upgrade-progress-panel` Glimmer component)
   - Loads progress data via AJAX
   - Groups `conditions` into sections and renders the gauge, status chips and requirement cards
   - Registered as a user menu tab via `api.registerUserMenuTab`

### Code Structure

```
discourse-upgrade-process/
├── app/
│   └── controllers/
│       └── discourse_upgrade_process/
│           └── upgrade_progress_controller.rb    # Thin HTTP layer
├── assets/
│   ├── javascripts/
│   │   └── discourse/
│   │       ├── components/
│   │       │   └── upgrade-progress-panel.gjs    # Panel component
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
│       ├── engine.rb                             # Rails engine
│       └── progress_report.rb                    # Requirement calculations
├── spec/
│   └── requests/
│       └── upgrade_progress_controller_spec.rb   # Request specs
└── plugin.rb                                     # Plugin initialization
```

## Development

### Running Tests

```bash
bin/rspec plugins/discourse-upgrade-process/spec
```

### Linting

```bash
bin/lint plugins/discourse-upgrade-process
```

### Debugging

Check the `/u/:username/upgrade-progress.json` response directly in the browser or via curl while logged in.

## Compatibility

- **Discourse Version**: Requires a recent Discourse (uses the modern user menu API)
- **Browser Support**: Modern browsers

## Credits

- **Author**: James
- **Repository**: https://github.com/nodeloc/discourse-upgrade-process
- **Version**: 2.0.0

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

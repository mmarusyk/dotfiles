#!/usr/bin/env bash
# dots update: bootstrap → update → verify. Upgrades only each app's own
# packages and never runs configure or a full system upgrade.

dots_cmd_update() {
  dots_phase_bootstrap update || return 0
  dots_phase update || return 0
  dots_phase_verify update
}

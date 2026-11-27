#!/usr/bin/env bash
# dots install: bootstrap → install → configure → verify

dots_cmd_install() {
  dots_phase_bootstrap install || return 0
  dots_phase install || return 0
  dots_phase configure || return 0
  dots_phase_verify install
}

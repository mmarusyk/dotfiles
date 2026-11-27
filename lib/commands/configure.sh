#!/usr/bin/env bash
# dots configure: configure → verify

dots_cmd_configure() {
  dots_phase configure || return 0
  dots_phase_verify configure
}

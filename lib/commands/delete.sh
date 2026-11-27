#!/usr/bin/env bash
# dots delete: delete → verify, in reverse dependency order.

dots_cmd_delete() {
  dots_phase delete || return 0
  dots_phase_verify delete
}

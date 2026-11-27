#!/usr/bin/env bash
# Erlang and Elixir (latest), managed by mise. Erlang first: Elixir runs on it.
# shellcheck disable=SC2034  # app data, read by the engine
DEPENDS=(mise)
MISE="erlang@latest elixir@latest"

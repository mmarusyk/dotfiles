# Tests

```bash
tests/unit.sh            # bats unit tests under bash 3.2 and 5.2
tests/unit.sh 3.2        # one bash version
tests/idempotency.sh     # install twice, status, delete twice in ubuntu:24.04
bin/dots install -n -v   # preview on this machine
```

Both test scripts need docker or podman (set `CONTAINER_ENGINE` to choose).

- **Unit tests** (`tests/unit/*.bats`) cover the `.env` parser, the command resolver and `dots_next`, config overrides, the linker cases, dependency sorting and cycles, CLI exit codes, the update and delete reports, and the app contract. `tests/unit.sh` hides your `.env` from them. Each test gets its own `DOTS_ROOT`, `HOME` and state folder.
- **Idempotency test** runs in a fresh `ubuntu:24.04` container as a non-root user with sudo and a test `.env`. It covers every app, `herdr` included, except the snap ones (`vscode`, `ghostty`, `obsidian`), because snapd needs systemd and containers don't run it; check those with `dots status` on a real machine. The second `install --yes` and the second `delete --yes` must both show 0 changed and 0 failed, and `status` must exit 0.
- **ShellCheck** at `--severity=warning`:

  ```bash
  shellcheck --severity=warning -x install.sh bin/dots tests/*.sh \
    $(find lib apps profiles -name '*.sh') tests/unit/*.bats tests/unit/*.bash
  ```

CI runs all three on every push and pull request. macOS is tested by hand.

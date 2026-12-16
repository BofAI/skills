# Machine Interface Contract

Use this reference when parsing results, handling errors, polling transactions, paginating, or
providing secrets non-interactively. It summarizes the stable `wallet-cli.result.v1` contract in
wallet-cli 5.0.0. Plugin commands use the same contract; what each plugin adds is in its reference
under [plugins/](plugins/).

## Calling convention

```bash
wallet-cli <command> -o json [--network <id>] [--timeout <ms>] [--account <id|label>]
```

JSON mode writes exactly one terminal result object to stdout. Diagnostics go to stderr. A
long-running command can also write progress lines to stderr, in JSON mode as
`{"type":"activity","message":"…"}` (and `{"type":"awaiting_device",…}` for a Ledger prompt). They
are informational; never parse them for the outcome.

`--timeout` is one deadline for the whole command: node, service, and device calls, approvals,
Ledger confirmation, and waiting for confirmation (built-in 180000, which `config timeoutMs` can
change; `0` disables it). Time spent at an interactive TTY prompt does not count; reading a
`*-stdin` source does. No transaction or payment is submitted with less than 2000 ms left; that
step fails with `timeout`, and approvals sent before it stay on chain. `--wait-timeout` and the
`waitTimeoutMs` config key no longer exist. Use at most one bare `--wait` or `--no-wait`; giving
either a value or both flags fails with `invalid_option`.

## Network ids

Use canonical CAIP-2 ids for TRON chain operations:

| Network | Canonical id | Permanent input alias |
|---|---|---|
| Mainnet | `tron:728126428` | `tron:mainnet` |
| Nile | `tron:3448148188` | `tron:nile` |
| Shasta | `tron:2494104990` | `tron:shasta` |

Aliases are accepted only when selecting a network. `chain.network`, `networks` results, and
configuration keys report canonical ids, so never compare those fields with an alias.

## Startup wallet-data upgrades

Operational commands check the persisted wallet schema before executing the requested command.
`--help`, `--version`, `--json-schema`, and bare `wallet-cli` never read wallet data and skip this
check. When an upgrade runs, stdout still contains one valid result envelope, but its canonical command is
`migration` and `data.originalCommandExecuted` is `false`. The triggering command was not run.

- A successful upgrade reports `data.upgraded: true`. Inspect and report it, then reapply the
  authorization and confirmation rules before invoking the original command once. Obtain a new
  mainnet or high-risk confirmation if migration occurred after the earlier confirmation.
- An interactive cancellation reports exit `0`, `data.upgraded: false`, and
  `data.cancelled: true`. Stop without retrying.
- A password-bearing migration without an approved password channel returns exit `2` with
  `error.code: "migration_required"`. Return control to the user or use an already approved
  `--password-stdin` source.
- Do not interpret the migration envelope using the triggering command's leaf schema.
- Discovery output is not an operational result envelope: root/group `--json-schema` returns a
  command catalog and leaf `--json-schema` returns its input schema. Do not require
  `wallet-cli.result.v1` when parsing discovery output.

## Exit codes

| Exit | Meaning | First response |
|---|---|---|
| `0` | The CLI completed the requested command | Inspect `success`, then command-specific state |
| `1` | Runtime, network, wallet, signing, or chain execution failure | Branch on `error.code`; reconcile ambiguous broadcasts |
| `2` | Malformed or invalid invocation | Correct flags/values using `--json-schema`; do not retry unchanged |

The exit-code class is the hard contract. Error-code values are extensible, so tolerate unknown
codes within the same exit class.

## Result envelope

Success:

```json
{
  "schema": "wallet-cli.result.v1",
  "success": true,
  "command": "account.balance",
  "data": {},
  "meta": { "durationMs": 42, "warnings": [] },
  "chain": { "family": "tron", "network": "tron:3448148188", "chainId": "3448148188" }
}
```

Failure:

```json
{
  "schema": "wallet-cli.result.v1",
  "success": false,
  "command": "tx.info",
  "error": { "code": "rpc_error", "message": "human-readable only" },
  "meta": { "durationMs": 42, "warnings": [] },
  "chain": { "family": "tron", "network": "tron:3448148188", "chainId": "3448148188" }
}
```

- Require `schema == "wallet-cli.result.v1"`; stop on a different schema.
- `command` is the canonical operation id, not necessarily the literal words entered. It is empty
  (`""`) when the call failed before a command was resolved, as with `unknown_command`.
- `data` exists on success; `error` exists on failure.
- `chain` is present when a network was selected. Its presence does not mean that a node was
  contacted.
- `meta.plugin` is `{name, version}` of the plugin that served the command, on success and on
  failure. Core commands never carry it. Use it to tell which plugin version answered.
- `error.code` is machine-readable. `error.message` is unstable and must not be parsed.
- `bigint` values and on-chain amounts are decimal strings. Keep those fields as strings or
  arbitrary-precision integers; never use floating point for them.
- Other counters and configuration values follow the command-specific documentation and schema and
  may be JSON numbers. For example, `chain params.data.value` is a number in wallet-cli 5.0.0; do
  not coerce a field based only on it coming from the chain.
- Ordered listings echo their ordering in `meta.query` as `{orderBy, sort}`; listings without an
  ordering flag omit it. No core command orders its listing; plugin listings may.
- A plugin's own payload fields, warnings, and error codes are in its reference.
- In `account history`, `status: "unknown"` is not success. A TRC10 row carries `assetId` and
  `rawAmount`; an empty `amount` means the human amount is unavailable, not zero.

## Warnings

`meta.warnings` is always an array whose elements may be either strings or objects:

```json
["plain notice", {"code":"owner_lockout_partial","message":"human-readable notice"}]
```

Normalize both forms for display. Branch only on object `code`, never warning message text. A
warning does not change `success`; high-risk warning codes can require stopping even on exit `0`.

For `permission update`, stop on `owner_lockout` and require explicit review of
`owner_lockout_partial` or `active_can_update_permission` before proceeding.

## Error decisions

- Exit `2`, including `usage_error`, `missing_option`, `invalid_option`, and `invalid_value`: inspect
  the leaf `--json-schema`, fix the request, then retry.
- `error.details.outcome: "unknown"` (on `timeout`, `rpc_error`, `invalid_node_response`, or a
  plugin's payment or service write): the request may have acted, whatever the code's retry class
  says. Never rebuild or re-sign it. Reconcile first:
  - a chain broadcast: look up `error.details.txId` with `tx status`, or rebroadcast the same
    signed transaction with `tx broadcast`;
  - `tx multisig`: list the account's TronLink collection with `tx multisig` on the same network,
    even when a `txId` is present;
  - a plugin command without a `txId`: use the evidence that plugin's reference names (a GasFree
    `traceId` or `nonce`, an x402 `candidateTxHash`, a B.AI order, `sunpump token-search`).
- `timeout` without `outcome`: no transaction was sent except the approvals in
  `error.details.approvalTxIds`, and a pending one may still confirm; check them first.
  Increase the timeout only if still within the task deadline.
- `rpc_error`: verify network, endpoint, address, funds, resources, and permission. Do not retry
  blindly.
- `provider_rate_limited`: a node or service answered HTTP 429 (`error.details.httpStatus: 429`).
  Wait for `error.details.retryAfterSeconds` when present (TRON and EVM nodes never report it),
  then retry a read once. If invocations ran in parallel, rerun them one at a time. A TRON
  broadcast refused with HTTP 429 carries `error.details.txId` and no `outcome`: the node did not
  accept it, and a new attempt is a new transaction under the confirmation rules.
- `unknown_command`: the first word can be the group of a plugin that is not installed, or of one
  whose installation record cannot be read. Run `plugin list` and follow the first-use check under
  Plugins in SKILL.md.
- `plugin_load_failed` or `plugin_incompatible` on a plugin command: that plugin cannot run. Run
  `plugin list`, report its `state` and `reason`, and stop. Every other command still works.
- `auth_required` or `auth_failed`: use the approved secret channel or return control to the user;
  never request the password in chat.
- `insufficient_balance`, `insufficient_token_balance`, or `insufficient_stake`: stop and report
  the shortfall.
- `internal_error`: stop and report; do not loop.
- If `error.details.matches` exists, present the structured candidates and ask the user to select
  rather than parsing `error.message`.

Codes that need a specific action:

| Code | Exit | Action |
|---|---|---|
| `chain_id_mismatch` | 1 | The transaction or typed data names another chain than `--network`. Stop and report; never switch the network on your own |
| `signed_payload_mismatch` | 1 | A signature, including any Ledger signature, does not match the account or payload; it was not used. Stop and report; do not retry |
| `unsupported_network_capability` | 2 | The selected network does not offer the command. Read the command's `support` in `--json-schema` for a network that does; never switch a write to mainnet without asking |
| `ledger_setting_required` / `device_not_found` / `device_unavailable` / `device_disconnected` | 1 | Return device setup to the user; do not retry on your own |
| `tx_expired` | 1 | The transaction expired before, during, or after signing, or the node rejected it as expired. For a core chain transaction that was not accepted, rebuild, re-sign, and confirm again. For a plugin payment the outcome can be unknown; follow the plugin's reference before any new attempt |
| `dry_run_violation` | 1 | A plugin command tried to sign or submit under `--dry-run` or `--build-only`, and the CLI barred it. Stop and report |

Plugin management codes:

| Code | Exit | Action |
|---|---|---|
| `plugin_conflict` | 2 | `plugin install`: a plugin of that name is already installed, or one of its groups is taken. `plugin update`: a group of the new version is taken, the package now holds another plugin, or the plugin changed during the update. Run `plugin list` and report; do not uninstall on your own |
| `plugin_not_installed` | 2 | `plugin update` / `plugin uninstall`: no plugin by that name. Use the name `plugin list` shows |
| `plugin_invalid` | 1 | The package is not a valid plugin. Nothing was installed. Check the package name against the table in SKILL.md; report |
| `plugin_incompatible` | 1 | The plugin SDK version of this wallet-cli is outside the range the plugin declares. Report the message, which names the side to update when one is sure to help; do not change either side on your own |
| `plugin_integrity` | 1 | The download does not match the registry's SHA-512 integrity value. Nothing was installed. Stop and report; do not retry on your own |
| `plugin_load_failed` | 1 | An installed plugin could not be loaded. Its commands fail with this code. Report the `reason` from `plugin list` |

`plugin install` and `plugin update` can also fail with `not_found` (the registry has no such
package or version), `provider_error`, `provider_rate_limited`, `timeout`, or `io_error`. An
`io_error` whose message says the plugin is installed happened after the install took effect, so
run `plugin list` before any retry. A plugin's own error codes are in its reference; treat a code
you do not know as its exit class says.

## Pagination

Commands that accept `--limit` and `--offset` report:

```json
{"offset":0,"limit":50,"total":null}
```

under `meta.pagination`. `total: null` means the endpoint exposes no total. Page until a short page
is returned; do not treat null as zero and do not fetch unbounded pages without need.

Plugin listings report their window the same way and can add `hasMore` (boolean) and `nextCursor`
(string, passed back with `--cursor`). Each plugin reference gives its own paging limits.

## Transaction state

Broadcasting commands wait for confirmation by default and report the outcome in `data.stage`:
`confirmed`, `failed`, or `submitted`. A mined revert returns exit `0`, `success: true`, and
`stage: "failed"`. `submitted` is pending, not completed: the wait ended first (the time limit ran
out, or polling hit an error that cannot be retried unchanged; a warning says which), or
`--no-wait` was passed:

```json
{"kind":"send","stage":"submitted","txId":"..."}
```

After a `submitted` stage, poll `tx status` using a finite deadline:

| `data.state` | Terminal | Action |
|---|---|---|
| `confirmed` | yes | Report completion with txid/block |
| `failed` | yes | Report the on-chain failure; do not retry automatically |
| `pending` | no | Continue within the deadline |
| `not_found` | no | Continue within the deadline; verify network before concluding |

Ids that the chain assigns (a proposal id, a TRC10 asset id, an exchange id, an ERC-8004 Agent id)
exist only in a confirmed receipt. Read them from the confirmed result or a later query; never
repeat the write to obtain one.

### Plugin commands

Each core command is one transaction with one exit code. A plugin command can differ, and its
reference says how:

- It can send approval transactions before its main one. Their ids are in `data.approvalTxIds`,
  or in `error.details.approvalTxIds` after a failure. Approvals are not rolled back.
- It can settle outside the chain. Then `--wait` and `--no-wait` fail with `invalid_option`.
- Its result can carry an id that `tx status` does not accept, such as a GasFree `traceId`.
- Under `--dry-run` or `--build-only`, a plugin command neither signs nor submits.

## Duplicate prevention

- One authorized request produces at most one transaction unless the user explicitly authorizes a
  batch or the command itself sends approvals first (see Plugin commands).
- Persist or retain the `txId`/`traceId` immediately after submission.
- After timeout, lost output, `pending`, or `not_found`, reconcile within a bounded period before
  considering another broadcast.
- Stop on first batch failure by default and report the per-item states.

## Secret channels

Secrets are never valid in argv or environment variables.

- Use CLI-supported flags such as `--password-stdin`, `--tx-stdin`, `--message-stdin`, or
  `--api-key-stdin` (service credentials for `config`) only with an approved, non-logging stdin
  source.
- Only one `*-stdin` option may consume stdin in a single process.
- `--password-stdin` with stdin a terminal fails at once with `invalid_option` (exit 2) and reads
  nothing. Connect it to a pipe from the approved secret source.
- A plugin credential (`gasfreeApiKey`, `gasfreeApiSecret`, `baiApiKey`) is read, written, and
  listed by `config` only while a plugin that declares it is installed, or while `config.yaml`
  already holds it. Any other unknown key fails with `invalid_value` (exit 2).
- Mnemonic/private-key import and `change-password` require a hidden interactive TTY; return those
  steps to the user.
- Never capture secret-producing output such as `address generate --print-secret` in model context.

## Fee estimates

A dry run's `fee` is what the chain's simulation predicts and is a lower bound; never derive
`--fee-limit` from it. Some plugin commands also report `feeCovers`, which states how much of the
operation the figure covers; see the plugin's reference. When reporting a fee, say what it covers.

## Plugins

- `--json-schema` lists an installed plugin's commands under `commands[]` and its error codes
  under `errorCodes`. A plugin that is not installed contributes nothing.
- A plugin command returns the same envelope and exit codes as a core command, and `--timeout`,
  `--dry-run`, and the unknown-outcome rules apply to it as written here.
- A plugin that is `incompatible` or `broken` affects only its own groups. They fail with
  `plugin_incompatible` or `plugin_load_failed` while the plugin's installation record can be
  read. If the record cannot be read, `plugin list` shows the plugin as `broken`, its group words
  fail with `unknown_command`, and its commands are absent from `--json-schema`.
- `plugin list -o json` returns one entry per plugin in `data[]`:
  `{name, version, sdkVersion, groups, state, reason?, source, integrity, installedAt}`.

## Version boundary

This contract is pinned to wallet-cli `5.0.0`. If the installed version differs, stop and obtain
approval before changing it. Do not silently apply this reference to another version. Each plugin
reference states the plugin version it was verified against.

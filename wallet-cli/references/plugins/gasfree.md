# GasFree Plugin

Read this reference before any `gasfree` command. GasFree (open.gasfree.io) puts a signed TRC20
transfer on chain for the user and charges its fee in the transferred token, so the account needs
no TRX.

- Verified against plugin version `1.0.0` with wallet-cli `5.0.0`. If `plugin list -o json` shows
  another major version, warn the user and take flags from
  `wallet-cli gasfree <command> --json-schema -o json`.
- Credentials: `gasfreeApiKey`, `gasfreeApiSecret`

## Networks and credentials

TRON only; every command fails with `family_mismatch` on an EVM network. Read each command's
`support` from `wallet-cli --json-schema -o json`. With the built-in configuration the commands run
on mainnet and Nile, and Shasta fails with `unsupported_network_capability` (exit 2). `--network`
selects the GasFree service environment, so pass it explicitly for every command.

Every command needs the GasFree API key and secret. The user sets each one with
`config gasfreeApiKey --api-key-stdin` and `config gasfreeApiSecret --api-key-stdin`; never ask for
the values in chat and never read them. Without them, a command fails with
`gasfree_credentials_missing` (exit 2).

## Commands

| Goal | Command | Kind |
|---|---|---|
| GasFree address, activation status, nonce, balances, and fees | `gasfree info` | read |
| Gas-free token transfer | `gasfree transfer --to <address\|contact> --amount <n> [--token <symbol>]` | write |
| Track a transfer | `gasfree trace <traceId>` | read |

- Each account has its own derived GasFree address. Tokens are received at and paid from that
  address, not the account's ordinary address. `gasfree info` shows it.
- `--amount` is in token units. `--token` defaults to `USDT` and must be a token the provider
  supports (`gasfree info`).
- Fees are charged in the token, on top of the amount: a service fee for each transfer, and a
  one-time activation fee on the first transfer from a GasFree address that is not activated.
- There is no `--sign-only` or `--build-only`. `--dry-run` reports the fee breakdown and the
  balance check; it needs no password, signs nothing, and submits nothing.
- The permission-group and expiration flags of TRON transaction commands do not apply.
- When the account has TRX or energy, `tx send` is usually cheaper. Say so if the user has not
  asked for GasFree specifically.

## Results and tracking

- Amounts and fees are base-unit strings with `decimals`: `amount`, `serviceFee`, `activateFee`,
  `authorizedMaxFee`, `totalDeducted`.
- `gasfree transfer` returns a `traceId`, not a `txId`. A `traceId` means that the provider
  accepted the transfer; it is not yet on chain.
- By default the command follows the provider's states (`WAITING` → `INPROGRESS` → `CONFIRMING` →
  `SUCCEED` / `FAILED`) within `--timeout` and reports `data.stage`: `confirmed` (`state:
  "SUCCEED"`, with `txId` when the provider supplies it), `failed` (`state: "FAILED"`, with
  `failureReason`), or `submitted`.
- A provider-side failure still exits `0` with `success: true`. Branch on `data.stage` and
  `data.state`, never on the exit code.
- After `--no-wait` or a `submitted` stage, follow the transfer with `gasfree trace <traceId>` on
  the same network until `SUCCEED` or `FAILED`, with a finite deadline. Never pass a trace id to
  `tx status`.
- Report the `traceId`, and the `txId` once the provider supplies one. Describe `submitted` as
  pending, never as completed.

## Errors

| Code | Exit | Action |
|---|---|---|
| `gasfree_credentials_missing` | 2 | Return to the user to set the credentials with `config <key> --api-key-stdin` |
| `unsupported_token` | 2 | The provider does not support that token. Show the supported tokens from `gasfree info` |
| `gasfree_auth_failed` | 1 | The service rejected the credentials (HTTP 401/403). Report; the user checks the key, the secret, and the network |
| `gasfree_rejected` | 1 | The service refused the transfer. Report; do not retry unchanged |
| `gasfree_integrity` | 1 | A receipt or polled record does not match the signed authorization. Stop. If `error.details.traceId` is present, the outcome is unknown: check it with `gasfree trace` before any new transfer |
| `insufficient_token_balance` | 1 | The GasFree address holds less than amount plus fees. Stop and report the shortfall |
| `provider_rate_limited` | 1 | HTTP 429 from GasFree. Back off for `error.details.retryAfterSeconds` when present |

### Unknown outcome

A `timeout` or `provider_error` after the transfer was submitted carries
`paymentStatus: "unknown"`, `outcome: "unknown"`, and `retryPayment: false`, with `nonce` and the
other transfer fields in `error.details`, and no `traceId`. The transfer may have been accepted.
Never transfer again before you reconcile:

- with a known `traceId`: `gasfree trace <traceId>`;
- without one: compare the `nonce` that `gasfree info` reports with `error.details.nonce`. The CLI
  does not look the transfer up itself.

Show the result of the reconciliation to the user, with both nonce values when that is the
evidence, before any new transfer. A new transfer needs a new confirmation.

## Safety

- Read-only, run within scope: `gasfree info`, `gasfree trace`.
- Write: `gasfree transfer`. It follows the confirmation matrix in [safety.md](../safety.md): on
  Nile, a clear request authorizes the exact transfer; on mainnet, run `--dry-run`, preview, and
  obtain explicit confirmation immediately before execution.
- In the preview, show the network, the owner account, the GasFree address that pays (`from`), the
  recipient, the token and its contract address, the amount, the service fee, the activation fee,
  the authorized maximum fee, and the total deducted. Say that the fees are not locked: the
  command takes no fee limit, and the real transfer reads the provider's fees again and authorizes
  whatever they are then.
- A watch-only account cannot submit (`watch_only_no_signer`).

# SunPump Plugin

Read this reference before any `sunpump` command. SunPump is a token launchpad on TRON: a new token
trades against a bonding-curve contract until it launches to SunSwap.

- Verified against plugin version `1.0.0` with wallet-cli `5.0.0`. If `plugin list -o json` shows
  another major version, warn the user and take flags from
  `wallet-cli sunpump <command> --json-schema -o json`.
- Credentials: none

## Networks

TRON only; every command fails with `family_mismatch` on an EVM network.

Availability depends on each network's configuration. Read the command's `support` from
`wallet-cli --json-schema -o json`; a network marked `unsupported` fails with
`unsupported_network_capability` (exit 2). With the built-in configuration, every command runs on
mainnet only: Nile and Shasta are unsupported.

When the user names no network for a read-only query (`token-list`, `token-info`, `token-search`),
run it on `tron:728126428` and say so. Never extend that to a write.

## Commands

Take the commands, positionals, and flags from `wallet-cli sunpump --json-schema -o json`.

- `buy` and `sell` trade on the bonding curve. A closed curve fails with
  `launchpad_trading_closed`; a launched token trades through `sunswap swap` instead, which needs
  the `sunswap` plugin.
- `--trx` is whole TRX and is the total: the platform fee comes out of it. `--amount` is whole
  tokens. `--slippage` is a decimal fraction (default `0.05`, which is 5%). `--min-out` is base
  units of the token on a buy and SUN on a sell. `--slippage` and `--min-out` exclude each other,
  and `--quote` refuses both.
- SunPump charges a 1% platform fee with a 0.01 TRX minimum, reported separately from the network
  fee. On a small trade the minimum is far more than 1%; the quote and the dry run warn and report
  `platformFeePercent`. Surface that warning.
- `--quote` needs no account. `--dry-run` and `--build-only` need an account but no password.
- A buy is one transaction and approves nothing. The first sale of a token approves the launchpad
  for an unlimited amount, once per token; the spender is an upgradeable proxy.
- `launch` signs nothing and takes no account or password, and SunPump chooses the new token's
  owner. Read the launch rules below before any launch.

## Results

- Token amounts are base-unit strings carried with their scale (`tokensIn` / `tokenDecimals`).
  Scale with the sibling decimals, never an assumed one.
- `token-list` and `token-search` report `meta.pagination` with `total: null`; a page shorter than
  `--limit` is the end.
- A confirmed `buy` reports `tokensOut` and a confirmed `sell` reports `trxOut`, read from the
  transaction's own receipt, with `amountsEstimated: false`. If the receipt cannot be read, the
  pre-trade estimate stays, `amountsEstimated` is `true`, a warning says why, and the trade remains
  successful.
- A first `sell` sends its approval before the sale. The approval id is in `data.approvalTxIds`
  beside the main `txId`, or in `error.details.approvalTxIds` after a failure. The approval always
  waits for confirmation, also with `--no-wait`, and shares the `--timeout` deadline with the sale.
  It is not rolled back; check it before any retry. With `--build-only`, the approval comes first
  in the output when one is needed.
- A dry run's `fee` is a lower bound. `feeCovers` is `"approvals"` while the sale's approval is
  still pending, because the sale cannot be simulated yet, and `"all"` otherwise. When reporting a
  fee, say what it covers.

## Errors

| Code | Exit | Action |
|---|---|---|
| `launchpad_trading_closed` | 1 | The curve is awaiting launch or has launched (`sunpump token-info`). If launched, move to `sunswap swap` with a new preview |
| `launchpad_token_not_found` | 1 | Report; the address or network is wrong |
| `launch_outcome_unknown` | 1 | Never retry. Run `sunpump token-search <symbol>` to find out whether the token exists |
| `slippage_exceeded` | 1 | Never retry with a wider tolerance on your own; that is a new trade and needs a new confirmation |
| `provider_rate_limited` | 1 | The SunPump API returned HTTP 429. Back off for `error.details.retryAfterSeconds` when present |
| `provider_error` on `launch` | 1 | The service refused the launch, for example a name or symbol it will not take. Report its message |
| `invalid_value` | 2 | Also raised when a `sunswap` or `sunpump` network block in `config.yaml` is invalid. Report the message; do not edit the file |

## Safety

The confirmation matrix in [safety.md](../safety.md) applies unchanged. With the built-in
configuration every write here is mainnet-only, so it means preview and confirm.

- Read-only, run within scope: `token-list`, `token-info`, `token-search`, and every `--quote`.
- Writes: `buy`, `sell`, `launch`.
- On mainnet, run `--dry-run` and confirm from its result. A `--quote` carries no floor and no
  approvals, so it is not a preview.
- Identify the token by its contract address in the preview; the symbol is a label.
- Keep the CLI default slippage (5%) unless the user sets a tolerance or a minimum to receive. On
  the real `buy` or `sell`, pass the dry run's floor as `--min-out` (`tokensOutMinimum` for a buy,
  `trxOutMinimum` for a sell) and leave out `--slippage`, which would compute a new floor from a
  new quote. A lower floor needs a new confirmation.
- Follow the CLI's choice of approval amount. The unlimited grant of a first `sell` is by design;
  do not block or work around it. In the preview, show the approval the dry run reports
  (`approvals[]` spender and amount, including `"unlimited"`). One confirmation covers the command
  and the approvals its dry run listed.

### `sunpump launch`

A launch creates a permanent, public token. Treat it as high-risk.

1. Run `sunpump launch ... --dry-run -o json`.
2. Confirm explicitly, stating that SunPump chooses the token's owner — not the user's account — and
   that a launch cannot be undone.
3. Execute once. On `launch_outcome_unknown`, never retry: run `sunpump token-search <symbol>` to
   find out whether the token exists, then report. A second launch is a second permanent token.
4. A launch is created by the SunPump service, not by a local transaction: there is no `txId`,
   `stage`, `confirmed`, fee, `--wait`, or `--no-wait`, and `data.token.owner` is the creator the
   service chose, not the local account. Check `createTxHash` with `tx info`; do not treat
   `tx status` as the launch outcome. An `rpc_error` from `tx info` is inconclusive (the hash may
   not be on chain yet, or the node request failed); it does not mean the launch failed. Wait and
   check again, and never launch again because of it.

### Ledger

`sunpump buy` and `sell` need **Custom contracts** and **Sign by Hash** enabled in the Ledger TRON
app. On `ledger_setting_required`, ask the user to enable the named setting; do not retry on your
own.

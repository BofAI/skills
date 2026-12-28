# SunSwap Plugin

Read this reference before any `sunswap` command. SunSwap is a decentralized exchange on TRON.

- Verified against plugin version `1.0.0` with wallet-cli `5.0.0`. If `plugin list -o json` shows
  another major version, warn the user and take flags from
  `wallet-cli sunswap <command> --json-schema -o json`.
- Credentials: none

## Networks

TRON only; every command fails with `family_mismatch` on an EVM network.

Availability depends on each network's configuration, not on the build. Read the command's
`support` from `wallet-cli --json-schema -o json`; a network marked `unsupported` fails with
`unsupported_network_capability` (exit 2). With the built-in configuration:

- the six market queries and `swap` run on mainnet only;
- the liquidity commands and `position-info` run on mainnet and Nile;
- no command runs on Shasta.

When the user names no network for a market query (`pool-list`, `pool-search`, `position-list`,
`token-list`, `token-search`, `price`), run it on `tron:728126428` and say so. Never extend that to
a write or to `position-info`.

## Commands

Take the commands, positionals, and flags from `wallet-cli sunswap --json-schema -o json`.

- `--dry-run` and `--build-only` need no password and work for a watch-only account.
- `--build-only` fails with `invalid_option` when the call must carry a new Permit2 signature:
  always for a router swap that spends a token, and for a V4 `add-liquidity` whose standing
  Permit2 grants do not cover the amounts. Use `--dry-run` for those.
- Take a V4 pool's `--tick-spacing` and `--hooks` from `sunswap pool-list --protocol V4`.
- `position-info` on a network without a price source reports no USD fields and warns
  `sunswap_prices_unavailable`.

## Swap

- `swap` chooses its market from chain state: TRX against a SunPump token that has not launched
  trades on that token's bonding curve; everything else goes through the SunSwap router. The
  `sunpump` plugin is not needed for that. The result names the market in `market`.
- `<amountIn>` is whole tokens. `--slippage` is a decimal fraction (default `0.005`, which is
  0.5%). `--min-out` is in base units of the token received. Give one or the other, never both,
  and neither with `--quote`.
- When the route already quotes less than `--min-out`, the command stops with `slippage_exceeded`
  before anything is approved, signed, or sent. With `--min-out`, the result has
  `amountOutMinimum` and no `slippage`.
- A swap that spends TRX is one transaction and needs no approval and no Permit2 grant.
- A router swap that spends a token sends an exact TRC20 approval to Permit2 first, unless an
  allowance already covers the trade, and signs a Permit2 grant for exactly this trade that
  expires in one hour. A curve swap that sells a SunPump token approves the launchpad for an
  unlimited amount.

## Liquidity

- `--amount0`, `--amount1`, `--min0`, and `--min1` are whole tokens. `--slippage` is a decimal
  fraction from `0.0001` to `0.5`.
- V2: each side's minimum defaults to 95% of the computed amount. `--slippage` is refused.
- V3 `add-liquidity`: each side has a floor, the sized deposit lowered by `--slippage` (default
  `0.05`, which is 5%). `--min0` / `--min1` set one side's floor exactly, and `--slippage` then
  applies only to the other side.
- V3 and V4 `remove-liquidity`: each side has a floor, the estimated principal before fees lowered
  by `--slippage` (default `0.05`). `--min0` / `--min1` set one side's floor exactly. On V4,
  `--slippage` no longer lowers an explicit `--min0` / `--min1`.
- `--min0 0` or `--min1 0` accepts any amount on that side, and the dry run warns. Use it only
  when the user asks for it, and surface the warning in the preview.
- On V3 and V4, a `--min0` / `--min1` above the estimate fails with `slippage_exceeded` before any
  approval or signature. V2 has no such check, so a minimum the pool no longer meets fails later.
- V4 `add-liquidity`: `--min0` / `--min1` are refused. The bound is a ceiling: `--slippage` raises
  what the deposit may cost, and without it the ceiling is exactly the computed amounts. On a
  native pair the account must hold the ceiling.
- `remove-liquidity --liquidity` is LP tokens in whole tokens on V2, and the position's internal
  liquidity (not a token amount, not scaled) on V3 and V4.
- A V3 or V4 withdrawal also pays out every fee the position has accrued. Use `collect-fees` to
  take the fees without the principal. `collect-fees` refuses V2 and a position owed nothing.
- A new position's id exists only in the confirmed receipt.

### TRX and WTRX on V3

V2 and V4 take and return native TRX. V3 pools hold WTRX (wrapped TRX, a TRC20 token exchanged 1:1
with TRX), and wallet-cli neither wraps nor unwraps it for you:

- `add-liquidity --protocol V3` reads `TRX` as WTRX and spends the account's WTRX. With too little,
  it fails with `insufficient_token_balance`; it never converts TRX.
- `remove-liquidity` and `collect-fees` on V3 pay out WTRX, not TRX. Say so when reporting the
  result, because the account's TRX balance does not rise.
- wallet-cli has no wrap or unwrap command. Before proposing a wrap, mention that V2 and V4 accept
  TRX directly. If the user still wants V3, wrapping is `contract send --contract <WTRX address>
  --method "deposit()" --value <TRX>`. Unwrapping is `--method "withdraw(uint256)"` with the
  base-unit amount in `--params`. Take the WTRX address from CLI output, such as the pool's tokens
  in `sunswap pool-search WTRX`, never from memory. Each is its own write, with its own dry run,
  preview, and confirmation.
- `sunswap pool-list --token TRX` matches only native-TRX pools. When the user asks about TRX
  pools, query `WTRX` as well, or the V3 pools are missing.

## Results

- Token amounts are base-unit strings carried with their `decimals`
  (`{address, symbol, decimals, amount}`, `lpAmount` / `lpDecimals`). Scale with the sibling
  `decimals`, never an assumed one. A V3 or V4 position's `liquidity`, `liquidityAfter`, and
  `liquidityExpected` have no decimals; do not scale them.
- JSON identifies tokens by address only. Text output may show symbols that JSON omits.
- A confirmed trade reports amounts read from its own receipt with `amountsEstimated: false`. If
  the receipt cannot be read, the pre-trade estimate stays, `amountsEstimated` is `true`, a warning
  says why, and the trade remains successful. A router swap's `priceImpactPercent` and trading fee
  are always quoted figures (`priceImpactEstimated: true`).
- Warnings worth branching on are `{code, message}` objects whose code starts with `sunswap_`.

### Pagination

`pool-list`, `pool-search`, `position-list`, `token-list`, and `token-search` report
`meta.pagination`, which may add `hasMore`. SunSwap serves only the first 1000 rows of any
ordering. `--offset` must be a multiple of `--limit`, and a window past row 1000 fails locally with
`invalid_value` (exit 2) before any request. `sunswap pool-list --min-tvl` can come back short with
`hasMore: true` and a `sunswap_scan_truncated` warning.

### Commands that send several transactions

The liquidity commands and a `swap` that spends a token send approvals before the main
transaction. Their ids are in `data.approvalTxIds`, in the order sent, beside the main `txId`.
Approvals always wait for confirmation, also with `--no-wait`, which applies only to the main
transaction. Approvals and the main transaction share the `--timeout` deadline; an approval that
does not confirm in time stops the command with `timeout`. If a later step fails, the original
error code is kept and `error.details.approvalTxIds` lists the approvals already submitted. They
are not rolled back; check each before any retry. Track every approval id alongside the main
`txId`.

With `--build-only`, such a command returns `data.transactions[]` instead of a single transaction
whenever an approval is still needed: each entry has `purpose` `"approval"` or `"main"`, in the
order they must be sent. Sign and broadcast each one only after the one before it confirms; the
main call reverts if it lands before its approval. These transactions expire one hour after they
are built, and the main call of `add-liquidity` / `remove-liquidity` is also bounded by
`--deadline` (default 30 minutes from the build). With no approval needed, the output is the
ordinary single unsigned transaction.

### Fee estimates

`--fee-limit` defaults to a constant and is never derived from an estimate. `feeCovers` states what
a dry run's `fee` covers:

| `feeCovers` | `fee` covers |
|---|---|
| `"all"` | the whole operation |
| `"approvals"` | the approval transactions only; the main call cannot be simulated yet |
| `"none"` | nothing; `fee` is a `{feeModel, note}` object and `feeUnavailableReason` says why |

When reporting a fee, say what it covers.

## Errors

| Code | Exit | Action |
|---|---|---|
| `slippage_exceeded` | 1 | A floor was not met, or a minimum is above the estimate. Never retry with a wider tolerance on your own; that is a new trade and needs a new confirmation |
| `no_matching_route` | 1 | The same request may succeed later; a retry still needs fresh authorization |
| `permit_mismatch` / `router_call_mismatch` | 1 | A CLI safety check refused to sign or send. Stop and report; do not retry |
| `pool_not_found` / `pool_already_exists` / `position_not_found` | 1 | Report; the user adjusts the pair, pool key, or position id |
| `launchpad_trading_closed` | 1 | `swap` met a SunPump bonding curve that is closed. Report it; do not retry on your own |
| `provider_rate_limited` | 1 | The SunSwap market or route service returned HTTP 429. Back off for `error.details.retryAfterSeconds` when present |
| `ambiguous_token_symbol` / `unsupported_token` | 2 | See Tokens below |
| `invalid_value` | 2 | Also raised when a `sunswap` or `sunpump` network block in `config.yaml` is invalid. Report the message; do not edit the file |

## Safety

The confirmation matrix in [safety.md](../safety.md) applies unchanged. With the built-in
configuration, `swap` is mainnet-only, so it means preview and confirm; only the Nile liquidity
commands fall under testnet authorization.

- Read-only, run within scope: the six market queries, `position-info`, and `swap --quote`.
- Writes: `swap`, `add-liquidity`, `remove-liquidity`, `collect-fees`.
- On mainnet, run `--dry-run` and confirm from its result. A `--quote` carries no floor and no
  approvals, so it is not a preview.

### Tokens

- In the preview, identify each token by contract address (`tokenIn.address`, `token0.address`);
  the symbol is a label, and impersonation tokens share real symbols.
- On `ambiguous_token_symbol`, let the user choose by contract address. Never pick one. The error
  carries no `error.details`: its message lists every candidate address, so show that message to
  the user as written instead of parsing it into a choice yourself.
- Call out any side resolved from the user's own token book (`fromTokenBook`).
- `sunswap price` returning `"0"` means the token is not indexed, not that it is worthless.

### Slippage and floors

- Keep the CLI defaults (`swap` 0.5%, liquidity 5%) unless the user sets a tolerance or a minimum.
- On the real `swap`, pass the dry run's `amountOutMinimum` as `--min-out` and leave out
  `--slippage`, which would compute a new floor from a new quote. A lower floor needs a new
  confirmation.
- On the real `remove-liquidity` (V2, V3, and V4) and `add-liquidity` (V2 and V3), pass the dry
  run's floors as `--min0` and `--min1` and leave out `--slippage`: the command reads the pool
  again, and a floor you do not pass is computed anew and can be lower. Convert each side's
  `amountMinimum` from base units to a whole-token decimal string with that side's `decimals`,
  without rounding. Leave out a side whose `amountMinimum` is `"0"`. If the real run cannot meet a
  floor, run a new dry run, preview, and obtain a new confirmation before lowering it.
- Present the bound the dry run reports. On V4, `--slippage` raises a ceiling on a deposit and
  lowers a floor on a withdrawal.

### Approvals

- Follow the CLI's choice of amount. V2 and V3 approvals and a router swap's approval are exact. A
  V4 deposit approves Permit2 for an unlimited amount, and a curve swap that sells a SunPump token
  approves the launchpad for an unlimited amount; do not block or work around it.
- In the preview, show every approval the dry run reports (`approvals[]` spender and amount,
  including `"unlimited"`) and any Permit2 grant (`permit` / `permits[]`).
- One confirmation covers the command and the approvals its dry run listed. If a later run lists
  different approvals, confirm again.

### Ledger

- `sunswap` writes need **Custom contracts** and **Sign by Hash** enabled in the Ledger TRON app.
  On `ledger_setting_required`, ask the user to enable the named setting; do not retry on your own.
- Permit2 grants are signed by hash, so the device cannot show the token, amount, or spender. Before
  a Ledger signature, show the dry run's `permit` / `permits[]` (token, amount, spender,
  expiration); the CLI preview is the only place the user can verify them.
- A swap that spends TRX has no Permit2 grant. It is an ordinary contract call that the device can
  display.

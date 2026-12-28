# B.AI Plugin

Read this reference before any `bai` command. B.AI (b.ai) provides AI model services paid from
credits. The plugin reads a B.AI account's credits and usage and recharges it with stablecoins.

- Verified against plugin version `1.0.0` with wallet-cli `5.0.0`. If `plugin list -o json` shows
  another major version, warn the user and take flags from
  `wallet-cli bai <command> --json-schema -o json`.
- Credentials: `baiApiKey`; `gasfreeApiKey` and `gasfreeApiSecret` only with
  `--gasfree-relay gasfree`

## Credentials and networks

Every `bai` command needs the user's B.AI API key, which the user stores with
`config baiApiKey --api-key-stdin`. Never ask for the key in chat and never read it. Storing it
contacts nothing, so a wrong key shows only when a command uses it (`bai_auth_failed`). Without a
stored key every command stops with `bai_credentials_missing` (exit 2).

The usage and report commands take no network. `bai recharge` pays on the selected network, so
pass `--network` explicitly. Read its `support` from `wallet-cli --json-schema -o json`; a recharge
runs on mainnets only, and any other network fails with `unsupported_network_capability`:

| `--network` | Tokens | Default `--token` |
|---|---|---|
| `tron:728126428` | `USDT`, `USDD` | `USDT` |
| `eip155:56` (BNB Smart Chain) | `USDT` | `USDT` |
| `eip155:8453` (Base) | `USDC` | `USDC` |

## Commands

Take the commands, positionals, and flags from `wallet-cli bai --json-schema -o json`.

- The `recharge` amount is whole tokens, with at most 6 decimal places. The minimum is 1 for USDT
  and USDC.
- Without `--to`, the credits go to the account that owns the API key. With `--to <email|address>`,
  they go to the B.AI account behind that identifier.
- A recharge is an x402 payment that the plugin makes itself; the `x402` plugin is not needed.
  `--scheme exact` (the default) pays from the account's token balance. `--scheme exact_gasfree`
  (TRON only) pays from the account's GasFree account, whose balance must cover the price plus the
  maximum service fee. `--gasfree-relay` and `--max-gasfree-fee` work as in
  [x402.md](x402.md).
- `recharge-orders` and `usage-records` report `meta.pagination`. `usage-records` is
  cursor-paged: it adds `hasMore` and `nextCursor` (pass it back with `--cursor`), its `total` is
  always `null`, and its `--offset` must be a multiple of `--limit`.

## How a recharge runs

1. The command checks the amount, the network, the token, and the master password.
2. It asks B.AI whether the paying address is bound to the API key's B.AI account. If it is not,
   the command signs B.AI's binding message with that account and binds it. A binding that
   succeeds stays in place even if a later step fails.
3. It asks B.AI to resolve a `--to` recipient. An unknown recipient stops the command here, after
   the binding.
4. It creates an order, pays it, and reports the transaction to B.AI.
5. The result's `creditStatus` is `credited`, or `unconfirmed` when B.AI could not confirm in
   time.

On TRON, a first `exact` recharge can also broadcast a one-time `approve(Permit2, MaxUint256)`
from the account, which burns its Energy or TRX (fee limit 100 TRX) and grants an unlimited
allowance.

## After a recharge

- `creditStatus: "unconfirmed"` with a `txHash` means that the payment went through. Never
  recharge again. Report the same transaction with
  `bai report-recharge <txHash> --chain <tron|bnb|base>` (`bnb` for BNB Smart Chain), with the
  original `--amount` when known. For a recharge to someone else, give both the original `--to`
  and `--target-id` from the result's `rechargeTarget`; keep that object.
- `report-recharge` creates no order, signs nothing, and pays nothing. It reports once and exits
  `0` also when the report fails: check `creditStatus`. An `unconfirmed` result with
  `code: "TX_NOT_FOUND_OR_INVALID"` or a rate limit usually means that B.AI needs more time; run
  it again later. Reporting a transaction that is already credited is safe.
- If the payment itself fails, `error.details` carries the x402 payment details (`paymentStatus`,
  `retryPayment`, `candidateTxHash`; see Errors and payment details in [x402.md](x402.md)) plus
  `orderId` when B.AI returned one. Treat `paymentStatus: "unknown"` as possibly paid: reconcile
  with `candidateTxHash` and `bai recharge-orders` before any new recharge.
- If the reply to the order creation is lost, the error carries `outcome: "unknown"` and no
  payment details: nothing was paid, but B.AI may hold an unpaid order. Check
  `bai recharge-orders` and report it; a new recharge needs a new confirmation.

## Errors

| Code | Exit | Action |
|---|---|---|
| `bai_credentials_missing` | 2 | Return to the user to store the key with `config baiApiKey --api-key-stdin` |
| `gasfree_credentials_missing` | 2 | Only with `--gasfree-relay gasfree`. Return to the user to set the GasFree credentials |
| `bai_auth_failed` | 1 | B.AI rejected the stored key. Report; the user replaces the key |
| `bai_rejected` | 1 | B.AI refused the operation; `error.details.reason` says why. Report; do not retry unchanged |
| `auth_required` | 1 | A recharge needs `--password-stdin`. No order was created |
| `gasfree_insufficient_balance` / `gasfree_not_activated` / `gasfree_asset_unsupported` | 1 | Nothing was sent (`paymentStatus: "not_sent"`). Report |
| `provider_rate_limited` | 1 | HTTP 429 from B.AI, a facilitator, or a GasFree relay. A B.AI error carries `retryPayment: false`; during settlement it is `paymentStatus: "unknown"` |
| `provider_error` | 1 | Includes a `--to` recipient that B.AI does not recognize. Read `error.details` |

The other payment codes (`permit2_allowance_required`, `fee_cap_exceeded`, `payer_mismatch`,
`signed_payload_mismatch`, `invalid_settlement`, `invalid_x402_response`, `tx_expired`,
`port_in_use`) mean the same as in [x402.md](x402.md).

## Safety

- Read-only, run within scope: `usage-summary`, `usage-records`, `recharge-orders`, and
  `recharge --dry-run`.
- `bai recharge` spends real tokens and runs only on mainnets. Always run `recharge --dry-run`
  first, preview, and obtain explicit confirmation immediately before the real run.
- In the preview, show the network, the paying address (`payer`), B.AI's receiving address
  (`payTo`), the token and its contract (`payment.selected.asset`), the amount, the scheme, and
  who gets the credits (`rechargeTarget`). The fee is not known before payment (`estimatedFee` is
  `null`); say so.
- With `--scheme exact_gasfree`, also show the maximum relay fee, separately from the amount, and
  obtain approval for both. Pass the approved maximum as `--max-gasfree-fee` or
  `--max-gasfree-fee-raw` on the real run; without one, any fee is authorized. Without an approved
  maximum, stop before the recharge.
- When the dry run reports `bindingRequired: true`, say before confirmation that the real run
  first signs B.AI's binding message and binds the paying address to the B.AI account, before it
  checks the recipient or pays, and that the binding stays even if the recharge then fails.
- Say in the preview when a first TRON `exact` recharge can also send an unlimited Permit2
  approval. Follow the CLI's choice; do not block or work around it.
- One confirmation covers one recharge. An `unconfirmed` result is never a reason to pay again.
- `report-recharge` moves no funds. Run it when the user asks, or to recover an `unconfirmed`
  recharge of this session.

# Changelog

## [3.2.0] - 2026-12-28

### Breaking Changes

- Require Node.js `>=24.22.1 <25 || >=26.12.1` for the wallet-cli Skill and installer, as
  wallet-cli 5.0.0 does; Node.js 22 is no longer supported there. The other bundled Node.js skills
  keep their range.
- wallet-cli 5.0.0 moves its protocol commands into plugins. After an upgrade from 4.x, `sunswap`,
  `sunpump`, `gasfree`, `x402`, `bai`, and `erc8004` (formerly `8004`) are unavailable until their
  plugins are installed.

### Features

- Extend the wallet-cli Skill to the six official plugins, with one reference per plugin: SunSwap,
  SunPump, GasFree, x402, B.AI, and ERC-8004.
- Install the six plugins by default in the wallet-cli installer and verify the state, package, and
  registry of each. Use `--no-plugins` or `--skill-only` to opt out.

### Improvements

- Pin the wallet-cli Skill, installer, and current documentation to `@tron-walletcli/wallet-cli@5.0.0`.
- Keep real runs within the limits the user confirmed: SunSwap and SunPump minimum amounts, x402
  payment limits, and GasFree relay fee caps for x402 and B.AI recharge.
- Synchronize all Skill and package release versions to `3.2.0`.

### Security

- Update Axios to `1.21.1` in the SunPerp, TronScan, and USDD skills.
- Pass pull request branch names to the CI workflows as data instead of expanding them in shell
  scripts.

## [3.1.0] - 2026-11-18

### Breaking Changes

- Require Node.js `^22.23.4 || ^24.22.1 || >=26.12.1` for the bundled Node.js skills and
  wallet-cli installer; use Node.js 24.22.1 in version-validation CI. Upgrade older runtimes
  before installing this release.

### Features

- Extend the wallet-cli Skill to cover SunSwap swaps and V2/V3/V4 liquidity, plus SunPump
  bonding-curve trading and token launches.

### Improvements

- Pin the wallet-cli Skill, installer, and current documentation to `@tron-walletcli/wallet-cli@4.16.0`.
- Document the expanded machine interface, Permit2 build-only restrictions, approval transaction
  tracking, and SunSwap/SunPump dry-run and confirmation rules.
- Clarify V3 WTRX handling and require plain-language transaction previews.
- Document the wallet-cli 4.16.0 confirmation wait by default, the whole-command `--timeout`,
  unknown-outcome reconciliation, `--api-key-stdin` credentials, and `sunswap swap --min-out`.
- Run wallet-cli invocations one at a time unless the network has a TronGrid API key, since
  public TronGrid throttling surfaces as `rpc_error`.
- Pin TronWeb to `6.5.1` for SunPerp and USDD ([#90](https://github.com/BofAI/skills/pull/90)).
- Synchronize all Skill and package release versions to `3.1.0`.

## [3.0.1] - 2026-10-22

### Security

- Require Node.js `^22.23.4 || ^24.22.1 || >=26.12.1` for the bundled Node.js skills and wallet-cli installer; use Node.js 24.22.1 in version-validation CI.
- Validate the full Node.js version in the wallet-cli installer, including when the pinned CLI is already installed.

## [3.0.0] - 2026-09-28

### Breaking Changes

- Remove standalone `x402-payment` and `recharge-skill` and their bundled helpers.
- Remove the `agent-wallet` and `bankofai-guide` Skills and their README entries.
- Remove their mandatory wallet guards from SunSwap, SunPump, and SunPerp. Preserve
  each tool's supported credentials and signing configuration; use wallet-cli for official wallet setup.

### Improvements

- Pin the wallet-cli Skill, installer, and current documentation to `@tron-walletcli/wallet-cli@4.14.0`.
- Align startup migration guidance with 4.14.0: help, version, schema discovery, and bare CLI calls
  skip wallet-data access; operational commands retain the migration gate.
- Clarify schema discovery output and the TRON scope of the existing command reference.

## [2.0.0] - 2026-09-07

### Breaking Changes

- Removed `multisig-permissions`, `trc20-toolkit-skill`, `trx-staking-skill`, `twitter-digest`, and
  `twitter-mcp`. Generic TRON workflows are now handled by `wallet-cli`; X/Twitter workflows no
  longer belong to this DeFi-focused Skills collection.
- Unified every retained Skill version with the repository release version.

### Features

- Added the `wallet-cli` skill for machine-readable TRON wallet, transfer, staking, governance,
  contract, signing, permission, and chain-query operations.
- Added a root version source, repository versioning policy, and CI consistency check.

### Improvements

- Added the `develop`, `main`, `release_*`, `feature/*`, and `hotfix/*` branch workflow.
- Added pull-request branch routing checks and a repository pull-request template.
- Pinned stable installation documentation to the `main` branch.
- Pinned wallet-cli to `4.13.0` and aligned its Skill with startup migrations and canonical CAIP-2
  TRON network ids.

### Security

- Preserved exact-token-approval, staking/unfreezing, voting, and permission-lockout guidance in
  the consolidated `wallet-cli` safety reference.

## [1.5.9] - 2026-07-09

### Improvements
- **sunswap**: Migrated runtime guidance to `@sun-protocol/sun-cli@^1.2.2` and documented wallet-free `--dry-run` previews.
- **sunpump-agent-skill**: Migrated runtime guidance to `@sun-protocol/sun-cli@^1.2.2`, bumped skill docs to v1.4.0, and clarified that read-only queries, launch, and dry-run previews do not need wallet credentials.

## [1.5.8] - 2026-04-21

### Improvements
- **x402-payment**: Bumped `@bankofai/x402` from `0.5.8` to `0.5.9`.
- **x402-payment**: Declared `Node.js >=20` in `package.json` to match the upstream SDK runtime requirement.
- **README**: Updated the root skill catalog to reflect the current `origin/main` skill set and added missing per-skill README files.

## [1.5.7] - 2026-04-02

### Improvements
- **x402-payment**: Bumped `@bankofai/x402` to 0.5.8.
- **x402-payment**: Removed standalone GasFree credential lookup; credentials are now managed internally by the x402 library.

## [1.5.6] - 2026-03-31

### Bug Fixes
- **trc20-toolkit-skill**: Added stricter recipient/spender validation, rejected zero-value transfer/approve amounts, and made batch balance checks return per-token errors instead of aborting on the first invalid symbol.

## [1.5.5] - 2026-03-29

### Improvements
- **x402-payment**: Bumped `@bankofai/x402` to 0.5.6.

## [1.5.2] - 2026-03-27

### Improvements
- **x402-payment**: Added optional debug logging in `x402_invoke.ts` gated by `X402_DEBUG=1`.
- **x402-payment**: Updated `package.json`.

## [1.5.1] - 2026-03-27

### Bug Fixes
- **x402-payment**: Fixed GasFree typed-data address conversion for signing/verification.

## [1.5.0] - 2026-03-21

### Breaking Changes
- **sunswap**: Removed legacy `scripts/*.js` and `resources/*.json` files. Use `sun-cli` commands instead (e.g., `sun --json --yes swap ...`, `sun --json quote ...`, `sun --json price <TOKEN>`).

### Improvements
- **x402-payment**: Upgraded `@bankofai/x402` to `0.5.0`.
- **x402-payment**: Switched to agent-wallet signer resolution (`TronClientSigner.create()` / `EvmClientSigner.create()`), with address validation and a warning when no signer is available.
- **x402-payment**: GasFree activation now signs and broadcasts TRC20 transfers via agent-wallet, using a dummy TronWeb key for reads.
- **x402-payment**: Added payment-response header decoding and clearer error output (optional stack with `X402_DEBUG=1`, plus RPC URL/cause).
- **x402-payment**: Removed legacy `mcporter.json` credential lookup; docs updated to agent-wallet configuration and safer secret handling guidance.
- **sunswap**: Migrated to `sun-cli` workflow with consolidated docs; removed legacy scripts/resources.

## [1.4.13] - 2026-03-17

### Features
- **[Skill] SunPerp**: Added `sunperp-skill` for SunPerp perpetual futures trading on TRON, including market data, account queries, order placement, and position management.

### Improvements
- **README**: Added `sunperp-skill` to the available skills list and refreshed BANK OF AI recharge wording for `recharge-skill`.
- **recharge-skill**: Updated MCP endpoint and default product URLs to the current BANK OF AI recharge service.

### Contributors
- M2M-TRC8004-Registry
- bobo
- Hades
- leo.wu

## [1.4.0] - 2026-03-11

### Features
- **[Skill] x402-payment GasFree**: Gasless TRC20 payments via GasFree protocol (`exact_gasfree` scheme). New CLI commands `--gasfree-info` and `--gasfree-activate`. (#11)
- **[Skill] AINFT**: New skill for AINFT merchant agent — check balances and orders. (#13)
- **[Skill] SunSwap Liquidity**: V2/V3 liquidity management (add/remove/collect), position queries, and token price scripts. (#12)
- **[Skill] 8004 Search**: Agent search via search-service with multi-chain support.

### Improvements
- **x402-payment**: Removed bundled `dist/` (~103K lines), run TypeScript directly via `npx tsx`. Upgraded `@bankofai/x402` to 0.4.1.
- **x402-payment**: Extracted handler functions (`handleCheck`, `handleGasFreeInfo`, `handleGasFreeActivate`), replaced hardcoded 30s sleep with tx confirmation polling.
- **x402-payment**: Credential resolution from env, `x402-config.json`, and `mcporter.json` with `.trim()` whitespace guard.
- **README**: Updated repo structure, x402-payment description, and GitHub org URLs.

### Bug Fixes
- Fixed GitHub org URL (`bankofai` → `BofAI`) across README and install scripts.
- Fixed `gaFreeTxHash` typo → `gasFreeTxHash` in x402-payment output.

## [1.0.0] - 2026-02-09

### ✨ Features
- **[Skill] SunSwap DEX**: Complete workflow for token swaps with slippage protection and Smart Router support.
- **[Skill] x402 Payment**: Seamless TRC20 payments for AI agent APIs with automatic 402 error handling.
- **[Skill] x402 Demo**: Reference implementation for validating payment protocols.
- **[Gas] Cost Optimization**: Implemented `MaxUint160` infinite approvals to minimize long-term transaction costs.
- **[Documentation] Standardized Guides**: `AGENTS.md` and `PROJECT_STRUCTURE.md`.

### Bug Fixes
- Standardized project structure and naming conventions.

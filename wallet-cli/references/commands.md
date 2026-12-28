# Command Routing

Use this reference to select a wallet-cli command family. It summarizes the core of version 5.0.0;
the CLI's generated schema remains authoritative for exact flags and combinations. The protocol
groups (`sunswap`, `sunpump`, `gasfree`, `x402`, `bai`, `erc8004`) are plugins; see
[Protocol plugins](#protocol-plugins).

## Discover the live command contract

```bash
wallet-cli --json-schema -o json
wallet-cli <group> --json-schema -o json
wallet-cli <group> <command> --json-schema -o json
```

Root and group schemas return command catalogs. A leaf schema describes its accepted inputs. In the
root catalog, a command entry can carry:

- `positionals`: the positional arguments in argv order, present only when the command takes any;
- `inputSchema.required`: only what a caller must pass. An option with a default is optional, and
  its `default` is the value used when it is omitted;
- `families`: the chain families (`tron`, `evm`) a chain command serves;
- `support`: each configured network mapped to `supported`, `unsupported`, or `needs-inputs`. An
  `unsupported` network fails with `unsupported_network_capability` before any request;
  `needs-inputs` means the command works there only with an input it otherwise defaults;
- `exclusive`: groups of flags of which exactly one or at most one may be given.

The catalog lists a plugin's commands only while that plugin is installed. Use `--help` only when
the schema does not communicate enough human meaning.

Every operational example below must also include `-o json`. TRON chain operations must include an
explicit canonical `--network tron:728126428|tron:3448148188|tron:2494104990`; an EVM operation of
a plugin takes an `eip155:` id from Networks in [safety.md](safety.md).

## Local wallet and account lifecycle

| Goal | Command family | Notes |
|---|---|---|
| Create an HD wallet | `create` | Hidden password prompt or supported stdin channel |
| Import an account | `import mnemonic|private-key|keystore|ledger|watch` | Human-only; the Agent must not invoke any import subcommand |
| List/select accounts | `list`, `use`, `current` | `--account` can select without changing the active account |
| Derive or rename | `derive`, `rename` | Local wallet-state changes |
| Back up | `backup` | Human-only; writes secret recovery material |
| Delete | `delete` | Human-only; HD-root deletion can cascade |
| Change password | `change-password` | Human-only; hidden interactive TTY operation |
| Generate an unstored keypair | `address generate` | `--print-secret` exposes a private key to stdout |

## Read-only chain operations

| Goal | Command family |
|---|---|
| Account balance, details, history, portfolio | `account balance|info|history|portfolio` |
| Transaction state or receipt | `tx status|info` |
| Account permissions | `permission show` |
| Staking and delegation state | `stake info|delegated` |
| Votes and rewards | `vote list|status`, `reward balance` |
| Blocks and node state | `block`, `chain params|prices|node` |
| Token metadata and balances | `token info|balance|list` |
| Contract reads and metadata | `contract call|info` |
| Governance proposals | `proposal list|show` |
| TRC10 assets | `asset info|list` |
| Protocol exchange pairs | `exchange show|list` |

## Transfers and transaction lifecycle

Use `tx send` for TRX, TRC20, or TRC10 transfers. It accepts exactly one amount representation and
at most one token selector:

```bash
wallet-cli tx send --to T... --amount 1 --network tron:3448148188 --dry-run -o json
```

- No selector means TRX.
- `--token` resolves an address-book symbol. It must match exactly one entry, or the command stops
  with `token_not_in_book` or `ambiguous_token_symbol` (exit 2); let the user choose the token by
  contract address (`--contract`, TRC20) or asset id (`--asset-id`, TRC10).
- `--contract` selects a TRC20 contract address.
- `--asset-id` selects a TRC10 id.
- `--amount` is a human-unit decimal string; `--raw-amount` is an unscaled integer string.
- `--dry-run` builds and estimates without signing or broadcasting.
- `--sign-only` emits signed transaction hex; `--build-only` emits unsigned hex.
- By default the command waits for confirmation and can still return `data.stage: "submitted"`
  when `--timeout` runs out first; `--no-wait` returns at submission.
- A TRC20 transfer above the token balance fails with `insufficient_token_balance` before signing,
  also with `--dry-run`.

Use `tx sign` and `tx approvals` for file-based multi-signature artifacts. Use `tx multisig` for the
TronLink collaboration service. Broadcast only after signature threshold validation:

```text
build unsigned → collect signatures → inspect approvals → dry-run broadcast → broadcast once
```

`tx broadcast` validates expiration, network, and signature weight before submission, then waits
for confirmation like `tx send`. When the node answers that it already holds the same signed
transaction, the result carries `alreadyKnown: true` instead of an error.

## Resource, governance, and contract writes

| Goal | Command family |
|---|---|
| Stake and delegate resources | `stake freeze|unfreeze|withdraw|cancel-unfreeze|delegate|undelegate` |
| Vote or claim rewards | `vote cast`, `reward withdraw` |
| Activate or name an account | `account activate`, `account set` |
| Contract write/deploy/governance | `contract send|deploy|clear-abi|set-origin-energy-limit|set-user-resource-percent` |
| Replace permissions | `permission update` |
| Proposal governance | `proposal create|approve|delete` |
| Super-representative operation | `witness create|update|set-brokerage` |
| TRC10 lifecycle | `asset issue|update|participate|unfreeze` |
| Protocol exchange | `exchange create|inject|withdraw|trade` |

Treat every command in this section as a write. Apply the network and confirmation matrix in
[safety.md](safety.md) before execution.

## Plugin management

| Goal | Command | Kind |
|---|---|---|
| List installed plugins and their state | `plugin list` | read |
| Install a plugin | `plugin install <package>` | write; needs approval |
| Update one plugin or all of them | `plugin update [<name>]` | write; needs approval |
| Uninstall a plugin | `plugin uninstall <name>` | write; needs approval |

- `plugin install` takes the npm package name. `plugin update` and `plugin uninstall` take the
  plugin's installed name as `plugin list` shows it (`sunswap`), not the package name.
- Install without a version. The source is recorded as `<package>@latest`, which `plugin update`
  follows. An exact version (`<package>@1.0.0`) pins the plugin, and `plugin update` then leaves
  it unchanged.
- `plugin list` reports each plugin's `name`, `version`, `sdkVersion`, `groups`, `state`
  (`ok`, `incompatible`, `broken`), `reason` when the state is not `ok`, and `source`. It exits `0`
  also when a plugin is not `ok`. A plugin that is not `ok` affects only its own groups.
- Installing a plugin that is already installed fails with `plugin_conflict` (exit 2). That is not
  a reason to uninstall it.
- `plugin update` reports one entry per plugin with `status` `updated` (`from`, `to`), `unchanged`
  (`version`), or `failed` (`code`, `message`). On a failure the same list is in
  `error.details.results`. An `updated` entry with `incomplete` was replaced but could not be
  confirmed on disk; run `plugin list` before any retry.
- After the user upgrades wallet-cli itself, run `plugin list` again: a plugin whose SDK range no
  longer matches shows as `incompatible`.
- The rules for which packages may be installed, and for approval, are in SKILL.md and in Plugin
  installation in [safety.md](safety.md).

## Protocol plugins

Each group needs its plugin. Follow the first-use check under Plugins in SKILL.md, then read the
group's reference from the table there; do not use a group's commands from memory.

Do not rely on a hard-coded list of networks for a plugin command. Availability depends on each
network's configuration, so read the command's `support` from `wallet-cli --json-schema -o json`.
On a network marked `unsupported`, the command fails with `unsupported_network_capability`
(exit 2); never switch a write to another network without asking.

## Local address books and configuration

- `contact add|list|remove` manages recipient aliases accepted by `--to`.
- `token add|list|remove|info|balance` manages token metadata and queries token state.
- `config` changes CLI configuration, including service credentials, which it accepts only through
  `config <key> --api-key-stdin`. Never print or read credential values into model context. The
  plugin credential keys (`gasfreeApiKey`, `gasfreeApiSecret`, `baiApiKey`) are known to `config`
  only while a plugin that declares them is installed, or while `config.yaml` already holds them.
  Never set or unset `pluginRegistry`.
- `networks` lists canonical network ids.
- `encoding convert` converts or validates address and binary encodings locally.
- `contract create2` computes a CREATE2 address locally; it signs and sends nothing.
- `message sign` and `typed-data sign` create externally usable signatures; treat them as visible
  writes and confirm the exact payload/domain before signing.

## Scope boundary

This skill covers the TRON wallet workflows above and, through the plugin references, the six
protocol plugins on the networks they support, including the EVM networks of `x402`, `bai`, and
`erc8004`. The core of wallet-cli 5.0.0 also runs its portable commands (such as `tx send`,
`account balance`, `token`, and `contract call|send|deploy`) on EVM networks; discover their
contracts separately rather than applying TRON-only flags or transaction-state assumptions.

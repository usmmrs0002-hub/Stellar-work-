# Escrow balance invariant monitor

The escrow contract exposes a read-only `check_escrow_invariant(token)` view
(see issue #13) that returns `true` when, for the given token:

```
token.balance(contract) == token_fees(token)
                         + Σ job.amount over active jobs using `token`
                         + Σ JobStorageDeposit(id) over active jobs using `token`
```

`scripts/check-escrow-invariant.sh` and the
`Escrow Invariant Monitor` workflow at
`.github/workflows/escrow-invariant-monitor.yml` automate this check on a
weekly schedule (Mondays 06:00 UTC) and on manual `workflow_dispatch`. A
failed run surfaces as a red GitHub Action so subscribers can react before a
silent accounting bug becomes a fund loss.

## Secrets

Configure these repository secrets before the workflow can run:

| Secret                  | Description                                                                 |
| ----------------------- | --------------------------------------------------------------------------- |
| `ESCROW_CONTRACT_ID`    | Contract id of the deployed escrow (`C...`).                                |
| `ESCROW_NETWORK`        | Soroban network identifier passed to `soroban-cli` (`testnet`, `mainnet`).  |
| `ESCROW_SOURCE_SECRET`  | Secret key of a low-privilege account used only to pay simulation fees.     |
| `ESCROW_TOKENS`         | Comma-separated list of token contract addresses to check.                  |

The monitor only invokes the read-only view (`--send=no`), so the source
account never signs a state-changing transaction. Keep the account funded just
enough to cover simulation fees.

## Exit codes

| Code | Meaning                                                                    |
| ---- | -------------------------------------------------------------------------- |
| `0`  | Every configured token reported `true`.                                    |
| `1`  | At least one token reported `false`. Investigate before any next withdrawal.|
| `2`  | Configuration or tooling failure (missing env, unexpected CLI response).    |

The `withdraw_fees` entry point now performs the same invariant check
on-chain as a defense-in-depth assertion: if the post-withdrawal balance
cannot be reconciled against tracked active job amounts, the call reverts
with `Error::InvariantViolation`. The off-chain monitor catches drift
*before* a withdrawal is attempted; the on-chain check catches it at the
moment funds would leave the contract.

## Local run

```bash
export ESCROW_CONTRACT_ID=CXXX...
export ESCROW_NETWORK=testnet
export ESCROW_SOURCE=monitor      # soroban-cli identity already registered
export ESCROW_TOKENS=GXXX...,CYYY...
bash scripts/check-escrow-invariant.sh
```

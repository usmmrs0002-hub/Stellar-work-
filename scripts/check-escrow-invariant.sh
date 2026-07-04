#!/usr/bin/env bash
#
# check-escrow-invariant.sh
#
# Off-chain monitor for issue #13. Calls the read-only
# `check_escrow_invariant(token)` view on the deployed escrow contract for each
# configured token and exits non-zero if any token reports an invariant
# violation. Intended to run from a scheduled GitHub Action (see
# .github/workflows/escrow-invariant-monitor.yml) so a failure surfaces as a
# workflow alert without on-chain side effects.
#
# Required environment variables:
#   ESCROW_CONTRACT_ID   Contract id of the deployed escrow (`C...`).
#   ESCROW_NETWORK       Soroban network passed to `soroban contract invoke`,
#                        e.g. `testnet` or `mainnet`.
#   ESCROW_SOURCE        Source account identity registered with soroban-cli.
#                        Used only for fee payment on the simulation call.
#   ESCROW_TOKENS        Comma-separated list of token addresses to check.
#
# Exits 0 when every token reports `true`, 1 on any `false`, 2 on a configuration
# or tooling error so the workflow can distinguish corruption from infrastructure
# noise.

set -euo pipefail

if ! command -v soroban >/dev/null 2>&1; then
  echo "error: soroban-cli not found on PATH" >&2
  exit 2
fi

: "${ESCROW_CONTRACT_ID:?ESCROW_CONTRACT_ID must be set}"
: "${ESCROW_NETWORK:?ESCROW_NETWORK must be set}"
: "${ESCROW_SOURCE:?ESCROW_SOURCE must be set}"
: "${ESCROW_TOKENS:?ESCROW_TOKENS must be set (comma-separated)}"

violation_count=0
checked_count=0

IFS=',' read -ra tokens <<<"${ESCROW_TOKENS}"
for token in "${tokens[@]}"; do
  token_trimmed="$(echo -n "${token}" | tr -d '[:space:]')"
  if [[ -z "${token_trimmed}" ]]; then
    continue
  fi

  checked_count=$((checked_count + 1))
  echo "checking token ${token_trimmed}"

  result="$(
    soroban contract invoke \
      --id "${ESCROW_CONTRACT_ID}" \
      --network "${ESCROW_NETWORK}" \
      --source-account "${ESCROW_SOURCE}" \
      --send=no \
      -- \
      check_escrow_invariant \
      --token "${token_trimmed}"
  )"

  result_trimmed="$(echo -n "${result}" | tr -d '[:space:]"')"
  if [[ "${result_trimmed}" == "true" ]]; then
    echo "  ok: invariant holds"
  elif [[ "${result_trimmed}" == "false" ]]; then
    echo "  FAIL: invariant violated for ${token_trimmed}" >&2
    violation_count=$((violation_count + 1))
  else
    echo "  error: unexpected response from soroban-cli: ${result}" >&2
    exit 2
  fi
done

if [[ "${checked_count}" -eq 0 ]]; then
  echo "error: ESCROW_TOKENS is set but contained no entries" >&2
  exit 2
fi

if [[ "${violation_count}" -gt 0 ]]; then
  echo "${violation_count} of ${checked_count} tokens reported an invariant violation" >&2
  exit 1
fi

echo "${checked_count} of ${checked_count} tokens passed the escrow invariant check"

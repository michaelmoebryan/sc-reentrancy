# Smart Contract Security Examples

A compact Foundry portfolio project that turns three common Solidity
vulnerabilities into executable exploit proofs. Each vulnerable contract is
paired with a corrected implementation and regression tests that run the same
attack path against the fix.

> [!WARNING]
> Contracts under `src/vulnerable` are intentionally unsafe and exist only for
> education. Do not deploy them or reuse their patterns in production.

## Security Examples

| Vulnerability | Root cause | Exploit proof | Fixed version |
| --- | --- | --- | --- |
| Reentrancy | Ether is sent before the caller's balance is updated | A callback repeatedly withdraws `1 ether` and drains an `11 ether` vault | Checks-effects-interactions plus OpenZeppelin `ReentrancyGuard` |
| Missing access control | An administrative withdrawal has no caller authorization | An arbitrary address withdraws the treasury's full `10 ether` | OpenZeppelin `Ownable` with an explicit initial owner |
| Signature replay | A valid signed claim is never consumed | The same `2 ether` authorization is submitted twice | EIP-712 typed data, per-recipient nonces, and deadlines |

## Repository Layout

```text
src/
├── attackers/
│   └── ReentrancyAttacker.sol
├── fixed/
│   ├── SafeDistributor.sol
│   ├── SafeTreasury.sol
│   └── SafeVault.sol
└── vulnerable/
    ├── ReplayableDistributor.sol
    ├── VulnerableTreasury.sol
    └── VulnerableVault.sol
test/
├── AccessControl.t.sol
├── Reentrancy.t.sol
└── SignatureReplay.t.sol
```

## Setup

Install [Foundry](https://getfoundry.sh/introduction/installation/) and clone
the repository with its pinned dependencies:

```bash
git clone --recurse-submodules <repository-url>
cd sc-reentrancy
forge --version
```

For an existing clone that does not contain the libraries:

```bash
git submodule update --init --recursive
```

The project pins:

- Solidity `0.8.24`
- OpenZeppelin Contracts `v5.6.1`
- forge-std `v1.16.1`
- Foundry `v1.7.1` in CI

## Run the Project

```bash
forge fmt --check
forge build --sizes
forge test -vvv
```

Run individual exploit traces with maximum verbosity:

```bash
forge test --match-test testExploitDrainsVulnerableVault -vvvv
forge test --match-test testExploitAllowsArbitraryCallerToDrainTreasury -vvvv
forge test --match-test testExploitReplaysIdenticalAuthorization -vvvv
```

The full suite contains 12 tests. Expected exploit outcomes are:

- `VulnerableVault` loses all `11 ether`, while still reporting the victim's
  `10 ether` internal balance.
- `VulnerableTreasury` lets an unrelated caller take all `10 ether`.
- `ReplayableDistributor` pays one signed `2 ether` claim twice.
- The same attack paths fail against the fixed contracts without losing funds
  or corrupting nonce/accounting state.

## 1. Reentrancy

### Root cause

`VulnerableVault.withdraw` copies the caller's balance, sends Ether, and only
then writes the reduced balance. During the external call, the stored balance
is unchanged.

### Exploit sequence

1. A victim deposits `10 ether`.
2. The attacker deposits `1 ether`.
3. The attacker requests a `1 ether` withdrawal.
4. Its `receive` callback re-enters while the vault still records a `1 ether`
   attacker balance.
5. The callback repeats until the vault is empty.

Each stack frame writes the same stale `0` balance when it returns, so Solidity
underflow protection does not prevent the drain.

### Mitigation

`SafeVault` reduces the stored balance before sending Ether and applies
`ReentrancyGuard.nonReentrant`. The state update removes the stale-balance
window; the guard provides explicit defense in depth.

## 2. Missing Access Control

### Root cause

`VulnerableTreasury.withdraw` validates the recipient, amount, treasury
balance, and transfer result, but never validates `msg.sender`. Correct input
validation is not a substitute for authorization.

### Exploit sequence

1. The treasury holds `10 ether`.
2. Any address calls `withdraw(attacker, 10 ether)`.
3. The contract sends the complete balance because the caller is unrestricted.

### Mitigation

`SafeTreasury` inherits OpenZeppelin `Ownable`, sets an explicit initial owner,
and applies `onlyOwner` to the administrative withdrawal function.

## 3. Signature Replay

### Root cause

`ReplayableDistributor` verifies that a trusted signer approved a recipient and
amount, but it does not record that the authorization was used. A signature can
be cryptographically valid and still be unsafe to reuse.

The vulnerable digest includes the contract address and chain ID to keep this
example focused on same-contract replay rather than cross-contract or
cross-chain replay.

### Exploit sequence

1. The trusted signer authorizes a `2 ether` claim.
2. The recipient submits the signature and receives `2 ether`.
3. The exact same calldata is submitted again.
4. Signature recovery succeeds again and a second payout occurs.

### Mitigation

`SafeDistributor` signs the EIP-712 type:

```text
Claim(address recipient,uint256 amount,uint256 nonce,uint256 deadline)
```

It requires the supplied nonce to match the recipient's stored nonce, rejects
expired claims, and increments the nonce before transferring Ether. EIP-712
also binds the authorization to the contract's domain. Public
`claimDigest(...)` and `domainSeparator()` helpers expose the exact values an
off-chain signer should use.

## Interview Discussion Points

- **Checks-effects-interactions:** update trusted state before handing control
  to an untrusted address.
- **Defense in depth:** state ordering fixes the core reentrancy issue;
  `ReentrancyGuard` makes the protected boundary explicit.
- **Authorization boundaries:** identify which functions move assets or change
  privileged state, then enforce who may call them.
- **Signature semantics:** a recovered signer proves authorship, not freshness
  or single use.
- **Nonces:** bind each authorization to a unique expected state transition.
- **Deadlines:** limit how long a leaked or delayed authorization remains valid.
- **Typed data:** EIP-712 makes signed fields and domain separation explicit to
  wallets, clients, and auditors.

## Scope

This repository is intentionally small and deterministic. It uses native Ether
and focuses on unit-level exploit understanding. Fuzzing, invariant tests,
deployment scripts, frontend code, testnet deployment, and gas snapshots are
outside this version.

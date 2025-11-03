## Summary

This PR introduces the identity-vault smart contract, a secure vault system for holding and releasing assets related to decentralized identity. The contract enables permissionless access and programmable workflows through conditional asset release mechanisms tied to identity verification.

## Changes

### Smart Contract: identity-vault

A complete Clarity smart contract implementing secure identity-linked asset management with the following capabilities:

**Vault Management:**
- Create vaults with customizable beneficiaries and release conditions
- Deposit additional funds to existing vaults
- Lock and unlock vaults for security
- Cancel unreleased vaults with full balance recovery
- Track vault states (active, locked, released, cancelled)

**Conditional Release Mechanisms:**
- **Time-Lock**: Release after specified block height
- **Identity Verification**: Require verified identity credentials
- **Multi-Signature**: Require multiple approvals before release
- **Threshold**: Custom threshold-based conditions
- Automatic condition validation on release

**Identity Verification System:**
- Authorize trusted verifiers
- Verify identity credentials with expiry dates
- Track verification timestamps and verifiers
- Automatic expiry checking
- Decentralized verification process

**Multi-Signature Support:**
- Configure required signature counts per vault
- Approve releases with authorized signers
- Track approval status and timestamps
- Prevent duplicate approvals
- Automatic threshold checking

**Authorization & Access Control:**
- Grant and revoke vault access permissions
- Delegate release authority to specific addresses
- Owner-only administrative functions
- Verifier authorization management

**Asset Tracking:**
- Track vault balances and released amounts
- Monitor total locked value across all vaults
- User-specific vault indexing
- Metadata hash storage for additional data

## Technical Details

- **Language**: Clarity
- **Lines of Code**: 428
- **Contract Functions**: 13 public, 10 read-only, 5 private
- **Data Structures**: 8 maps for vaults, authorizations, verifications, approvals, and user tracking
- **Vault States**: 4 states (active, locked, released, cancelled)
- **Release Conditions**: 4 types (time-lock, identity-verified, multi-sig, threshold)

## Testing

Contract passes Clarinet syntax validation with zero errors.

## Security Considerations

- Owner and beneficiary separation prevents self-dealing
- State validation prevents invalid transitions
- Condition checking ensures proper release authorization
- Minimum deposit requirements prevent spam
- Authorization checks protect vault operations
- Multi-signature prevents unilateral fund release
- Identity verification provides KYC/AML compliance option
- Time-locks enable escrow and vesting scenarios

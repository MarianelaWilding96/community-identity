;; title: identity-vault
;; version: 1.0.0
;; summary: Secure vault for holding and releasing assets related to identity
;; description: Manages custody, conditions, and release of identity-linked assets

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-vault-locked (err u105))
(define-constant err-condition-not-met (err u106))
(define-constant err-insufficient-balance (err u107))
(define-constant err-vault-expired (err u108))
(define-constant err-vault-not-expired (err u109))
(define-constant err-invalid-beneficiary (err u110))

;; Vault state constants
(define-constant state-active u0)
(define-constant state-locked u1)
(define-constant state-released u2)
(define-constant state-cancelled u3)

;; Release condition types
(define-constant condition-time-lock u0)
(define-constant condition-identity-verified u1)
(define-constant condition-multi-sig u2)
(define-constant condition-threshold u3)

;; data vars
(define-data-var vault-nonce uint u0)
(define-data-var total-vaults uint u0)
(define-data-var total-locked-value uint u0)
(define-data-var minimum-deposit uint u1000)

;; data maps
(define-map vaults
  { vault-id: uint }
  {
    owner: principal,
    beneficiary: principal,
    balance: uint,
    state: uint,
    created-at: uint,
    release-condition: uint,
    condition-value: uint,
    released-amount: uint,
    metadata-hash: (buff 32)
  }
)

(define-map vault-authorizations
  { vault-id: uint, address: principal }
  { authorized: bool, can-release: bool }
)

(define-map identity-verifications
  { identity: principal }
  {
    verified: bool,
    verifier: principal,
    verified-at: uint,
    expiry: uint
  }
)

(define-map multi-sig-approvals
  { vault-id: uint, signer: principal }
  { approved: bool, approved-at: uint }
)

(define-map vault-conditions
  { vault-id: uint }
  {
    required-signatures: uint,
    current-signatures: uint,
    threshold-amount: uint
  }
)

(define-map user-vaults
  { user: principal, index: uint }
  { vault-id: uint }
)

(define-map user-vault-count
  { user: principal }
  { count: uint }
)

(define-map authorized-verifiers
  { verifier: principal }
  { authorized: bool }
)

;; private functions
(define-private (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (is-authorized-verifier (verifier principal))
  (default-to false (get authorized (map-get? authorized-verifiers { verifier: verifier })))
)

(define-private (is-identity-verified (identity principal))
  (let
    (
      (verification (map-get? identity-verifications { identity: identity }))
    )
    (match verification
      verification-data
        (and (get verified verification-data)
             (> (get expiry verification-data) stacks-block-height))
      false
    )
  )
)

(define-private (check-time-lock (vault-id uint) (condition-value uint))
  (let
    (
      (vault (unwrap! (map-get? vaults { vault-id: vault-id }) false))
    )
    (>= stacks-block-height (+ (get created-at vault) condition-value))
  )
)

(define-private (check-multi-sig (vault-id uint))
  (let
    (
      (conditions (unwrap! (map-get? vault-conditions { vault-id: vault-id }) false))
    )
    (>= (get current-signatures conditions) (get required-signatures conditions))
  )
)

(define-private (increment-user-vault-count (user principal) (vault-id uint))
  (let
    (
      (current-count (default-to { count: u0 } (map-get? user-vault-count { user: user })))
    )
    (map-set user-vaults
      { user: user, index: (get count current-count) }
      { vault-id: vault-id }
    )
    (map-set user-vault-count
      { user: user }
      { count: (+ (get count current-count) u1) }
    )
  )
)

;; public functions
(define-public (create-vault (beneficiary principal) (amount uint) (release-condition uint) (condition-value uint) (metadata-hash (buff 32)))
  (let
    (
      (vault-id (var-get vault-nonce))
    )
    (asserts! (>= amount (var-get minimum-deposit)) err-invalid-amount)
    (asserts! (not (is-eq beneficiary tx-sender)) err-invalid-beneficiary)
    (map-set vaults
      { vault-id: vault-id }
      {
        owner: tx-sender,
        beneficiary: beneficiary,
        balance: amount,
        state: state-active,
        created-at: stacks-block-height,
        release-condition: release-condition,
        condition-value: condition-value,
        released-amount: u0,
        metadata-hash: metadata-hash
      }
    )
    (if (is-eq release-condition condition-multi-sig)
      (map-set vault-conditions
        { vault-id: vault-id }
        { required-signatures: condition-value, current-signatures: u0, threshold-amount: u0 }
      )
      true
    )
    (increment-user-vault-count tx-sender vault-id)
    (increment-user-vault-count beneficiary vault-id)
    (var-set vault-nonce (+ vault-id u1))
    (var-set total-vaults (+ (var-get total-vaults) u1))
    (var-set total-locked-value (+ (var-get total-locked-value) amount))
    (ok vault-id)
  )
)

(define-public (deposit-to-vault (vault-id uint) (amount uint))
  (let
    (
      (vault (unwrap! (map-get? vaults { vault-id: vault-id }) err-not-found))
    )
    (asserts! (is-eq (get owner vault) tx-sender) err-unauthorized)
    (asserts! (is-eq (get state vault) state-active) err-vault-locked)
    (asserts! (> amount u0) err-invalid-amount)
    (map-set vaults
      { vault-id: vault-id }
      (merge vault { balance: (+ (get balance vault) amount) })
    )
    (var-set total-locked-value (+ (var-get total-locked-value) amount))
    (ok true)
  )
)

(define-public (lock-vault (vault-id uint))
  (let
    (
      (vault (unwrap! (map-get? vaults { vault-id: vault-id }) err-not-found))
    )
    (asserts! (is-eq (get owner vault) tx-sender) err-unauthorized)
    (asserts! (is-eq (get state vault) state-active) err-vault-locked)
    (map-set vaults
      { vault-id: vault-id }
      (merge vault { state: state-locked })
    )
    (ok true)
  )
)

(define-public (unlock-vault (vault-id uint))
  (let
    (
      (vault (unwrap! (map-get? vaults { vault-id: vault-id }) err-not-found))
    )
    (asserts! (is-eq (get owner vault) tx-sender) err-unauthorized)
    (asserts! (is-eq (get state vault) state-locked) err-vault-locked)
    (map-set vaults
      { vault-id: vault-id }
      (merge vault { state: state-active })
    )
    (ok true)
  )
)

(define-public (verify-identity (identity principal) (expiry uint))
  (begin
    (asserts! (is-authorized-verifier tx-sender) err-unauthorized)
    (asserts! (> expiry stacks-block-height) err-vault-expired)
    (map-set identity-verifications
      { identity: identity }
      {
        verified: true,
        verifier: tx-sender,
        verified-at: stacks-block-height,
        expiry: expiry
      }
    )
    (ok true)
  )
)

(define-public (approve-release (vault-id uint))
  (let
    (
      (vault (unwrap! (map-get? vaults { vault-id: vault-id }) err-not-found))
      (auth (map-get? vault-authorizations { vault-id: vault-id, address: tx-sender }))
      (conditions (unwrap! (map-get? vault-conditions { vault-id: vault-id }) err-not-found))
    )
    (asserts! (is-eq (get release-condition vault) condition-multi-sig) err-condition-not-met)
    (asserts! (or (is-eq (get owner vault) tx-sender)
                  (and (is-some auth) (get can-release (unwrap-panic auth))))
              err-unauthorized)
    (asserts! (is-none (map-get? multi-sig-approvals { vault-id: vault-id, signer: tx-sender }))
              err-already-exists)
    (map-set multi-sig-approvals
      { vault-id: vault-id, signer: tx-sender }
      { approved: true, approved-at: stacks-block-height }
    )
    (map-set vault-conditions
      { vault-id: vault-id }
      (merge conditions { current-signatures: (+ (get current-signatures conditions) u1) })
    )
    (ok true)
  )
)

(define-public (release-funds (vault-id uint) (amount uint))
  (let
    (
      (vault (unwrap! (map-get? vaults { vault-id: vault-id }) err-not-found))
      (condition-met (if (is-eq (get release-condition vault) condition-time-lock)
                       (check-time-lock vault-id (get condition-value vault))
                       (if (is-eq (get release-condition vault) condition-identity-verified)
                         (is-identity-verified (get beneficiary vault))
                         (if (is-eq (get release-condition vault) condition-multi-sig)
                           (check-multi-sig vault-id)
                           true))))
    )
    (asserts! (is-eq (get beneficiary vault) tx-sender) err-unauthorized)
    (asserts! (not (is-eq (get state vault) state-released)) err-vault-locked)
    (asserts! condition-met err-condition-not-met)
    (asserts! (<= amount (get balance vault)) err-insufficient-balance)
    (let
      (
        (new-balance (- (get balance vault) amount))
        (new-released (+ (get released-amount vault) amount))
      )
      (map-set vaults
        { vault-id: vault-id }
        (merge vault {
          balance: new-balance,
          released-amount: new-released,
          state: (if (is-eq new-balance u0) state-released (get state vault))
        })
      )
      (var-set total-locked-value (- (var-get total-locked-value) amount))
      (ok amount)
    )
  )
)

(define-public (cancel-vault (vault-id uint))
  (let
    (
      (vault (unwrap! (map-get? vaults { vault-id: vault-id }) err-not-found))
    )
    (asserts! (is-eq (get owner vault) tx-sender) err-unauthorized)
    (asserts! (not (is-eq (get state vault) state-released)) err-vault-locked)
    (asserts! (is-eq (get released-amount vault) u0) err-vault-locked)
    (map-set vaults
      { vault-id: vault-id }
      (merge vault { state: state-cancelled })
    )
    (var-set total-locked-value (- (var-get total-locked-value) (get balance vault)))
    (ok (get balance vault))
  )
)

(define-public (grant-authorization (vault-id uint) (address principal) (can-release bool))
  (let
    (
      (vault (unwrap! (map-get? vaults { vault-id: vault-id }) err-not-found))
    )
    (asserts! (is-eq (get owner vault) tx-sender) err-unauthorized)
    (map-set vault-authorizations
      { vault-id: vault-id, address: address }
      { authorized: true, can-release: can-release }
    )
    (ok true)
  )
)

(define-public (revoke-authorization (vault-id uint) (address principal))
  (let
    (
      (vault (unwrap! (map-get? vaults { vault-id: vault-id }) err-not-found))
    )
    (asserts! (is-eq (get owner vault) tx-sender) err-unauthorized)
    (map-delete vault-authorizations { vault-id: vault-id, address: address })
    (ok true)
  )
)

(define-public (authorize-verifier (verifier principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (map-set authorized-verifiers
      { verifier: verifier }
      { authorized: true }
    )
    (ok true)
  )
)

(define-public (revoke-verifier (verifier principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (map-set authorized-verifiers
      { verifier: verifier }
      { authorized: false }
    )
    (ok true)
  )
)

(define-public (update-minimum-deposit (new-minimum uint))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (var-set minimum-deposit new-minimum)
    (ok true)
  )
)

;; read only functions
(define-read-only (get-vault (vault-id uint))
  (ok (map-get? vaults { vault-id: vault-id }))
)

(define-read-only (get-vault-conditions (vault-id uint))
  (ok (map-get? vault-conditions { vault-id: vault-id }))
)

(define-read-only (get-authorization (vault-id uint) (address principal))
  (ok (map-get? vault-authorizations { vault-id: vault-id, address: address }))
)

(define-read-only (get-identity-verification (identity principal))
  (ok (map-get? identity-verifications { identity: identity }))
)

(define-read-only (get-multi-sig-approval (vault-id uint) (signer principal))
  (ok (map-get? multi-sig-approvals { vault-id: vault-id, signer: signer }))
)

(define-read-only (get-user-vault (user principal) (index uint))
  (ok (map-get? user-vaults { user: user, index: index }))
)

(define-read-only (get-user-vault-count (user principal))
  (ok (default-to { count: u0 } (map-get? user-vault-count { user: user })))
)

(define-read-only (get-total-vaults)
  (ok (var-get total-vaults))
)

(define-read-only (get-total-locked-value)
  (ok (var-get total-locked-value))
)

(define-read-only (is-verifier-authorized (verifier principal))
  (ok (is-authorized-verifier verifier))
)


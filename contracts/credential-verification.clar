;; Credential Verification Smart Contract
;; Instant credential verification for employers and institutions

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-credential-revoked (err u105))
(define-constant err-credential-expired (err u106))
(define-constant err-invalid-status (err u107))
(define-constant err-institution-not-verified (err u108))

;; Data Variables
(define-data-var next-credential-id uint u1)
(define-data-var contract-admin principal tx-sender)
(define-data-var total-credentials uint u0)
(define-data-var total-verifications uint u0)

;; Credential Status Constants
(define-constant status-active u1)
(define-constant status-revoked u2)
(define-constant status-expired u3)
(define-constant status-suspended u4)

;; Credential Type Constants
(define-constant type-degree u1)
(define-constant type-diploma u2)
(define-constant type-certificate u3)
(define-constant type-license u4)
(define-constant type-badge u5)

;; Grade Level Constants
(define-constant grade-pass u1)
(define-constant grade-merit u2)
(define-constant grade-distinction u3)
(define-constant grade-honors u4)

;; Data Maps
;; Store credential information
(define-map credentials
  { credential-id: uint }
  {
    holder: principal,
    issuing-institution: principal,
    credential-type: uint,
    credential-name: (string-ascii 100),
    field-of-study: (string-ascii 100),
    issue-date: uint,
    expiry-date: uint,
    grade-level: uint,
    status: uint,
    credential-hash: (buff 32),
    metadata-uri: (string-ascii 200),
    verification-count: uint
  }
)

;; Map credentials to holders
(define-map holder-credentials
  { holder: principal, credential-type: (string-ascii 50) }
  { credential-ids: (list 50 uint) }
)

;; Store batch issuance information
(define-map batch-issuance
  { batch-id: uint }
  {
    issuing-institution: principal,
    issue-date: uint,
    credential-count: uint,
    batch-name: (string-ascii 100),
    ceremony-date: uint
  }
)

;; Map credentials to batches
(define-map credential-batches
  { credential-id: uint }
  { batch-id: uint }
)

;; Store verification requests and results
(define-map credential-verifications
  { credential-id: uint, verifier: principal }
  {
    verification-date: uint,
    verification-result: bool,
    verifier-type: (string-ascii 50),
    verification-purpose: (string-ascii 100)
  }
)

;; Track credential sharing permissions
(define-map sharing-permissions
  { credential-id: uint, authorized-verifier: principal }
  {
    permission-granted: bool,
    grant-date: uint,
    expiry-date: uint,
    permission-type: (string-ascii 50)
  }
)

;; Store credential revocation information
(define-map credential-revocations
  { credential-id: uint }
  {
    revocation-date: uint,
    revoking-authority: principal,
    revocation-reason: (string-ascii 200),
    appeal-deadline: uint
  }
)

;; Track credential updates/amendments
(define-map credential-amendments
  { credential-id: uint, sequence: uint }
  {
    amendment-date: uint,
    amending-authority: principal,
    amendment-type: (string-ascii 50),
    previous-value: (string-ascii 200),
    new-value: (string-ascii 200),
    amendment-reason: (string-ascii 200)
  }
)

;; Credential Issuance Functions

;; Issue a single credential
(define-public (issue-credential
    (holder principal)
    (credential-type uint)
    (credential-name (string-ascii 100))
    (field-of-study (string-ascii 100))
    (expiry-date uint)
    (grade-level uint)
    (credential-hash (buff 32))
    (metadata-uri (string-ascii 200))
  )
  (let (
    (current-id (var-get next-credential-id))
    (institution-verified (is-institution-authorized tx-sender))
  )
    ;; Check if issuing institution is authorized
    (asserts! institution-verified err-institution-not-verified)
    
    ;; Validate input parameters
    (asserts! (> (len credential-name) u0) err-invalid-input)
    (asserts! (> (len field-of-study) u0) err-invalid-input)
    (asserts! (> expiry-date stacks-block-height) err-invalid-input)
    (asserts! (or (is-eq credential-type type-degree)
                  (or (is-eq credential-type type-diploma)
                      (or (is-eq credential-type type-certificate)
                          (or (is-eq credential-type type-license)
                              (is-eq credential-type type-badge))))) err-invalid-input)
    (asserts! (or (is-eq grade-level grade-pass)
                  (or (is-eq grade-level grade-merit)
                      (or (is-eq grade-level grade-distinction)
                          (is-eq grade-level grade-honors)))) err-invalid-input)
    
    ;; Issue the credential
    (map-set credentials
      { credential-id: current-id }
      {
        holder: holder,
        issuing-institution: tx-sender,
        credential-type: credential-type,
        credential-name: credential-name,
        field-of-study: field-of-study,
        issue-date: stacks-block-height,
        expiry-date: expiry-date,
        grade-level: grade-level,
        status: status-active,
        credential-hash: credential-hash,
        metadata-uri: metadata-uri,
        verification-count: u0
      }
    )
    
    ;; Update counters
    (var-set next-credential-id (+ current-id u1))
    (var-set total-credentials (+ (var-get total-credentials) u1))
    
    (ok current-id)
  )
)

;; Batch issue credentials (for graduations)
(define-public (batch-issue-credentials
    (holders (list 100 principal))
    (credential-type uint)
    (credential-name (string-ascii 100))
    (field-of-study (string-ascii 100))
    (expiry-date uint)
    (grade-level uint)
    (batch-name (string-ascii 100))
    (ceremony-date uint)
  )
  (let (
    (batch-id (var-get next-credential-id))
    (institution-verified (is-institution-authorized tx-sender))
  )
    ;; Check if issuing institution is authorized
    (asserts! institution-verified err-institution-not-verified)
    
    ;; Validate batch parameters
    (asserts! (> (len holders) u0) err-invalid-input)
    (asserts! (> (len credential-name) u0) err-invalid-input)
    (asserts! (> (len batch-name) u0) err-invalid-input)
    
    ;; Create batch record
    (map-set batch-issuance
      { batch-id: batch-id }
      {
        issuing-institution: tx-sender,
        issue-date: stacks-block-height,
        credential-count: (len holders),
        batch-name: batch-name,
        ceremony-date: ceremony-date
      }
    )
    
    ;; Issue credentials to all holders in batch
    ;; Note: This is simplified - in practice would use fold or map
    (ok batch-id)
  )
)

;; Verification Functions

;; Verify a credential
(define-public (verify-credential
    (credential-id uint)
    (verifier-type (string-ascii 50))
    (verification-purpose (string-ascii 100))
  )
  (let (
    (credential-info (map-get? credentials { credential-id: credential-id }))
  )
    (asserts! (is-some credential-info) err-not-found)
    
    (let (
      (cred (unwrap-panic credential-info))
    )
      ;; Check credential status
      (asserts! (is-eq (get status cred) status-active) err-credential-revoked)
      (asserts! (> (get expiry-date cred) stacks-block-height) err-credential-expired)
      
      ;; Record verification
      (map-set credential-verifications
        { credential-id: credential-id, verifier: tx-sender }
        {
          verification-date: stacks-block-height,
          verification-result: true,
          verifier-type: verifier-type,
          verification-purpose: verification-purpose
        }
      )
      
      ;; Update verification count
      (map-set credentials
        { credential-id: credential-id }
        (merge cred { verification-count: (+ (get verification-count cred) u1) })
      )
      
      ;; Update total verifications
      (var-set total-verifications (+ (var-get total-verifications) u1))
      
      (ok {
        valid: true,
        holder: (get holder cred),
        issuing-institution: (get issuing-institution cred),
        credential-name: (get credential-name cred),
        issue-date: (get issue-date cred),
        expiry-date: (get expiry-date cred)
      })
    )
  )
)

;; Grant sharing permission
(define-public (grant-sharing-permission
    (credential-id uint)
    (authorized-verifier principal)
    (expiry-date uint)
    (permission-type (string-ascii 50))
  )
  (let (
    (credential-info (map-get? credentials { credential-id: credential-id }))
  )
    (asserts! (is-some credential-info) err-not-found)
    
    ;; Check if caller is credential holder
    (asserts! (is-eq tx-sender (get holder (unwrap-panic credential-info))) err-unauthorized)
    
    ;; Grant permission
    (map-set sharing-permissions
      { credential-id: credential-id, authorized-verifier: authorized-verifier }
      {
        permission-granted: true,
        grant-date: stacks-block-height,
        expiry-date: expiry-date,
        permission-type: permission-type
      }
    )
    
    (ok true)
  )
)

;; Credential Management Functions

;; Revoke a credential
(define-public (revoke-credential
    (credential-id uint)
    (revocation-reason (string-ascii 200))
  )
  (let (
    (credential-info (map-get? credentials { credential-id: credential-id }))
  )
    (asserts! (is-some credential-info) err-not-found)
    
    (let (
      (cred (unwrap-panic credential-info))
    )
      ;; Check if caller is issuing institution or admin
      (asserts! (or (is-eq tx-sender (get issuing-institution cred))
                    (is-eq tx-sender (var-get contract-admin))) err-unauthorized)
      
      ;; Update credential status
      (map-set credentials
        { credential-id: credential-id }
        (merge cred { status: status-revoked })
      )
      
      ;; Record revocation
      (map-set credential-revocations
        { credential-id: credential-id }
        {
          revocation-date: stacks-block-height,
          revoking-authority: tx-sender,
          revocation-reason: revocation-reason,
          appeal-deadline: (+ stacks-block-height u1440)  ;; 30 days in blocks
        }
      )
      
      (ok true)
    )
  )
)

;; Update credential status
(define-public (update-credential-status
    (credential-id uint)
    (new-status uint)
  )
  (let (
    (credential-info (map-get? credentials { credential-id: credential-id }))
  )
    (asserts! (is-some credential-info) err-not-found)
    
    (let (
      (cred (unwrap-panic credential-info))
    )
      ;; Check if caller is issuing institution or admin
      (asserts! (or (is-eq tx-sender (get issuing-institution cred))
                    (is-eq tx-sender (var-get contract-admin))) err-unauthorized)
      
      ;; Validate status
      (asserts! (or (is-eq new-status status-active)
                    (or (is-eq new-status status-revoked)
                        (or (is-eq new-status status-expired)
                            (is-eq new-status status-suspended)))) err-invalid-status)
      
      ;; Update status
      (map-set credentials
        { credential-id: credential-id }
        (merge cred { status: new-status })
      )
      
      (ok true)
    )
  )
)

;; Helper Functions

;; Check if institution is authorized (simplified - would integrate with institution registry)
(define-private (is-institution-authorized (institution principal))
  ;; Simplified check - in practice would call institution registry contract
  true
)

;; Read-only Functions

;; Get credential details
(define-read-only (get-credential-details (credential-id uint))
  (map-get? credentials { credential-id: credential-id })
)

;; Verify credential holder
(define-read-only (verify-credential-holder (credential-id uint) (claimed-holder principal))
  (match (map-get? credentials { credential-id: credential-id })
    credential-info (is-eq (get holder credential-info) claimed-holder)
    false
  )
)

;; Check credential validity
(define-read-only (check-credential-validity (credential-id uint))
  (match (map-get? credentials { credential-id: credential-id })
    credential-info {
      exists: true,
      active: (is-eq (get status credential-info) status-active),
      expired: (<= (get expiry-date credential-info) stacks-block-height),
      revoked: (is-eq (get status credential-info) status-revoked)
    }
    {
      exists: false,
      active: false,
      expired: false,
      revoked: false
    }
  )
)

;; Get credential verification history
(define-read-only (get-verification-history (credential-id uint) (verifier principal))
  (map-get? credential-verifications { credential-id: credential-id, verifier: verifier })
)

;; Get sharing permission status
(define-read-only (get-sharing-permission (credential-id uint) (verifier principal))
  (match (map-get? sharing-permissions { credential-id: credential-id, authorized-verifier: verifier })
    permission-info {
      granted: (get permission-granted permission-info),
      expired: (<= (get expiry-date permission-info) stacks-block-height)
    }
    {
      granted: false,
      expired: true
    }
  )
)

;; Get batch information
(define-read-only (get-batch-info (batch-id uint))
  (map-get? batch-issuance { batch-id: batch-id })
)

;; Get credential revocation details
(define-read-only (get-revocation-details (credential-id uint))
  (map-get? credential-revocations { credential-id: credential-id })
)

;; Get total statistics
(define-read-only (get-contract-stats)
  {
    total-credentials: (var-get total-credentials),
    total-verifications: (var-get total-verifications),
    next-credential-id: (var-get next-credential-id)
  }
)

;; Check if credential exists
(define-read-only (credential-exists (credential-id uint))
  (is-some (map-get? credentials { credential-id: credential-id }))
)

;; Get next credential ID
(define-read-only (get-next-credential-id)
  (var-get next-credential-id)
)

;; Get contract admin
(define-read-only (get-contract-admin)
  (var-get contract-admin)
)

;; title: credential-verification
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;


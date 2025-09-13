;; Institution Registry Smart Contract
;; Verified educational institution and certification body registration

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-not-verified (err u105))
(define-constant err-invalid-status (err u106))

;; Data Variables
(define-data-var next-institution-id uint u1)
(define-data-var contract-admin principal tx-sender)
(define-data-var total-institutions uint u0)

;; Institution Status Constants
(define-constant status-pending u1)
(define-constant status-verified u2)
(define-constant status-suspended u3)
(define-constant status-revoked u4)

;; Institution Type Constants
(define-constant type-university u1)
(define-constant type-college u2)
(define-constant type-certification-body u3)
(define-constant type-online-platform u4)
(define-constant type-training-center u5)

;; Data Maps
;; Store institution information
(define-map institutions
  { institution-id: uint }
  {
    name: (string-ascii 100),
    principal-address: principal,
    institution-type: uint,
    country: (string-ascii 50),
    accreditation-body: (string-ascii 100),
    registration-date: uint,
    verification-date: uint,
    status: uint,
    reputation-score: uint,
    credentials-issued: uint,
    website: (string-ascii 200),
    contact-email: (string-ascii 100)
  }
)

;; Map institution principals to IDs
(define-map institution-principals
  { principal-address: principal }
  { institution-id: uint }
)

;; Map to track authorized verifiers (accreditation bodies)
(define-map authorized-verifiers
  { verifier: principal }
  {
    authorized: bool,
    verifier-name: (string-ascii 100),
    authorization-date: uint,
    credentials-verified: uint
  }
)

;; Store credential types that institutions can issue
(define-map institution-credential-types
  { institution-id: uint, credential-type: (string-ascii 50) }
  {
    authorized: bool,
    authorization-date: uint,
    authorizing-verifier: principal
  }
)

;; Track accreditation history
(define-map accreditation-history
  { institution-id: uint, sequence: uint }
  {
    action: (string-ascii 50),
    previous-status: uint,
    new-status: uint,
    verifier: principal,
    action-date: uint,
    notes: (string-ascii 200)
  }
)

;; Map to store institution ratings and reviews
(define-map institution-ratings
  { institution-id: uint, reviewer: principal }
  {
    rating: uint,
    review-date: uint,
    verified-interaction: bool
  }
)

;; Administrative Functions

;; Add authorized verifier (accreditation body)
(define-public (add-authorized-verifier (verifier principal) (verifier-name (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) err-owner-only)
    (asserts! (> (len verifier-name) u0) err-invalid-input)
    (ok (map-set authorized-verifiers
      { verifier: verifier }
      {
        authorized: true,
        verifier-name: verifier-name,
        authorization-date: stacks-block-height,
        credentials-verified: u0
      }
    ))
  )
)

;; Remove authorized verifier
(define-public (remove-authorized-verifier (verifier principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-admin)) err-owner-only)
    (ok (map-set authorized-verifiers
      { verifier: verifier }
      {
        authorized: false,
        verifier-name: "",
        authorization-date: stacks-block-height,
        credentials-verified: u0
      }
    ))
  )
)

;; Institution Registration Functions

;; Register a new educational institution
(define-public (register-institution 
    (name (string-ascii 100))
    (institution-type uint)
    (country (string-ascii 50))
    (accreditation-body (string-ascii 100))
    (website (string-ascii 200))
    (contact-email (string-ascii 100))
  )
  (let (
    (current-id (var-get next-institution-id))
    (existing-registration (map-get? institution-principals { principal-address: tx-sender }))
  )
    ;; Check if institution is already registered
    (asserts! (is-none existing-registration) err-already-exists)
    
    ;; Validate input parameters
    (asserts! (> (len name) u0) err-invalid-input)
    (asserts! (> (len country) u0) err-invalid-input)
    (asserts! (> (len accreditation-body) u0) err-invalid-input)
    (asserts! (or (is-eq institution-type type-university)
                  (or (is-eq institution-type type-college)
                      (or (is-eq institution-type type-certification-body)
                          (or (is-eq institution-type type-online-platform)
                              (is-eq institution-type type-training-center))))) err-invalid-input)
    
    ;; Register the institution
    (map-set institutions
      { institution-id: current-id }
      {
        name: name,
        principal-address: tx-sender,
        institution-type: institution-type,
        country: country,
        accreditation-body: accreditation-body,
        registration-date: stacks-block-height,
        verification-date: u0,
        status: status-pending,
        reputation-score: u50,
        credentials-issued: u0,
        website: website,
        contact-email: contact-email
      }
    )
    
    ;; Map principal to institution ID
    (map-set institution-principals
      { principal-address: tx-sender }
      { institution-id: current-id }
    )
    
    ;; Record registration in history
    (map-set accreditation-history
      { institution-id: current-id, sequence: u0 }
      {
        action: "registered",
        previous-status: u0,
        new-status: status-pending,
        verifier: tx-sender,
        action-date: stacks-block-height,
        notes: "Institution registration submitted"
      }
    )
    
    ;; Update counters
    (var-set next-institution-id (+ current-id u1))
    (var-set total-institutions (+ (var-get total-institutions) u1))
    (ok current-id)
  )
)

;; Verification Functions

;; Verify an institution (only authorized verifiers)
(define-public (verify-institution (institution-id uint) (notes (string-ascii 200)))
  (let (
    (institution-info (map-get? institutions { institution-id: institution-id }))
    (verifier-auth (map-get? authorized-verifiers { verifier: tx-sender }))
  )
    ;; Check verifier authorization
    (asserts! (is-some verifier-auth) err-unauthorized)
    (asserts! (get authorized (unwrap-panic verifier-auth)) err-unauthorized)
    
    ;; Check institution exists and is pending
    (asserts! (is-some institution-info) err-not-found)
    (asserts! (is-eq (get status (unwrap-panic institution-info)) status-pending) err-invalid-status)
    
    ;; Update institution status
    (map-set institutions
      { institution-id: institution-id }
      (merge (unwrap-panic institution-info)
        {
          status: status-verified,
          verification-date: stacks-block-height
        }
      )
    )
    
    ;; Record verification in history
    (let (
      (history-count (get-history-count institution-id))
    )
      (map-set accreditation-history
        { institution-id: institution-id, sequence: history-count }
        {
          action: "verified",
          previous-status: status-pending,
          new-status: status-verified,
          verifier: tx-sender,
          action-date: stacks-block-height,
          notes: notes
        }
      )
    )
    
    ;; Update verifier stats
    (map-set authorized-verifiers
      { verifier: tx-sender }
      (merge (unwrap-panic verifier-auth)
        { credentials-verified: (+ (get credentials-verified (unwrap-panic verifier-auth)) u1) }
      )
    )
    
    (ok true)
  )
)

;; Suspend institution
(define-public (suspend-institution (institution-id uint) (notes (string-ascii 200)))
  (let (
    (institution-info (map-get? institutions { institution-id: institution-id }))
    (verifier-auth (map-get? authorized-verifiers { verifier: tx-sender }))
  )
    ;; Check authorization
    (asserts! (or (is-eq tx-sender (var-get contract-admin))
                  (and (is-some verifier-auth) (get authorized (unwrap-panic verifier-auth)))) err-unauthorized)
    
    ;; Check institution exists
    (asserts! (is-some institution-info) err-not-found)
    
    (let (
      (current-status (get status (unwrap-panic institution-info)))
    )
      ;; Update institution status
      (map-set institutions
        { institution-id: institution-id }
        (merge (unwrap-panic institution-info) { status: status-suspended })
      )
      
      ;; Record suspension in history
      (let (
        (history-count (get-history-count institution-id))
      )
        (map-set accreditation-history
          { institution-id: institution-id, sequence: history-count }
          {
            action: "suspended",
            previous-status: current-status,
            new-status: status-suspended,
            verifier: tx-sender,
            action-date: stacks-block-height,
            notes: notes
          }
        )
      )
    )
    
    (ok true)
  )
)

;; Grant credential authority to institution
(define-public (grant-credential-authority 
    (institution-id uint)
    (credential-type (string-ascii 50))
  )
  (let (
    (institution-info (map-get? institutions { institution-id: institution-id }))
    (verifier-auth (map-get? authorized-verifiers { verifier: tx-sender }))
  )
    ;; Check verifier authorization
    (asserts! (is-some verifier-auth) err-unauthorized)
    (asserts! (get authorized (unwrap-panic verifier-auth)) err-unauthorized)
    
    ;; Check institution exists and is verified
    (asserts! (is-some institution-info) err-not-found)
    (asserts! (is-eq (get status (unwrap-panic institution-info)) status-verified) err-not-verified)
    
    ;; Validate credential type
    (asserts! (> (len credential-type) u0) err-invalid-input)
    
    ;; Grant credential authority
    (map-set institution-credential-types
      { institution-id: institution-id, credential-type: credential-type }
      {
        authorized: true,
        authorization-date: stacks-block-height,
        authorizing-verifier: tx-sender
      }
    )
    
    (ok true)
  )
)

;; Update institution profile
(define-public (update-institution-profile 
    (website (string-ascii 200))
    (contact-email (string-ascii 100))
  )
  (let (
    (institution-lookup (map-get? institution-principals { principal-address: tx-sender }))
  )
    (asserts! (is-some institution-lookup) err-not-found)
    
    (let (
      (institution-id (get institution-id (unwrap-panic institution-lookup)))
      (institution-info (map-get? institutions { institution-id: institution-id }))
    )
      (asserts! (is-some institution-info) err-not-found)
      
      ;; Update profile
      (map-set institutions
        { institution-id: institution-id }
        (merge (unwrap-panic institution-info)
          {
            website: website,
            contact-email: contact-email
          }
        )
      )
      
      (ok true)
    )
  )
)

;; Rate institution
(define-public (rate-institution (institution-id uint) (rating uint))
  (let (
    (institution-info (map-get? institutions { institution-id: institution-id }))
  )
    ;; Check institution exists
    (asserts! (is-some institution-info) err-not-found)
    
    ;; Validate rating (1-100)
    (asserts! (and (>= rating u1) (<= rating u100)) err-invalid-input)
    
    ;; Record rating
    (map-set institution-ratings
      { institution-id: institution-id, reviewer: tx-sender }
      {
        rating: rating,
        review-date: stacks-block-height,
        verified-interaction: false  ;; Could be enhanced to check actual interactions
      }
    )
    
    (ok true)
  )
)

;; Helper Functions

;; Get history count for an institution
(define-private (get-history-count (institution-id uint))
  ;; Simplified - in practice would iterate through all sequences
  u1
)

;; Read-only Functions

;; Get institution information
(define-read-only (get-institution-info (institution-id uint))
  (map-get? institutions { institution-id: institution-id })
)

;; Get institution by principal
(define-read-only (get-institution-by-principal (principal-address principal))
  (match (map-get? institution-principals { principal-address: principal-address })
    institution-lookup (map-get? institutions { institution-id: (get institution-id institution-lookup) })
    none
  )
)

;; Check if institution is verified
(define-read-only (is-institution-verified (institution-id uint))
  (match (map-get? institutions { institution-id: institution-id })
    institution-info (is-eq (get status institution-info) status-verified)
    false
  )
)

;; Check if verifier is authorized
(define-read-only (is-verifier-authorized (verifier principal))
  (match (map-get? authorized-verifiers { verifier: verifier })
    verifier-info (get authorized verifier-info)
    false
  )
)

;; Get credential authority status
(define-read-only (has-credential-authority (institution-id uint) (credential-type (string-ascii 50)))
  (match (map-get? institution-credential-types { institution-id: institution-id, credential-type: credential-type })
    authority-info (get authorized authority-info)
    false
  )
)

;; Get accreditation history
(define-read-only (get-accreditation-history (institution-id uint) (sequence uint))
  (map-get? accreditation-history { institution-id: institution-id, sequence: sequence })
)

;; Get institution rating
(define-read-only (get-institution-rating (institution-id uint) (reviewer principal))
  (map-get? institution-ratings { institution-id: institution-id, reviewer: reviewer })
)

;; Get total institutions
(define-read-only (get-total-institutions)
  (var-get total-institutions)
)

;; Get next institution ID
(define-read-only (get-next-institution-id)
  (var-get next-institution-id)
)

;; Get contract admin
(define-read-only (get-contract-admin)
  (var-get contract-admin)
)

;; Get verifier info
(define-read-only (get-verifier-info (verifier principal))
  (map-get? authorized-verifiers { verifier: verifier })
)

;; title: institution-registry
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


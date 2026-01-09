;; CredMed - Decentralized Health Credential Verification System
;; A comprehensive smart contract for verifying healthcare professional credentials
;; Enables secure, transparent verification of doctors, nurses, and healthcare providers

;; ===========================================
;; ERROR CONSTANTS
;; ===========================================

(define-constant ERR_UNAUTHORIZED (err u1))
(define-constant ERR_NOT_FOUND (err u2))
(define-constant ERR_INVALID_CREDENTIAL (err u3))
(define-constant ERR_ALREADY_EXISTS (err u4))
(define-constant ERR_EXPIRED (err u5))
(define-constant ERR_SUSPENDED (err u6))
(define-constant ERR_REVOKED (err u7))
(define-constant ERR_INVALID_INSTITUTION (err u8))
(define-constant ERR_INVALID_STATUS (err u9))
(define-constant ERR_INVALID_DATE (err u10))

;; ===========================================
;; STATUS CONSTANTS
;; ===========================================

(define-constant STATUS_PENDING u0)
(define-constant STATUS_VERIFIED u1)
(define-constant STATUS_SUSPENDED u2)
(define-constant STATUS_REVOKED u3)
(define-constant STATUS_EXPIRED u4)

;; ===========================================
;; CREDENTIAL TYPE CONSTANTS
;; ===========================================

(define-constant CREDENTIAL_MEDICAL_LICENSE u1)
(define-constant CREDENTIAL_NURSING_LICENSE u2)
(define-constant CREDENTIAL_SPECIALTY_CERT u3)
(define-constant CREDENTIAL_BOARD_CERT u4)
(define-constant CREDENTIAL_PHARMACY_LICENSE u5)
(define-constant CREDENTIAL_DENTISTRY_LICENSE u6)

;; ===========================================
;; DATA VARIABLES
;; ===========================================

(define-data-var contract-owner principal tx-sender)
(define-data-var total-credentials uint u0)
(define-data-var total-institutions uint u0)
(define-data-var total-verifications uint u0)

;; ===========================================
;; DATA MAPS
;; ===========================================

;; Healthcare Professional Credentials
(define-map credentials
  { credential-id: uint }
  {
    professional: principal,
    credential-type: uint,
    license-number: (string-ascii 50),
    issuing-authority: (string-ascii 100),
    issue-date: uint,
    expiry-date: uint,
    specialization: (string-ascii 100),
    status: uint,
    verification-count: uint,
    created-at: uint,
    updated-at: uint
  }
)

;; Authorized Institutions
(define-map institutions
  { institution-id: uint }
  {
    name: (string-ascii 200),
    institution-type: (string-ascii 50),
    authorizer: principal,
    is-active: bool,
    verification-power: uint,
    created-at: uint,
    total-verifications: uint
  }
)

;; Credential Verifications
(define-map verifications
  { verification-id: uint }
  {
    credential-id: uint,
    institution-id: uint,
    verifier: principal,
    verification-date: uint,
    verification-notes: (string-ascii 500),
    is-valid: bool
  }
)

;; Professional Profiles
(define-map professional-profiles
  { professional: principal }
  {
    full-name: (string-ascii 100),
    email-hash: (buff 32),
    total-credentials: uint,
    verified-credentials: uint,
    profile-created: uint,
    last-updated: uint
  }
)

;; Institution Authorization
(define-map institution-authorizers
  { authorizer: principal }
  { is-authorized: bool, authorized-at: uint }
)

;; Professional to Credential Mapping
(define-map professional-credentials
  { professional: principal, index: uint }
  { credential-id: uint }
)

;; ===========================================
;; PRIVATE HELPER FUNCTIONS
;; ===========================================

(define-private (is-contract-owner (caller principal))
  (is-eq caller (var-get contract-owner))
)

(define-private (is-authorized-institution (institution-id uint))
  (match (map-get? institutions { institution-id: institution-id })
    institution (get is-active institution)
    false
  )
)

(define-private (is-valid-status (status uint))
  (or (is-eq status STATUS_PENDING)
      (or (is-eq status STATUS_VERIFIED)
          (or (is-eq status STATUS_SUSPENDED)
              (or (is-eq status STATUS_REVOKED)
                  (is-eq status STATUS_EXPIRED)
              )
          )
      )
  )
)

(define-private (is-expired (expiry-date uint))
  (> stacks-block-height expiry-date)
)

(define-private (increment-credential-counter)
  (let ((current-count (var-get total-credentials)))
    (var-set total-credentials (+ current-count u1))
    (+ current-count u1)
  )
)

(define-private (increment-institution-counter)
  (let ((current-count (var-get total-institutions)))
    (var-set total-institutions (+ current-count u1))
    (+ current-count u1)
  )
)

(define-private (increment-verification-counter)
  (let ((current-count (var-get total-verifications)))
    (var-set total-verifications (+ current-count u1))
    (+ current-count u1)
  )
)

;; ===========================================
;; PUBLIC FUNCTIONS
;; ===========================================

;; Register a new healthcare credential
(define-public (register-credential
  (credential-type uint)
  (license-number (string-ascii 50))
  (issuing-authority (string-ascii 100))
  (issue-date uint)
  (expiry-date uint)
  (specialization (string-ascii 100))
)
  (let 
    (
      (credential-id (increment-credential-counter))
      (professional tx-sender)
    )
    ;; Validate inputs
    (asserts! (> expiry-date issue-date) ERR_INVALID_DATE)
    (asserts! (> expiry-date stacks-block-height) ERR_EXPIRED)
    
    ;; Create credential record
    (map-set credentials
      { credential-id: credential-id }
      {
        professional: professional,
        credential-type: credential-type,
        license-number: license-number,
        issuing-authority: issuing-authority,
        issue-date: issue-date,
        expiry-date: expiry-date,
        specialization: specialization,
        status: STATUS_PENDING,
        verification-count: u0,
        created-at: stacks-block-height,
        updated-at: stacks-block-height
      }
    )
    
    ;; Update or create professional profile
    (match (map-get? professional-profiles { professional: professional })
      existing-profile
        (map-set professional-profiles
          { professional: professional }
          (merge existing-profile {
            total-credentials: (+ (get total-credentials existing-profile) u1),
            last-updated: stacks-block-height
          })
        )
      ;; Create new profile
      (map-set professional-profiles
        { professional: professional }
        {
          full-name: "",
          email-hash: 0x00000000000000000000000000000000,
          total-credentials: u1,
          verified-credentials: u0,
          profile-created: stacks-block-height,
          last-updated: stacks-block-height
        }
      )
    )
    
    ;; Map credential to professional
    (map-set professional-credentials
      { 
        professional: professional, 
        index: (match (map-get? professional-profiles { professional: professional })
          profile (get total-credentials profile)
          u1
        )
      }
      { credential-id: credential-id }
    )
    
    (ok credential-id)
  )
)

;; Verify a credential (only authorized institutions)
(define-public (verify-credential
  (credential-id uint)
  (institution-id uint)
  (verification-notes (string-ascii 500))
  (is-valid bool)
)
  (let
    (
      (verification-id (increment-verification-counter))
      (verifier tx-sender)
    )
    ;; Check if institution is authorized
    (asserts! (is-authorized-institution institution-id) ERR_INVALID_INSTITUTION)
    
    ;; Check if credential exists
    (match (map-get? credentials { credential-id: credential-id })
      credential
        (begin
          ;; Create verification record
          (map-set verifications
            { verification-id: verification-id }
            {
              credential-id: credential-id,
              institution-id: institution-id,
              verifier: verifier,
              verification-date: stacks-block-height,
              verification-notes: verification-notes,
              is-valid: is-valid
            }
          )
          
          ;; Update credential status and verification count
          (map-set credentials
            { credential-id: credential-id }
            (merge credential {
              status: (if is-valid STATUS_VERIFIED STATUS_SUSPENDED),
              verification-count: (+ (get verification-count credential) u1),
              updated-at: stacks-block-height
            })
          )
          
          ;; Update professional profile if verified
          (if is-valid
            (match (map-get? professional-profiles { professional: (get professional credential) })
              profile
                (map-set professional-profiles
                  { professional: (get professional credential) }
                  (merge profile {
                    verified-credentials: (+ (get verified-credentials profile) u1),
                    last-updated: stacks-block-height
                  })
                )
              false
            )
            true
          )
          
          ;; Update institution verification count
          (match (map-get? institutions { institution-id: institution-id })
            institution
              (map-set institutions
                { institution-id: institution-id }
                (merge institution {
                  total-verifications: (+ (get total-verifications institution) u1)
                })
              )
            false
          )
          
          (ok verification-id)
        )
      ERR_NOT_FOUND
    )
  )
)

;; Add authorized institution (only contract owner)
(define-public (add-institution
  (name (string-ascii 200))
  (institution-type (string-ascii 50))
  (verification-power uint)
)
  (let
    (
      (institution-id (increment-institution-counter))
      (authorizer tx-sender)
    )
    ;; Only contract owner can add institutions
    (asserts! (is-contract-owner tx-sender) ERR_UNAUTHORIZED)
    
    (map-set institutions
      { institution-id: institution-id }
      {
        name: name,
        institution-type: institution-type,
        authorizer: authorizer,
        is-active: true,
        verification-power: verification-power,
        created-at: stacks-block-height,
        total-verifications: u0
      }
    )
    
    (ok institution-id)
  )
)

;; Update credential status (professional or contract owner)
(define-public (update-credential-status
  (credential-id uint)
  (new-status uint)
)
  (match (map-get? credentials { credential-id: credential-id })
    credential
      (begin
        ;; Check authorization
        (asserts! (or (is-eq tx-sender (get professional credential))
                     (is-contract-owner tx-sender)) ERR_UNAUTHORIZED)
        
        ;; Validate status
        (asserts! (is-valid-status new-status) ERR_INVALID_STATUS)
        
        ;; Update credential
        (map-set credentials
          { credential-id: credential-id }
          (merge credential {
            status: new-status,
            updated-at: stacks-block-height
          })
        )
        
        (ok true)
      )
    ERR_NOT_FOUND
  )
)

;; Update professional profile
(define-public (update-professional-profile
  (full-name (string-ascii 100))
  (email-hash (buff 32))
)
  (let
    (
      (professional tx-sender)
    )
    (match (map-get? professional-profiles { professional: professional })
      existing-profile
        (begin
          (map-set professional-profiles
            { professional: professional }
            (merge existing-profile {
              full-name: full-name,
              email-hash: email-hash,
              last-updated: stacks-block-height
            })
          )
          (ok true)
        )
      ;; Create new profile if doesn't exist
      (begin
        (map-set professional-profiles
          { professional: professional }
          {
            full-name: full-name,
            email-hash: email-hash,
            total-credentials: u0,
            verified-credentials: u0,
            profile-created: stacks-block-height,
            last-updated: stacks-block-height
          }
        )
        (ok true)
      )
    )
  )
)

;; ===========================================
;; READ-ONLY FUNCTIONS
;; ===========================================

;; Get credential details
(define-read-only (get-credential (credential-id uint))
  (map-get? credentials { credential-id: credential-id })
)

;; Check if credential is valid and not expired
(define-read-only (is-credential-valid (credential-id uint))
  (match (map-get? credentials { credential-id: credential-id })
    credential
      (and
        (is-eq (get status credential) STATUS_VERIFIED)
        (not (is-expired (get expiry-date credential)))
      )
    false
  )
)

;; Get institution information
(define-read-only (get-institution-info (institution-id uint))
  (map-get? institutions { institution-id: institution-id })
)

;; Get professional profile
(define-read-only (get-professional-profile (professional principal))
  (map-get? professional-profiles { professional: professional })
)

;; Get verification details
(define-read-only (get-verification (verification-id uint))
  (map-get? verifications { verification-id: verification-id })
)

;; Get credential status
(define-read-only (get-credential-status (credential-id uint))
  (match (map-get? credentials { credential-id: credential-id })
    credential (ok (get status credential))
    ERR_NOT_FOUND
  )
)

;; Get total credentials count
(define-read-only (get-total-credentials)
  (var-get total-credentials)
)

;; Get total institutions count
(define-read-only (get-total-institutions)
  (var-get total-institutions)
)

;; Get total verifications count
(define-read-only (get-total-verifications)
  (var-get total-verifications)
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (var-get contract-owner)
)

;; Check if professional has valid credentials
(define-read-only (has-valid-credentials (professional principal))
  (match (map-get? professional-profiles { professional: professional })
    profile (> (get verified-credentials profile) u0)
    false
  )
)

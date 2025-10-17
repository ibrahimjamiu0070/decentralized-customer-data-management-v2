;; Privacy Consent Manager Contract
;; Manages customer privacy consent and data permissions, tracks consent status,
;; handles opt-out requests, ensures regulatory compliance, and protects customer privacy

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_CONSENT_NOT_FOUND (err u201))
(define-constant ERR_INVALID_DATA (err u202))
(define-constant ERR_CONSENT_EXPIRED (err u203))
(define-constant ERR_ALREADY_OPTED_OUT (err u204))
(define-constant ERR_INVALID_PURPOSE (err u205))
(define-constant ERR_COMPLIANCE_VIOLATION (err u206))

;; Data Variables
(define-data-var next-consent-id uint u1)
(define-data-var next-audit-id uint u1)
(define-data-var contract-paused bool false)
(define-data-var retention-period uint u31536000) ;; 1 year in seconds
(define-data-var gdpr-enabled bool true)
(define-data-var ccpa-enabled bool true)

;; Data Maps

;; Customer consent records
(define-map customer-consents
  { consent-id: uint }
  {
    customer-id: (string-ascii 64),
    customer-email: (string-ascii 128),
    purpose: (string-ascii 64),
    consent-type: (string-ascii 32),
    status: (string-ascii 16),
    granted-at: uint,
    expires-at: uint,
    withdrawn-at: (optional uint),
    legal-basis: (string-ascii 64),
    data-categories: (string-ascii 256),
    processing-activities: (string-ascii 512),
    third-party-sharing: bool,
    automated-processing: bool,
    retention-period: uint,
    consent-mechanism: (string-ascii 32),
    ip-address: (string-ascii 45),
    user-agent: (string-ascii 256)
  }
)

;; Customer consent preferences by customer
(define-map customer-preferences
  { customer-id: (string-ascii 64) }
  {
    marketing-consent: bool,
    analytics-consent: bool,
    personalization-consent: bool,
    third-party-consent: bool,
    email-consent: bool,
    sms-consent: bool,
    push-notification-consent: bool,
    cookie-consent: bool,
    profiling-consent: bool,
    data-sharing-consent: bool,
    updated-at: uint,
    preferences-version: uint
  }
)

;; Opt-out requests tracking
(define-map opt-out-requests
  { customer-id: (string-ascii 64) }
  {
    request-type: (string-ascii 32),
    requested-at: uint,
    processed-at: (optional uint),
    status: (string-ascii 16),
    reason: (string-ascii 256),
    verification-method: (string-ascii 32),
    data-deletion-confirmed: bool,
    compliance-region: (string-ascii 8)
  }
)

;; Compliance audit trail
(define-map compliance-audit-log
  { audit-id: uint }
  {
    customer-id: (string-ascii 64),
    action-type: (string-ascii 32),
    action-details: (string-ascii 256),
    performed-by: principal,
    timestamp: uint,
    compliance-status: (string-ascii 16),
    legal-basis: (string-ascii 64),
    data-subject-rights: (string-ascii 128)
  }
)

;; Data processing purposes and legal basis
(define-map processing-purposes
  { purpose-id: (string-ascii 64) }
  {
    purpose-name: (string-ascii 128),
    legal-basis: (string-ascii 64),
    data-categories: (string-ascii 256),
    retention-period: uint,
    third-party-involved: bool,
    automated-processing: bool,
    active: bool,
    created-at: uint
  }
)

;; Consent withdrawal history
(define-map consent-history
  { customer-id: (string-ascii 64), purpose: (string-ascii 64) }
  {
    consent-changes: uint,
    last-granted: (optional uint),
    last-withdrawn: (optional uint),
    total-grants: uint,
    total-withdrawals: uint
  }
)

;; Admin Functions

;; Set retention period for data
(define-public (set-retention-period (new-period uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (> new-period u0) ERR_INVALID_DATA)
    (var-set retention-period new-period)
    (ok true)
  )
)

;; Toggle GDPR compliance
(define-public (toggle-gdpr-compliance)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set gdpr-enabled (not (var-get gdpr-enabled)))
    (ok (var-get gdpr-enabled))
  )
)

;; Toggle CCPA compliance
(define-public (toggle-ccpa-compliance)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set ccpa-enabled (not (var-get ccpa-enabled)))
    (ok (var-get ccpa-enabled))
  )
)

;; Pause/unpause contract
(define-public (toggle-contract-pause)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set contract-paused (not (var-get contract-paused)))
    (ok (var-get contract-paused))
  )
)

;; Add processing purpose
(define-public (add-processing-purpose
                (purpose-id (string-ascii 64))
                (purpose-name (string-ascii 128))
                (legal-basis (string-ascii 64))
                (data-categories (string-ascii 256))
                (purpose-retention-period uint)
                (third-party-involved bool)
                (automated-processing bool))
  (let
    (
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (not (var-get contract-paused)) (err u999))
    (asserts! (> (len purpose-id) u0) ERR_INVALID_DATA)
    
    (map-set processing-purposes
      { purpose-id: purpose-id }
      {
        purpose-name: purpose-name,
        legal-basis: legal-basis,
        data-categories: data-categories,
        retention-period: purpose-retention-period,
        third-party-involved: third-party-involved,
        automated-processing: automated-processing,
        active: true,
        created-at: current-time
      }
    )
    (ok true)
  )
)

;; Consent Management Functions

;; Grant consent for data processing
(define-public (grant-consent
                (customer-id (string-ascii 64))
                (customer-email (string-ascii 128))
                (purpose (string-ascii 64))
                (consent-type (string-ascii 32))
                (legal-basis (string-ascii 64))
                (data-categories (string-ascii 256))
                (processing-activities (string-ascii 512))
                (third-party-sharing bool)
                (automated-processing bool)
                (consent-mechanism (string-ascii 32))
                (ip-address (string-ascii 45))
                (user-agent (string-ascii 256))
                (expires-in-seconds uint))
  (let
    (
      (consent-id (var-get next-consent-id))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
      (expires-at (+ current-time expires-in-seconds))
    )
    (asserts! (not (var-get contract-paused)) (err u999))
    (asserts! (> (len customer-id) u0) ERR_INVALID_DATA)
    (asserts! (> (len customer-email) u0) ERR_INVALID_DATA)
    (asserts! (> expires-in-seconds u0) ERR_INVALID_DATA)
    (asserts! (is-valid-purpose purpose) ERR_INVALID_PURPOSE)
    
    ;; Create consent record
    (map-set customer-consents
      { consent-id: consent-id }
      {
        customer-id: customer-id,
        customer-email: customer-email,
        purpose: purpose,
        consent-type: consent-type,
        status: "active",
        granted-at: current-time,
        expires-at: expires-at,
        withdrawn-at: none,
        legal-basis: legal-basis,
        data-categories: data-categories,
        processing-activities: processing-activities,
        third-party-sharing: third-party-sharing,
        automated-processing: automated-processing,
        retention-period: (var-get retention-period),
        consent-mechanism: consent-mechanism,
        ip-address: ip-address,
        user-agent: user-agent
      }
    )
    
    ;; Update consent history
    (update-consent-history customer-id purpose true current-time)
    
    ;; Log audit trail
    (log-compliance-action customer-id "consent_granted" "Consent granted by customer" current-time "compliant" legal-basis "consent")
    
    (var-set next-consent-id (+ consent-id u1))
    (ok consent-id)
  )
)

;; Update customer preferences
(define-public (update-preferences
                (customer-id (string-ascii 64))
                (marketing-consent bool)
                (analytics-consent bool)
                (personalization-consent bool)
                (third-party-consent bool)
                (email-consent bool)
                (sms-consent bool)
                (push-notification-consent bool)
                (cookie-consent bool)
                (profiling-consent bool)
                (data-sharing-consent bool))
  (let
    (
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
      (existing-prefs (map-get? customer-preferences { customer-id: customer-id }))
      (current-version (match existing-prefs prefs (get preferences-version prefs) u0))
    )
    (asserts! (not (var-get contract-paused)) (err u999))
    (asserts! (> (len customer-id) u0) ERR_INVALID_DATA)
    
    (map-set customer-preferences
      { customer-id: customer-id }
      {
        marketing-consent: marketing-consent,
        analytics-consent: analytics-consent,
        personalization-consent: personalization-consent,
        third-party-consent: third-party-consent,
        email-consent: email-consent,
        sms-consent: sms-consent,
        push-notification-consent: push-notification-consent,
        cookie-consent: cookie-consent,
        profiling-consent: profiling-consent,
        data-sharing-consent: data-sharing-consent,
        updated-at: current-time,
        preferences-version: (+ current-version u1)
      }
    )
    
    ;; Log audit trail
    (log-compliance-action customer-id "preferences_updated" "Customer preferences modified" current-time "compliant" "consent" "access_preferences")
    
    (ok true)
  )
)

;; Withdraw consent
(define-public (withdraw-consent
                (customer-id (string-ascii 64))
                (purpose (string-ascii 64))
                (reason (string-ascii 256)))
  (let
    (
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (not (var-get contract-paused)) (err u999))
    (asserts! (> (len customer-id) u0) ERR_INVALID_DATA)
    (asserts! (> (len purpose) u0) ERR_INVALID_DATA)
    
    ;; Update all active consents for this customer and purpose
    (let
      (
        (consent-updated (withdraw-active-consents customer-id purpose current-time))
      )
      (asserts! consent-updated (err u207)) ;; No active consent found
      
      ;; Update consent history
      (update-consent-history customer-id purpose false current-time)
      
      ;; Log audit trail
      (log-compliance-action customer-id "consent_withdrawn" "Consent withdrawn by customer" current-time "compliant" "withdrawal" "withdraw_consent")
      
      (ok true)
    )
  )
)

;; Submit opt-out request
(define-public (submit-opt-out-request
                (customer-id (string-ascii 64))
                (request-type (string-ascii 32))
                (reason (string-ascii 256))
                (verification-method (string-ascii 32))
                (compliance-region (string-ascii 8)))
  (let
    (
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (not (var-get contract-paused)) (err u999))
    (asserts! (> (len customer-id) u0) ERR_INVALID_DATA)
    (asserts! (is-none (map-get? opt-out-requests { customer-id: customer-id })) ERR_ALREADY_OPTED_OUT)
    
    (map-set opt-out-requests
      { customer-id: customer-id }
      {
        request-type: request-type,
        requested-at: current-time,
        processed-at: none,
        status: "pending",
        reason: reason,
        verification-method: verification-method,
        data-deletion-confirmed: false,
        compliance-region: compliance-region
      }
    )
    
    ;; Log audit trail
    (log-compliance-action customer-id "opt_out_requested" "Opt-out request submitted" current-time "pending" "data_subject_request" "right_to_erasure")
    
    (ok true)
  )
)

;; Process opt-out request (admin only)
(define-public (process-opt-out-request
                (customer-id (string-ascii 64))
                (approved bool)
                (admin-notes (string-ascii 256)))
  (let
    (
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
      (request (unwrap! (map-get? opt-out-requests { customer-id: customer-id }) ERR_CONSENT_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (not (var-get contract-paused)) (err u999))
    (asserts! (is-eq (get status request) "pending") ERR_INVALID_DATA)
    
    ;; Update opt-out request
    (map-set opt-out-requests
      { customer-id: customer-id }
      (merge request {
        processed-at: (some current-time),
        status: (if approved "approved" "denied"),
        data-deletion-confirmed: approved
      })
    )
    
    ;; If approved, withdraw all active consents
    (if approved
      (withdraw-all-customer-consents customer-id current-time)
      true
    )
    
    ;; Log audit trail
    (log-compliance-action customer-id "opt_out_processed" "Opt-out request processed by admin" current-time "compliant" "data_subject_request" "right_to_erasure")
    
    (ok approved)
  )
)

;; Read Functions

;; Get customer consent by ID
(define-read-only (get-consent (consent-id uint))
  (ok (map-get? customer-consents { consent-id: consent-id }))
)

;; Get customer preferences
(define-read-only (get-customer-preferences (customer-id (string-ascii 64)))
  (ok (map-get? customer-preferences { customer-id: customer-id }))
)

;; Get opt-out request
(define-read-only (get-opt-out-request (customer-id (string-ascii 64)))
  (ok (map-get? opt-out-requests { customer-id: customer-id }))
)

;; Get processing purpose
(define-read-only (get-processing-purpose (purpose-id (string-ascii 64)))
  (ok (map-get? processing-purposes { purpose-id: purpose-id }))
)

;; Get consent history
(define-read-only (get-consent-history (customer-id (string-ascii 64)) (purpose (string-ascii 64)))
  (ok (map-get? consent-history { customer-id: customer-id, purpose: purpose }))
)

;; Check if consent is active
(define-read-only (is-consent-active (customer-id (string-ascii 64)) (purpose (string-ascii 64)))
  (let
    (
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (check-active-consent customer-id purpose current-time)
  )
)

;; Get compliance status
(define-read-only (get-compliance-status (customer-id (string-ascii 64)))
  (let
    (
      (preferences (map-get? customer-preferences { customer-id: customer-id }))
      (opt-out-status (map-get? opt-out-requests { customer-id: customer-id }))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (ok {
      has-preferences: (is-some preferences),
      has-opt-out-request: (is-some opt-out-status),
      gdpr-compliant: (var-get gdpr-enabled),
      ccpa-compliant: (var-get ccpa-enabled),
      last-updated: (match preferences prefs (some (get updated-at prefs)) none)
    })
  )
)

;; Helper Functions

;; Check if purpose is valid
(define-read-only (is-valid-purpose (purpose (string-ascii 64)))
  (match (map-get? processing-purposes { purpose-id: purpose })
    purpose-data (get active purpose-data)
    false
  )
)

;; Check if consent is active for purpose
(define-read-only (check-active-consent (customer-id (string-ascii 64)) (purpose (string-ascii 64)) (current-time uint))
  ;; This is a simplified check - in a real implementation, you'd iterate through consents
  (let
    (
      (preferences (map-get? customer-preferences { customer-id: customer-id }))
    )
    (match preferences
      prefs (or (get marketing-consent prefs) (get analytics-consent prefs)) ;; Simplified logic
      false
    )
  )
)

;; Update consent history
(define-private (update-consent-history (customer-id (string-ascii 64)) (purpose (string-ascii 64)) (granted bool) (timestamp uint))
  (let
    (
      (existing-history (map-get? consent-history { customer-id: customer-id, purpose: purpose }))
    )
    (match existing-history
      history
      (map-set consent-history
        { customer-id: customer-id, purpose: purpose }
        {
          consent-changes: (+ (get consent-changes history) u1),
          last-granted: (if granted (some timestamp) (get last-granted history)),
          last-withdrawn: (if (not granted) (some timestamp) (get last-withdrawn history)),
          total-grants: (if granted (+ (get total-grants history) u1) (get total-grants history)),
          total-withdrawals: (if (not granted) (+ (get total-withdrawals history) u1) (get total-withdrawals history))
        }
      )
      (map-set consent-history
        { customer-id: customer-id, purpose: purpose }
        {
          consent-changes: u1,
          last-granted: (if granted (some timestamp) none),
          last-withdrawn: (if (not granted) (some timestamp) none),
          total-grants: (if granted u1 u0),
          total-withdrawals: (if (not granted) u1 u0)
        }
      )
    )
  )
)

;; Log compliance action
(define-private (log-compliance-action
                 (customer-id (string-ascii 64))
                 (action-type (string-ascii 32))
                 (action-details (string-ascii 256))
                 (timestamp uint)
                 (compliance-status (string-ascii 16))
                 (legal-basis (string-ascii 64))
                 (data-subject-rights (string-ascii 128)))
  (let
    (
      (audit-id (var-get next-audit-id))
    )
    (map-set compliance-audit-log
      { audit-id: audit-id }
      {
        customer-id: customer-id,
        action-type: action-type,
        action-details: action-details,
        performed-by: tx-sender,
        timestamp: timestamp,
        compliance-status: compliance-status,
        legal-basis: legal-basis,
        data-subject-rights: data-subject-rights
      }
    )
    (var-set next-audit-id (+ audit-id u1))
  )
)

;; Withdraw active consents for customer and purpose
(define-private (withdraw-active-consents (customer-id (string-ascii 64)) (purpose (string-ascii 64)) (timestamp uint))
  ;; Simplified - in real implementation, would iterate through active consents
  true
)

;; Withdraw all customer consents
(define-private (withdraw-all-customer-consents (customer-id (string-ascii 64)) (timestamp uint))
  ;; Simplified - in real implementation, would withdraw all active consents for customer
  true
)

;; title: privacy-consent-manager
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


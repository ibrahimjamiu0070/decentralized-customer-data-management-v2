;; Customer Profile Unifier Contract
;; Unifies customer data from multiple sources, creates comprehensive profiles,
;; manages data quality, tracks customer interactions, and enables personalized experiences

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_PROFILE_NOT_FOUND (err u101))
(define-constant ERR_INVALID_DATA (err u102))
(define-constant ERR_DUPLICATE_SOURCE (err u103))
(define-constant ERR_INSUFFICIENT_QUALITY (err u104))
(define-constant ERR_PROFILE_LOCKED (err u105))

;; Data Variables
(define-data-var next-profile-id uint u1)
(define-data-var next-interaction-id uint u1)
(define-data-var quality-threshold uint u70)
(define-data-var contract-paused bool false)

;; Data Maps

;; Customer profiles with comprehensive information
(define-map customer-profiles
  { profile-id: uint }
  {
    customer-id: (string-ascii 64),
    email: (string-ascii 128),
    first-name: (string-ascii 64),
    last-name: (string-ascii 64),
    phone: (string-ascii 32),
    birth-date: uint,
    gender: (string-ascii 16),
    address: (string-ascii 256),
    preferences: (string-ascii 512),
    quality-score: uint,
    status: (string-ascii 16),
    created-at: uint,
    updated-at: uint,
    interaction-count: uint,
    data-source-count: uint
  }
)

;; Data sources for profile enrichment
(define-map profile-data-sources
  { profile-id: uint, source: (string-ascii 64) }
  {
    source-type: (string-ascii 32),
    data-quality: uint,
    last-updated: uint,
    confidence-score: uint,
    metadata: (string-ascii 256)
  }
)

;; Customer interactions tracking
(define-map customer-interactions
  { interaction-id: uint }
  {
    profile-id: uint,
    interaction-type: (string-ascii 32),
    channel: (string-ascii 32),
    timestamp: uint,
    value: uint,
    metadata: (string-ascii 256),
    processed: bool
  }
)

;; Profile access permissions
(define-map profile-permissions
  { profile-id: uint, accessor: principal }
  {
    permission-level: (string-ascii 16),
    granted-at: uint,
    expires-at: uint,
    granted-by: principal
  }
)

;; Customer ID to profile ID mapping
(define-map customer-lookup
  { customer-id: (string-ascii 64) }
  { profile-id: uint }
)

;; Profile analytics and metrics
(define-map profile-analytics
  { profile-id: uint }
  {
    completeness-score: uint,
    engagement-score: uint,
    recency-score: uint,
    frequency-score: uint,
    monetary-score: uint,
    risk-score: uint,
    lifetime-value: uint
  }
)

;; Admin Functions

;; Set quality threshold for profiles
(define-public (set-quality-threshold (new-threshold uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (and (>= new-threshold u0) (<= new-threshold u100)) ERR_INVALID_DATA)
    (var-set quality-threshold new-threshold)
    (ok true)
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

;; Profile Management Functions

;; Create a new customer profile
(define-public (create-profile 
                (customer-id (string-ascii 64))
                (email (string-ascii 128))
                (first-name (string-ascii 64))
                (last-name (string-ascii 64))
                (phone (string-ascii 32))
                (birth-date uint)
                (gender (string-ascii 16))
                (address (string-ascii 256))
                (preferences (string-ascii 512)))
  (let
    (
      (profile-id (var-get next-profile-id))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (not (var-get contract-paused)) (err u999))
    (asserts! (> (len customer-id) u0) ERR_INVALID_DATA)
    (asserts! (> (len email) u0) ERR_INVALID_DATA)
    (asserts! (is-none (map-get? customer-lookup { customer-id: customer-id })) ERR_DUPLICATE_SOURCE)
    
    ;; Create profile
    (map-set customer-profiles
      { profile-id: profile-id }
      {
        customer-id: customer-id,
        email: email,
        first-name: first-name,
        last-name: last-name,
        phone: phone,
        birth-date: birth-date,
        gender: gender,
        address: address,
        preferences: preferences,
        quality-score: (calculate-initial-quality-score first-name last-name email phone address),
        status: "active",
        created-at: current-time,
        updated-at: current-time,
        interaction-count: u0,
        data-source-count: u1
      }
    )
    
    ;; Create customer lookup
    (map-set customer-lookup
      { customer-id: customer-id }
      { profile-id: profile-id }
    )
    
    ;; Initialize analytics
    (map-set profile-analytics
      { profile-id: profile-id }
      {
        completeness-score: (calculate-completeness-score first-name last-name email phone address),
        engagement-score: u50,
        recency-score: u100,
        frequency-score: u0,
        monetary-score: u0,
        risk-score: u20,
        lifetime-value: u0
      }
    )
    
    ;; Grant owner permissions
    (map-set profile-permissions
      { profile-id: profile-id, accessor: tx-sender }
      {
        permission-level: "owner",
        granted-at: current-time,
        expires-at: u0,
        granted-by: tx-sender
      }
    )
    
    (var-set next-profile-id (+ profile-id u1))
    (ok profile-id)
  )
)

;; Update customer profile
(define-public (update-profile
                (profile-id uint)
                (email (string-ascii 128))
                (phone (string-ascii 32))
                (address (string-ascii 256))
                (preferences (string-ascii 512)))
  (let
    (
      (profile (unwrap! (map-get? customer-profiles { profile-id: profile-id }) ERR_PROFILE_NOT_FOUND))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (not (var-get contract-paused)) (err u999))
    (asserts! (has-profile-access profile-id tx-sender "write") ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status profile) "active") ERR_PROFILE_LOCKED)
    
    (map-set customer-profiles
      { profile-id: profile-id }
      (merge profile {
        email: email,
        phone: phone,
        address: address,
        preferences: preferences,
        updated-at: current-time,
        quality-score: (calculate-updated-quality-score profile email phone address)
      })
    )
    (ok true)
  )
)

;; Add data source to profile
(define-public (add-data-source
                (profile-id uint)
                (source (string-ascii 64))
                (source-type (string-ascii 32))
                (data-quality uint)
                (confidence-score uint)
                (metadata (string-ascii 256)))
  (let
    (
      (profile (unwrap! (map-get? customer-profiles { profile-id: profile-id }) ERR_PROFILE_NOT_FOUND))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (not (var-get contract-paused)) (err u999))
    (asserts! (has-profile-access profile-id tx-sender "write") ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? profile-data-sources { profile-id: profile-id, source: source })) ERR_DUPLICATE_SOURCE)
    
    ;; Add data source
    (map-set profile-data-sources
      { profile-id: profile-id, source: source }
      {
        source-type: source-type,
        data-quality: data-quality,
        last-updated: current-time,
        confidence-score: confidence-score,
        metadata: metadata
      }
    )
    
    ;; Update profile source count
    (map-set customer-profiles
      { profile-id: profile-id }
      (merge profile {
        data-source-count: (+ (get data-source-count profile) u1),
        updated-at: current-time
      })
    )
    (ok true)
  )
)

;; Record customer interaction
(define-public (record-interaction
                (profile-id uint)
                (interaction-type (string-ascii 32))
                (channel (string-ascii 32))
                (value uint)
                (metadata (string-ascii 256)))
  (let
    (
      (interaction-id (var-get next-interaction-id))
      (profile (unwrap! (map-get? customer-profiles { profile-id: profile-id }) ERR_PROFILE_NOT_FOUND))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (not (var-get contract-paused)) (err u999))
    (asserts! (has-profile-access profile-id tx-sender "write") ERR_UNAUTHORIZED)
    
    ;; Record interaction
    (map-set customer-interactions
      { interaction-id: interaction-id }
      {
        profile-id: profile-id,
        interaction-type: interaction-type,
        channel: channel,
        timestamp: current-time,
        value: value,
        metadata: metadata,
        processed: false
      }
    )
    
    ;; Update profile interaction count
    (map-set customer-profiles
      { profile-id: profile-id }
      (merge profile {
        interaction-count: (+ (get interaction-count profile) u1),
        updated-at: current-time
      })
    )
    
    (var-set next-interaction-id (+ interaction-id u1))
    (ok interaction-id)
  )
)

;; Grant profile access permission
(define-public (grant-access
                (profile-id uint)
                (accessor principal)
                (permission-level (string-ascii 16))
                (expires-at uint))
  (let
    (
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (not (var-get contract-paused)) (err u999))
    (asserts! (has-profile-access profile-id tx-sender "owner") ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? customer-profiles { profile-id: profile-id })) ERR_PROFILE_NOT_FOUND)
    
    (map-set profile-permissions
      { profile-id: profile-id, accessor: accessor }
      {
        permission-level: permission-level,
        granted-at: current-time,
        expires-at: expires-at,
        granted-by: tx-sender
      }
    )
    (ok true)
  )
)

;; Read Functions

;; Get customer profile by ID
(define-read-only (get-profile (profile-id uint))
  (begin
    (asserts! (has-profile-access profile-id tx-sender "read") ERR_UNAUTHORIZED)
    (ok (map-get? customer-profiles { profile-id: profile-id }))
  )
)

;; Get customer profile by customer ID
(define-read-only (get-profile-by-customer-id (customer-id (string-ascii 64)))
  (match (map-get? customer-lookup { customer-id: customer-id })
    lookup-data (get-profile (get profile-id lookup-data))
    ERR_PROFILE_NOT_FOUND
  )
)

;; Get profile analytics
(define-read-only (get-profile-analytics (profile-id uint))
  (begin
    (asserts! (has-profile-access profile-id tx-sender "read") ERR_UNAUTHORIZED)
    (ok (map-get? profile-analytics { profile-id: profile-id }))
  )
)

;; Get data sources for profile
(define-read-only (get-profile-data-sources (profile-id uint) (source (string-ascii 64)))
  (begin
    (asserts! (has-profile-access profile-id tx-sender "read") ERR_UNAUTHORIZED)
    (ok (map-get? profile-data-sources { profile-id: profile-id, source: source }))
  )
)

;; Get customer interaction
(define-read-only (get-interaction (interaction-id uint))
  (ok (map-get? customer-interactions { interaction-id: interaction-id }))
)

;; Helper Functions

;; Check if user has access to profile
(define-read-only (has-profile-access (profile-id uint) (accessor principal) (required-level (string-ascii 16)))
  (let
    (
      (permission (map-get? profile-permissions { profile-id: profile-id, accessor: accessor }))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (match permission
      perm-data
      (and
        (or (is-eq (get expires-at perm-data) u0) (> (get expires-at perm-data) current-time))
        (or
          (is-eq (get permission-level perm-data) "owner")
          (and (is-eq required-level "read") (or (is-eq (get permission-level perm-data) "read") (is-eq (get permission-level perm-data) "write")))
          (and (is-eq required-level "write") (is-eq (get permission-level perm-data) "write"))
        )
      )
      false
    )
  )
)

;; Calculate initial quality score based on provided data
(define-read-only (calculate-initial-quality-score
                   (first-name (string-ascii 64))
                   (last-name (string-ascii 64))
                   (email (string-ascii 128))
                   (phone (string-ascii 32))
                   (address (string-ascii 256)))
  (let
    (
      (base-score u0)
      (name-score (if (and (> (len first-name) u0) (> (len last-name) u0)) u20 u0))
      (email-score (if (> (len email) u5) u30 u0))
      (phone-score (if (> (len phone) u0) u15 u0))
      (address-score (if (> (len address) u0) u25 u0))
    )
    (+ base-score name-score email-score phone-score address-score)
  )
)

;; Calculate completeness score
(define-read-only (calculate-completeness-score
                   (first-name (string-ascii 64))
                   (last-name (string-ascii 64))
                   (email (string-ascii 128))
                   (phone (string-ascii 32))
                   (address (string-ascii 256)))
  (let
    (
      (fields-filled (+ 
                     (if (> (len first-name) u0) u1 u0)
                     (if (> (len last-name) u0) u1 u0)
                     (if (> (len email) u0) u1 u0)
                     (if (> (len phone) u0) u1 u0)
                     (if (> (len address) u0) u1 u0)))
    )
    (* fields-filled u20)
  )
)

;; Calculate updated quality score
(define-read-only (calculate-updated-quality-score
                   (profile { customer-id: (string-ascii 64), email: (string-ascii 128), first-name: (string-ascii 64), last-name: (string-ascii 64), phone: (string-ascii 32), birth-date: uint, gender: (string-ascii 16), address: (string-ascii 256), preferences: (string-ascii 512), quality-score: uint, status: (string-ascii 16), created-at: uint, updated-at: uint, interaction-count: uint, data-source-count: uint })
                   (email (string-ascii 128))
                   (phone (string-ascii 32))
                   (address (string-ascii 256)))
  (calculate-initial-quality-score 
    (get first-name profile)
    (get last-name profile)
    email
    phone
    address)
)

;; title: customer-profile-unifier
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


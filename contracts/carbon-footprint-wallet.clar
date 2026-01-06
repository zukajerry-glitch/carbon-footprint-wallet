;; Carbon Footprint Wallet Smart Contract
;; A decentralized system for tracking personal carbon emissions on-chain

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-amount (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-category (err u104))
(define-constant err-goal-not-found (err u105))
(define-constant err-goal-expired (err u106))
(define-constant err-insufficient-reduction (err u107))
(define-constant err-milestone-claimed (err u108))
(define-constant err-invalid-date (err u109))
(define-constant err-unauthorized (err u110))

;; Emission categories
(define-constant category-transportation u1)
(define-constant category-energy u2)
(define-constant category-food u3)
(define-constant category-waste u4)
(define-constant category-water u5)
(define-constant category-goods u6)

;; Milestone tiers
(define-constant tier-bronze u1)
(define-constant tier-silver u2)
(define-constant tier-gold u3)
(define-constant tier-platinum u4)

;; Data Variables
(define-data-var total-emissions uint u0)
(define-data-var total-offsets uint u0)
(define-data-var total-users uint u0)
(define-data-var emission-entry-nonce uint u0)
(define-data-var goal-nonce uint u0)
(define-data-var offset-nonce uint u0)

;; Data Maps

;; User profile tracking
(define-map user-profiles
  principal
  {
    total-footprint: uint,
    total-offset: uint,
    net-emissions: uint,
    entry-count: uint,
    goal-count: uint,
    registration-block: uint,
    active: bool
  }
)

;; Individual emission entries
(define-map emission-entries
  uint
  {
    user: principal,
    category: uint,
    amount: uint,
    description: (string-ascii 256),
    timestamp: uint,
    block-height: uint
  }
)

;; User emission entries index
(define-map user-emission-index
  { user: principal, index: uint }
  uint
)

;; Category totals per user
(define-map user-category-totals
  { user: principal, category: uint }
  uint
)

;; Carbon reduction goals
(define-map reduction-goals
  uint
  {
    user: principal,
    target-reduction: uint,
    baseline-emissions: uint,
    deadline: uint,
    created-at: uint,
    achieved: bool,
    active: bool
  }
)

;; User goals index
(define-map user-goal-index
  { user: principal, index: uint }
  uint
)

;; Milestones achieved
(define-map user-milestones
  { user: principal, tier: uint }
  {
    achieved: bool,
    claimed-at: uint,
    reduction-amount: uint
  }
)

;; Carbon offset records
(define-map offset-records
  uint
  {
    user: principal,
    amount: uint,
    provider: (string-ascii 128),
    verification-id: (string-ascii 128),
    timestamp: uint,
    block-height: uint
  }
)

;; User offset index
(define-map user-offset-index
  { user: principal, index: uint }
  uint
)

;; Monthly emission summaries
(define-map monthly-emissions
  { user: principal, year: uint, month: uint }
  uint
)

;; Annual emission summaries
(define-map annual-emissions
  { user: principal, year: uint }
  uint
)

;; Private Functions

;; Validate emission category
(define-private (is-valid-category (category uint))
  (or
    (is-eq category category-transportation)
    (or
      (is-eq category category-energy)
      (or
        (is-eq category category-food)
        (or
          (is-eq category category-waste)
          (or
            (is-eq category category-water)
            (is-eq category category-goods)
          )
        )
      )
    )
  )
)

;; Initialize user profile if not exists
(define-private (ensure-user-profile (user principal))
  (match (map-get? user-profiles user)
    profile true
    (begin
      (map-set user-profiles user {
        total-footprint: u0,
        total-offset: u0,
        net-emissions: u0,
        entry-count: u0,
        goal-count: u0,
        registration-block: burn-block-height,
        active: true
      })
      (var-set total-users (+ (var-get total-users) u1))
      true
    )
  )
)

;; Update user category total
(define-private (update-category-total (user principal) (category uint) (amount uint))
  (let
    (
      (current-total (default-to u0 (map-get? user-category-totals { user: user, category: category })))
    )
    (map-set user-category-totals
      { user: user, category: category }
      (+ current-total amount)
    )
  )
)

;; Calculate net emissions
(define-private (calculate-net-emissions (total-footprint uint) (total-offset uint))
  (if (>= total-footprint total-offset)
    (- total-footprint total-offset)
    u0
  )
)

;; Public Functions

;; Register or activate user profile
(define-public (register-user)
  (let
    (
      (user tx-sender)
    )
    (ensure-user-profile user)
    (ok true)
  )
)

;; Record a new emission entry
(define-public (record-emission (category uint) (amount uint) (description (string-ascii 256)))
  (let
    (
      (user tx-sender)
      (entry-id (var-get emission-entry-nonce))
      (user-profile (unwrap! (map-get? user-profiles user) err-not-found))
      (new-total (+ (get total-footprint user-profile) amount))
      (new-count (+ (get entry-count user-profile) u1))
      (current-year (/ burn-block-height u52560))
      (current-month (/ (mod burn-block-height u52560) u4380))
    )
    ;; Validate inputs
    (asserts! (is-valid-category category) err-invalid-category)
    (asserts! (> amount u0) err-invalid-amount)
    
    ;; Ensure user profile exists
    (ensure-user-profile user)
    
    ;; Store emission entry
    (map-set emission-entries entry-id {
      user: user,
      category: category,
      amount: amount,
      description: description,
      timestamp: burn-block-height,
      block-height: burn-block-height
    })
    
    ;; Update user emission index
    (map-set user-emission-index
      { user: user, index: (get entry-count user-profile) }
      entry-id
    )
    
    ;; Update category total
    (update-category-total user category amount)
    
    ;; Update monthly emissions
    (let
      (
        (current-monthly (default-to u0 (map-get? monthly-emissions { user: user, year: current-year, month: current-month })))
      )
      (map-set monthly-emissions
        { user: user, year: current-year, month: current-month }
        (+ current-monthly amount)
      )
    )
    
    ;; Update annual emissions
    (let
      (
        (current-annual (default-to u0 (map-get? annual-emissions { user: user, year: current-year })))
      )
      (map-set annual-emissions
        { user: user, year: current-year }
        (+ current-annual amount)
      )
    )
    
    ;; Update user profile
    (map-set user-profiles user
      (merge user-profile {
        total-footprint: new-total,
        net-emissions: (calculate-net-emissions new-total (get total-offset user-profile)),
        entry-count: new-count
      })
    )
    
    ;; Update global total
    (var-set total-emissions (+ (var-get total-emissions) amount))
    (var-set emission-entry-nonce (+ entry-id u1))
    
    (ok entry-id)
  )
)

;; Record carbon offset
(define-public (record-offset (amount uint) (provider (string-ascii 128)) (verification-id (string-ascii 128)))
  (let
    (
      (user tx-sender)
      (offset-id (var-get offset-nonce))
      (user-profile (unwrap! (map-get? user-profiles user) err-not-found))
      (new-offset-total (+ (get total-offset user-profile) amount))
    )
    ;; Validate amount
    (asserts! (> amount u0) err-invalid-amount)
    
    ;; Ensure user profile exists
    (ensure-user-profile user)
    
    ;; Store offset record
    (map-set offset-records offset-id {
      user: user,
      amount: amount,
      provider: provider,
      verification-id: verification-id,
      timestamp: burn-block-height,
      block-height: burn-block-height
    })
    
    ;; Update user offset index
    (let
      (
        (offset-count (default-to u0 (map-get? user-offset-index { user: user, index: u0 })))
      )
      (map-set user-offset-index
        { user: user, index: offset-count }
        offset-id
      )
    )
    
    ;; Update user profile
    (map-set user-profiles user
      (merge user-profile {
        total-offset: new-offset-total,
        net-emissions: (calculate-net-emissions (get total-footprint user-profile) new-offset-total)
      })
    )
    
    ;; Update global total
    (var-set total-offsets (+ (var-get total-offsets) amount))
    (var-set offset-nonce (+ offset-id u1))
    
    (ok offset-id)
  )
)

;; Set a carbon reduction goal
(define-public (set-reduction-goal (target-reduction uint) (deadline uint))
  (let
    (
      (user tx-sender)
      (goal-id (var-get goal-nonce))
      (user-profile (unwrap! (map-get? user-profiles user) err-not-found))
      (baseline (get total-footprint user-profile))
    )
    ;; Validate inputs
    (asserts! (> target-reduction u0) err-invalid-amount)
    (asserts! (> deadline burn-block-height) err-invalid-date)
    
    ;; Store goal
    (map-set reduction-goals goal-id {
      user: user,
      target-reduction: target-reduction,
      baseline-emissions: baseline,
      deadline: deadline,
      created-at: burn-block-height,
      achieved: false,
      active: true
    })
    
    ;; Update user goal index
    (map-set user-goal-index
      { user: user, index: (get goal-count user-profile) }
      goal-id
    )
    
    ;; Update user profile
    (map-set user-profiles user
      (merge user-profile {
        goal-count: (+ (get goal-count user-profile) u1)
      })
    )
    
    (var-set goal-nonce (+ goal-id u1))
    (ok goal-id)
  )
)

;; Check and complete a goal
(define-public (complete-goal (goal-id uint))
  (let
    (
      (user tx-sender)
      (goal (unwrap! (map-get? reduction-goals goal-id) err-goal-not-found))
      (user-profile (unwrap! (map-get? user-profiles user) err-not-found))
      (current-emissions (get total-footprint user-profile))
      (reduction-achieved (if (>= (get baseline-emissions goal) current-emissions)
                            (- (get baseline-emissions goal) current-emissions)
                            u0))
    )
    ;; Validate
    (asserts! (is-eq (get user goal) user) err-unauthorized)
    (asserts! (get active goal) err-goal-not-found)
    (asserts! (<= burn-block-height (get deadline goal)) err-goal-expired)
    (asserts! (>= reduction-achieved (get target-reduction goal)) err-insufficient-reduction)
    
    ;; Mark goal as achieved
    (map-set reduction-goals goal-id
      (merge goal {
        achieved: true,
        active: false
      })
    )
    
    (ok true)
  )
)

;; Claim milestone achievement
(define-public (claim-milestone (tier uint))
  (let
    (
      (user tx-sender)
      (user-profile (unwrap! (map-get? user-profiles user) err-not-found))
      (milestone (map-get? user-milestones { user: user, tier: tier }))
      (reduction-amount (get net-emissions user-profile))
      (required-reduction (if (is-eq tier tier-bronze)
                            u1000
                            (if (is-eq tier tier-silver)
                              u5000
                              (if (is-eq tier tier-gold)
                                u10000
                                u25000))))
    )
    ;; Check if already claimed
    (asserts! (is-none milestone) err-milestone-claimed)
    
    ;; Validate tier and reduction
    (asserts! (<= tier tier-platinum) err-invalid-category)
    (asserts! (>= (get total-offset user-profile) required-reduction) err-insufficient-reduction)
    
    ;; Record milestone
    (map-set user-milestones
      { user: user, tier: tier }
      {
        achieved: true,
        claimed-at: burn-block-height,
        reduction-amount: reduction-amount
      }
    )
    
    (ok true)
  )
)

;; Read-only Functions

;; Get user profile
(define-read-only (get-user-profile (user principal))
  (ok (map-get? user-profiles user))
)

;; Get emission entry
(define-read-only (get-emission-entry (entry-id uint))
  (ok (map-get? emission-entries entry-id))
)

;; Get user emission by index
(define-read-only (get-user-emission (user principal) (index uint))
  (match (map-get? user-emission-index { user: user, index: index })
    entry-id (ok (map-get? emission-entries entry-id))
    (ok none)
  )
)

;; Get category total for user
(define-read-only (get-category-total (user principal) (category uint))
  (ok (default-to u0 (map-get? user-category-totals { user: user, category: category })))
)

;; Get reduction goal
(define-read-only (get-reduction-goal (goal-id uint))
  (ok (map-get? reduction-goals goal-id))
)

;; Get user goal by index
(define-read-only (get-user-goal (user principal) (index uint))
  (match (map-get? user-goal-index { user: user, index: index })
    goal-id (ok (map-get? reduction-goals goal-id))
    (ok none)
  )
)

;; Get milestone status
(define-read-only (get-milestone-status (user principal) (tier uint))
  (ok (map-get? user-milestones { user: user, tier: tier }))
)

;; Get offset record
(define-read-only (get-offset-record (offset-id uint))
  (ok (map-get? offset-records offset-id))
)

;; Get user offset by index
(define-read-only (get-user-offset (user principal) (index uint))
  (match (map-get? user-offset-index { user: user, index: index })
    offset-id (ok (map-get? offset-records offset-id))
    (ok none)
  )
)

;; Get monthly emissions
(define-read-only (get-monthly-emissions (user principal) (year uint) (month uint))
  (ok (default-to u0 (map-get? monthly-emissions { user: user, year: year, month: month })))
)

;; Get annual emissions
(define-read-only (get-annual-emissions (user principal) (year uint))
  (ok (default-to u0 (map-get? annual-emissions { user: user, year: year })))
)

;; Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-emissions: (var-get total-emissions),
    total-offsets: (var-get total-offsets),
    total-users: (var-get total-users),
    net-global-emissions: (if (>= (var-get total-emissions) (var-get total-offsets))
                            (- (var-get total-emissions) (var-get total-offsets))
                            u0)
  })
)

;; Get total entry count
(define-read-only (get-total-entries)
  (ok (var-get emission-entry-nonce))
)

;; Get total goal count
(define-read-only (get-total-goals)
  (ok (var-get goal-nonce))
)

;; Get total offset count
(define-read-only (get-total-offsets)
  (ok (var-get offset-nonce))
)

;; title: carbon-footprint-wallet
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


;; gardener-contribution-rewards.clar
;; Token incentives for plot maintenance, watering volunteers, compost donors, and knowledge sharing

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u400))
(define-constant ERR-INVALID-AMOUNT (err u401))
(define-constant ERR-INSUFFICIENT-BALANCE (err u402))
(define-constant ERR-CONTRIBUTION-NOT-FOUND (err u403))
(define-constant ERR-ALREADY-CLAIMED (err u404))
(define-constant ERR-INVALID-TYPE (err u405))
(define-constant ERR-REWARD-NOT-FOUND (err u406))

;; Reward rates per contribution type
(define-constant MAINTENANCE-REWARD u100)
(define-constant WATERING-VOLUNTEER-REWARD u75)
(define-constant COMPOST-DONATION-REWARD u50)
(define-constant KNOWLEDGE-SHARING-REWARD u150)

;; Data Variables
(define-data-var total-tokens-distributed uint u0)
(define-data-var contribution-counter uint u0)
(define-data-var reward-pool uint u1000000)

;; Data Maps
(define-map gardener-balances
  { gardener: principal }
  { balance: uint, total-earned: uint, last-claim: uint }
)

(define-map contributions
  { contribution-id: uint }
  {
    gardener: principal,
    contribution-type: (string-ascii 30),
    description: (string-ascii 200),
    reward-amount: uint,
    timestamp: uint,
    verified: bool,
    claimed: bool
  }
)

(define-map contribution-types
  { type-name: (string-ascii 30) }
  { reward-rate: uint, total-contributions: uint }
)

(define-map gardener-contributions
  { gardener: principal }
  { 
    contribution-ids: (list 100 uint),
    maintenance-count: uint,
    volunteer-count: uint,
    compost-count: uint,
    knowledge-count: uint
  }
)

(define-map leaderboard
  { position: uint }
  { gardener: principal, total-points: uint }
)

(define-map reward-milestones
  { milestone-id: uint }
  {
    gardener: principal,
    milestone-type: (string-ascii 50),
    achieved-at: uint,
    bonus-reward: uint
  }
)

;; Private Functions
(define-private (get-reward-amount (contribution-type (string-ascii 30)))
  (if (is-eq contribution-type "maintenance")
    MAINTENANCE-REWARD
    (if (is-eq contribution-type "volunteer-watering")
      WATERING-VOLUNTEER-REWARD
      (if (is-eq contribution-type "compost-donation")
        COMPOST-DONATION-REWARD
        (if (is-eq contribution-type "knowledge-sharing")
          KNOWLEDGE-SHARING-REWARD
          u0
        )
      )
    )
  )
)

(define-private (update-contribution-count 
    (gardener principal)
    (contribution-type (string-ascii 30))
  )
  (let
    (
      (current-data (default-to 
        { contribution-ids: (list), maintenance-count: u0, volunteer-count: u0, compost-count: u0, knowledge-count: u0 }
        (map-get? gardener-contributions { gardener: gardener })
      ))
    )
    (if (is-eq contribution-type "maintenance")
      (merge current-data { maintenance-count: (+ (get maintenance-count current-data) u1) })
      (if (is-eq contribution-type "volunteer-watering")
        (merge current-data { volunteer-count: (+ (get volunteer-count current-data) u1) })
        (if (is-eq contribution-type "compost-donation")
          (merge current-data { compost-count: (+ (get compost-count current-data) u1) })
          (if (is-eq contribution-type "knowledge-sharing")
            (merge current-data { knowledge-count: (+ (get knowledge-count current-data) u1) })
            current-data
          )
        )
      )
    )
  )
)

;; Public Functions
(define-public (record-contribution
    (contribution-type (string-ascii 30))
    (description (string-ascii 200))
  )
  (let
    (
      (new-contribution-id (+ (var-get contribution-counter) u1))
      (reward-amount (get-reward-amount contribution-type))
      (caller tx-sender)
    )
    ;; Validate contribution type
    (asserts! (> reward-amount u0) ERR-INVALID-TYPE)
    
    ;; Create contribution record
    (map-set contributions
      { contribution-id: new-contribution-id }
      {
        gardener: caller,
        contribution-type: contribution-type,
        description: description,
        reward-amount: reward-amount,
        timestamp: stacks-block-height,
        verified: false,
        claimed: false
      }
    )
    
    ;; Update gardener contributions
    (match (map-get? gardener-contributions { gardener: caller })
      existing-data
        (let
          (
            (updated-data (update-contribution-count caller contribution-type))
          )
          (map-set gardener-contributions
            { gardener: caller }
            (merge updated-data {
              contribution-ids: (unwrap-panic (as-max-len? (append (get contribution-ids existing-data) new-contribution-id) u100))
            })
          )
        )
      (map-set gardener-contributions
        { gardener: caller }
        (merge (update-contribution-count caller contribution-type) {
          contribution-ids: (list new-contribution-id)
        })
      )
    )
    
    ;; Update contribution type statistics
    (match (map-get? contribution-types { type-name: contribution-type })
      existing-type
        (map-set contribution-types
          { type-name: contribution-type }
          {
            reward-rate: (get reward-rate existing-type),
            total-contributions: (+ (get total-contributions existing-type) u1)
          }
        )
      (map-set contribution-types
        { type-name: contribution-type }
        { reward-rate: reward-amount, total-contributions: u1 }
      )
    )
    
    ;; Update counter
    (var-set contribution-counter new-contribution-id)
    
    (ok new-contribution-id)
  )
)

(define-public (verify-contribution (contribution-id uint))
  (let
    (
      (contribution (unwrap! (map-get? contributions { contribution-id: contribution-id }) ERR-CONTRIBUTION-NOT-FOUND))
    )
    ;; Only contract owner can verify
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (map-set contributions
      { contribution-id: contribution-id }
      (merge contribution { verified: true })
    )
    
    (ok true)
  )
)

(define-public (claim-reward (contribution-id uint))
  (let
    (
      (contribution (unwrap! (map-get? contributions { contribution-id: contribution-id }) ERR-CONTRIBUTION-NOT-FOUND))
      (gardener (get gardener contribution))
      (reward-amount (get reward-amount contribution))
      (current-balance (default-to 
        { balance: u0, total-earned: u0, last-claim: u0 }
        (map-get? gardener-balances { gardener: gardener })
      ))
    )
    ;; Authorization and validation checks
    (asserts! (is-eq tx-sender gardener) ERR-NOT-AUTHORIZED)
    (asserts! (get verified contribution) ERR-NOT-AUTHORIZED)
    (asserts! (not (get claimed contribution)) ERR-ALREADY-CLAIMED)
    (asserts! (<= reward-amount (var-get reward-pool)) ERR-INSUFFICIENT-BALANCE)
    
    ;; Update contribution as claimed
    (map-set contributions
      { contribution-id: contribution-id }
      (merge contribution { claimed: true })
    )
    
    ;; Update gardener balance
    (map-set gardener-balances
      { gardener: gardener }
      {
        balance: (+ (get balance current-balance) reward-amount),
        total-earned: (+ (get total-earned current-balance) reward-amount),
        last-claim: stacks-block-height
      }
    )
    
    ;; Update totals
    (var-set total-tokens-distributed (+ (var-get total-tokens-distributed) reward-amount))
    (var-set reward-pool (- (var-get reward-pool) reward-amount))
    
    (ok reward-amount)
  )
)

(define-public (record-milestone
    (gardener principal)
    (milestone-type (string-ascii 50))
    (bonus-reward uint)
  )
  (let
    (
      (milestone-id (var-get contribution-counter))
    )
    ;; Only contract owner can record milestones
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> bonus-reward u0) ERR-INVALID-AMOUNT)
    
    (map-set reward-milestones
      { milestone-id: milestone-id }
      {
        gardener: gardener,
        milestone-type: milestone-type,
        achieved-at: stacks-block-height,
        bonus-reward: bonus-reward
      }
    )
    
    ;; Award bonus directly
    (match (map-get? gardener-balances { gardener: gardener })
      existing-balance
        (map-set gardener-balances
          { gardener: gardener }
          {
            balance: (+ (get balance existing-balance) bonus-reward),
            total-earned: (+ (get total-earned existing-balance) bonus-reward),
            last-claim: stacks-block-height
          }
        )
      (map-set gardener-balances
        { gardener: gardener }
        {
          balance: bonus-reward,
          total-earned: bonus-reward,
          last-claim: stacks-block-height
        }
      )
    )
    
    (var-set total-tokens-distributed (+ (var-get total-tokens-distributed) bonus-reward))
    (var-set reward-pool (- (var-get reward-pool) bonus-reward))
    
    (ok true)
  )
)

(define-public (transfer-tokens (recipient principal) (amount uint))
  (let
    (
      (sender-balance (default-to 
        { balance: u0, total-earned: u0, last-claim: u0 }
        (map-get? gardener-balances { gardener: tx-sender })
      ))
      (recipient-balance (default-to 
        { balance: u0, total-earned: u0, last-claim: u0 }
        (map-get? gardener-balances { gardener: recipient })
      ))
    )
    ;; Validation
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (>= (get balance sender-balance) amount) ERR-INSUFFICIENT-BALANCE)
    
    ;; Update balances
    (map-set gardener-balances
      { gardener: tx-sender }
      (merge sender-balance { balance: (- (get balance sender-balance) amount) })
    )
    
    (map-set gardener-balances
      { gardener: recipient }
      (merge recipient-balance { balance: (+ (get balance recipient-balance) amount) })
    )
    
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-balance (gardener principal))
  (ok (map-get? gardener-balances { gardener: gardener }))
)

(define-read-only (get-contribution (contribution-id uint))
  (ok (map-get? contributions { contribution-id: contribution-id }))
)

(define-read-only (get-gardener-contributions (gardener principal))
  (ok (map-get? gardener-contributions { gardener: gardener }))
)

(define-read-only (get-contribution-type-stats (type-name (string-ascii 30)))
  (ok (map-get? contribution-types { type-name: type-name }))
)

(define-read-only (get-total-tokens-distributed)
  (ok (var-get total-tokens-distributed))
)

(define-read-only (get-reward-pool)
  (ok (var-get reward-pool))
)

(define-read-only (get-total-contributions)
  (ok (var-get contribution-counter))
)

(define-read-only (get-milestone (milestone-id uint))
  (ok (map-get? reward-milestones { milestone-id: milestone-id }))
)

;; title: gardener-contribution-rewards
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


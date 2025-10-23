;; harvest-yield-tracker.clar
;; Record crop production, seasonal trends, success rates, and community food bank donations

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-HARVEST-NOT-FOUND (err u301))
(define-constant ERR-INVALID-QUANTITY (err u302))
(define-constant ERR-INVALID-QUALITY (err u303))
(define-constant ERR-SEASON-NOT-FOUND (err u304))
(define-constant ERR-DONATION-NOT-FOUND (err u305))
(define-constant ERR-PLOT-NOT-FOUND (err u306))

;; Data Variables
(define-data-var harvest-counter uint u0)
(define-data-var donation-counter uint u0)
(define-data-var total-yield uint u0)
(define-data-var total-donations uint u0)

;; Data Maps
(define-map harvest-records
  { harvest-id: uint }
  {
    plot-id: uint,
    gardener: principal,
    crop-type: (string-ascii 50),
    quantity: uint,
    quality-rating: uint,
    harvest-date: uint,
    season: (string-ascii 20),
    notes: (string-ascii 200)
  }
)

(define-map plot-harvests
  { plot-id: uint }
  { harvest-ids: (list 100 uint), total-harvests: uint }
)

(define-map crop-statistics
  { crop-type: (string-ascii 50), season: (string-ascii 20) }
  {
    total-quantity: uint,
    harvest-count: uint,
    average-quality: uint,
    success-rate: uint
  }
)

(define-map seasonal-trends
  { season: (string-ascii 20), year: uint }
  {
    total-yield: uint,
    plot-count: uint,
    top-crop: (string-ascii 50),
    average-quality: uint
  }
)

(define-map food-bank-donations
  { donation-id: uint }
  {
    harvest-id: uint,
    donor: principal,
    crop-type: (string-ascii 50),
    quantity: uint,
    food-bank: (string-ascii 100),
    donation-date: uint,
    verified: bool
  }
)

(define-map gardener-contributions
  { gardener: principal }
  {
    total-harvests: uint,
    total-yield: uint,
    total-donations: uint,
    top-crop: (string-ascii 50)
  }
)

;; Private Functions
(define-private (validate-quantity (quantity uint))
  (> quantity u0)
)

(define-private (validate-quality (rating uint))
  (and (>= rating u1) (<= rating u10))
)

(define-private (update-crop-statistics 
    (crop-type (string-ascii 50))
    (season (string-ascii 20))
    (quantity uint)
    (quality uint)
  )
  (let
    (
      (current-stats (default-to 
        { total-quantity: u0, harvest-count: u0, average-quality: u0, success-rate: u0 }
        (map-get? crop-statistics { crop-type: crop-type, season: season })
      ))
      (new-count (+ (get harvest-count current-stats) u1))
      (new-total (+ (get total-quantity current-stats) quantity))
      (new-avg-quality (/ (+ (* (get average-quality current-stats) (get harvest-count current-stats)) quality) new-count))
    )
    (map-set crop-statistics
      { crop-type: crop-type, season: season }
      {
        total-quantity: new-total,
        harvest-count: new-count,
        average-quality: new-avg-quality,
        success-rate: (if (>= new-avg-quality u7) u100 u75)
      }
    )
  )
)

;; Public Functions
(define-public (record-harvest
    (plot-id uint)
    (crop-type (string-ascii 50))
    (quantity uint)
    (quality-rating uint)
    (season (string-ascii 20))
    (notes (string-ascii 200))
  )
  (let
    (
      (new-harvest-id (+ (var-get harvest-counter) u1))
      (caller tx-sender)
    )
    ;; Validate inputs
    (asserts! (validate-quantity quantity) ERR-INVALID-QUANTITY)
    (asserts! (validate-quality quality-rating) ERR-INVALID-QUALITY)
    
    ;; Create harvest record
    (map-set harvest-records
      { harvest-id: new-harvest-id }
      {
        plot-id: plot-id,
        gardener: caller,
        crop-type: crop-type,
        quantity: quantity,
        quality-rating: quality-rating,
        harvest-date: stacks-block-height,
        season: season,
        notes: notes
      }
    )
    
    ;; Update plot harvests
    (match (map-get? plot-harvests { plot-id: plot-id })
      existing-data
        (map-set plot-harvests
          { plot-id: plot-id }
          {
            harvest-ids: (unwrap-panic (as-max-len? (append (get harvest-ids existing-data) new-harvest-id) u100)),
            total-harvests: (+ (get total-harvests existing-data) u1)
          }
        )
      (map-set plot-harvests
        { plot-id: plot-id }
        { harvest-ids: (list new-harvest-id), total-harvests: u1 }
      )
    )
    
    ;; Update gardener contributions
    (match (map-get? gardener-contributions { gardener: caller })
      existing-contrib
        (map-set gardener-contributions
          { gardener: caller }
          {
            total-harvests: (+ (get total-harvests existing-contrib) u1),
            total-yield: (+ (get total-yield existing-contrib) quantity),
            total-donations: (get total-donations existing-contrib),
            top-crop: crop-type
          }
        )
      (map-set gardener-contributions
        { gardener: caller }
        {
          total-harvests: u1,
          total-yield: quantity,
          total-donations: u0,
          top-crop: crop-type
        }
      )
    )
    
    ;; Update crop statistics
    (update-crop-statistics crop-type season quantity quality-rating)
    
    ;; Update counters
    (var-set harvest-counter new-harvest-id)
    (var-set total-yield (+ (var-get total-yield) quantity))
    
    (ok new-harvest-id)
  )
)

(define-public (donate-to-food-bank
    (harvest-id uint)
    (quantity uint)
    (food-bank (string-ascii 100))
  )
  (let
    (
      (harvest (unwrap! (map-get? harvest-records { harvest-id: harvest-id }) ERR-HARVEST-NOT-FOUND))
      (new-donation-id (+ (var-get donation-counter) u1))
      (caller tx-sender)
    )
    ;; Authorization check
    (asserts! (is-eq (get gardener harvest) caller) ERR-NOT-AUTHORIZED)
    (asserts! (validate-quantity quantity) ERR-INVALID-QUANTITY)
    (asserts! (<= quantity (get quantity harvest)) ERR-INVALID-QUANTITY)
    
    ;; Create donation record
    (map-set food-bank-donations
      { donation-id: new-donation-id }
      {
        harvest-id: harvest-id,
        donor: caller,
        crop-type: (get crop-type harvest),
        quantity: quantity,
        food-bank: food-bank,
        donation-date: stacks-block-height,
        verified: false
      }
    )
    
    ;; Update gardener contributions
    (match (map-get? gardener-contributions { gardener: caller })
      existing-contrib
        (map-set gardener-contributions
          { gardener: caller }
          (merge existing-contrib {
            total-donations: (+ (get total-donations existing-contrib) quantity)
          })
        )
      ;; Should not happen as gardener must have harvests first
      false
    )
    
    ;; Update counters
    (var-set donation-counter new-donation-id)
    (var-set total-donations (+ (var-get total-donations) quantity))
    
    (ok new-donation-id)
  )
)

(define-public (verify-donation (donation-id uint))
  (let
    (
      (donation (unwrap! (map-get? food-bank-donations { donation-id: donation-id }) ERR-DONATION-NOT-FOUND))
    )
    (map-set food-bank-donations
      { donation-id: donation-id }
      (merge donation { verified: true })
    )
    (ok true)
  )
)

(define-public (update-seasonal-trends
    (season (string-ascii 20))
    (year uint)
    (total-yield-amount uint)
    (plot-count uint)
    (top-crop (string-ascii 50))
    (avg-quality uint)
  )
  (begin
    (map-set seasonal-trends
      { season: season, year: year }
      {
        total-yield: total-yield-amount,
        plot-count: plot-count,
        top-crop: top-crop,
        average-quality: avg-quality
      }
    )
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-harvest-record (harvest-id uint))
  (ok (map-get? harvest-records { harvest-id: harvest-id }))
)

(define-read-only (get-plot-harvest-data (plot-id uint))
  (ok (map-get? plot-harvests { plot-id: plot-id }))
)

(define-read-only (get-crop-statistics (crop-type (string-ascii 50)) (season (string-ascii 20)))
  (ok (map-get? crop-statistics { crop-type: crop-type, season: season }))
)

(define-read-only (get-seasonal-trends (season (string-ascii 20)) (year uint))
  (ok (map-get? seasonal-trends { season: season, year: year }))
)

(define-read-only (get-donation-record (donation-id uint))
  (ok (map-get? food-bank-donations { donation-id: donation-id }))
)

(define-read-only (get-gardener-stats (gardener principal))
  (ok (map-get? gardener-contributions { gardener: gardener }))
)

(define-read-only (get-total-harvests)
  (ok (var-get harvest-counter))
)

(define-read-only (get-total-yield)
  (ok (var-get total-yield))
)

(define-read-only (get-total-donations)
  (ok (var-get total-donations))
)

(define-read-only (get-total-donation-records)
  (ok (var-get donation-counter))
)

;; title: harvest-yield-tracker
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


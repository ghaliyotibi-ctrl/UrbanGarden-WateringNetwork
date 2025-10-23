;; irrigation-schedule-optimizer.clar
;; Track weather forecasts, automate watering alerts, coordinate shared hose times, and log water consumption

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-SCHEDULE-NOT-FOUND (err u201))
(define-constant ERR-INVALID-TIME (err u202))
(define-constant ERR-INVALID-DURATION (err u203))
(define-constant ERR-TIME-SLOT-OCCUPIED (err u204))
(define-constant ERR-WEATHER-NOT-FOUND (err u205))
(define-constant ERR-INVALID-WATER-AMOUNT (err u206))
(define-constant ERR-SCHEDULE-ALREADY-COMPLETED (err u207))

;; Data Variables
(define-data-var schedule-counter uint u0)
(define-data-var total-water-consumed uint u0)
(define-data-var alert-counter uint u0)

;; Data Maps
(define-map irrigation-schedules
  { schedule-id: uint }
  {
    plot-id: uint,
    gardener: principal,
    start-time: uint,
    duration: uint,
    water-amount: uint,
    hose-location: (string-ascii 50),
    status: (string-ascii 20),
    created-at: uint,
    completed-at: (optional uint)
  }
)

(define-map time-slot-bookings
  { time-slot: uint, hose-location: (string-ascii 50) }
  { schedule-id: uint, is-occupied: bool }
)

(define-map weather-data
  { date: uint }
  {
    temperature: uint,
    precipitation-chance: uint,
    humidity: uint,
    wind-speed: uint,
    recorded-by: principal,
    recorded-at: uint
  }
)

(define-map watering-alerts
  { alert-id: uint }
  {
    plot-id: uint,
    alert-type: (string-ascii 30),
    message: (string-ascii 200),
    priority: uint,
    created-at: uint,
    is-acknowledged: bool
  }
)

(define-map water-consumption-log
  { log-id: uint }
  {
    plot-id: uint,
    gardener: principal,
    water-used: uint,
    duration: uint,
    timestamp: uint,
    efficiency-rating: uint
  }
)

(define-map gardener-schedules
  { gardener: principal }
  { schedule-ids: (list 100 uint) }
)

(define-map consumption-counter
  { tracker: (string-ascii 10) }
  { count: uint }
)

;; Private Functions
(define-private (is-time-slot-available (time-slot uint) (hose-location (string-ascii 50)))
  (match (map-get? time-slot-bookings { time-slot: time-slot, hose-location: hose-location })
    booking (not (get is-occupied booking))
    true
  )
)

(define-private (validate-duration (duration uint))
  (and (> duration u0) (<= duration u240))
)

(define-private (validate-water-amount (amount uint))
  (and (> amount u0) (<= amount u10000))
)

;; Public Functions
(define-public (create-irrigation-schedule
    (plot-id uint)
    (start-time uint)
    (duration uint)
    (water-amount uint)
    (hose-location (string-ascii 50))
  )
  (let
    (
      (new-schedule-id (+ (var-get schedule-counter) u1))
      (caller tx-sender)
    )
    ;; Validate inputs
    (asserts! (> start-time stacks-block-height) ERR-INVALID-TIME)
    (asserts! (validate-duration duration) ERR-INVALID-DURATION)
    (asserts! (validate-water-amount water-amount) ERR-INVALID-WATER-AMOUNT)
    (asserts! (is-time-slot-available start-time hose-location) ERR-TIME-SLOT-OCCUPIED)
    
    ;; Create schedule
    (map-set irrigation-schedules
      { schedule-id: new-schedule-id }
      {
        plot-id: plot-id,
        gardener: caller,
        start-time: start-time,
        duration: duration,
        water-amount: water-amount,
        hose-location: hose-location,
        status: "scheduled",
        created-at: stacks-block-height,
        completed-at: none
      }
    )
    
    ;; Book time slot
    (map-set time-slot-bookings
      { time-slot: start-time, hose-location: hose-location }
      { schedule-id: new-schedule-id, is-occupied: true }
    )
    
    ;; Update gardener's schedules
    (match (map-get? gardener-schedules { gardener: caller })
      existing-data
        (map-set gardener-schedules
          { gardener: caller }
          { schedule-ids: (unwrap-panic (as-max-len? (append (get schedule-ids existing-data) new-schedule-id) u100)) }
        )
      (map-set gardener-schedules
        { gardener: caller }
        { schedule-ids: (list new-schedule-id) }
      )
    )
    
    ;; Update counter
    (var-set schedule-counter new-schedule-id)
    
    (ok new-schedule-id)
  )
)

(define-public (complete-irrigation-schedule
    (schedule-id uint)
    (actual-water-used uint)
  )
  (let
    (
      (schedule (unwrap! (map-get? irrigation-schedules { schedule-id: schedule-id }) ERR-SCHEDULE-NOT-FOUND))
      (log-counter (default-to { count: u0 } (map-get? consumption-counter { tracker: "log" })))
      (new-log-id (+ (get count log-counter) u1))
    )
    ;; Authorization check
    (asserts! (is-eq (get gardener schedule) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status schedule) "scheduled") ERR-SCHEDULE-ALREADY-COMPLETED)
    (asserts! (validate-water-amount actual-water-used) ERR-INVALID-WATER-AMOUNT)
    
    ;; Update schedule status
    (map-set irrigation-schedules
      { schedule-id: schedule-id }
      (merge schedule {
        status: "completed",
        completed-at: (some stacks-block-height)
      })
    )
    
    ;; Log water consumption
    (map-set water-consumption-log
      { log-id: new-log-id }
      {
        plot-id: (get plot-id schedule),
        gardener: tx-sender,
        water-used: actual-water-used,
        duration: (get duration schedule),
        timestamp: stacks-block-height,
        efficiency-rating: (if (<= actual-water-used (get water-amount schedule)) u100 u75)
      }
    )
    
    ;; Update counters
    (map-set consumption-counter
      { tracker: "log" }
      { count: new-log-id }
    )
    (var-set total-water-consumed (+ (var-get total-water-consumed) actual-water-used))
    
    ;; Release time slot
    (map-set time-slot-bookings
      { time-slot: (get start-time schedule), hose-location: (get hose-location schedule) }
      { schedule-id: schedule-id, is-occupied: false }
    )
    
    (ok true)
  )
)

(define-public (record-weather-data
    (date uint)
    (temperature uint)
    (precipitation-chance uint)
    (humidity uint)
    (wind-speed uint)
  )
  (begin
    (map-set weather-data
      { date: date }
      {
        temperature: temperature,
        precipitation-chance: precipitation-chance,
        humidity: humidity,
        wind-speed: wind-speed,
        recorded-by: tx-sender,
        recorded-at: stacks-block-height
      }
    )
    (ok true)
  )
)

(define-public (create-watering-alert
    (plot-id uint)
    (alert-type (string-ascii 30))
    (message (string-ascii 200))
    (priority uint)
  )
  (let
    (
      (new-alert-id (+ (var-get alert-counter) u1))
    )
    (map-set watering-alerts
      { alert-id: new-alert-id }
      {
        plot-id: plot-id,
        alert-type: alert-type,
        message: message,
        priority: priority,
        created-at: stacks-block-height,
        is-acknowledged: false
      }
    )
    
    (var-set alert-counter new-alert-id)
    
    (ok new-alert-id)
  )
)

(define-public (acknowledge-alert (alert-id uint))
  (let
    (
      (alert (unwrap! (map-get? watering-alerts { alert-id: alert-id }) ERR-SCHEDULE-NOT-FOUND))
    )
    (map-set watering-alerts
      { alert-id: alert-id }
      (merge alert { is-acknowledged: true })
    )
    (ok true)
  )
)

(define-public (cancel-schedule (schedule-id uint))
  (let
    (
      (schedule (unwrap! (map-get? irrigation-schedules { schedule-id: schedule-id }) ERR-SCHEDULE-NOT-FOUND))
    )
    (asserts! (is-eq (get gardener schedule) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status schedule) "scheduled") ERR-SCHEDULE-ALREADY-COMPLETED)
    
    ;; Update schedule
    (map-set irrigation-schedules
      { schedule-id: schedule-id }
      (merge schedule { status: "cancelled" })
    )
    
    ;; Release time slot
    (map-set time-slot-bookings
      { time-slot: (get start-time schedule), hose-location: (get hose-location schedule) }
      { schedule-id: schedule-id, is-occupied: false }
    )
    
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-schedule (schedule-id uint))
  (ok (map-get? irrigation-schedules { schedule-id: schedule-id }))
)

(define-read-only (get-weather-data (date uint))
  (ok (map-get? weather-data { date: date }))
)

(define-read-only (get-alert (alert-id uint))
  (ok (map-get? watering-alerts { alert-id: alert-id }))
)

(define-read-only (get-consumption-log (log-id uint))
  (ok (map-get? water-consumption-log { log-id: log-id }))
)

(define-read-only (get-gardener-schedules (gardener principal))
  (ok (map-get? gardener-schedules { gardener: gardener }))
)

(define-read-only (get-total-water-consumed)
  (ok (var-get total-water-consumed))
)

(define-read-only (get-total-schedules)
  (ok (var-get schedule-counter))
)

(define-read-only (get-total-alerts)
  (ok (var-get alert-counter))
)

(define-read-only (is-time-slot-free (time-slot uint) (hose-location (string-ascii 50)))
  (ok (is-time-slot-available time-slot hose-location))
)

;; title: irrigation-schedule-optimizer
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


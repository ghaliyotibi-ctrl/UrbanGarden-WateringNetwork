;; plot-sensor-registry.clar
;; Map garden plots with soil moisture levels, sunlight exposure, plant types, and water access points

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-PLOT-NOT-FOUND (err u101))
(define-constant ERR-PLOT-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-MOISTURE (err u103))
(define-constant ERR-INVALID-SUNLIGHT (err u104))
(define-constant ERR-INVALID-PLANT-TYPE (err u105))
(define-constant ERR-PLOT-NOT-ACTIVE (err u106))

;; Data Variables
(define-data-var plot-counter uint u0)
(define-data-var total-active-plots uint u0)

;; Data Maps
(define-map plots
  { plot-id: uint }
  {
    owner: principal,
    soil-moisture: uint,
    sunlight-exposure: uint,
    plant-type: (string-ascii 50),
    water-access-point: (string-ascii 50),
    location-x: uint,
    location-y: uint,
    plot-size: uint,
    last-updated: uint,
    is-active: bool
  }
)

(define-map plot-owners
  { owner: principal }
  { plot-ids: (list 100 uint) }
)

(define-map sensor-readings
  { plot-id: uint, reading-id: uint }
  {
    timestamp: uint,
    moisture-level: uint,
    temperature: uint,
    humidity: uint,
    recorded-by: principal
  }
)

(define-map plot-reading-counter
  { plot-id: uint }
  { count: uint }
)

;; Private Functions
(define-private (is-plot-owner (plot-id uint) (user principal))
  (match (map-get? plots { plot-id: plot-id })
    plot (is-eq (get owner plot) user)
    false
  )
)

(define-private (validate-moisture (moisture uint))
  (and (>= moisture u0) (<= moisture u100))
)

(define-private (validate-sunlight (sunlight uint))
  (and (>= sunlight u0) (<= sunlight u100))
)

;; Public Functions
(define-public (register-plot 
    (soil-moisture uint) 
    (sunlight-exposure uint) 
    (plant-type (string-ascii 50))
    (water-access-point (string-ascii 50))
    (location-x uint)
    (location-y uint)
    (plot-size uint)
  )
  (let
    (
      (new-plot-id (+ (var-get plot-counter) u1))
      (caller tx-sender)
    )
    ;; Validate inputs
    (asserts! (validate-moisture soil-moisture) ERR-INVALID-MOISTURE)
    (asserts! (validate-sunlight sunlight-exposure) ERR-INVALID-SUNLIGHT)
    (asserts! (> (len plant-type) u0) ERR-INVALID-PLANT-TYPE)
    
    ;; Create plot
    (map-set plots
      { plot-id: new-plot-id }
      {
        owner: caller,
        soil-moisture: soil-moisture,
        sunlight-exposure: sunlight-exposure,
        plant-type: plant-type,
        water-access-point: water-access-point,
        location-x: location-x,
        location-y: location-y,
        plot-size: plot-size,
        last-updated: stacks-block-height,
        is-active: true
      }
    )
    
    ;; Update owner's plot list
    (match (map-get? plot-owners { owner: caller })
      existing-data
        (map-set plot-owners
          { owner: caller }
          { plot-ids: (unwrap-panic (as-max-len? (append (get plot-ids existing-data) new-plot-id) u100)) }
        )
      (map-set plot-owners
        { owner: caller }
        { plot-ids: (list new-plot-id) }
      )
    )
    
    ;; Initialize reading counter
    (map-set plot-reading-counter
      { plot-id: new-plot-id }
      { count: u0 }
    )
    
    ;; Update counters
    (var-set plot-counter new-plot-id)
    (var-set total-active-plots (+ (var-get total-active-plots) u1))
    
    (ok new-plot-id)
  )
)

(define-public (update-plot-data
    (plot-id uint)
    (soil-moisture uint)
    (sunlight-exposure uint)
    (plant-type (string-ascii 50))
  )
  (let
    (
      (plot (unwrap! (map-get? plots { plot-id: plot-id }) ERR-PLOT-NOT-FOUND))
    )
    ;; Authorization check
    (asserts! (is-plot-owner plot-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active plot) ERR-PLOT-NOT-ACTIVE)
    
    ;; Validate inputs
    (asserts! (validate-moisture soil-moisture) ERR-INVALID-MOISTURE)
    (asserts! (validate-sunlight sunlight-exposure) ERR-INVALID-SUNLIGHT)
    
    ;; Update plot
    (map-set plots
      { plot-id: plot-id }
      (merge plot {
        soil-moisture: soil-moisture,
        sunlight-exposure: sunlight-exposure,
        plant-type: plant-type,
        last-updated: stacks-block-height
      })
    )
    
    (ok true)
  )
)

(define-public (record-sensor-reading
    (plot-id uint)
    (moisture-level uint)
    (temperature uint)
    (humidity uint)
  )
  (let
    (
      (plot (unwrap! (map-get? plots { plot-id: plot-id }) ERR-PLOT-NOT-FOUND))
      (counter-data (default-to { count: u0 } (map-get? plot-reading-counter { plot-id: plot-id })))
      (new-reading-id (+ (get count counter-data) u1))
    )
    ;; Authorization check
    (asserts! (is-plot-owner plot-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active plot) ERR-PLOT-NOT-ACTIVE)
    
    ;; Record sensor reading
    (map-set sensor-readings
      { plot-id: plot-id, reading-id: new-reading-id }
      {
        timestamp: stacks-block-height,
        moisture-level: moisture-level,
        temperature: temperature,
        humidity: humidity,
        recorded-by: tx-sender
      }
    )
    
    ;; Update counter
    (map-set plot-reading-counter
      { plot-id: plot-id }
      { count: new-reading-id }
    )
    
    (ok new-reading-id)
  )
)

(define-public (deactivate-plot (plot-id uint))
  (let
    (
      (plot (unwrap! (map-get? plots { plot-id: plot-id }) ERR-PLOT-NOT-FOUND))
    )
    (asserts! (is-plot-owner plot-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active plot) ERR-PLOT-NOT-ACTIVE)
    
    (map-set plots
      { plot-id: plot-id }
      (merge plot { is-active: false })
    )
    
    (var-set total-active-plots (- (var-get total-active-plots) u1))
    
    (ok true)
  )
)

(define-public (reactivate-plot (plot-id uint))
  (let
    (
      (plot (unwrap! (map-get? plots { plot-id: plot-id }) ERR-PLOT-NOT-FOUND))
    )
    (asserts! (is-plot-owner plot-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (get is-active plot)) ERR-PLOT-NOT-ACTIVE)
    
    (map-set plots
      { plot-id: plot-id }
      (merge plot { is-active: true })
    )
    
    (var-set total-active-plots (+ (var-get total-active-plots) u1))
    
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-plot-info (plot-id uint))
  (ok (map-get? plots { plot-id: plot-id }))
)

(define-read-only (get-sensor-reading (plot-id uint) (reading-id uint))
  (ok (map-get? sensor-readings { plot-id: plot-id, reading-id: reading-id }))
)

(define-read-only (get-plot-reading-count (plot-id uint))
  (ok (default-to { count: u0 } (map-get? plot-reading-counter { plot-id: plot-id })))
)

(define-read-only (get-owner-plots (owner principal))
  (ok (map-get? plot-owners { owner: owner }))
)

(define-read-only (get-total-plots)
  (ok (var-get plot-counter))
)

(define-read-only (get-active-plots-count)
  (ok (var-get total-active-plots))
)

(define-read-only (is-plot-active (plot-id uint))
  (match (map-get? plots { plot-id: plot-id })
    plot (ok (get is-active plot))
    ERR-PLOT-NOT-FOUND
  )
)

;; title: plot-sensor-registry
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


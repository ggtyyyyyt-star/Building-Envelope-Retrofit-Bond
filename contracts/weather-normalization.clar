;; title: weather-normalization
;; version: 1.0.0
;; summary: Weather normalization contract for HDD/CDD regression analysis
;; description: Handles heating and cooling degree day regression with occupancy and internal gains adjustments

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-BUILDING (err u101))
(define-constant ERR-INVALID-READING (err u102))
(define-constant ERR-INVALID-BASELINE (err u103))
(define-constant ERR-ALREADY-EXISTS (err u104))
(define-constant ERR-NOT-FOUND (err u105))
(define-constant ERR-INVALID-OCCUPANCY (err u106))
(define-constant ERR-INVALID-TEMPERATURE (err u107))

;; Data variables
(define-data-var contract-owner principal tx-sender)
(define-data-var baseline-balance-point uint u650) ;; 65.0F in tenths

;; Building registry - tracks registered buildings
(define-map buildings
  { building-id: uint }
  {
    owner: principal,
    baseline-established: bool,
    baseline-consumption: uint,
    balance-point: uint,
    active: bool
  }
)

;; Energy consumption readings with weather data
(define-map energy-readings
  { building-id: uint, timestamp: uint }
  {
    consumption: uint, ;; kWh
    heating-degree-days: uint,
    cooling-degree-days: uint,
    occupancy-factor: uint, ;; Percentage (0-100)
    internal-gains: uint, ;; kWh
    recorded-by: principal
  }
)

;; Baseline period data
(define-map baseline-periods
  { building-id: uint }
  {
    start-timestamp: uint,
    end-timestamp: uint,
    total-consumption: uint,
    total-hdd: uint,
    total-cdd: uint,
    reading-count: uint,
    average-occupancy: uint
  }
)

;; Regression coefficients for each building
(define-map regression-coefficients
  { building-id: uint }
  {
    heating-slope: uint, ;; kWh per HDD (scaled by 1000)
    cooling-slope: uint, ;; kWh per CDD (scaled by 1000)
    base-load: uint, ;; kWh
    r-squared: uint, ;; Coefficient of determination (scaled by 1000)
    calculated-at: uint
  }
)

;; Public functions

;; Register a new building
(define-public (register-building (building-id uint) (balance-point uint))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-none (map-get? buildings { building-id: building-id })) ERR-ALREADY-EXISTS)
    (asserts! (and (>= balance-point u550) (<= balance-point u750)) ERR-INVALID-TEMPERATURE)
    (ok (map-set buildings
      { building-id: building-id }
      {
        owner: caller,
        baseline-established: false,
        baseline-consumption: u0,
        balance-point: balance-point,
        active: true
      }
    ))
  )
)

;; Record energy consumption reading
(define-public (record-reading 
  (building-id uint)
  (timestamp uint)
  (consumption uint)
  (heating-degree-days uint)
  (cooling-degree-days uint)
  (occupancy-factor uint)
  (internal-gains uint))
  (let
    (
      (building (unwrap! (map-get? buildings { building-id: building-id }) ERR-INVALID-BUILDING))
    )
    (asserts! (get active building) ERR-INVALID-BUILDING)
    (asserts! (<= occupancy-factor u100) ERR-INVALID-OCCUPANCY)
    (asserts! (> consumption u0) ERR-INVALID-READING)
    (ok (map-set energy-readings
      { building-id: building-id, timestamp: timestamp }
      {
        consumption: consumption,
        heating-degree-days: heating-degree-days,
        cooling-degree-days: cooling-degree-days,
        occupancy-factor: occupancy-factor,
        internal-gains: internal-gains,
        recorded-by: tx-sender
      }
    ))
  )
)

;; Establish baseline period
(define-public (establish-baseline
  (building-id uint)
  (start-timestamp uint)
  (end-timestamp uint)
  (total-consumption uint)
  (total-hdd uint)
  (total-cdd uint)
  (reading-count uint)
  (average-occupancy uint))
  (let
    (
      (building (unwrap! (map-get? buildings { building-id: building-id }) ERR-INVALID-BUILDING))
    )
    (asserts! (is-eq (get owner building) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (< start-timestamp end-timestamp) ERR-INVALID-BASELINE)
    (asserts! (> reading-count u0) ERR-INVALID-BASELINE)
    (map-set baseline-periods
      { building-id: building-id }
      {
        start-timestamp: start-timestamp,
        end-timestamp: end-timestamp,
        total-consumption: total-consumption,
        total-hdd: total-hdd,
        total-cdd: total-cdd,
        reading-count: reading-count,
        average-occupancy: average-occupancy
      }
    )
    (ok (map-set buildings
      { building-id: building-id }
      (merge building { baseline-established: true, baseline-consumption: total-consumption })
    ))
  )
)

;; Calculate and store regression coefficients
(define-public (calculate-regression
  (building-id uint)
  (heating-slope uint)
  (cooling-slope uint)
  (base-load uint)
  (r-squared uint))
  (let
    (
      (building (unwrap! (map-get? buildings { building-id: building-id }) ERR-INVALID-BUILDING))
    )
    (asserts! (is-eq (get owner building) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get baseline-established building) ERR-INVALID-BASELINE)
    (asserts! (<= r-squared u1000) ERR-INVALID-READING)
    (ok (map-set regression-coefficients
      { building-id: building-id }
      {
        heating-slope: heating-slope,
        cooling-slope: cooling-slope,
        base-load: base-load,
        r-squared: r-squared,
        calculated-at: stacks-block-height
      }
    ))
  )
)

;; Update occupancy adjustment for a reading
(define-public (adjust-occupancy
  (building-id uint)
  (timestamp uint)
  (new-occupancy-factor uint))
  (let
    (
      (building (unwrap! (map-get? buildings { building-id: building-id }) ERR-INVALID-BUILDING))
      (reading (unwrap! (map-get? energy-readings { building-id: building-id, timestamp: timestamp }) ERR-NOT-FOUND))
    )
    (asserts! (is-eq (get owner building) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-occupancy-factor u100) ERR-INVALID-OCCUPANCY)
    (ok (map-set energy-readings
      { building-id: building-id, timestamp: timestamp }
      (merge reading { occupancy-factor: new-occupancy-factor })
    ))
  )
)

;; Deactivate building
(define-public (deactivate-building (building-id uint))
  (let
    (
      (building (unwrap! (map-get? buildings { building-id: building-id }) ERR-INVALID-BUILDING))
    )
    (asserts! (is-eq (get owner building) tx-sender) ERR-NOT-AUTHORIZED)
    (ok (map-set buildings
      { building-id: building-id }
      (merge building { active: false })
    ))
  )
)

;; Read-only functions

;; Get building information
(define-read-only (get-building (building-id uint))
  (map-get? buildings { building-id: building-id })
)

;; Get energy reading
(define-read-only (get-reading (building-id uint) (timestamp uint))
  (map-get? energy-readings { building-id: building-id, timestamp: timestamp })
)

;; Get baseline period
(define-read-only (get-baseline-period (building-id uint))
  (map-get? baseline-periods { building-id: building-id })
)

;; Get regression coefficients
(define-read-only (get-regression (building-id uint))
  (map-get? regression-coefficients { building-id: building-id })
)

;; Calculate normalized consumption
(define-read-only (calculate-normalized-consumption
  (building-id uint)
  (consumption uint)
  (hdd uint)
  (cdd uint)
  (occupancy-factor uint))
  (let
    (
      (coefficients (unwrap! (map-get? regression-coefficients { building-id: building-id }) ERR-NOT-FOUND))
      (heating-component (/ (* (get heating-slope coefficients) hdd) u1000))
      (cooling-component (/ (* (get cooling-slope coefficients) cdd) u1000))
      (base (get base-load coefficients))
      (occupancy-adjustment (/ (* consumption occupancy-factor) u100))
      (predicted (+ (+ heating-component cooling-component) base))
    )
    (ok {
      predicted: predicted,
      actual: consumption,
      occupancy-adjusted: occupancy-adjustment,
      variance: (if (> consumption predicted) (- consumption predicted) (- predicted consumption))
    })
  )
)

;; Check if building is authorized
(define-read-only (is-building-owner (building-id uint) (caller principal))
  (match (map-get? buildings { building-id: building-id })
    building (is-eq (get owner building) caller)
    false
  )
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (var-get contract-owner)
)


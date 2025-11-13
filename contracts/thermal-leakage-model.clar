;; title: thermal-leakage-model
;; version: 1.0.0
;; summary: Thermal leakage calibration contract
;; description: Calibrates UA from interval data and blower door tests to quantify thermal performance

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INVALID-BUILDING (err u201))
(define-constant ERR-INVALID-TEST (err u202))
(define-constant ERR-INVALID-UA (err u203))
(define-constant ERR-ALREADY-EXISTS (err u204))
(define-constant ERR-NOT-FOUND (err u205))
(define-constant ERR-INVALID-PRESSURE (err u206))
(define-constant ERR-INVALID-INTERVAL (err u207))
(define-constant ERR-CALIBRATION-FAILED (err u208))

;; Data variables
(define-data-var contract-owner principal tx-sender)
(define-data-var standard-pressure uint u50) ;; 50 Pascals standard test pressure

;; Building envelope registry
(define-map building-envelopes
  { building-id: uint }
  {
    owner: principal,
    ua-value: uint, ;; Overall heat transfer coefficient (Btu/hr/F) scaled by 100
    calibrated: bool,
    last-updated: uint,
    active: bool
  }
)

;; Blower door test results
(define-map blower-door-tests
  { building-id: uint, test-id: uint }
  {
    test-date: uint,
    test-pressure: uint, ;; Pascals
    air-leakage-rate: uint, ;; CFM at test pressure
    building-volume: uint, ;; cubic feet
    ach50: uint, ;; Air changes per hour at 50 Pa (scaled by 100)
    tested-by: principal,
    certified: bool
  }
)

;; Interval energy data points
(define-map interval-data
  { building-id: uint, interval-id: uint }
  {
    timestamp: uint,
    energy-consumption: uint, ;; kWh
    indoor-temp: uint, ;; F scaled by 10
    outdoor-temp: uint, ;; F scaled by 10
    delta-temp: uint, ;; Temperature difference
    duration: uint ;; minutes
  }
)

;; Calibration results
(define-map calibration-results
  { building-id: uint }
  {
    calculated-ua: uint,
    blower-door-ua: uint,
    interval-data-ua: uint,
    variance: uint,
    confidence: uint, ;; Percentage (0-100)
    calibrated-at: uint,
    sample-size: uint
  }
)

;; Thermal improvement tracking
(define-map thermal-improvements
  { building-id: uint, improvement-id: uint }
  {
    improvement-date: uint,
    ua-before: uint,
    ua-after: uint,
    improvement-percentage: uint,
    description: (string-ascii 256),
    verified: bool
  }
)

;; Public functions

;; Register building envelope
(define-public (register-envelope (building-id uint))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-none (map-get? building-envelopes { building-id: building-id })) ERR-ALREADY-EXISTS)
    (ok (map-set building-envelopes
      { building-id: building-id }
      {
        owner: caller,
        ua-value: u0,
        calibrated: false,
        last-updated: stacks-block-height,
        active: true
      }
    ))
  )
)

;; Record blower door test
(define-public (record-blower-door-test
  (building-id uint)
  (test-id uint)
  (test-date uint)
  (test-pressure uint)
  (air-leakage-rate uint)
  (building-volume uint)
  (certified bool))
  (let
    (
      (envelope (unwrap! (map-get? building-envelopes { building-id: building-id }) ERR-INVALID-BUILDING))
      (ach50-calculated (/ (* air-leakage-rate u6000) building-volume)) ;; Calculate ACH50
    )
    (asserts! (get active envelope) ERR-INVALID-BUILDING)
    (asserts! (> test-pressure u0) ERR-INVALID-PRESSURE)
    (asserts! (> air-leakage-rate u0) ERR-INVALID-TEST)
    (ok (map-set blower-door-tests
      { building-id: building-id, test-id: test-id }
      {
        test-date: test-date,
        test-pressure: test-pressure,
        air-leakage-rate: air-leakage-rate,
        building-volume: building-volume,
        ach50: ach50-calculated,
        tested-by: tx-sender,
        certified: certified
      }
    ))
  )
)

;; Record interval energy data
(define-public (record-interval-data
  (building-id uint)
  (interval-id uint)
  (timestamp uint)
  (energy-consumption uint)
  (indoor-temp uint)
  (outdoor-temp uint)
  (duration uint))
  (let
    (
      (envelope (unwrap! (map-get? building-envelopes { building-id: building-id }) ERR-INVALID-BUILDING))
      (temp-delta (if (> indoor-temp outdoor-temp)
                    (- indoor-temp outdoor-temp)
                    (- outdoor-temp indoor-temp)))
    )
    (asserts! (get active envelope) ERR-INVALID-BUILDING)
    (asserts! (> duration u0) ERR-INVALID-INTERVAL)
    (ok (map-set interval-data
      { building-id: building-id, interval-id: interval-id }
      {
        timestamp: timestamp,
        energy-consumption: energy-consumption,
        indoor-temp: indoor-temp,
        outdoor-temp: outdoor-temp,
        delta-temp: temp-delta,
        duration: duration
      }
    ))
  )
)

;; Calculate and store calibrated UA value
(define-public (calibrate-ua
  (building-id uint)
  (calculated-ua uint)
  (blower-door-ua uint)
  (interval-data-ua uint)
  (sample-size uint))
  (let
    (
      (envelope (unwrap! (map-get? building-envelopes { building-id: building-id }) ERR-INVALID-BUILDING))
      (variance (if (> calculated-ua blower-door-ua)
                  (- calculated-ua blower-door-ua)
                  (- blower-door-ua calculated-ua)))
      (confidence (if (<= variance (/ calculated-ua u10)) u95 u75)) ;; 95% if within 10%
    )
    (asserts! (is-eq (get owner envelope) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> calculated-ua u0) ERR-INVALID-UA)
    (asserts! (> sample-size u0) ERR-CALIBRATION-FAILED)
    (map-set calibration-results
      { building-id: building-id }
      {
        calculated-ua: calculated-ua,
        blower-door-ua: blower-door-ua,
        interval-data-ua: interval-data-ua,
        variance: variance,
        confidence: confidence,
      calibrated-at: stacks-block-height,
        sample-size: sample-size
      }
    )
    (ok (map-set building-envelopes
      { building-id: building-id }
      (merge envelope {
        ua-value: calculated-ua,
        calibrated: true,
        last-updated: stacks-block-height
      })
    ))
  )
)

;; Record thermal improvement
(define-public (record-improvement
  (building-id uint)
  (improvement-id uint)
  (improvement-date uint)
  (ua-before uint)
  (ua-after uint)
  (description (string-ascii 256)))
  (let
    (
      (envelope (unwrap! (map-get? building-envelopes { building-id: building-id }) ERR-INVALID-BUILDING))
      (improvement-pct (if (> ua-before ua-after)
                         (/ (* (- ua-before ua-after) u100) ua-before)
                         u0))
    )
    (asserts! (is-eq (get owner envelope) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> ua-before u0) ERR-INVALID-UA)
    (asserts! (> ua-after u0) ERR-INVALID-UA)
    (ok (map-set thermal-improvements
      { building-id: building-id, improvement-id: improvement-id }
      {
        improvement-date: improvement-date,
        ua-before: ua-before,
        ua-after: ua-after,
        improvement-percentage: improvement-pct,
        description: description,
        verified: false
      }
    ))
  )
)

;; Verify thermal improvement
(define-public (verify-improvement
  (building-id uint)
  (improvement-id uint))
  (let
    (
      (envelope (unwrap! (map-get? building-envelopes { building-id: building-id }) ERR-INVALID-BUILDING))
      (improvement (unwrap! (map-get? thermal-improvements { building-id: building-id, improvement-id: improvement-id }) ERR-NOT-FOUND))
    )
    (asserts! (is-eq (get owner envelope) tx-sender) ERR-NOT-AUTHORIZED)
    (ok (map-set thermal-improvements
      { building-id: building-id, improvement-id: improvement-id }
      (merge improvement { verified: true })
    ))
  )
)

;; Update UA value
(define-public (update-ua (building-id uint) (new-ua uint))
  (let
    (
      (envelope (unwrap! (map-get? building-envelopes { building-id: building-id }) ERR-INVALID-BUILDING))
    )
    (asserts! (is-eq (get owner envelope) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> new-ua u0) ERR-INVALID-UA)
    (ok (map-set building-envelopes
      { building-id: building-id }
      (merge envelope {
        ua-value: new-ua,
        last-updated: stacks-block-height
      })
    ))
  )
)

;; Read-only functions

;; Get building envelope
(define-read-only (get-envelope (building-id uint))
  (map-get? building-envelopes { building-id: building-id })
)

;; Get blower door test
(define-read-only (get-blower-door-test (building-id uint) (test-id uint))
  (map-get? blower-door-tests { building-id: building-id, test-id: test-id })
)

;; Get interval data
(define-read-only (get-interval-data (building-id uint) (interval-id uint))
  (map-get? interval-data { building-id: building-id, interval-id: interval-id })
)

;; Get calibration results
(define-read-only (get-calibration (building-id uint))
  (map-get? calibration-results { building-id: building-id })
)

;; Get thermal improvement
(define-read-only (get-improvement (building-id uint) (improvement-id uint))
  (map-get? thermal-improvements { building-id: building-id, improvement-id: improvement-id })
)

;; Calculate estimated heat loss
(define-read-only (calculate-heat-loss
  (building-id uint)
  (indoor-temp uint)
  (outdoor-temp uint))
  (let
    (
      (envelope (unwrap! (map-get? building-envelopes { building-id: building-id }) ERR-INVALID-BUILDING))
      (ua (get ua-value envelope))
      (temp-delta (if (> indoor-temp outdoor-temp)
                    (- indoor-temp outdoor-temp)
                    (- outdoor-temp indoor-temp)))
      (heat-loss (/ (* ua temp-delta) u100)) ;; Btu/hr
    )
    (ok {
      ua-value: ua,
      temperature-delta: temp-delta,
      heat-loss-rate: heat-loss,
      calibrated: (get calibrated envelope)
    })
  )
)

;; Check building ownership
(define-read-only (is-envelope-owner (building-id uint) (caller principal))
  (match (map-get? building-envelopes { building-id: building-id })
    envelope (is-eq (get owner envelope) caller)
    false
  )
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (var-get contract-owner)
)


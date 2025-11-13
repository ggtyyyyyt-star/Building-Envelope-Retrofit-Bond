;; title: pay-for-savings
;; version: 1.0.0
;; summary: Performance-based payment contract for energy savings
;; description: Manages payments based on verified MMBtu savings with comfort and moisture constraints

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-INVALID-CONTRACT (err u301))
(define-constant ERR-INVALID-PAYMENT (err u302))
(define-constant ERR-INSUFFICIENT-FUNDS (err u303))
(define-constant ERR-ALREADY-EXISTS (err u304))
(define-constant ERR-NOT-FOUND (err u305))
(define-constant ERR-INVALID-SAVINGS (err u306))
(define-constant ERR-COMFORT-VIOLATION (err u307))
(define-constant ERR-MOISTURE-VIOLATION (err u308))
(define-constant ERR-CONTRACT-INACTIVE (err u309))
(define-constant ERR-PAYMENT-FAILED (err u310))

;; Constants
(define-constant MMBTU-TO-KWH u293) ;; 1 MMBtu = 293 kWh (scaled)
(define-constant MIN-COMFORT-TEMP u680) ;; 68.0F in tenths
(define-constant MAX-COMFORT-TEMP u780) ;; 78.0F in tenths
(define-constant MAX-MOISTURE-LEVEL u60) ;; 60% relative humidity

;; Data variables
(define-data-var contract-owner principal tx-sender)
(define-data-var default-price-per-mmbtu uint u5000) ;; $50.00 per MMBtu (in cents)

;; Savings contracts registry
(define-map savings-contracts
  { contract-id: uint }
  {
    building-id: uint,
    owner: principal,
    investor: principal,
    price-per-mmbtu: uint,
    baseline-consumption: uint,
    contract-start: uint,
    contract-end: uint,
    total-paid: uint,
    total-savings: uint,
    active: bool
  }
)

;; Savings periods and measurements
(define-map savings-periods
  { contract-id: uint, period-id: uint }
  {
    period-start: uint,
    period-end: uint,
    baseline-consumption: uint,
    actual-consumption: uint,
    mmbtu-saved: uint,
    payment-amount: uint,
    verified: bool,
    paid: bool
  }
)

;; Comfort monitoring data
(define-map comfort-metrics
  { contract-id: uint, period-id: uint }
  {
    avg-temperature: uint,
    min-temperature: uint,
    max-temperature: uint,
    comfort-violations: uint,
    compliant: bool
  }
)

;; Moisture monitoring data
(define-map moisture-metrics
  { contract-id: uint, period-id: uint }
  {
    avg-humidity: uint,
    max-humidity: uint,
    moisture-violations: uint,
    compliant: bool
  }
)

;; Payment history
(define-map payment-records
  { contract-id: uint, payment-id: uint }
  {
    period-id: uint,
    amount: uint,
    mmbtu-saved: uint,
    paid-at: uint,
    paid-to: principal,
    transaction-id: (optional (buff 32))
  }
)

;; Escrow balances
(define-map escrow-balances
  { contract-id: uint }
  { balance: uint }
)

;; Public functions

;; Create new savings contract
(define-public (create-savings-contract
  (contract-id uint)
  (building-id uint)
  (investor principal)
  (price-per-mmbtu uint)
  (baseline-consumption uint)
  (contract-start uint)
  (contract-end uint))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-none (map-get? savings-contracts { contract-id: contract-id })) ERR-ALREADY-EXISTS)
    (asserts! (< contract-start contract-end) ERR-INVALID-CONTRACT)
    (asserts! (> price-per-mmbtu u0) ERR-INVALID-PAYMENT)
    (ok (map-set savings-contracts
      { contract-id: contract-id }
      {
        building-id: building-id,
        owner: caller,
        investor: investor,
        price-per-mmbtu: price-per-mmbtu,
        baseline-consumption: baseline-consumption,
        contract-start: contract-start,
        contract-end: contract-end,
        total-paid: u0,
        total-savings: u0,
        active: true
      }
    ))
  )
)

;; Record savings period
(define-public (record-savings-period
  (contract-id uint)
  (period-id uint)
  (period-start uint)
  (period-end uint)
  (baseline-consumption uint)
  (actual-consumption uint))
  (let
    (
      (contract-data (unwrap! (map-get? savings-contracts { contract-id: contract-id }) ERR-INVALID-CONTRACT))
      (consumption-saved (if (> baseline-consumption actual-consumption)
                           (- baseline-consumption actual-consumption)
                           u0))
      (mmbtu-saved (/ consumption-saved MMBTU-TO-KWH))
      (payment-due (/ (* mmbtu-saved (get price-per-mmbtu contract-data)) u100))
    )
    (asserts! (get active contract-data) ERR-CONTRACT-INACTIVE)
    (asserts! (is-eq (get owner contract-data) tx-sender) ERR-NOT-AUTHORIZED)
    (ok (map-set savings-periods
      { contract-id: contract-id, period-id: period-id }
      {
        period-start: period-start,
        period-end: period-end,
        baseline-consumption: baseline-consumption,
        actual-consumption: actual-consumption,
        mmbtu-saved: mmbtu-saved,
        payment-amount: payment-due,
        verified: false,
        paid: false
      }
    ))
  )
)

;; Record comfort metrics
(define-public (record-comfort-metrics
  (contract-id uint)
  (period-id uint)
  (avg-temperature uint)
  (min-temperature uint)
  (max-temperature uint)
  (violations uint))
  (let
    (
      (contract-data (unwrap! (map-get? savings-contracts { contract-id: contract-id }) ERR-INVALID-CONTRACT))
      (is-compliant (and
                      (>= min-temperature MIN-COMFORT-TEMP)
                      (<= max-temperature MAX-COMFORT-TEMP)
                      (is-eq violations u0)))
    )
    (asserts! (is-eq (get owner contract-data) tx-sender) ERR-NOT-AUTHORIZED)
    (ok (map-set comfort-metrics
      { contract-id: contract-id, period-id: period-id }
      {
        avg-temperature: avg-temperature,
        min-temperature: min-temperature,
        max-temperature: max-temperature,
        comfort-violations: violations,
        compliant: is-compliant
      }
    ))
  )
)

;; Record moisture metrics
(define-public (record-moisture-metrics
  (contract-id uint)
  (period-id uint)
  (avg-humidity uint)
  (max-humidity uint)
  (violations uint))
  (let
    (
      (contract-data (unwrap! (map-get? savings-contracts { contract-id: contract-id }) ERR-INVALID-CONTRACT))
      (is-compliant (and
                      (<= max-humidity MAX-MOISTURE-LEVEL)
                      (is-eq violations u0)))
    )
    (asserts! (is-eq (get owner contract-data) tx-sender) ERR-NOT-AUTHORIZED)
    (ok (map-set moisture-metrics
      { contract-id: contract-id, period-id: period-id }
      {
        avg-humidity: avg-humidity,
        max-humidity: max-humidity,
        moisture-violations: violations,
        compliant: is-compliant
      }
    ))
  )
)

;; Verify savings period
(define-public (verify-savings-period (contract-id uint) (period-id uint))
  (let
    (
      (contract-data (unwrap! (map-get? savings-contracts { contract-id: contract-id }) ERR-INVALID-CONTRACT))
      (period (unwrap! (map-get? savings-periods { contract-id: contract-id, period-id: period-id }) ERR-NOT-FOUND))
      (comfort (unwrap! (map-get? comfort-metrics { contract-id: contract-id, period-id: period-id }) ERR-NOT-FOUND))
      (moisture (unwrap! (map-get? moisture-metrics { contract-id: contract-id, period-id: period-id }) ERR-NOT-FOUND))
    )
    (asserts! (is-eq (get investor contract-data) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get compliant comfort) ERR-COMFORT-VIOLATION)
    (asserts! (get compliant moisture) ERR-MOISTURE-VIOLATION)
    (ok (map-set savings-periods
      { contract-id: contract-id, period-id: period-id }
      (merge period { verified: true })
    ))
  )
)

;; Process payment for verified savings
(define-public (process-payment (contract-id uint) (period-id uint) (payment-id uint))
  (let
    (
      (contract-data (unwrap! (map-get? savings-contracts { contract-id: contract-id }) ERR-INVALID-CONTRACT))
      (period (unwrap! (map-get? savings-periods { contract-id: contract-id, period-id: period-id }) ERR-NOT-FOUND))
      (payment-amount (get payment-amount period))
      (mmbtu-saved (get mmbtu-saved period))
    )
    (asserts! (is-eq (get investor contract-data) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get verified period) ERR-INVALID-PAYMENT)
    (asserts! (not (get paid period)) ERR-INVALID-PAYMENT)
    (map-set payment-records
      { contract-id: contract-id, payment-id: payment-id }
      {
        period-id: period-id,
        amount: payment-amount,
        mmbtu-saved: mmbtu-saved,
        paid-at: stacks-block-height,
        paid-to: (get owner contract-data),
        transaction-id: none
      }
    )
    (map-set savings-periods
      { contract-id: contract-id, period-id: period-id }
      (merge period { paid: true })
    )
    (ok (map-set savings-contracts
      { contract-id: contract-id }
      (merge contract-data {
        total-paid: (+ (get total-paid contract-data) payment-amount),
        total-savings: (+ (get total-savings contract-data) mmbtu-saved)
      })
    ))
  )
)

;; Deposit to escrow
(define-public (deposit-to-escrow (contract-id uint) (amount uint))
  (let
    (
      (contract-data (unwrap! (map-get? savings-contracts { contract-id: contract-id }) ERR-INVALID-CONTRACT))
      (current-balance (default-to { balance: u0 } (map-get? escrow-balances { contract-id: contract-id })))
    )
    (asserts! (is-eq (get investor contract-data) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-INVALID-PAYMENT)
    (ok (map-set escrow-balances
      { contract-id: contract-id }
      { balance: (+ (get balance current-balance) amount) }
    ))
  )
)

;; Deactivate contract
(define-public (deactivate-contract (contract-id uint))
  (let
    (
      (contract-data (unwrap! (map-get? savings-contracts { contract-id: contract-id }) ERR-INVALID-CONTRACT))
    )
    (asserts! (is-eq (get owner contract-data) tx-sender) ERR-NOT-AUTHORIZED)
    (ok (map-set savings-contracts
      { contract-id: contract-id }
      (merge contract-data { active: false })
    ))
  )
)

;; Read-only functions

;; Get savings contract
(define-read-only (get-savings-contract (contract-id uint))
  (map-get? savings-contracts { contract-id: contract-id })
)

;; Get savings period
(define-read-only (get-savings-period (contract-id uint) (period-id uint))
  (map-get? savings-periods { contract-id: contract-id, period-id: period-id })
)

;; Get comfort metrics
(define-read-only (get-comfort-metrics (contract-id uint) (period-id uint))
  (map-get? comfort-metrics { contract-id: contract-id, period-id: period-id })
)

;; Get moisture metrics
(define-read-only (get-moisture-metrics (contract-id uint) (period-id uint))
  (map-get? moisture-metrics { contract-id: contract-id, period-id: period-id })
)

;; Get payment record
(define-read-only (get-payment-record (contract-id uint) (payment-id uint))
  (map-get? payment-records { contract-id: contract-id, payment-id: payment-id })
)

;; Get escrow balance
(define-read-only (get-escrow-balance (contract-id uint))
  (default-to { balance: u0 } (map-get? escrow-balances { contract-id: contract-id }))
)

;; Calculate potential payment
(define-read-only (calculate-potential-payment
  (contract-id uint)
  (baseline-consumption uint)
  (actual-consumption uint))
  (let
    (
      (contract-data (unwrap! (map-get? savings-contracts { contract-id: contract-id }) ERR-INVALID-CONTRACT))
      (consumption-saved (if (> baseline-consumption actual-consumption)
                           (- baseline-consumption actual-consumption)
                           u0))
      (mmbtu-saved (/ consumption-saved MMBTU-TO-KWH))
      (payment (/ (* mmbtu-saved (get price-per-mmbtu contract-data)) u100))
    )
    (ok {
      consumption-saved: consumption-saved,
      mmbtu-saved: mmbtu-saved,
      payment-amount: payment,
      price-per-mmbtu: (get price-per-mmbtu contract-data)
    })
  )
)

;; Check contract status
(define-read-only (is-contract-active (contract-id uint))
  (match (map-get? savings-contracts { contract-id: contract-id })
    contract-data (get active contract-data)
    false
  )
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (var-get contract-owner)
)


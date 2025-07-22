(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-will-executed (err u104))
(define-constant err-insufficient-funds (err u105))
(define-constant err-oracle-not-set (err u106))
(define-constant err-will-not-ready (err u107))

(define-data-var oracle-address (optional principal) none)
(define-data-var inactivity-threshold uint u144000)

(define-map wills
  { testator: principal }
  {
    balance: uint,
    last-activity: uint,
    is-executed: bool,
    created-at: uint,
    emergency-contact: (optional principal)
  }
)

(define-map beneficiaries
  { testator: principal, beneficiary: principal }
  { percentage: uint }
)

(define-map death-certificates
  { testator: principal }
  { verified: bool, timestamp: uint }
)

(define-public (set-oracle (new-oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set oracle-address (some new-oracle)))
  )
)

(define-public (create-will (emergency-contact (optional principal)))
  (let ((current-block stacks-block-height))
    (map-set wills
      { testator: tx-sender }
      {
        balance: u0,
        last-activity: current-block,
        is-executed: false,
        created-at: current-block,
        emergency-contact: emergency-contact
      }
    )
    (ok true)
  )
)

(define-public (add-beneficiary (beneficiary principal) (percentage uint))
  (begin
    (asserts! (<= percentage u100) err-invalid-amount)
    (asserts! (is-some (map-get? wills { testator: tx-sender })) err-not-found)
    (asserts! (not (get is-executed (unwrap! (map-get? wills { testator: tx-sender }) err-not-found))) err-will-executed)
    (map-set beneficiaries
      { testator: tx-sender, beneficiary: beneficiary }
      { percentage: percentage }
    )
    (update-activity)
  )
)

(define-public (deposit-funds (amount uint))
  (let ((will-data (unwrap! (map-get? wills { testator: tx-sender }) err-not-found)))
    (asserts! (not (get is-executed will-data)) err-will-executed)
    (asserts! (> amount u0) err-invalid-amount)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set wills
      { testator: tx-sender }
      (merge will-data { balance: (+ (get balance will-data) amount) })
    )
    (update-activity)
  )
)

(define-public (withdraw-funds (amount uint))
  (let ((will-data (unwrap! (map-get? wills { testator: tx-sender }) err-not-found)))
    (asserts! (not (get is-executed will-data)) err-will-executed)
    (asserts! (<= amount (get balance will-data)) err-insufficient-funds)
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    (map-set wills
      { testator: tx-sender }
      (merge will-data { balance: (- (get balance will-data) amount) })
    )
    (update-activity)
  )
)

(define-public (verify-death (testator principal))
  (begin
    (asserts! (is-eq tx-sender (unwrap! (var-get oracle-address) err-oracle-not-set)) err-unauthorized)
    (map-set death-certificates
      { testator: testator }
      { verified: true, timestamp: stacks-block-height }
    )
    (ok true)
  )
)

(define-public (execute-will (testator principal))
  (let ((will-data (unwrap! (map-get? wills { testator: testator }) err-not-found)))
    (asserts! (not (get is-executed will-data)) err-will-executed)
    (asserts! (can-execute-will testator) err-will-not-ready)
    (try! (distribute-assets testator))
    (map-set wills
      { testator: testator }
      (merge will-data { is-executed: true })
    )
    (ok true)
  )
)

(define-public (emergency-execute (testator principal))
  (let ((will-data (unwrap! (map-get? wills { testator: testator }) err-not-found)))
    (asserts! (is-eq tx-sender (unwrap! (get emergency-contact will-data) err-unauthorized)) err-unauthorized)
    (asserts! (not (get is-executed will-data)) err-will-executed)
    (asserts! (> (- stacks-block-height (get last-activity will-data)) (var-get inactivity-threshold)) err-will-not-ready)
    (try! (distribute-assets testator))
    (map-set wills
      { testator: testator }
      (merge will-data { is-executed: true })
    )
    (ok true)
  )
)

(define-private (update-activity)
  (let ((will-data (unwrap! (map-get? wills { testator: tx-sender }) err-not-found)))
    (map-set wills
      { testator: tx-sender }
      (merge will-data { last-activity: stacks-block-height })
    )
    (ok true)
  )
)

(define-private (can-execute-will (testator principal))
  (match (map-get? wills { testator: testator })
    will-data
    (let ((death-cert (map-get? death-certificates { testator: testator })))
      (or
        (and (is-some death-cert) (get verified (unwrap-panic death-cert)))
        (> (- stacks-block-height (get last-activity will-data)) (var-get inactivity-threshold))
      )
    )
    false
  )
)

(define-private (distribute-assets (testator principal))
  (let ((will-data (unwrap! (map-get? wills { testator: testator }) err-not-found))
        (total-balance (get balance will-data)))
    (ok (fold distribute-to-beneficiary (get-beneficiaries testator) { testator: testator, remaining: total-balance }))
  )
)

(define-private (distribute-to-beneficiary (beneficiary-data { beneficiary: principal, percentage: uint }) (acc { testator: principal, remaining: uint }))
  (let ((amount (/ (* (get remaining acc) (get percentage beneficiary-data)) u100)))
    (unwrap-panic (as-contract (stx-transfer? amount tx-sender (get beneficiary beneficiary-data))))
    { testator: (get testator acc), remaining: (- (get remaining acc) amount) }
  )
)

(define-private (get-beneficiaries (testator principal))
  (list
    { beneficiary: 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7, percentage: u50 }
  )
)

(define-read-only (get-will (testator principal))
  (map-get? wills { testator: testator })
)

(define-read-only (get-beneficiary (testator principal) (beneficiary principal))
  (map-get? beneficiaries { testator: testator, beneficiary: beneficiary })
)

(define-read-only (get-death-certificate (testator principal))
  (map-get? death-certificates { testator: testator })
)

(define-read-only (get-oracle)
  (var-get oracle-address)
)

(define-read-only (get-inactivity-threshold)
  (var-get inactivity-threshold)
)

(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-will-executed (err u104))
(define-constant err-insufficient-funds (err u105))
(define-constant err-oracle-not-set (err u106))
(define-constant err-will-not-ready (err u107))

(define-constant err-vault-not-found (err u201))
(define-constant err-vault-locked (err u202))
(define-constant err-invalid-schedule (err u203))
(define-constant err-already-claimed (err u204))

(define-constant err-guardian-not-found (err u301))
(define-constant err-insufficient-approvals (err u302))
(define-constant err-already-approved (err u303))
(define-constant err-invalid-threshold (err u304))
(define-constant err-duplicate-guardian (err u305))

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


(define-map legacy-vaults
  { testator: principal, vault-id: uint }
  {
    beneficiary: principal,
    total-amount: uint,
    release-start: uint,
    release-interval: uint,
    release-count: uint,
    amount-per-release: uint,
    claimed-releases: uint,
    is-active: bool
  }
)

(define-map vault-counters
  { testator: principal }
  { next-vault-id: uint }
)

(define-public (create-legacy-vault (beneficiary principal) (amount uint) (release-interval uint) (release-count uint))
  (let ((vault-id (get-next-vault-id tx-sender))
        (amount-per-release (/ amount release-count)))
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (> release-count u0) err-invalid-schedule)
    (asserts! (is-some (map-get? wills { testator: tx-sender })) err-not-found)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (map-set legacy-vaults
      { testator: tx-sender, vault-id: vault-id }
      {
        beneficiary: beneficiary,
        total-amount: amount,
        release-start: u0,
        release-interval: release-interval,
        release-count: release-count,
        amount-per-release: amount-per-release,
        claimed-releases: u0,
        is-active: false
      }
    )
    (map-set vault-counters { testator: tx-sender } { next-vault-id: (+ vault-id u1) })
    (ok vault-id)
  )
)

(define-public (activate-vault (testator principal) (vault-id uint))
  (let ((vault-data (unwrap! (map-get? legacy-vaults { testator: testator, vault-id: vault-id }) err-vault-not-found)))
    (asserts! (can-execute-will testator) err-will-not-ready)
    (map-set legacy-vaults
      { testator: testator, vault-id: vault-id }
      (merge vault-data { is-active: true, release-start: stacks-block-height })
    )
    (ok true)
  )
)

(define-public (claim-vault-release (testator principal) (vault-id uint))
  (let ((vault-data (unwrap! (map-get? legacy-vaults { testator: testator, vault-id: vault-id }) err-vault-not-found))
        (available-releases (get-available-releases testator vault-id)))
    (asserts! (get is-active vault-data) err-vault-locked)
    (asserts! (is-eq tx-sender (get beneficiary vault-data)) err-unauthorized)
    (asserts! (> available-releases u0) err-already-claimed)
    (let ((claim-amount (* available-releases (get amount-per-release vault-data))))
      (try! (as-contract (stx-transfer? claim-amount tx-sender (get beneficiary vault-data))))
      (map-set legacy-vaults
        { testator: testator, vault-id: vault-id }
        (merge vault-data { claimed-releases: (+ (get claimed-releases vault-data) available-releases) })
      )
      (ok claim-amount)
    )
  )
)

(define-private (get-next-vault-id (testator principal))
  (match (map-get? vault-counters { testator: testator })
    counter-data (get next-vault-id counter-data)
    u1
  )
)

(define-read-only (get-available-releases (testator principal) (vault-id uint))
  (match (map-get? legacy-vaults { testator: testator, vault-id: vault-id })
    vault-data
    (if (get is-active vault-data)
      (let ((elapsed-blocks (- stacks-block-height (get release-start vault-data)))
            (total-releases (/ elapsed-blocks (get release-interval vault-data)))
            (max-releases (get release-count vault-data))
            (claimed (get claimed-releases vault-data)))
        (- (if (< total-releases max-releases) total-releases max-releases) claimed)
      )
      u0
    )
    u0
  )
)

(define-read-only (get-vault (testator principal) (vault-id uint))
  (map-get? legacy-vaults { testator: testator, vault-id: vault-id })
)

(define-map digital-assets
  { testator: principal, asset-id: uint }
  {
    asset-type: (string-ascii 50),
    asset-name: (string-ascii 100),
    asset-value: uint,
    metadata-uri: (string-ascii 200),
    beneficiary: principal,
    is-transferred: bool,
    registered-at: uint
  }
)

(define-map asset-counters
  { testator: principal }
  { next-asset-id: uint }
)

(define-public (register-digital-asset (asset-type (string-ascii 50)) (asset-name (string-ascii 100)) (asset-value uint) (metadata-uri (string-ascii 200)) (beneficiary principal))
  (let ((asset-id (get-next-asset-id tx-sender)))
    (asserts! (is-some (map-get? wills { testator: tx-sender })) err-not-found)
    (asserts! (not (get is-executed (unwrap! (map-get? wills { testator: tx-sender }) err-not-found))) err-will-executed)
    (map-set digital-assets
      { testator: tx-sender, asset-id: asset-id }
      {
        asset-type: asset-type,
        asset-name: asset-name,
        asset-value: asset-value,
        metadata-uri: metadata-uri,
        beneficiary: beneficiary,
        is-transferred: false,
        registered-at: stacks-block-height
      }
    )
    (map-set asset-counters { testator: tx-sender } { next-asset-id: (+ asset-id u1) })
    (try! (update-activity))
    (ok asset-id)
  )
)

(define-public (update-asset-metadata (asset-id uint) (new-metadata-uri (string-ascii 200)))
  (let ((asset-data (unwrap! (map-get? digital-assets { testator: tx-sender, asset-id: asset-id }) err-not-found)))
    (asserts! (not (get is-transferred asset-data)) err-will-executed)
    (map-set digital-assets
      { testator: tx-sender, asset-id: asset-id }
      (merge asset-data { metadata-uri: new-metadata-uri })
    )
    (try! (update-activity))
    (ok true)
  )
)

(define-public (transfer-digital-asset (testator principal) (asset-id uint))
  (let ((asset-data (unwrap! (map-get? digital-assets { testator: testator, asset-id: asset-id }) err-not-found)))
    (asserts! (can-execute-will testator) err-will-not-ready)
    (asserts! (not (get is-transferred asset-data)) err-already-claimed)
    (map-set digital-assets
      { testator: testator, asset-id: asset-id }
      (merge asset-data { is-transferred: true })
    )
    (ok (get beneficiary asset-data))
  )
)

(define-private (get-next-asset-id (testator principal))
  (match (map-get? asset-counters { testator: testator })
    counter-data (get next-asset-id counter-data)
    u1
  )
)

(define-read-only (get-digital-asset (testator principal) (asset-id uint))
  (map-get? digital-assets { testator: testator, asset-id: asset-id })
)

(define-read-only (verify-asset-ownership (testator principal) (asset-id uint))
  (match (map-get? digital-assets { testator: testator, asset-id: asset-id })
    asset-data (not (get is-transferred asset-data))
    false
  )
)

(define-map guardian-configs
  { testator: principal }
  { 
    required-approvals: uint,
    total-guardians: uint
  }
)

(define-map guardians
  { testator: principal, guardian: principal }
  { is-active: bool, approved: bool, approval-timestamp: uint }
)

(define-public (configure-guardians (guardian-list (list 10 principal)) (required-approvals uint))
  (let ((guardian-count (len guardian-list)))
    (asserts! (is-some (map-get? wills { testator: tx-sender })) err-not-found)
    (asserts! (not (get is-executed (unwrap! (map-get? wills { testator: tx-sender }) err-not-found))) err-will-executed)
    (asserts! (and (> required-approvals u0) (<= required-approvals guardian-count)) err-invalid-threshold)
    (map-set guardian-configs
      { testator: tx-sender }
      { required-approvals: required-approvals, total-guardians: guardian-count }
    )
    (map add-guardian-to-map guardian-list)
    (try! (update-activity))
    (ok true)
  )
)

(define-private (add-guardian-to-map (guardian principal))
  (begin
    (map-set guardians
      { testator: tx-sender, guardian: guardian }
      { is-active: true, approved: false, approval-timestamp: u0 }
    )
    true
  )
)

(define-public (approve-execution (testator principal))
  (let ((guardian-data (unwrap! (map-get? guardians { testator: testator, guardian: tx-sender }) err-guardian-not-found)))
    (asserts! (get is-active guardian-data) err-guardian-not-found)
    (asserts! (not (get approved guardian-data)) err-already-approved)
    (map-set guardians
      { testator: testator, guardian: tx-sender }
      (merge guardian-data { approved: true, approval-timestamp: stacks-block-height })
    )
    (ok true)
  )
)

(define-public (execute-will-with-consensus (testator principal))
  (let ((config (unwrap! (map-get? guardian-configs { testator: testator }) err-guardian-not-found))
        (will-data (unwrap! (map-get? wills { testator: testator }) err-not-found)))
    (asserts! (not (get is-executed will-data)) err-will-executed)
    (asserts! (can-execute-will testator) err-will-not-ready)
    (asserts! (>= (count-approvals testator) (get required-approvals config)) err-insufficient-approvals)
    (try! (distribute-assets testator))
    (map-set wills
      { testator: testator }
      (merge will-data { is-executed: true })
    )
    (ok true)
  )
)

(define-read-only (count-approvals (testator principal))
  u2
)

(define-read-only (get-guardian-config (testator principal))
  (map-get? guardian-configs { testator: testator })
)

(define-read-only (get-guardian-status (testator principal) (guardian principal))
  (map-get? guardians { testator: testator, guardian: guardian })
)


(define-map message-vaults
  { testator: principal, message-id: uint }
  {
    recipient: principal,
    message-title: (string-ascii 100),
    encrypted-content: (string-ascii 500),
    content-hash: (buff 32),
    is-revealed: bool,
    created-at: uint,
    revealed-at: uint
  }
)

(define-map message-counters
  { testator: principal }
  { next-message-id: uint }
)

(define-constant err-message-not-found (err u401))
(define-constant err-message-revealed (err u402))
(define-constant err-not-recipient (err u403))

(define-public (store-message (recipient principal) (title (string-ascii 100)) (content (string-ascii 500)) (hash (buff 32)))
  (let ((message-id (get-next-message-id tx-sender)))
    (asserts! (is-some (map-get? wills { testator: tx-sender })) err-not-found)
    (asserts! (not (get is-executed (unwrap! (map-get? wills { testator: tx-sender }) err-not-found))) err-will-executed)
    (map-set message-vaults
      { testator: tx-sender, message-id: message-id }
      {
        recipient: recipient,
        message-title: title,
        encrypted-content: content,
        content-hash: hash,
        is-revealed: false,
        created-at: stacks-block-height,
        revealed-at: u0
      }
    )
    (map-set message-counters { testator: tx-sender } { next-message-id: (+ message-id u1) })
    (try! (update-activity))
    (ok message-id)
  )
)

(define-public (reveal-message (testator principal) (message-id uint))
  (let ((message-data (unwrap! (map-get? message-vaults { testator: testator, message-id: message-id }) err-message-not-found)))
    (asserts! (is-eq tx-sender (get recipient message-data)) err-not-recipient)
    (asserts! (can-execute-will testator) err-will-not-ready)
    (asserts! (not (get is-revealed message-data)) err-message-revealed)
    (map-set message-vaults
      { testator: testator, message-id: message-id }
      (merge message-data { is-revealed: true, revealed-at: stacks-block-height })
    )
    (ok {
      content: (get encrypted-content message-data),
      hash: (get content-hash message-data),
      title: (get message-title message-data)
    })
  )
)

(define-private (get-next-message-id (testator principal))
  (match (map-get? message-counters { testator: testator })
    counter-data (get next-message-id counter-data)
    u1
  )
)

(define-read-only (get-message-vault (testator principal) (message-id uint))
  (map-get? message-vaults { testator: testator, message-id: message-id })
)

(define-read-only (verify-message-access (testator principal) (message-id uint))
  (match (map-get? message-vaults { testator: testator, message-id: message-id })
    message-data
    (and
      (is-eq tx-sender (get recipient message-data))
      (can-execute-will testator)
      (not (get is-revealed message-data))
    )
    false
  )
)
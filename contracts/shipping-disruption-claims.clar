;; Shipping Disruption Claims Contract
;; Automated refunds for customers when packages are delayed or damaged during transit

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_NOT_FOUND (err u404))
(define-constant ERR_INVALID_POLICY (err u400))
(define-constant ERR_POLICY_EXPIRED (err u402))
(define-constant ERR_INSUFFICIENT_FUNDS (err u403))
(define-constant ERR_CLAIM_ALREADY_PROCESSED (err u405))
(define-constant ERR_INVALID_CLAIM_TYPE (err u406))
(define-constant ERR_POLICY_NOT_ACTIVE (err u407))
(define-constant ERR_ALREADY_EXISTS (err u409))
(define-constant ERR_INVALID_AMOUNT (err u410))

;; Claim types
(define-constant CLAIM_TYPE_DELAY "DELAY")
(define-constant CLAIM_TYPE_DAMAGE "DAMAGE")
(define-constant CLAIM_TYPE_LOSS "LOSS")

;; Policy status
(define-constant POLICY_STATUS_ACTIVE "ACTIVE")
(define-constant POLICY_STATUS_EXPIRED "EXPIRED")
(define-constant POLICY_STATUS_CLAIMED "CLAIMED")
(define-constant POLICY_STATUS_CANCELLED "CANCELLED")

;; Claim status
(define-constant CLAIM_STATUS_PENDING "PENDING")
(define-constant CLAIM_STATUS_APPROVED "APPROVED")
(define-constant CLAIM_STATUS_REJECTED "REJECTED")
(define-constant CLAIM_STATUS_PAID "PAID")

;; Premium rates (basis points - 100 = 1%)
(define-constant DELAY_PREMIUM_RATE u50)    ;; 0.5%
(define-constant DAMAGE_PREMIUM_RATE u75)   ;; 0.75%
(define-constant LOSS_PREMIUM_RATE u100)    ;; 1%

;; Coverage percentages (basis points - 10000 = 100%)
(define-constant DELAY_COVERAGE_PERCENT u2000)   ;; 20%
(define-constant DAMAGE_COVERAGE_PERCENT u8000)  ;; 80%
(define-constant LOSS_COVERAGE_PERCENT u10000)   ;; 100%

;; Data Maps
(define-map insurance-policies
    { policy-id: uint }
    {
        tracking-number: (string-ascii 50),
        policy-holder: principal,
        coverage-amount: uint,
        premium-paid: uint,
        shipment-value: uint,
        expected-delivery: uint,
        policy-status: (string-ascii 20),
        created-at: uint,
        covers-delay: bool,
        covers-damage: bool,
        covers-loss: bool
    }
)

(define-map tracking-policies
    { tracking-number: (string-ascii 50) }
    { policy-id: uint }
)

(define-map insurance-claims
    { claim-id: uint }
    {
        policy-id: uint,
        claimant: principal,
        claim-type: (string-ascii 10),
        claim-amount: uint,
        claim-status: (string-ascii 30),
        filed-at: uint,
        processed-at: (optional uint),
        evidence-hash: (optional (buff 32)),
        notes: (string-ascii 200)
    }
)

(define-map claim-payouts
    { claim-id: uint }
    {
        payout-amount: uint,
        paid-at: uint,
        transaction-id: (optional (string-ascii 100))
    }
)

(define-map premium-pool
    { period: uint }
    {
        total-premiums: uint,
        total-claims: uint,
        net-balance: int
    }
)

(define-map authorized-adjusters
    { adjuster-address: principal }
    {
        is-authorized: bool,
        authorized-at: uint,
        claims-processed: uint
    }
)

;; Data Variables
(define-data-var next-policy-id uint u1)
(define-data-var next-claim-id uint u1)
(define-data-var total-policies uint u0)
(define-data-var total-claims uint u0)
(define-data-var total-payouts uint u0)
(define-data-var contract-balance uint u0)
(define-data-var current-period uint u1)

;; Private Functions
(define-private (is-valid-claim-type (claim-type (string-ascii 10)))
    (or
        (is-eq claim-type CLAIM_TYPE_DELAY)
        (is-eq claim-type CLAIM_TYPE_DAMAGE)
        (is-eq claim-type CLAIM_TYPE_LOSS)
    )
)

(define-private (is-authorized-adjuster (adjuster principal))
    (match (map-get? authorized-adjusters { adjuster-address: adjuster })
        adjuster-data (get is-authorized adjuster-data)
        false
    )
)

(define-private (calculate-premium (shipment-value uint) (covers-delay bool) (covers-damage bool) (covers-loss bool))
    (let
        (
            (delay-premium (if covers-delay (* shipment-value DELAY_PREMIUM_RATE) u0))
            (damage-premium (if covers-damage (* shipment-value DAMAGE_PREMIUM_RATE) u0))
            (loss-premium (if covers-loss (* shipment-value LOSS_PREMIUM_RATE) u0))
            (total-rate (+ delay-premium damage-premium loss-premium))
        )
        (/ total-rate u10000)
    )
)

(define-private (calculate-claim-amount (policy-id uint) (claim-type (string-ascii 10)))
    (match (map-get? insurance-policies { policy-id: policy-id })
        policy-data
        (let
            (
                (shipment-value (get shipment-value policy-data))
                (coverage-percent (if (is-eq claim-type CLAIM_TYPE_DELAY)
                    DELAY_COVERAGE_PERCENT
                    (if (is-eq claim-type CLAIM_TYPE_DAMAGE)
                        DAMAGE_COVERAGE_PERCENT
                        (if (is-eq claim-type CLAIM_TYPE_LOSS)
                            LOSS_COVERAGE_PERCENT
                            u0
                        )
                    )
                ))
            )
            (/ (* shipment-value coverage-percent) u10000)
        )
        u0
    )
)

(define-private (update-premium-pool (premium uint) (claim-amount uint))
    (let
        (
            (period (var-get current-period))
            (current-pool (default-to 
                { total-premiums: u0, total-claims: u0, net-balance: 0 }
                (map-get? premium-pool { period: period })
            ))
            (new-premiums (+ (get total-premiums current-pool) premium))
            (new-claims (+ (get total-claims current-pool) claim-amount))
            (new-balance (- (to-int new-premiums) (to-int new-claims)))
        )
        (map-set premium-pool
            { period: period }
            {
                total-premiums: new-premiums,
                total-claims: new-claims,
                net-balance: new-balance
            }
        )
        true
    )
)

(define-private (can-cover-claim (policy-id uint) (claim-type (string-ascii 10)))
    (match (map-get? insurance-policies { policy-id: policy-id })
        policy-data
        (if (is-eq claim-type CLAIM_TYPE_DELAY)
            (get covers-delay policy-data)
            (if (is-eq claim-type CLAIM_TYPE_DAMAGE)
                (get covers-damage policy-data)
                (if (is-eq claim-type CLAIM_TYPE_LOSS)
                    (get covers-loss policy-data)
                    false
                )
            )
        )
        false
    )
)

;; Public Functions

;; Authorize a claims adjuster
(define-public (authorize-adjuster (adjuster-address principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (map-set authorized-adjusters
            { adjuster-address: adjuster-address }
            {
                is-authorized: true,
                authorized-at: stacks-block-height,
                claims-processed: u0
            }
        )
        (ok true)
    )
)

;; Create insurance policy for a shipment
(define-public (create-policy
    (tracking-number (string-ascii 50))
    (shipment-value uint)
    (expected-delivery uint)
    (covers-delay bool)
    (covers-damage bool)
    (covers-loss bool)
)
    (let
        (
            (policy-id (var-get next-policy-id))
            (premium-amount (calculate-premium shipment-value covers-delay covers-damage covers-loss))
            (max-coverage (* shipment-value u2)) ;; Max 2x shipment value
        )
        (asserts! (> shipment-value u0) ERR_INVALID_AMOUNT)
        (asserts! (> expected-delivery stacks-block-height) ERR_INVALID_POLICY)
        (asserts! (is-none (map-get? tracking-policies { tracking-number: tracking-number })) ERR_ALREADY_EXISTS)
        (asserts! (<= premium-amount (stx-get-balance tx-sender)) ERR_INSUFFICIENT_FUNDS)
        
        ;; Transfer premium to contract
        (try! (stx-transfer? premium-amount tx-sender (as-contract tx-sender)))
        
        ;; Create policy
        (map-set insurance-policies
            { policy-id: policy-id }
            {
                tracking-number: tracking-number,
                policy-holder: tx-sender,
                coverage-amount: (if (< max-coverage shipment-value) max-coverage shipment-value),
                premium-paid: premium-amount,
                shipment-value: shipment-value,
                expected-delivery: expected-delivery,
                policy-status: POLICY_STATUS_ACTIVE,
                created-at: stacks-block-height,
                covers-delay: covers-delay,
                covers-damage: covers-damage,
                covers-loss: covers-loss
            }
        )
        
        ;; Link tracking number to policy
        (map-set tracking-policies
            { tracking-number: tracking-number }
            { policy-id: policy-id }
        )
        
        ;; Update counters and pool
        (var-set next-policy-id (+ policy-id u1))
        (var-set total-policies (+ (var-get total-policies) u1))
        (var-set contract-balance (+ (var-get contract-balance) premium-amount))
        (update-premium-pool premium-amount u0)
        
        (ok policy-id)
    )
)

;; File an insurance claim
(define-public (file-claim
    (tracking-number (string-ascii 50))
    (claim-type (string-ascii 10))
    (evidence-hash (optional (buff 32)))
    (notes (string-ascii 200))
)
    (let
        (
            (policy-lookup (unwrap! (map-get? tracking-policies { tracking-number: tracking-number }) ERR_NOT_FOUND))
            (policy-id (get policy-id policy-lookup))
            (policy-data (unwrap! (map-get? insurance-policies { policy-id: policy-id }) ERR_NOT_FOUND))
            (claim-id (var-get next-claim-id))
            (claim-amount (calculate-claim-amount policy-id claim-type))
        )
        (asserts! (is-valid-claim-type claim-type) ERR_INVALID_CLAIM_TYPE)
        (asserts! (is-eq (get policy-holder policy-data) tx-sender) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get policy-status policy-data) POLICY_STATUS_ACTIVE) ERR_POLICY_NOT_ACTIVE)
        (asserts! (can-cover-claim policy-id claim-type) ERR_INVALID_POLICY)
        
        ;; Create claim
        (map-set insurance-claims
            { claim-id: claim-id }
            {
                policy-id: policy-id,
                claimant: tx-sender,
                claim-type: claim-type,
                claim-amount: claim-amount,
                claim-status: CLAIM_STATUS_PENDING,
                filed-at: stacks-block-height,
                processed-at: none,
                evidence-hash: evidence-hash,
                notes: notes
            }
        )
        
        ;; Update counters
        (var-set next-claim-id (+ claim-id u1))
        (var-set total-claims (+ (var-get total-claims) u1))
        
        (ok claim-id)
    )
)

;; Process insurance claim (for authorized adjusters)
(define-public (process-claim (claim-id uint) (approve bool) (adjuster-notes (string-ascii 200)))
    (let
        (
            (claim-data (unwrap! (map-get? insurance-claims { claim-id: claim-id }) ERR_NOT_FOUND))
            (policy-id (get policy-id claim-data))
            (policy-data (unwrap! (map-get? insurance-policies { policy-id: policy-id }) ERR_NOT_FOUND))
            (claim-amount (get claim-amount claim-data))
            (new-status (if approve CLAIM_STATUS_APPROVED CLAIM_STATUS_REJECTED))
        )
        (asserts! (is-authorized-adjuster tx-sender) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get claim-status claim-data) CLAIM_STATUS_PENDING) ERR_CLAIM_ALREADY_PROCESSED)
        
        ;; Update claim status
        (map-set insurance-claims
            { claim-id: claim-id }
            {
                policy-id: (get policy-id claim-data),
                claimant: (get claimant claim-data),
                claim-type: (get claim-type claim-data),
                claim-amount: (get claim-amount claim-data),
                claim-status: new-status,
                filed-at: (get filed-at claim-data),
                processed-at: (some stacks-block-height),
                evidence-hash: (get evidence-hash claim-data),
                notes: adjuster-notes
            }
        )
        
        ;; If approved, process payout
        (if approve
            (begin
                (asserts! (>= (var-get contract-balance) claim-amount) ERR_INSUFFICIENT_FUNDS)
                
                ;; Transfer payout to claimant
                (try! (as-contract (stx-transfer? claim-amount tx-sender (get claimant claim-data))))
                
                ;; Record payout
                (map-set claim-payouts
                    { claim-id: claim-id }
                    {
                        payout-amount: claim-amount,
                        paid-at: stacks-block-height,
                        transaction-id: none
                    }
                )
                
                ;; Update policy status to claimed
                (map-set insurance-policies
                    { policy-id: policy-id }
                    (merge policy-data { policy-status: POLICY_STATUS_CLAIMED })
                )
                
                ;; Update contract balance and pool
                (var-set contract-balance (- (var-get contract-balance) claim-amount))
                (var-set total-payouts (+ (var-get total-payouts) claim-amount))
                (update-premium-pool u0 claim-amount)
                
                ;; Update adjuster stats
                (match (map-get? authorized-adjusters { adjuster-address: tx-sender })
                    adjuster-data
                    (map-set authorized-adjusters
                        { adjuster-address: tx-sender }
                        (merge adjuster-data { claims-processed: (+ (get claims-processed adjuster-data) u1) })
                    )
                    true
                )
            )
            true
        )
        
        (ok new-status)
    )
)

;; Cancel policy (before expiration)
(define-public (cancel-policy (policy-id uint))
    (let
        (
            (policy-data (unwrap! (map-get? insurance-policies { policy-id: policy-id }) ERR_NOT_FOUND))
            (refund-amount (/ (get premium-paid policy-data) u2)) ;; 50% refund
        )
        (asserts! (is-eq (get policy-holder policy-data) tx-sender) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get policy-status policy-data) POLICY_STATUS_ACTIVE) ERR_POLICY_NOT_ACTIVE)
        (asserts! (>= (var-get contract-balance) refund-amount) ERR_INSUFFICIENT_FUNDS)
        
        ;; Update policy status
        (map-set insurance-policies
            { policy-id: policy-id }
            (merge policy-data { policy-status: POLICY_STATUS_CANCELLED })
        )
        
        ;; Process refund
        (try! (as-contract (stx-transfer? refund-amount tx-sender (get policy-holder policy-data))))
        
        ;; Update contract balance
        (var-set contract-balance (- (var-get contract-balance) refund-amount))
        
        (ok refund-amount)
    )
)

;; Deposit funds to contract (for contract owner)
(define-public (deposit-funds (amount uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        (var-set contract-balance (+ (var-get contract-balance) amount))
        
        (ok amount)
    )
)

;; Read-only Functions

;; Get policy information
(define-read-only (get-policy-info (policy-id uint))
    (map-get? insurance-policies { policy-id: policy-id })
)

;; Get policy by tracking number
(define-read-only (get-policy-by-tracking (tracking-number (string-ascii 50)))
    (match (map-get? tracking-policies { tracking-number: tracking-number })
        policy-lookup (map-get? insurance-policies { policy-id: (get policy-id policy-lookup) })
        none
    )
)

;; Get claim information
(define-read-only (get-claim-info (claim-id uint))
    (map-get? insurance-claims { claim-id: claim-id })
)

;; Get payout information
(define-read-only (get-payout-info (claim-id uint))
    (map-get? claim-payouts { claim-id: claim-id })
)

;; Calculate premium quote
(define-read-only (get-premium-quote (shipment-value uint) (covers-delay bool) (covers-damage bool) (covers-loss bool))
    (calculate-premium shipment-value covers-delay covers-damage covers-loss)
)

;; Get contract statistics
(define-read-only (get-contract-stats)
    {
        total-policies: (var-get total-policies),
        total-claims: (var-get total-claims),
        total-payouts: (var-get total-payouts),
        contract-balance: (var-get contract-balance),
        next-policy-id: (var-get next-policy-id),
        next-claim-id: (var-get next-claim-id)
    }
)

;; Get premium pool stats for period
(define-read-only (get-pool-stats (period uint))
    (map-get? premium-pool { period: period })
)


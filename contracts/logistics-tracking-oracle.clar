;; Logistics Tracking Oracle Contract
;; Handles shipping carrier APIs and package sensor data integration for delivery monitoring

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_NOT_FOUND (err u404))
(define-constant ERR_INVALID_TRACKING_NUMBER (err u400))
(define-constant ERR_INVALID_STATUS (err u402))
(define-constant ERR_INVALID_SENSOR_DATA (err u403))
(define-constant ERR_CARRIER_NOT_REGISTERED (err u405))
(define-constant ERR_ALREADY_EXISTS (err u409))

;; Shipping statuses
(define-constant STATUS_SHIPPED "SHIPPED")
(define-constant STATUS_IN_TRANSIT "IN_TRANSIT")
(define-constant STATUS_OUT_FOR_DELIVERY "OUT_FOR_DELIVERY")
(define-constant STATUS_DELIVERED "DELIVERED")
(define-constant STATUS_DELAYED "DELAYED")
(define-constant STATUS_DAMAGED "DAMAGED")
(define-constant STATUS_LOST "LOST")

;; Data Maps
(define-map shipping-carriers
    { carrier-id: (string-ascii 50) }
    {
        name: (string-ascii 100),
        api-endpoint: (string-ascii 200),
        is-active: bool,
        registered-at: uint,
        total-shipments: uint
    }
)

(define-map tracking-data
    { tracking-number: (string-ascii 50) }
    {
        carrier-id: (string-ascii 50),
        current-status: (string-ascii 20),
        origin: (string-ascii 100),
        destination: (string-ascii 100),
        expected-delivery: uint,
        actual-delivery: (optional uint),
        last-updated: uint,
        is-insured: bool,
        shipment-value: uint
    }
)

(define-map tracking-history
    { tracking-number: (string-ascii 50), sequence: uint }
    {
        status: (string-ascii 20),
        location: (string-ascii 100),
        timestamp: uint,
        notes: (string-ascii 200)
    }
)

(define-map sensor-data
    { tracking-number: (string-ascii 50), sensor-id: (string-ascii 30) }
    {
        sensor-type: (string-ascii 20),
        reading-value: int,
        unit: (string-ascii 10),
        threshold-min: (optional int),
        threshold-max: (optional int),
        is-threshold-exceeded: bool,
        recorded-at: uint
    }
)

(define-map authorized-oracles
    { oracle-address: principal }
    {
        is-authorized: bool,
        authorized-at: uint,
        total-updates: uint
    }
)

;; Data Variables
(define-data-var total-carriers uint u0)
(define-data-var total-shipments uint u0)
(define-data-var next-sequence-id uint u1)

;; Private Functions
(define-private (is-valid-status (status (string-ascii 20)))
    (or
        (is-eq status STATUS_SHIPPED)
        (is-eq status STATUS_IN_TRANSIT)
        (is-eq status STATUS_OUT_FOR_DELIVERY)
        (is-eq status STATUS_DELIVERED)
        (is-eq status STATUS_DELAYED)
        (is-eq status STATUS_DAMAGED)
        (is-eq status STATUS_LOST)
    )
)

(define-private (is-authorized-oracle (oracle principal))
    (match (map-get? authorized-oracles { oracle-address: oracle })
        auth-data (get is-authorized auth-data)
        false
    )
)

(define-private (increment-carrier-shipments (carrier-id (string-ascii 50)))
    (match (map-get? shipping-carriers { carrier-id: carrier-id })
        carrier-data
        (map-set shipping-carriers
            { carrier-id: carrier-id }
            (merge carrier-data { total-shipments: (+ (get total-shipments carrier-data) u1) })
        )
        false
    )
)

(define-private (check-sensor-thresholds (reading int) (threshold-min (optional int)) (threshold-max (optional int)))
    (let
        (
            (min-exceeded (match threshold-min
                min-val (< reading min-val)
                false
            ))
            (max-exceeded (match threshold-max
                max-val (> reading max-val)
                false
            ))
        )
        (or min-exceeded max-exceeded)
    )
)

;; Public Functions

;; Register a new shipping carrier
(define-public (register-carrier (carrier-id (string-ascii 50)) (name (string-ascii 100)) (api-endpoint (string-ascii 200)))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (is-none (map-get? shipping-carriers { carrier-id: carrier-id })) ERR_ALREADY_EXISTS)
        (map-set shipping-carriers
            { carrier-id: carrier-id }
            {
                name: name,
                api-endpoint: api-endpoint,
                is-active: true,
                registered-at: stacks-block-height,
                total-shipments: u0
            }
        )
        (var-set total-carriers (+ (var-get total-carriers) u1))
        (ok true)
    )
)

;; Authorize an oracle to submit tracking data
(define-public (authorize-oracle (oracle-address principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (map-set authorized-oracles
            { oracle-address: oracle-address }
            {
                is-authorized: true,
                authorized-at: stacks-block-height,
                total-updates: u0
            }
        )
        (ok true)
    )
)

;; Create initial tracking record for a shipment
(define-public (create-tracking-record 
    (tracking-number (string-ascii 50))
    (carrier-id (string-ascii 50))
    (origin (string-ascii 100))
    (destination (string-ascii 100))
    (expected-delivery uint)
    (is-insured bool)
    (shipment-value uint)
)
    (begin
        (asserts! (is-authorized-oracle tx-sender) ERR_UNAUTHORIZED)
        (asserts! (is-some (map-get? shipping-carriers { carrier-id: carrier-id })) ERR_CARRIER_NOT_REGISTERED)
        (asserts! (is-none (map-get? tracking-data { tracking-number: tracking-number })) ERR_ALREADY_EXISTS)
        
        ;; Create tracking record
        (map-set tracking-data
            { tracking-number: tracking-number }
            {
                carrier-id: carrier-id,
                current-status: STATUS_SHIPPED,
                origin: origin,
                destination: destination,
                expected-delivery: expected-delivery,
                actual-delivery: none,
                last-updated: stacks-block-height,
                is-insured: is-insured,
                shipment-value: shipment-value
            }
        )
        
        ;; Add initial tracking history
        (map-set tracking-history
            { tracking-number: tracking-number, sequence: u1 }
            {
                status: STATUS_SHIPPED,
                location: origin,
                timestamp: stacks-block-height,
                notes: "Package shipped from origin"
            }
        )
        
        ;; Update counters
        (increment-carrier-shipments carrier-id)
        (var-set total-shipments (+ (var-get total-shipments) u1))
        (var-set next-sequence-id (+ (var-get next-sequence-id) u1))
        
        (ok tracking-number)
    )
)

;; Update tracking status
(define-public (update-tracking-status
    (tracking-number (string-ascii 50))
    (new-status (string-ascii 20))
    (location (string-ascii 100))
    (notes (string-ascii 200))
)
    (begin
        (asserts! (is-authorized-oracle tx-sender) ERR_UNAUTHORIZED)
        (asserts! (is-valid-status new-status) ERR_INVALID_STATUS)
        
        (match (map-get? tracking-data { tracking-number: tracking-number })
            tracking-info
            (let
                (
                    (sequence-id (var-get next-sequence-id))
                    (updated-tracking (merge tracking-info 
                        { 
                            current-status: new-status,
                            last-updated: stacks-block-height,
                            actual-delivery: (if (is-eq new-status STATUS_DELIVERED) 
                                               (some stacks-block-height) 
                                               (get actual-delivery tracking-info))
                        }
                    ))
                )
                ;; Update tracking data
                (map-set tracking-data { tracking-number: tracking-number } updated-tracking)
                
                ;; Add to tracking history
                (map-set tracking-history
                    { tracking-number: tracking-number, sequence: sequence-id }
                    {
                        status: new-status,
                        location: location,
                        timestamp: stacks-block-height,
                        notes: notes
                    }
                )
                
                ;; Update oracle statistics
                (match (map-get? authorized-oracles { oracle-address: tx-sender })
                    oracle-data
                    (map-set authorized-oracles
                        { oracle-address: tx-sender }
                        (merge oracle-data { total-updates: (+ (get total-updates oracle-data) u1) })
                    )
                    true
                )
                
                (var-set next-sequence-id (+ sequence-id u1))
                (ok new-status)
            )
            ERR_NOT_FOUND
        )
    )
)

;; Record sensor data
(define-public (record-sensor-data
    (tracking-number (string-ascii 50))
    (sensor-id (string-ascii 30))
    (sensor-type (string-ascii 20))
    (reading-value int)
    (unit (string-ascii 10))
    (threshold-min (optional int))
    (threshold-max (optional int))
)
    (begin
        (asserts! (is-authorized-oracle tx-sender) ERR_UNAUTHORIZED)
        (asserts! (is-some (map-get? tracking-data { tracking-number: tracking-number })) ERR_INVALID_TRACKING_NUMBER)
        
        (let
            (
                (threshold-exceeded (check-sensor-thresholds reading-value threshold-min threshold-max))
            )
            ;; Record sensor data
            (map-set sensor-data
                { tracking-number: tracking-number, sensor-id: sensor-id }
                {
                    sensor-type: sensor-type,
                    reading-value: reading-value,
                    unit: unit,
                    threshold-min: threshold-min,
                    threshold-max: threshold-max,
                    is-threshold-exceeded: threshold-exceeded,
                    recorded-at: stacks-block-height
                }
            )
            
            ;; If threshold exceeded and it's a damage-related sensor, update status to damaged
            (if (and threshold-exceeded (or (is-eq sensor-type "shock") (is-eq sensor-type "impact")))
                (begin
                    (unwrap-panic (update-tracking-status tracking-number STATUS_DAMAGED "Sensor location" "Damage detected by sensors"))
                    (ok true)
                )
                (ok true)
            )
        )
    )
)

;; Read-only Functions

;; Get tracking information
(define-read-only (get-tracking-info (tracking-number (string-ascii 50)))
    (map-get? tracking-data { tracking-number: tracking-number })
)

;; Get tracking history
(define-read-only (get-tracking-history (tracking-number (string-ascii 50)) (sequence uint))
    (map-get? tracking-history { tracking-number: tracking-number, sequence: sequence })
)

;; Get carrier information
(define-read-only (get-carrier-info (carrier-id (string-ascii 50)))
    (map-get? shipping-carriers { carrier-id: carrier-id })
)

;; Get sensor data
(define-read-only (get-sensor-data (tracking-number (string-ascii 50)) (sensor-id (string-ascii 30)))
    (map-get? sensor-data { tracking-number: tracking-number, sensor-id: sensor-id })
)

;; Check if shipment is delayed
(define-read-only (is-shipment-delayed (tracking-number (string-ascii 50)))
    (match (map-get? tracking-data { tracking-number: tracking-number })
        tracking-info
        (let
            (
                (expected-delivery (get expected-delivery tracking-info))
                (current-status (get current-status tracking-info))
                (actual-delivery (get actual-delivery tracking-info))
            )
            (if (is-eq current-status STATUS_DELIVERED)
                (match actual-delivery
                    delivery-time (> delivery-time expected-delivery)
                    false
                )
                (and 
                    (> stacks-block-height expected-delivery)
                    (not (is-eq current-status STATUS_DELIVERED))
                )
            )
        )
        false
    )
)

;; Get contract statistics
(define-read-only (get-contract-stats)
    {
        total-carriers: (var-get total-carriers),
        total-shipments: (var-get total-shipments),
        next-sequence-id: (var-get next-sequence-id)
    }
)


;; title: VaxFlow
;; version: 1.0.0
;; summary: Verifiable vaccine supply chain protocol
;; description: Tokenizes vaccine units and monitors cold chain data via decentralized oracles

;; traits
;;

;; token definitions
;; Each vaccine batch is represented as a unique NFT
(define-non-fungible-token vaccine-batch uint)

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-batch-not-found (err u102))
(define-constant err-invalid-temperature (err u103))
(define-constant err-batch-already-exists (err u104))
(define-constant err-batch-compromised (err u105))
(define-constant err-invalid-status (err u106))
(define-constant err-oracle-not-registered (err u107))
(define-constant err-already-registered (err u108))

;; Temperature thresholds (in tenths of degrees Celsius)
;; Valid range: -80C to 8C (-800 to 80 in tenths)
(define-constant min-temp -800)
(define-constant max-temp 80)

;; Batch status constants
(define-constant status-created u1)
(define-constant status-in-transit u2)
(define-constant status-delivered u3)
(define-constant status-administered u4)
(define-constant status-compromised u5)

;; data vars
(define-data-var batch-counter uint u0)
(define-data-var oracle-count uint u0)

;; data maps

;; Vaccine batch metadata
(define-map batch-info
    uint
    {
        manufacturer: principal,
        vaccine-type: (string-ascii 50),
        quantity: uint,
        production-date: uint,
        expiry-date: uint,
        status: uint,
        current-holder: principal,
        is-compromised: bool
    }
)

;; Temperature reading records for each batch
(define-map temperature-records
    { batch-id: uint, record-id: uint }
    {
        temperature: int,
        timestamp: uint,
        oracle: principal,
        location: (string-ascii 100)
    }
)

;; Counter for temperature records per batch
(define-map batch-temp-record-count uint uint)

;; Custody chain - tracks all transfers
(define-map custody-history
    { batch-id: uint, transfer-id: uint }
    {
        from: principal,
        to: principal,
        timestamp: uint,
        location: (string-ascii 100)
    }
)

;; Counter for custody transfers per batch
(define-map batch-transfer-count uint uint)

;; Registered oracles that can submit temperature data
(define-map registered-oracles principal bool)

;; Authorized handlers (manufacturers, distributors, healthcare providers)
(define-map authorized-handlers principal
    {
        handler-type: (string-ascii 20),
        name: (string-ascii 100),
        is-active: bool
    }
)

;; public functions

;; Register a new oracle (contract owner only)
(define-public (register-oracle (oracle principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-none (map-get? registered-oracles oracle)) err-already-registered)
        (map-set registered-oracles oracle true)
        (var-set oracle-count (+ (var-get oracle-count) u1))
        (ok true)
    )
)

;; Remove an oracle (contract owner only)
(define-public (remove-oracle (oracle principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-some (map-get? registered-oracles oracle)) err-oracle-not-registered)
        (map-delete registered-oracles oracle)
        (var-set oracle-count (- (var-get oracle-count) u1))
        (ok true)
    )
)

;; Register a handler (manufacturer, distributor, healthcare provider)
(define-public (register-handler (handler principal) (handler-type (string-ascii 20)) (name (string-ascii 100)))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set authorized-handlers handler {
            handler-type: handler-type,
            name: name,
            is-active: true
        })
        (ok true)
    )
)

;; Deactivate a handler
(define-public (deactivate-handler (handler principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (match (map-get? authorized-handlers handler)
            handler-data
            (begin
                (map-set authorized-handlers handler (merge handler-data { is-active: false }))
                (ok true)
            )
            err-not-authorized
        )
    )
)

;; Mint a new vaccine batch (manufacturers only)
(define-public (mint-vaccine-batch
    (vaccine-type (string-ascii 50))
    (quantity uint)
    (production-date uint)
    (expiry-date uint))
    (let
        (
            (batch-id (+ (var-get batch-counter) u1))
            (handler-info (map-get? authorized-handlers tx-sender))
        )
        ;; Verify sender is an authorized manufacturer
        (asserts! (and
            (is-some handler-info)
            (is-eq (get handler-type (unwrap-panic handler-info)) "manufacturer")
            (get is-active (unwrap-panic handler-info))
        ) err-not-authorized)

        ;; Mint the NFT
        (try! (nft-mint? vaccine-batch batch-id tx-sender))

        ;; Store batch info
        (map-set batch-info batch-id {
            manufacturer: tx-sender,
            vaccine-type: vaccine-type,
            quantity: quantity,
            production-date: production-date,
            expiry-date: expiry-date,
            status: status-created,
            current-holder: tx-sender,
            is-compromised: false
        })

        ;; Initialize counters
        (map-set batch-temp-record-count batch-id u0)
        (map-set batch-transfer-count batch-id u0)

        ;; Update global counter
        (var-set batch-counter batch-id)

        (ok batch-id)
    )
)

;; Transfer vaccine batch to another handler
(define-public (transfer-batch (batch-id uint) (recipient principal) (location (string-ascii 100)))
    (let
        (
            (batch (unwrap! (map-get? batch-info batch-id) err-batch-not-found))
            (recipient-info (unwrap! (map-get? authorized-handlers recipient) err-not-authorized))
            (transfer-count (default-to u0 (map-get? batch-transfer-count batch-id)))
        )
        ;; Verify sender is current holder
        (asserts! (is-eq tx-sender (get current-holder batch)) err-not-authorized)
        ;; Verify batch is not compromised
        (asserts! (not (get is-compromised batch)) err-batch-compromised)
        ;; Verify recipient is active
        (asserts! (get is-active recipient-info) err-not-authorized)

        ;; Transfer NFT
        (try! (nft-transfer? vaccine-batch batch-id tx-sender recipient))

        ;; Update batch info
        (map-set batch-info batch-id (merge batch {
            current-holder: recipient,
            status: status-in-transit
        }))

        ;; Record custody transfer
        (map-set custody-history
            { batch-id: batch-id, transfer-id: transfer-count }
            {
                from: tx-sender,
                to: recipient,
                timestamp: stacks-block-height,
                location: location
            }
        )

        ;; Update transfer count
        (map-set batch-transfer-count batch-id (+ transfer-count u1))

        (ok true)
    )
)

;; Record temperature reading (oracles only)
(define-public (record-temperature
    (batch-id uint)
    (temperature int)
    (location (string-ascii 100)))
    (let
        (
            (batch (unwrap! (map-get? batch-info batch-id) err-batch-not-found))
            (record-count (default-to u0 (map-get? batch-temp-record-count batch-id)))
        )
        ;; Verify sender is registered oracle
        (asserts! (is-some (map-get? registered-oracles tx-sender)) err-oracle-not-registered)

        ;; Record temperature
        (map-set temperature-records
            { batch-id: batch-id, record-id: record-count }
            {
                temperature: temperature,
                timestamp: stacks-block-height,
                oracle: tx-sender,
                location: location
            }
        )

        ;; Update record count
        (map-set batch-temp-record-count batch-id (+ record-count u1))

        ;; Check if temperature is out of range and mark as compromised
        (if (or (< temperature min-temp) (> temperature max-temp))
            (begin
                (map-set batch-info batch-id (merge batch {
                    is-compromised: true,
                    status: status-compromised
                }))
                (ok false) ;; Returns false to indicate batch was compromised
            )
            (ok true)
        )
    )
)

;; Update batch status
(define-public (update-status (batch-id uint) (new-status uint))
    (let
        (
            (batch (unwrap! (map-get? batch-info batch-id) err-batch-not-found))
        )
        ;; Verify sender is current holder
        (asserts! (is-eq tx-sender (get current-holder batch)) err-not-authorized)
        ;; Verify valid status
        (asserts! (and (>= new-status status-created) (<= new-status status-administered)) err-invalid-status)
        ;; Cannot update if compromised
        (asserts! (not (get is-compromised batch)) err-batch-compromised)

        ;; Update status
        (map-set batch-info batch-id (merge batch { status: new-status }))

        (ok true)
    )
)

;; Mark batch as delivered
(define-public (confirm-delivery (batch-id uint))
    (let
        (
            (batch (unwrap! (map-get? batch-info batch-id) err-batch-not-found))
        )
        ;; Verify sender is current holder
        (asserts! (is-eq tx-sender (get current-holder batch)) err-not-authorized)
        ;; Cannot deliver if compromised
        (asserts! (not (get is-compromised batch)) err-batch-compromised)

        ;; Update status to delivered
        (map-set batch-info batch-id (merge batch { status: status-delivered }))

        (ok true)
    )
)

;; Mark batch as administered (vaccines given to patients)
(define-public (confirm-administration (batch-id uint))
    (let
        (
            (batch (unwrap! (map-get? batch-info batch-id) err-batch-not-found))
        )
        ;; Verify sender is current holder
        (asserts! (is-eq tx-sender (get current-holder batch)) err-not-authorized)
        ;; Cannot administer if compromised
        (asserts! (not (get is-compromised batch)) err-batch-compromised)

        ;; Update status to administered
        (map-set batch-info batch-id (merge batch { status: status-administered }))

        (ok true)
    )
)

;; read only functions

;; Get batch information
(define-read-only (get-batch-info (batch-id uint))
    (map-get? batch-info batch-id)
)

;; Get temperature record
(define-read-only (get-temperature-record (batch-id uint) (record-id uint))
    (map-get? temperature-records { batch-id: batch-id, record-id: record-id })
)

;; Get number of temperature records for a batch
(define-read-only (get-temp-record-count (batch-id uint))
    (default-to u0 (map-get? batch-temp-record-count batch-id))
)

;; Get custody transfer record
(define-read-only (get-custody-record (batch-id uint) (transfer-id uint))
    (map-get? custody-history { batch-id: batch-id, transfer-id: transfer-id })
)

;; Get number of transfers for a batch
(define-read-only (get-transfer-count (batch-id uint))
    (default-to u0 (map-get? batch-transfer-count batch-id))
)

;; Check if an address is a registered oracle
(define-read-only (is-oracle (address principal))
    (is-some (map-get? registered-oracles address))
)

;; Get handler information
(define-read-only (get-handler-info (handler principal))
    (map-get? authorized-handlers handler)
)

;; Check if batch is compromised
(define-read-only (is-batch-compromised (batch-id uint))
    (match (map-get? batch-info batch-id)
        batch (get is-compromised batch)
        false
    )
)

;; Get current batch holder
(define-read-only (get-batch-holder (batch-id uint))
    (match (map-get? batch-info batch-id)
        batch (some (get current-holder batch))
        none
    )
)

;; Get batch status
(define-read-only (get-batch-status (batch-id uint))
    (match (map-get? batch-info batch-id)
        batch (some (get status batch))
        none
    )
)

;; Get total number of batches created
(define-read-only (get-total-batches)
    (var-get batch-counter)
)

;; Get total number of registered oracles
(define-read-only (get-oracle-count)
    (var-get oracle-count)
)

;; Verify batch authenticity - checks if batch exists and is not compromised
(define-read-only (verify-batch (batch-id uint))
    (match (map-get? batch-info batch-id)
        batch {
            exists: true,
            is-valid: (not (get is-compromised batch)),
            status: (get status batch),
            manufacturer: (get manufacturer batch)
        }
        {
            exists: false,
            is-valid: false,
            status: u0,
            manufacturer: contract-owner
        }
    )
)

;; private functions
;;

;; title: oracle-adapter
;; version: 1.0.0
;; summary: Ingests FX quotes and enforces slippage/expiry constraints
;; description: Manages foreign exchange rate ingestion from authorized oracles,
;;              validates quote freshness, and enforces slippage protection.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-unauthorized-oracle (err u301))
(define-constant err-invalid-rate (err u302))
(define-constant err-quote-expired (err u303))
(define-constant err-slippage-exceeded (err u304))
(define-constant err-not-found (err u305))
(define-constant err-invalid-currency (err u306))
(define-constant err-invalid-expiry (err u307))
(define-constant err-oracle-exists (err u308))

;; Rate precision (6 decimals)
(define-constant rate-precision u1000000)

;; Maximum slippage in basis points (500 = 5%)
(define-constant max-slippage-bps u500)
(define-constant basis-points u10000)

;; Minimum quote validity period (5 minutes)
(define-constant min-validity-period u300)

;; Maximum quote validity period (24 hours)
(define-constant max-validity-period u86400)

;; Data Variables
(define-data-var total-oracles uint u0)
(define-data-var total-quotes uint u0)
(define-data-var global-slippage-tolerance uint u300) ;; Default 3%

;; Data Maps

;; Track authorized oracle addresses
(define-map authorized-oracles
    principal
    {
        is-active: bool,
        oracle-id: uint,
        added-at: uint,
        total-submissions: uint
    }
)

;; Store FX rate quotes by currency pair
(define-map fx-quotes
    { from-currency: (string-ascii 3), to-currency: (string-ascii 3) }
    {
        rate: uint,
        timestamp: uint,
        expiry: uint,
        oracle: principal,
        quote-id: uint
    }
)

;; Track quote history for audit purposes
(define-map quote-history
    uint
    {
        from-currency: (string-ascii 3),
        to-currency: (string-ascii 3),
        rate: uint,
        timestamp: uint,
        oracle: principal
    }
)

;; Store slippage tolerance per currency pair
(define-map pair-slippage
    { from-currency: (string-ascii 3), to-currency: (string-ascii 3) }
    uint
)

;; Track supported currency codes
(define-map supported-currencies
    (string-ascii 3)
    bool
)

;; Public Functions

;; Add authorized oracle (owner only)
(define-public (add-oracle (oracle principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-none (map-get? authorized-oracles oracle)) err-oracle-exists)
        
        (let ((oracle-id (+ (var-get total-oracles) u1)))
            (map-set authorized-oracles oracle {
                is-active: true,
                oracle-id: oracle-id,
                added-at: stacks-block-height,
                total-submissions: u0
            })
            (var-set total-oracles oracle-id)
            (ok oracle-id)
        )
    )
)

;; Remove oracle authorization (owner only)
(define-public (deactivate-oracle (oracle principal))
    (let ((oracle-data (unwrap! (map-get? authorized-oracles oracle) err-not-found)))
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set authorized-oracles oracle (merge oracle-data { is-active: false }))
        (ok true)
    )
)

;; Submit FX quote (authorized oracles only)
(define-public (submit-fx-quote 
    (from-currency (string-ascii 3))
    (to-currency (string-ascii 3))
    (rate uint)
    (validity-seconds uint))
    (let
        (
            (oracle-data (unwrap! (map-get? authorized-oracles tx-sender) err-unauthorized-oracle))
            (current-height stacks-block-height)
            (expiry (+ current-height validity-seconds))
            (quote-id (+ (var-get total-quotes) u1))
        )
        ;; Validate oracle is active
        (asserts! (get is-active oracle-data) err-unauthorized-oracle)
        
        ;; Validate inputs
        (asserts! (> rate u0) err-invalid-rate)
        (asserts! (>= validity-seconds min-validity-period) err-invalid-expiry)
        (asserts! (<= validity-seconds max-validity-period) err-invalid-expiry)
        
        ;; Check if currencies are supported (if any are registered)
        (asserts! (or 
            (is-none (map-get? supported-currencies from-currency))
            (default-to false (map-get? supported-currencies from-currency)))
            err-invalid-currency)
        (asserts! (or 
            (is-none (map-get? supported-currencies to-currency))
            (default-to false (map-get? supported-currencies to-currency)))
            err-invalid-currency)
        
        ;; Store the quote
        (map-set fx-quotes { from-currency: from-currency, to-currency: to-currency } {
            rate: rate,
            timestamp: current-height,
            expiry: expiry,
            oracle: tx-sender,
            quote-id: quote-id
        })
        
        ;; Store in history
        (map-set quote-history quote-id {
            from-currency: from-currency,
            to-currency: to-currency,
            rate: rate,
            timestamp: current-height,
            oracle: tx-sender
        })
        
        ;; Update oracle stats
        (map-set authorized-oracles tx-sender (merge oracle-data {
            total-submissions: (+ (get total-submissions oracle-data) u1)
        }))
        
        ;; Increment quote counter
        (var-set total-quotes quote-id)
        
        (ok quote-id)
    )
)

;; Update slippage tolerance for specific pair (owner only)
(define-public (set-pair-slippage 
    (from-currency (string-ascii 3))
    (to-currency (string-ascii 3))
    (slippage-bps uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= slippage-bps max-slippage-bps) err-slippage-exceeded)
        (map-set pair-slippage { from-currency: from-currency, to-currency: to-currency } slippage-bps)
        (ok true)
    )
)

;; Update global slippage tolerance (owner only)
(define-public (set-global-slippage (slippage-bps uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= slippage-bps max-slippage-bps) err-slippage-exceeded)
        (var-set global-slippage-tolerance slippage-bps)
        (ok true)
    )
)

;; Add supported currency (owner only)
(define-public (add-currency (currency (string-ascii 3)))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set supported-currencies currency true)
        (ok true)
    )
)

;; Validate rate against slippage (returns true if within tolerance)
(define-public (validate-rate-slippage
    (from-currency (string-ascii 3))
    (to-currency (string-ascii 3))
    (proposed-rate uint))
    (let
        (
            (current-quote (unwrap! (map-get? fx-quotes { from-currency: from-currency, to-currency: to-currency }) err-not-found))
            (current-rate (get rate current-quote))
            (slippage-tolerance (get-applicable-slippage from-currency to-currency))
        )
        ;; Check if quote is expired
        (asserts! (< stacks-block-height (get expiry current-quote)) err-quote-expired)
        
        ;; Calculate allowed rate range
        (let
            (
                (max-allowed-rate (+ current-rate (/ (* current-rate slippage-tolerance) basis-points)))
                (min-allowed-rate (- current-rate (/ (* current-rate slippage-tolerance) basis-points)))
            )
            (asserts! (and (>= proposed-rate min-allowed-rate) (<= proposed-rate max-allowed-rate)) err-slippage-exceeded)
            (ok true)
        )
    )
)

;; Read-Only Functions

;; Get current FX quote for a currency pair
(define-read-only (get-fx-quote (from-currency (string-ascii 3)) (to-currency (string-ascii 3)))
    (ok (map-get? fx-quotes { from-currency: from-currency, to-currency: to-currency }))
)

;; Get current rate (returns error if expired)
(define-read-only (get-current-rate (from-currency (string-ascii 3)) (to-currency (string-ascii 3)))
    (let
        (
            (quote-data (unwrap! (map-get? fx-quotes { from-currency: from-currency, to-currency: to-currency }) err-not-found))
        )
        (asserts! (< stacks-block-height (get expiry quote-data)) err-quote-expired)
        (ok (get rate quote-data))
    )
)

;; Check if quote is still valid
(define-read-only (is-quote-valid (from-currency (string-ascii 3)) (to-currency (string-ascii 3)))
    (match (map-get? fx-quotes { from-currency: from-currency, to-currency: to-currency })
        quote-data (ok (< stacks-block-height (get expiry quote-data)))
        (ok false)
    )
)

;; Get oracle information
(define-read-only (get-oracle-info (oracle principal))
    (ok (map-get? authorized-oracles oracle))
)

;; Check if address is authorized oracle
(define-read-only (is-authorized-oracle (oracle principal))
    (match (map-get? authorized-oracles oracle)
        oracle-data (ok (get is-active oracle-data))
        (ok false)
    )
)

;; Get quote from history
(define-read-only (get-historical-quote (quote-id uint))
    (ok (map-get? quote-history quote-id))
)

;; Get total number of oracles
(define-read-only (get-total-oracles)
    (ok (var-get total-oracles))
)

;; Get total number of quotes submitted
(define-read-only (get-total-quotes)
    (ok (var-get total-quotes))
)

;; Get global slippage tolerance
(define-read-only (get-global-slippage)
    (ok (var-get global-slippage-tolerance))
)

;; Get pair-specific slippage tolerance
(define-read-only (get-pair-slippage (from-currency (string-ascii 3)) (to-currency (string-ascii 3)))
    (ok (map-get? pair-slippage { from-currency: from-currency, to-currency: to-currency }))
)

;; Check if currency is supported
(define-read-only (is-currency-supported (currency (string-ascii 3)))
    (ok (default-to false (map-get? supported-currencies currency)))
)

;; Private Functions

;; Get applicable slippage tolerance (pair-specific or global)
(define-private (get-applicable-slippage (from-currency (string-ascii 3)) (to-currency (string-ascii 3)))
    (default-to 
        (var-get global-slippage-tolerance)
        (map-get? pair-slippage { from-currency: from-currency, to-currency: to-currency })
    )
)


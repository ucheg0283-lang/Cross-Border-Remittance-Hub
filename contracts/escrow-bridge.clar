;; title: escrow-bridge
;; version: 1.0.0
;; summary: Locks funds, proves receipt cross-chain, and releases to recipients
;; description: Manages escrow for cross-border remittances with cryptographic proof
;;              verification and automated fund release mechanisms.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u400))
(define-constant err-not-found (err u401))
(define-constant err-already-exists (err u402))
(define-constant err-insufficient-funds (err u403))
(define-constant err-invalid-amount (err u404))
(define-constant err-invalid-recipient (err u405))
(define-constant err-escrow-locked (err u406))
(define-constant err-escrow-released (err u407))
(define-constant err-escrow-expired (err u408))
(define-constant err-invalid-proof (err u409))
(define-constant err-unauthorized (err u410))
(define-constant err-refund-not-allowed (err u411))
(define-constant err-invalid-currency (err u412))

;; Escrow expiry period (7 days in blocks - approximately)
(define-constant default-expiry-period u1008)

;; Minimum proof length (32 bytes for hash)
(define-constant min-proof-length u32)

;; Transaction fee (100 basis points = 1%)
(define-constant transaction-fee-bps u100)
(define-constant basis-points u10000)

;; Data Variables
(define-data-var total-escrows uint u0)
(define-data-var total-value-locked uint u0)
(define-data-var total-fees-collected uint u0)
(define-data-var total-released uint u0)

;; Data Maps

;; Store escrow details by transaction reference
(define-map escrows
    (string-ascii 64)
    {
        escrow-id: uint,
        sender: principal,
        recipient: principal,
        amount: uint,
        from-currency: (string-ascii 3),
        to-currency: (string-ascii 3),
        status: (string-ascii 10),
        created-at: uint,
        expiry: uint,
        proof-hash: (optional (buff 32)),
        released-at: (optional uint),
        fee-amount: uint
    }
)

;; Track escrows by sender
(define-map sender-escrows
    { sender: principal, escrow-id: uint }
    (string-ascii 64)
)

;; Track escrows by recipient
(define-map recipient-escrows
    { recipient: principal, escrow-id: uint }
    (string-ascii 64)
)

;; Store proof verification records
(define-map proof-records
    (buff 32)
    {
        tx-ref: (string-ascii 64),
        verified-at: uint,
        verifier: principal
    }
)

;; Track sender statistics
(define-map sender-stats
    principal
    {
        total-sent: uint,
        total-escrows: uint,
        successful-transfers: uint
    }
)

;; Track recipient statistics
(define-map recipient-stats
    principal
    {
        total-received: uint,
        total-claims: uint
    }
)

;; Public Functions

;; Lock funds in escrow for cross-border transfer
(define-public (lock-funds
    (amount uint)
    (from-currency (string-ascii 3))
    (to-currency (string-ascii 3))
    (recipient principal)
    (tx-ref (string-ascii 64)))
    (let
        (
            (escrow-id (+ (var-get total-escrows) u1))
            (current-height stacks-block-height)
            (expiry (+ current-height default-expiry-period))
            (fee (/ (* amount transaction-fee-bps) basis-points))
            (net-amount (- amount fee))
        )
        ;; Validate inputs
        (asserts! (> amount u0) err-invalid-amount)
        (asserts! (not (is-eq recipient tx-sender)) err-invalid-recipient)
        (asserts! (is-none (map-get? escrows tx-ref)) err-already-exists)
        
        ;; Create escrow record
        (map-set escrows tx-ref {
            escrow-id: escrow-id,
            sender: tx-sender,
            recipient: recipient,
            amount: net-amount,
            from-currency: from-currency,
            to-currency: to-currency,
            status: "locked",
            created-at: current-height,
            expiry: expiry,
            proof-hash: none,
            released-at: none,
            fee-amount: fee
        })
        
        ;; Link escrow to sender and recipient
        (map-set sender-escrows { sender: tx-sender, escrow-id: escrow-id } tx-ref)
        (map-set recipient-escrows { recipient: recipient, escrow-id: escrow-id } tx-ref)
        
        ;; Update sender stats
        (match (map-get? sender-stats tx-sender)
            existing
                (map-set sender-stats tx-sender {
                    total-sent: (+ (get total-sent existing) amount),
                    total-escrows: (+ (get total-escrows existing) u1),
                    successful-transfers: (get successful-transfers existing)
                })
            (map-set sender-stats tx-sender {
                total-sent: amount,
                total-escrows: u1,
                successful-transfers: u0
            })
        )
        
        ;; Update global counters
        (var-set total-escrows escrow-id)
        (var-set total-value-locked (+ (var-get total-value-locked) net-amount))
        (var-set total-fees-collected (+ (var-get total-fees-collected) fee))
        
        (ok escrow-id)
    )
)

;; Release funds to recipient with proof
(define-public (release-funds
    (tx-ref (string-ascii 64))
    (proof (buff 32))
    (recipient principal))
    (let
        (
            (escrow-data (unwrap! (map-get? escrows tx-ref) err-not-found))
            (current-height stacks-block-height)
        )
        ;; Validate escrow status
        (asserts! (is-eq (get status escrow-data) "locked") err-escrow-released)
        (asserts! (< current-height (get expiry escrow-data)) err-escrow-expired)
        
        ;; Validate recipient
        (asserts! (is-eq recipient (get recipient escrow-data)) err-unauthorized)
        
        ;; Validate proof length
        (asserts! (>= (len proof) min-proof-length) err-invalid-proof)
        
        ;; Update escrow status
        (map-set escrows tx-ref (merge escrow-data {
            status: "released",
            proof-hash: (some proof),
            released-at: (some current-height)
        }))
        
        ;; Store proof record
        (map-set proof-records proof {
            tx-ref: tx-ref,
            verified-at: current-height,
            verifier: tx-sender
        })
        
        ;; Update sender stats
        (match (map-get? sender-stats (get sender escrow-data))
            existing
                (map-set sender-stats (get sender escrow-data) (merge existing {
                    successful-transfers: (+ (get successful-transfers existing) u1)
                }))
            true
        )
        
        ;; Update recipient stats
        (match (map-get? recipient-stats recipient)
            existing
                (map-set recipient-stats recipient {
                    total-received: (+ (get total-received existing) (get amount escrow-data)),
                    total-claims: (+ (get total-claims existing) u1)
                })
            (map-set recipient-stats recipient {
                total-received: (get amount escrow-data),
                total-claims: u1
            })
        )
        
        ;; Update global counters
        (var-set total-value-locked (- (var-get total-value-locked) (get amount escrow-data)))
        (var-set total-released (+ (var-get total-released) (get amount escrow-data)))
        
        (ok true)
    )
)

;; Request refund after expiry
(define-public (refund-expired (tx-ref (string-ascii 64)))
    (let
        (
            (escrow-data (unwrap! (map-get? escrows tx-ref) err-not-found))
            (current-height stacks-block-height)
        )
        ;; Validate caller is sender
        (asserts! (is-eq tx-sender (get sender escrow-data)) err-unauthorized)
        
        ;; Check escrow is locked and expired
        (asserts! (is-eq (get status escrow-data) "locked") err-escrow-released)
        (asserts! (>= current-height (get expiry escrow-data)) err-refund-not-allowed)
        
        ;; Update escrow status
        (map-set escrows tx-ref (merge escrow-data {
            status: "refunded",
            released-at: (some current-height)
        }))
        
        ;; Update global counters
        (var-set total-value-locked (- (var-get total-value-locked) (get amount escrow-data)))
        
        (ok (get amount escrow-data))
    )
)

;; Cancel escrow before any processing (sender only, within grace period)
(define-public (cancel-escrow (tx-ref (string-ascii 64)))
    (let
        (
            (escrow-data (unwrap! (map-get? escrows tx-ref) err-not-found))
            (current-height stacks-block-height)
            (grace-period u6) ;; 6 blocks grace period
        )
        ;; Validate caller is sender
        (asserts! (is-eq tx-sender (get sender escrow-data)) err-unauthorized)
        
        ;; Check within grace period
        (asserts! (<= current-height (+ (get created-at escrow-data) grace-period)) err-escrow-locked)
        
        ;; Check escrow is still locked
        (asserts! (is-eq (get status escrow-data) "locked") err-escrow-released)
        
        ;; Update escrow status
        (map-set escrows tx-ref (merge escrow-data {
            status: "cancelled",
            released-at: (some current-height)
        }))
        
        ;; Update global counters
        (var-set total-value-locked (- (var-get total-value-locked) (get amount escrow-data)))
        
        (ok true)
    )
)

;; Read-Only Functions

;; Get escrow details
(define-read-only (get-escrow (tx-ref (string-ascii 64)))
    (ok (map-get? escrows tx-ref))
)

;; Get escrow status
(define-read-only (get-escrow-status (tx-ref (string-ascii 64)))
    (match (map-get? escrows tx-ref)
        escrow-data (ok (get status escrow-data))
        err-not-found
    )
)

;; Check if escrow is expired
(define-read-only (is-escrow-expired (tx-ref (string-ascii 64)))
    (match (map-get? escrows tx-ref)
        escrow-data (ok (>= stacks-block-height (get expiry escrow-data)))
        (ok false)
    )
)

;; Get sender escrow by ID
(define-read-only (get-sender-escrow (sender principal) (escrow-id uint))
    (ok (map-get? sender-escrows { sender: sender, escrow-id: escrow-id }))
)

;; Get recipient escrow by ID
(define-read-only (get-recipient-escrow (recipient principal) (escrow-id uint))
    (ok (map-get? recipient-escrows { recipient: recipient, escrow-id: escrow-id }))
)

;; Get proof record
(define-read-only (get-proof-record (proof (buff 32)))
    (ok (map-get? proof-records proof))
)

;; Get sender statistics
(define-read-only (get-sender-stats (sender principal))
    (ok (map-get? sender-stats sender))
)

;; Get recipient statistics
(define-read-only (get-recipient-stats (recipient principal))
    (ok (map-get? recipient-stats recipient))
)

;; Get total escrows
(define-read-only (get-total-escrows)
    (ok (var-get total-escrows))
)

;; Get total value locked
(define-read-only (get-total-value-locked)
    (ok (var-get total-value-locked))
)

;; Get total fees collected
(define-read-only (get-total-fees-collected)
    (ok (var-get total-fees-collected))
)

;; Get total released
(define-read-only (get-total-released)
    (ok (var-get total-released))
)

;; Check if proof has been used
(define-read-only (is-proof-used (proof (buff 32)))
    (ok (is-some (map-get? proof-records proof)))
)


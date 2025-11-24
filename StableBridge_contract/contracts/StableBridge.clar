;; title: StableBridge
;; version: 1.0.0
;; summary: AMM pool for Bitcoin-backed stablecoins
;; description: Cross-chain liquidity and stable synthetic derivatives on Stacks

;; traits
;;

;; token definitions
;; LP token for liquidity providers
(define-fungible-token stablebridge-lp)

;; Synthetic stablecoin token
(define-fungible-token stable-synth)

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-enough-balance (err u101))
(define-constant err-invalid-amount (err u102))
(define-constant err-pool-empty (err u103))
(define-constant err-slippage-exceeded (err u104))
(define-constant err-zero-liquidity (err u105))
(define-constant err-already-initialized (err u106))
(define-constant err-not-initialized (err u107))
(define-constant err-transfer-failed (err u108))
(define-constant err-insufficient-liquidity (err u109))
(define-constant err-deadline-expired (err u110))

;; Fee constants (basis points - 100 = 1%)
(define-constant swap-fee u30) ;; 0.3% swap fee
(define-constant protocol-fee u5) ;; 0.05% protocol fee
(define-constant basis-points u10000)

;; Precision for calculations
(define-constant precision u1000000)

;; data vars
(define-data-var pool-initialized bool false)
(define-data-var total-stx-reserve uint u0)
(define-data-var total-stable-reserve uint u0)
(define-data-var total-lp-supply uint u0)
(define-data-var protocol-fee-balance uint u0)
(define-data-var oracle-price uint u0) ;; Price in micro-units (6 decimals)
(define-data-var pool-paused bool false)
(define-data-var k-last uint u0) ;; Last k value for fee calculation

;; data maps
(define-map liquidity-providers
    principal
    {
        lp-tokens: uint,
        stx-deposited: uint,
        stable-deposited: uint,
        rewards-claimed: uint
    }
)

(define-map bridge-requests
    uint
    {
        sender: principal,
        amount: uint,
        target-chain: (string-ascii 20),
        status: (string-ascii 10),
        timestamp: uint
    }
)

(define-data-var bridge-request-nonce uint u0)

;; public functions

;; Initialize the pool with initial liquidity
(define-public (initialize-pool (stx-amount uint) (stable-amount uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (not (var-get pool-initialized)) err-already-initialized)
        (asserts! (> stx-amount u0) err-invalid-amount)
        (asserts! (> stable-amount u0) err-invalid-amount)

        ;; Transfer STX to contract
        (try! (stx-transfer? stx-amount tx-sender (as-contract tx-sender)))

        ;; Mint initial stable tokens (simulating bridged BTC-backed stablecoins)
        (try! (ft-mint? stable-synth stable-amount tx-sender))

        ;; Calculate initial LP tokens (geometric mean)
        (let ((initial-lp (sqrti (* stx-amount stable-amount))))
            (try! (ft-mint? stablebridge-lp initial-lp tx-sender))

            ;; Update state
            (var-set total-stx-reserve stx-amount)
            (var-set total-stable-reserve stable-amount)
            (var-set total-lp-supply initial-lp)
            (var-set pool-initialized true)
            (var-set k-last (* stx-amount stable-amount))

            ;; Record LP position
            (map-set liquidity-providers tx-sender {
                lp-tokens: initial-lp,
                stx-deposited: stx-amount,
                stable-deposited: stable-amount,
                rewards-claimed: u0
            })

            (ok initial-lp)
        )
    )
)

;; Add liquidity to the pool
(define-public (add-liquidity (stx-amount uint) (stable-amount uint) (min-lp-tokens uint))
    (begin
        (asserts! (var-get pool-initialized) err-not-initialized)
        (asserts! (not (var-get pool-paused)) err-owner-only)
        (asserts! (> stx-amount u0) err-invalid-amount)
        (asserts! (> stable-amount u0) err-invalid-amount)

        (let (
            (stx-reserve (var-get total-stx-reserve))
            (stable-reserve (var-get total-stable-reserve))
            (lp-supply (var-get total-lp-supply))
            ;; Calculate LP tokens based on proportion of pool
            (lp-from-stx (/ (* stx-amount lp-supply) stx-reserve))
            (lp-from-stable (/ (* stable-amount lp-supply) stable-reserve))
            ;; Use minimum to ensure balanced addition
            (lp-tokens (if (< lp-from-stx lp-from-stable) lp-from-stx lp-from-stable))
        )
            (asserts! (>= lp-tokens min-lp-tokens) err-slippage-exceeded)
            (asserts! (> lp-tokens u0) err-zero-liquidity)

            ;; Transfer STX
            (try! (stx-transfer? stx-amount tx-sender (as-contract tx-sender)))

            ;; Transfer stable tokens
            (try! (ft-transfer? stable-synth stable-amount tx-sender (as-contract tx-sender)))

            ;; Mint LP tokens
            (try! (ft-mint? stablebridge-lp lp-tokens tx-sender))

            ;; Update reserves
            (var-set total-stx-reserve (+ stx-reserve stx-amount))
            (var-set total-stable-reserve (+ stable-reserve stable-amount))
            (var-set total-lp-supply (+ lp-supply lp-tokens))

            ;; Update LP position
            (let ((current-position (default-to
                    {lp-tokens: u0, stx-deposited: u0, stable-deposited: u0, rewards-claimed: u0}
                    (map-get? liquidity-providers tx-sender))))
                (map-set liquidity-providers tx-sender {
                    lp-tokens: (+ (get lp-tokens current-position) lp-tokens),
                    stx-deposited: (+ (get stx-deposited current-position) stx-amount),
                    stable-deposited: (+ (get stable-deposited current-position) stable-amount),
                    rewards-claimed: (get rewards-claimed current-position)
                })
            )

            (ok lp-tokens)
        )
    )
)

;; Remove liquidity from the pool
(define-public (remove-liquidity (lp-tokens uint) (min-stx uint) (min-stable uint))
    (begin
        (asserts! (var-get pool-initialized) err-not-initialized)
        (asserts! (> lp-tokens u0) err-invalid-amount)

        (let (
            (stx-reserve (var-get total-stx-reserve))
            (stable-reserve (var-get total-stable-reserve))
            (lp-supply (var-get total-lp-supply))
            ;; Calculate amounts to return
            (stx-amount (/ (* lp-tokens stx-reserve) lp-supply))
            (stable-amount (/ (* lp-tokens stable-reserve) lp-supply))
        )
            (asserts! (>= stx-amount min-stx) err-slippage-exceeded)
            (asserts! (>= stable-amount min-stable) err-slippage-exceeded)

            ;; Burn LP tokens
            (try! (ft-burn? stablebridge-lp lp-tokens tx-sender))

            ;; Transfer STX back
            (try! (as-contract (stx-transfer? stx-amount tx-sender tx-sender)))

            ;; Transfer stable tokens back
            (try! (as-contract (ft-transfer? stable-synth stable-amount tx-sender tx-sender)))

            ;; Update reserves
            (var-set total-stx-reserve (- stx-reserve stx-amount))
            (var-set total-stable-reserve (- stable-reserve stable-amount))
            (var-set total-lp-supply (- lp-supply lp-tokens))

            ;; Update LP position
            (let ((current-position (default-to
                    {lp-tokens: u0, stx-deposited: u0, stable-deposited: u0, rewards-claimed: u0}
                    (map-get? liquidity-providers tx-sender))))
                (map-set liquidity-providers tx-sender {
                    lp-tokens: (- (get lp-tokens current-position) lp-tokens),
                    stx-deposited: (get stx-deposited current-position),
                    stable-deposited: (get stable-deposited current-position),
                    rewards-claimed: (get rewards-claimed current-position)
                })
            )

            (ok {stx: stx-amount, stable: stable-amount})
        )
    )
)

;; Swap STX for stable tokens
(define-public (swap-stx-for-stable (stx-amount uint) (min-stable-out uint))
    (begin
        (asserts! (var-get pool-initialized) err-not-initialized)
        (asserts! (not (var-get pool-paused)) err-owner-only)
        (asserts! (> stx-amount u0) err-invalid-amount)

        (let (
            (stx-reserve (var-get total-stx-reserve))
            (stable-reserve (var-get total-stable-reserve))
            ;; Calculate output with fee
            (stx-with-fee (* stx-amount (- basis-points swap-fee)))
            (numerator (* stx-with-fee stable-reserve))
            (denominator (+ (* stx-reserve basis-points) stx-with-fee))
            (stable-out (/ numerator denominator))
            ;; Protocol fee
            (protocol-cut (/ (* stx-amount protocol-fee) basis-points))
        )
            (asserts! (>= stable-out min-stable-out) err-slippage-exceeded)
            (asserts! (< stable-out stable-reserve) err-insufficient-liquidity)

            ;; Transfer STX in
            (try! (stx-transfer? stx-amount tx-sender (as-contract tx-sender)))

            ;; Transfer stable out
            (try! (as-contract (ft-transfer? stable-synth stable-out tx-sender tx-sender)))

            ;; Update reserves
            (var-set total-stx-reserve (+ stx-reserve stx-amount))
            (var-set total-stable-reserve (- stable-reserve stable-out))
            (var-set protocol-fee-balance (+ (var-get protocol-fee-balance) protocol-cut))

            (ok stable-out)
        )
    )
)

;; Swap stable tokens for STX
(define-public (swap-stable-for-stx (stable-amount uint) (min-stx-out uint))
    (begin
        (asserts! (var-get pool-initialized) err-not-initialized)
        (asserts! (not (var-get pool-paused)) err-owner-only)
        (asserts! (> stable-amount u0) err-invalid-amount)

        (let (
            (stx-reserve (var-get total-stx-reserve))
            (stable-reserve (var-get total-stable-reserve))
            ;; Calculate output with fee
            (stable-with-fee (* stable-amount (- basis-points swap-fee)))
            (numerator (* stable-with-fee stx-reserve))
            (denominator (+ (* stable-reserve basis-points) stable-with-fee))
            (stx-out (/ numerator denominator))
            ;; Protocol fee in stable
            (protocol-cut (/ (* stable-amount protocol-fee) basis-points))
        )
            (asserts! (>= stx-out min-stx-out) err-slippage-exceeded)
            (asserts! (< stx-out stx-reserve) err-insufficient-liquidity)

            ;; Transfer stable in
            (try! (ft-transfer? stable-synth stable-amount tx-sender (as-contract tx-sender)))

            ;; Transfer STX out
            (try! (as-contract (stx-transfer? stx-out tx-sender tx-sender)))

            ;; Update reserves
            (var-set total-stable-reserve (+ stable-reserve stable-amount))
            (var-set total-stx-reserve (- stx-reserve stx-out))

            (ok stx-out)
        )
    )
)

;; Mint synthetic stablecoins (simulating bridge deposit)
(define-public (mint-stable (amount uint) (recipient principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> amount u0) err-invalid-amount)
        (ft-mint? stable-synth amount recipient)
    )
)

;; Burn synthetic stablecoins (simulating bridge withdrawal)
(define-public (burn-stable (amount uint))
    (begin
        (asserts! (> amount u0) err-invalid-amount)
        (ft-burn? stable-synth amount tx-sender)
    )
)

;; Create bridge request for cross-chain transfer
(define-public (create-bridge-request (amount uint) (target-chain (string-ascii 20)))
    (begin
        (asserts! (> amount u0) err-invalid-amount)

        ;; Burn tokens to bridge
        (try! (ft-burn? stable-synth amount tx-sender))

        (let ((request-id (var-get bridge-request-nonce)))
            (map-set bridge-requests request-id {
                sender: tx-sender,
                amount: amount,
                target-chain: target-chain,
                status: "pending",
                timestamp: stacks-block-height
            })
            (var-set bridge-request-nonce (+ request-id u1))
            (ok request-id)
        )
    )
)

;; Complete bridge request (oracle/relayer function)
(define-public (complete-bridge-request (request-id uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (match (map-get? bridge-requests request-id)
            request (begin
                (map-set bridge-requests request-id
                    (merge request {status: "completed"}))
                (ok true)
            )
            err-invalid-amount
        )
    )
)

;; Update oracle price
(define-public (update-oracle-price (new-price uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (var-set oracle-price new-price)
        (ok new-price)
    )
)

;; Pause/unpause pool
(define-public (set-pool-paused (paused bool))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (var-set pool-paused paused)
        (ok paused)
    )
)

;; Withdraw protocol fees
(define-public (withdraw-protocol-fees (recipient principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (let ((fees (var-get protocol-fee-balance)))
            (var-set protocol-fee-balance u0)
            (as-contract (stx-transfer? fees tx-sender recipient))
        )
    )
)

;; read only functions

;; Get current pool reserves
(define-read-only (get-pool-reserves)
    {
        stx-reserve: (var-get total-stx-reserve),
        stable-reserve: (var-get total-stable-reserve),
        lp-supply: (var-get total-lp-supply)
    }
)

;; Get LP position for an address
(define-read-only (get-lp-position (provider principal))
    (map-get? liquidity-providers provider)
)

;; Get bridge request details
(define-read-only (get-bridge-request (request-id uint))
    (map-get? bridge-requests request-id)
)

;; Calculate swap output for STX to stable
(define-read-only (get-stx-to-stable-output (stx-amount uint))
    (let (
        (stx-reserve (var-get total-stx-reserve))
        (stable-reserve (var-get total-stable-reserve))
        (stx-with-fee (* stx-amount (- basis-points swap-fee)))
        (numerator (* stx-with-fee stable-reserve))
        (denominator (+ (* stx-reserve basis-points) stx-with-fee))
    )
        (/ numerator denominator)
    )
)

;; Calculate swap output for stable to STX
(define-read-only (get-stable-to-stx-output (stable-amount uint))
    (let (
        (stx-reserve (var-get total-stx-reserve))
        (stable-reserve (var-get total-stable-reserve))
        (stable-with-fee (* stable-amount (- basis-points swap-fee)))
        (numerator (* stable-with-fee stx-reserve))
        (denominator (+ (* stable-reserve basis-points) stable-with-fee))
    )
        (/ numerator denominator)
    )
)

;; Get current price (stable per STX)
(define-read-only (get-spot-price)
    (let (
        (stx-reserve (var-get total-stx-reserve))
        (stable-reserve (var-get total-stable-reserve))
    )
        (if (is-eq stx-reserve u0)
            u0
            (/ (* stable-reserve precision) stx-reserve)
        )
    )
)

;; Get pool status
(define-read-only (get-pool-status)
    {
        initialized: (var-get pool-initialized),
        paused: (var-get pool-paused),
        oracle-price: (var-get oracle-price),
        protocol-fees: (var-get protocol-fee-balance)
    }
)

;; Get token balance for stable-synth
(define-read-only (get-stable-balance (account principal))
    (ft-get-balance stable-synth account)
)

;; Get LP token balance
(define-read-only (get-lp-balance (account principal))
    (ft-get-balance stablebridge-lp account)
)

;; private functions
;; Note: sqrti is a built-in function in Clarity 2.0, no custom implementation needed

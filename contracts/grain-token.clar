;; Grain Token Contract (GRAIN)
;; SIP-010 compatible fungible token representing grain warehouse receipts
;; Each token represents one bushel of grain stored in a registered warehouse

;; Token Definition
(define-fungible-token grain-token)

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant TOKEN-NAME "GrainFi Token")
(define-constant TOKEN-SYMBOL "GRAIN")
(define-constant TOKEN-DECIMALS u6) ;; 6 decimals for precise grain measurements
(define-constant TOKEN-URI u"https://grainfi.io/token-metadata.json")

;; Error codes
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-NOT-TOKEN-OWNER (err u101))
(define-constant ERR-INSUFFICIENT-BALANCE (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-MINT-FAILED (err u104))
(define-constant ERR-BURN-FAILED (err u105))
(define-constant ERR-TRANSFER-FAILED (err u106))
(define-constant ERR-INVALID-RECIPIENT (err u107))
(define-constant ERR-CONTRACT-PAUSED (err u108))
(define-constant ERR-BLACKLISTED (err u109))

;; Contract state
(define-data-var contract-paused bool false)
(define-data-var total-supply-var uint u0)

;; Authorized minters (warehouse registry contract)
(define-map authorized-minters principal bool)

;; Blacklist for compliance
(define-map blacklisted-addresses principal bool)

;; Token metadata per holder for grain tracking
(define-map token-metadata
  { owner: principal, grain-type: (string-ascii 20) }
  { 
    balance: uint,
    average-grade: uint, ;; weighted average grade
    last-updated: uint
  }
)

;; Grain type registry for token holders
(define-map holder-grain-types
  principal
  (list 20 (string-ascii 20)) ;; grain types held by user
)

;; Transfer restrictions per grain type
(define-map grain-type-restrictions
  (string-ascii 20)
  {
    min-transfer-amount: uint,
    transfer-fee-rate: uint, ;; basis points (10000 = 100%)
    restricted: bool
  }
)

;; Transfer history for compliance
(define-map transfer-history
  uint ;; transfer-id
  {
    from: principal,
    to: principal,
    amount: uint,
    grain-type: (string-ascii 20),
    block-height: uint,
    memo: (optional (string-ascii 100))
  }
)

(define-data-var transfer-counter uint u0)

;; Private Functions

;; Check if address is blacklisted
(define-private (is-blacklisted (address principal))
  (default-to false (map-get? blacklisted-addresses address))
)

;; Check if contract is paused
(define-private (is-contract-active)
  (not (var-get contract-paused))
)

;; Update holder grain types list
(define-private (update-holder-grain-types (holder principal) (grain-type (string-ascii 20)))
  (let (
    (current-types (default-to (list) (map-get? holder-grain-types holder)))
  )
    (if (is-none (index-of current-types grain-type))
      (begin
        (map-set holder-grain-types holder (unwrap! (as-max-len? (append current-types grain-type) u20) (err u999)))
        (ok true)
      )
      (ok true)
    )
  )
)

;; Record transfer in history
(define-private (record-transfer (from principal) (to principal) (amount uint) (grain-type (string-ascii 20)) (memo (optional (string-ascii 100))))
  (let (
    (transfer-id (+ (var-get transfer-counter) u1))
  )
    (map-set transfer-history transfer-id {
      from: from,
      to: to,
      amount: amount,
      grain-type: grain-type,
      block-height: stacks-block-height,
      memo: memo
    })
    (var-set transfer-counter transfer-id)
  )
)

;; Admin Functions

;; Add authorized minter (only contract owner)
(define-public (add-minter (minter principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set authorized-minters minter true)
    (ok true)
  )
)

;; Remove authorized minter
(define-public (remove-minter (minter principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-delete authorized-minters minter)
    (ok true)
  )
)

;; Pause/unpause contract
(define-public (set-contract-paused (paused bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (var-set contract-paused paused)
    (ok true)
  )
)

;; Blacklist address
(define-public (set-blacklisted (address principal) (blacklisted bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set blacklisted-addresses address blacklisted)
    (ok true)
  )
)

;; Set grain type restrictions
(define-public (set-grain-type-restrictions (grain-type (string-ascii 20)) (min-amount uint) (fee-rate uint) (restricted bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set grain-type-restrictions grain-type {
      min-transfer-amount: min-amount,
      transfer-fee-rate: fee-rate,
      restricted: restricted
    })
    (ok true)
  )
)

;; Minting and Burning (for warehouse integration)

;; Mint tokens when grain is deposited
(define-public (mint (amount uint) (recipient principal) (grain-type (string-ascii 20)) (grade uint))
  (let (
    (current-metadata (default-to { balance: u0, average-grade: u1, last-updated: u0 } 
                      (map-get? token-metadata { owner: recipient, grain-type: grain-type })))
    (new-balance (+ (get balance current-metadata) amount))
    (weighted-grade (if (is-eq (get balance current-metadata) u0)
                     grade
                     (/ (+ (* (get balance current-metadata) (get average-grade current-metadata))
                           (* amount grade))
                        new-balance)))
  )
    ;; Check authorization
    (asserts! (default-to false (map-get? authorized-minters tx-sender)) ERR-UNAUTHORIZED)
    
    ;; Check contract is active
    (asserts! (is-contract-active) ERR-CONTRACT-PAUSED)
    
    ;; Check recipient is not blacklisted
    (asserts! (not (is-blacklisted recipient)) ERR-BLACKLISTED)
    
    ;; Validate inputs
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (and (>= grade u1) (<= grade u4)) ERR-INVALID-AMOUNT)
    
    ;; Mint tokens
    (try! (ft-mint? grain-token amount recipient))
    
    ;; Update total supply
    (var-set total-supply-var (+ (var-get total-supply-var) amount))
    
    ;; Update metadata
    (map-set token-metadata { owner: recipient, grain-type: grain-type } {
      balance: new-balance,
      average-grade: weighted-grade,
      last-updated: stacks-block-height
    })
    
    ;; Update holder grain types
    (try! (update-holder-grain-types recipient grain-type))
    
    (ok amount)
  )
)

;; Burn tokens when grain is redeemed
(define-public (burn (amount uint) (owner principal) (grain-type (string-ascii 20)))
  (let (
    (current-metadata (unwrap! (map-get? token-metadata { owner: owner, grain-type: grain-type }) ERR-INSUFFICIENT-BALANCE))
    (new-balance (- (get balance current-metadata) amount))
  )
    ;; Check authorization
    (asserts! (default-to false (map-get? authorized-minters tx-sender)) ERR-UNAUTHORIZED)
    
    ;; Check sufficient balance
    (asserts! (>= (get balance current-metadata) amount) ERR-INSUFFICIENT-BALANCE)
    
    ;; Burn tokens
    (try! (ft-burn? grain-token amount owner))
    
    ;; Update total supply
    (var-set total-supply-var (- (var-get total-supply-var) amount))
    
    ;; Update metadata
    (if (is-eq new-balance u0)
      (map-delete token-metadata { owner: owner, grain-type: grain-type })
      (map-set token-metadata { owner: owner, grain-type: grain-type } 
        (merge current-metadata { balance: new-balance, last-updated: stacks-block-height }))
    )
    
    (ok amount)
  )
)

;; SIP-010 Standard Functions

;; Transfer tokens
(define-public (transfer (amount uint) (from principal) (to principal) (memo (optional (buff 34))))
  (begin
    ;; Check contract is active
    (asserts! (is-contract-active) ERR-CONTRACT-PAUSED)
    
    ;; Check addresses are not blacklisted
    (asserts! (not (is-blacklisted from)) ERR-BLACKLISTED)
    (asserts! (not (is-blacklisted to)) ERR-BLACKLISTED)
    
    ;; Check authorization
    (asserts! (is-eq tx-sender from) ERR-UNAUTHORIZED)
    
    ;; Validate amount
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    
    ;; Execute transfer
    (try! (ft-transfer? grain-token amount from to))
    
    (ok true)
  )
)

;; Get token name
(define-read-only (get-name)
  (ok TOKEN-NAME)
)

;; Get token symbol  
(define-read-only (get-symbol)
  (ok TOKEN-SYMBOL)
)

;; Get token decimals
(define-read-only (get-decimals)
  (ok TOKEN-DECIMALS)
)

;; Get balance of address
(define-read-only (get-balance (who principal))
  (ok (ft-get-balance grain-token who))
)

;; Get total supply
(define-read-only (get-total-supply)
  (ok (var-get total-supply-var))
)

;; Get token URI
(define-read-only (get-token-uri)
  (ok (some TOKEN-URI))
)

;; Additional Read-Only Functions

;; Get grain metadata for holder
(define-read-only (get-grain-metadata (owner principal) (grain-type (string-ascii 20)))
  (map-get? token-metadata { owner: owner, grain-type: grain-type })
)

;; Get grain types held by address
(define-read-only (get-holder-grain-types (holder principal))
  (default-to (list) (map-get? holder-grain-types holder))
)

;; Get transfer history entry
(define-read-only (get-transfer-history (transfer-id uint))
  (map-get? transfer-history transfer-id)
)

;; Get grain type restrictions
(define-read-only (get-grain-type-restrictions (grain-type (string-ascii 20)))
  (map-get? grain-type-restrictions grain-type)
)

;; Check if address is authorized minter
(define-read-only (is-authorized-minter (minter principal))
  (default-to false (map-get? authorized-minters minter))
)

;; Get contract status
(define-read-only (get-contract-status)
  {
    paused: (var-get contract-paused),
    total-supply: (var-get total-supply-var),
    transfer-count: (var-get transfer-counter)
  }
)

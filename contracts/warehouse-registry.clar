;; Grain Warehouse Registry Contract
;; Manages grain warehouses, deposits, receipts, and redemptions for the GrainFi system

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-WAREHOUSE-NOT-FOUND (err u101))
(define-constant ERR-RECEIPT-NOT-FOUND (err u102))
(define-constant ERR-INSUFFICIENT-CAPACITY (err u103))
(define-constant ERR-INVALID-GRAIN-TYPE (err u104))
(define-constant ERR-INVALID-GRADE (err u105))
(define-constant ERR-INSUFFICIENT-BALANCE (err u106))
(define-constant ERR-WAREHOUSE-EXISTS (err u107))
(define-constant ERR-INVALID-QUANTITY (err u108))
(define-constant ERR-RECEIPT-ALREADY-REDEEMED (err u109))
(define-constant ERR-NOT-RECEIPT-OWNER (err u110))

;; Registration fee for new warehouses (1000 STX)
(define-constant WAREHOUSE-REGISTRATION-FEE u1000000000)

;; Valid grain types with consistent length
(define-constant VALID-GRAIN-TYPES (list "wheat" "corn" "soybeans" "rice" "oats"))

;; Data Variables
(define-data-var warehouse-counter uint u0)
(define-data-var receipt-counter uint u0)

;; Warehouse data structure
(define-map warehouses
  uint ;; warehouse-id
  {
    operator: principal,
    name: (string-ascii 100),
    capacity: uint, ;; total capacity in bushels
    current-inventory: uint, ;; current stored amount
    grain-types: (list 10 (string-ascii 20)), ;; supported grain types
    active: bool,
    registration-block: uint
  }
)

;; Grain receipt data structure
(define-map grain-receipts
  uint ;; receipt-id
  {
    warehouse-id: uint,
    owner: principal,
    grain-type: (string-ascii 20),
    quantity: uint, ;; in bushels
    grade: uint, ;; 1=premium, 2=good, 3=fair, 4=poor
    deposit-block: uint,
    redeemed: bool,
    redeemed-quantity: uint
  }
)

;; Track receipts by owner for easy lookup
(define-map owner-receipts
  principal
  (list 100 uint) ;; list of receipt-ids
)

;; Track receipts by warehouse for inventory management
(define-map warehouse-receipts
  uint ;; warehouse-id
  (list 1000 uint) ;; list of receipt-ids
)

;; Grain inventory per warehouse and grain type
(define-map warehouse-inventory
  { warehouse-id: uint, grain-type: (string-ascii 20) }
  uint ;; quantity stored
)

;; Private Functions

;; Check if grain type is valid
(define-private (is-valid-grain-type (grain-type (string-ascii 20)))
  (or 
    (is-eq grain-type "wheat")
    (is-eq grain-type "corn")
    (is-eq grain-type "soybeans")
    (is-eq grain-type "rice")
    (is-eq grain-type "oats")
  )
)

;; Check if grade is valid (1-4)
(define-private (is-valid-grade (grade uint))
  (and (>= grade u1) (<= grade u4))
)

;; Add receipt to owner's list
(define-private (add-receipt-to-owner (owner principal) (receipt-id uint))
  (let ((current-receipts (default-to (list) (map-get? owner-receipts owner))))
    (map-set owner-receipts owner (unwrap! (as-max-len? (append current-receipts receipt-id) u100) (err u999)))
    (ok true)
  )
)

;; Add receipt to warehouse's list
(define-private (add-receipt-to-warehouse (warehouse-id uint) (receipt-id uint))
  (let ((current-receipts (default-to (list) (map-get? warehouse-receipts warehouse-id))))
    (map-set warehouse-receipts warehouse-id (unwrap! (as-max-len? (append current-receipts receipt-id) u1000) (err u999)))
    (ok true)
  )
)

;; Update warehouse inventory
(define-private (update-warehouse-inventory (warehouse-id uint) (grain-type (string-ascii 20)) (quantity uint) (add bool))
  (let (
    (current-inventory (default-to u0 (map-get? warehouse-inventory { warehouse-id: warehouse-id, grain-type: grain-type })))
    (new-inventory (if add (+ current-inventory quantity) (- current-inventory quantity)))
  )
    (map-set warehouse-inventory { warehouse-id: warehouse-id, grain-type: grain-type } new-inventory)
    (ok new-inventory)
  )
)

;; Public Functions

;; Register a new warehouse
(define-public (register-warehouse (name (string-ascii 100)) (capacity uint) (grain-types (list 10 (string-ascii 20))))
  (let (
    (warehouse-id (+ (var-get warehouse-counter) u1))
  )
    ;; Check minimum capacity
    (asserts! (> capacity u0) ERR-INVALID-QUANTITY)
    
    ;; Verify all grain types are valid
    (asserts! (is-eq (len grain-types) (len (filter is-valid-grain-type grain-types))) ERR-INVALID-GRAIN-TYPE)
    
    ;; Collect registration fee
    (try! (stx-transfer? WAREHOUSE-REGISTRATION-FEE tx-sender CONTRACT-OWNER))
    
    ;; Create warehouse entry
    (map-set warehouses warehouse-id {
      operator: tx-sender,
      name: name,
      capacity: capacity,
      current-inventory: u0,
      grain-types: grain-types,
      active: true,
      registration-block: stacks-block-height
    })
    
    ;; Initialize empty receipt list for warehouse
    (map-set warehouse-receipts warehouse-id (list))
    
    ;; Update counter
    (var-set warehouse-counter warehouse-id)
    
    (ok warehouse-id)
  )
)

;; Deposit grain into warehouse and issue receipt
(define-public (deposit-grain (warehouse-id uint) (grain-type (string-ascii 20)) (quantity uint) (grade uint))
  (let (
    (warehouse (unwrap! (map-get? warehouses warehouse-id) ERR-WAREHOUSE-NOT-FOUND))
    (receipt-id (+ (var-get receipt-counter) u1))
    (current-total-inventory (get current-inventory warehouse))
    (new-total-inventory (+ current-total-inventory quantity))
  )
    ;; Validate inputs
    (asserts! (> quantity u0) ERR-INVALID-QUANTITY)
    (asserts! (is-valid-grain-type grain-type) ERR-INVALID-GRAIN-TYPE)
    (asserts! (is-valid-grade grade) ERR-INVALID-GRADE)
    
    ;; Check warehouse is active
    (asserts! (get active warehouse) ERR-WAREHOUSE-NOT-FOUND)
    
    ;; Check capacity
    (asserts! (<= new-total-inventory (get capacity warehouse)) ERR-INSUFFICIENT-CAPACITY)
    
    ;; Check grain type is supported
    (asserts! (is-some (index-of (get grain-types warehouse) grain-type)) ERR-INVALID-GRAIN-TYPE)
    
    ;; Only warehouse operator can deposit grain
    (asserts! (is-eq tx-sender (get operator warehouse)) ERR-UNAUTHORIZED)
    
    ;; Update warehouse inventory
    (map-set warehouses warehouse-id (merge warehouse { current-inventory: new-total-inventory }))
    
    ;; Update grain-specific inventory
    (unwrap-panic (update-warehouse-inventory warehouse-id grain-type quantity true))
    
    ;; Create grain receipt
    (map-set grain-receipts receipt-id {
      warehouse-id: warehouse-id,
      owner: tx-sender,
      grain-type: grain-type,
      quantity: quantity,
      grade: grade,
      deposit-block: stacks-block-height,
      redeemed: false,
      redeemed-quantity: u0
    })
    
    ;; Add to owner and warehouse receipt lists
    (try! (add-receipt-to-owner tx-sender receipt-id))
    (try! (add-receipt-to-warehouse warehouse-id receipt-id))
    
    ;; Update receipt counter
    (var-set receipt-counter receipt-id)
    
    (ok receipt-id)
  )
)

;; Transfer receipt ownership
(define-public (transfer-receipt (receipt-id uint) (new-owner principal))
  (let (
    (receipt (unwrap! (map-get? grain-receipts receipt-id) ERR-RECEIPT-NOT-FOUND))
  )
    ;; Only current owner can transfer
    (asserts! (is-eq tx-sender (get owner receipt)) ERR-NOT-RECEIPT-OWNER)
    
    ;; Cannot transfer redeemed receipts
    (asserts! (not (get redeemed receipt)) ERR-RECEIPT-ALREADY-REDEEMED)
    
    ;; Update receipt owner
    (map-set grain-receipts receipt-id (merge receipt { owner: new-owner }))
    
    ;; Add to new owner's list
    (try! (add-receipt-to-owner new-owner receipt-id))
    
    (ok true)
  )
)

;; Redeem grain from warehouse
(define-public (redeem-grain (receipt-id uint) (quantity uint))
  (let (
    (receipt (unwrap! (map-get? grain-receipts receipt-id) ERR-RECEIPT-NOT-FOUND))
    (warehouse (unwrap! (map-get? warehouses (get warehouse-id receipt)) ERR-WAREHOUSE-NOT-FOUND))
    (available-quantity (- (get quantity receipt) (get redeemed-quantity receipt)))
    (new-redeemed-quantity (+ (get redeemed-quantity receipt) quantity))
  )
    ;; Validate inputs
    (asserts! (> quantity u0) ERR-INVALID-QUANTITY)
    
    ;; Only receipt owner can redeem
    (asserts! (is-eq tx-sender (get owner receipt)) ERR-NOT-RECEIPT-OWNER)
    
    ;; Check sufficient quantity available
    (asserts! (<= quantity available-quantity) ERR-INSUFFICIENT-BALANCE)
    
    ;; Check warehouse is active
    (asserts! (get active warehouse) ERR-WAREHOUSE-NOT-FOUND)
    
    ;; Update warehouse inventory
    (map-set warehouses (get warehouse-id receipt) 
      (merge warehouse { current-inventory: (- (get current-inventory warehouse) quantity) }))
    
    ;; Update grain-specific inventory
    (unwrap-panic (update-warehouse-inventory (get warehouse-id receipt) (get grain-type receipt) quantity false))
    
    ;; Update receipt
    (map-set grain-receipts receipt-id (merge receipt { 
      redeemed-quantity: new-redeemed-quantity,
      redeemed: (is-eq new-redeemed-quantity (get quantity receipt))
    }))
    
    (ok true)
  )
)

;; Read-only functions

;; Get warehouse details
(define-read-only (get-warehouse (warehouse-id uint))
  (map-get? warehouses warehouse-id)
)

;; Get receipt details
(define-read-only (get-receipt (receipt-id uint))
  (map-get? grain-receipts receipt-id)
)

;; Get receipts owned by a principal
(define-read-only (get-owner-receipts (owner principal))
  (default-to (list) (map-get? owner-receipts owner))
)

;; Get all receipts for a warehouse
(define-read-only (get-warehouse-receipts (warehouse-id uint))
  (default-to (list) (map-get? warehouse-receipts warehouse-id))
)

;; Get grain inventory for warehouse and grain type
(define-read-only (get-warehouse-grain-inventory (warehouse-id uint) (grain-type (string-ascii 20)))
  (default-to u0 (map-get? warehouse-inventory { warehouse-id: warehouse-id, grain-type: grain-type }))
)

;; Get current warehouse counter
(define-read-only (get-warehouse-counter)
  (var-get warehouse-counter)
)

;; Get current receipt counter
(define-read-only (get-receipt-counter)
  (var-get receipt-counter)
)

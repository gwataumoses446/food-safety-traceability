;; Product Registry Contract
;; Manages food product registration, metadata, and origin tracking
;; for the blockchain-based food safety traceability system

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_PRODUCT_EXISTS (err u101))
(define-constant ERR_PRODUCT_NOT_FOUND (err u102))
(define-constant ERR_INVALID_PRODUCT_ID (err u103))
(define-constant ERR_INVALID_INPUT (err u104))
(define-constant ERR_BATCH_NOT_FOUND (err u105))
(define-constant ERR_INVALID_STATUS (err u106))

;; Product Status Constants
(define-constant STATUS_REGISTERED u1)
(define-constant STATUS_IN_TRANSIT u2)
(define-constant STATUS_DELIVERED u3)
(define-constant STATUS_RECALLED u4)
(define-constant STATUS_EXPIRED u5)

;; Data Variables
(define-data-var next-product-id uint u1)
(define-data-var next-batch-id uint u1)
(define-data-var total-products uint u0)
(define-data-var total-batches uint u0)

;; Product Data Structure
(define-map products 
  { product-id: uint }
  {
    name: (string-ascii 100),
    category: (string-ascii 50),
    origin-farm: (string-ascii 100),
    producer: principal,
    production-date: uint,
    expiry-date: uint,
    batch-id: uint,
    status: uint,
    certification: (string-ascii 100),
    created-at: uint,
    updated-at: uint
  }
)

;; Batch Information
(define-map batches
  { batch-id: uint }
  {
    batch-number: (string-ascii 50),
    total-products: uint,
    production-facility: (string-ascii 100),
    quality-grade: (string-ascii 20),
    testing-results: (string-ascii 200),
    created-by: principal,
    created-at: uint
  }
)

;; Producer Authorization
(define-map authorized-producers principal bool)

;; Product Metadata Extensions
(define-map product-metadata
  { product-id: uint }
  {
    description: (string-ascii 200),
    ingredients: (string-ascii 300),
    allergen-info: (string-ascii 100),
    nutritional-info: (string-ascii 200),
    storage-conditions: (string-ascii 100),
    handling-instructions: (string-ascii 150)
  }
)

;; Quality Test Records
(define-map quality-tests
  { product-id: uint, test-id: uint }
  {
    test-type: (string-ascii 50),
    test-result: (string-ascii 100),
    test-date: uint,
    tested-by: principal,
    certification-body: (string-ascii 100),
    passed: bool
  }
)

(define-data-var next-test-id uint u1)

;; Private Functions

;; Check if caller is contract owner
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

;; Check if caller is authorized producer
(define-private (is-authorized-producer (producer principal))
  (default-to false (map-get? authorized-producers producer))
)

;; Validate product status
(define-private (is-valid-status (status uint))
  (and (>= status STATUS_REGISTERED)
       (<= status STATUS_EXPIRED))
)

;; Validate product ID
(define-private (product-exists (product-id uint))
  (is-some (map-get? products { product-id: product-id }))
)

;; Validate batch ID
(define-private (batch-exists (batch-id uint))
  (is-some (map-get? batches { batch-id: batch-id }))
)

;; Get current block height as timestamp
(define-private (get-current-timestamp)
  stacks-block-height
)

;; Public Functions

;; Initialize contract (can only be called once by owner)
(define-public (initialize)
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (map-set authorized-producers CONTRACT_OWNER true)
    (ok true)
  )
)

;; Add authorized producer (only contract owner)
(define-public (add-authorized-producer (producer principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (map-set authorized-producers producer true)
    (ok true)
  )
)

;; Remove authorized producer (only contract owner)
(define-public (remove-authorized-producer (producer principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (map-delete authorized-producers producer)
    (ok true)
  )
)

;; Create a new batch
(define-public (create-batch 
    (batch-number (string-ascii 50))
    (production-facility (string-ascii 100))
    (quality-grade (string-ascii 20))
    (testing-results (string-ascii 200))
  )
  (let 
    (
      (batch-id (var-get next-batch-id))
      (current-time (get-current-timestamp))
    )
    (begin
      (asserts! (is-authorized-producer tx-sender) ERR_UNAUTHORIZED)
      (asserts! (> (len batch-number) u0) ERR_INVALID_INPUT)
      (asserts! (> (len production-facility) u0) ERR_INVALID_INPUT)
      
      (map-set batches
        { batch-id: batch-id }
        {
          batch-number: batch-number,
          total-products: u0,
          production-facility: production-facility,
          quality-grade: quality-grade,
          testing-results: testing-results,
          created-by: tx-sender,
          created-at: current-time
        }
      )
      
      (var-set next-batch-id (+ batch-id u1))
      (var-set total-batches (+ (var-get total-batches) u1))
      (ok batch-id)
    )
  )
)

;; Register a new product
(define-public (register-product
    (name (string-ascii 100))
    (category (string-ascii 50))
    (origin-farm (string-ascii 100))
    (production-date uint)
    (expiry-date uint)
    (batch-id uint)
    (certification (string-ascii 100))
  )
  (let
    (
      (product-id (var-get next-product-id))
      (current-time (get-current-timestamp))
    )
    (begin
      (asserts! (is-authorized-producer tx-sender) ERR_UNAUTHORIZED)
      (asserts! (> (len name) u0) ERR_INVALID_INPUT)
      (asserts! (> (len category) u0) ERR_INVALID_INPUT)
      (asserts! (> (len origin-farm) u0) ERR_INVALID_INPUT)
      (asserts! (< production-date expiry-date) ERR_INVALID_INPUT)
      (asserts! (batch-exists batch-id) ERR_BATCH_NOT_FOUND)
      
      (map-set products
        { product-id: product-id }
        {
          name: name,
          category: category,
          origin-farm: origin-farm,
          producer: tx-sender,
          production-date: production-date,
          expiry-date: expiry-date,
          batch-id: batch-id,
          status: STATUS_REGISTERED,
          certification: certification,
          created-at: current-time,
          updated-at: current-time
        }
      )
      
      ;; Update batch product count
      (match (map-get? batches { batch-id: batch-id })
        batch-data (map-set batches
                      { batch-id: batch-id }
                      (merge batch-data { total-products: (+ (get total-products batch-data) u1) })
                    )
        false
      )
      
      (var-set next-product-id (+ product-id u1))
      (var-set total-products (+ (var-get total-products) u1))
      (ok product-id)
    )
  )
)

;; Add product metadata
(define-public (add-product-metadata
    (product-id uint)
    (description (string-ascii 200))
    (ingredients (string-ascii 300))
    (allergen-info (string-ascii 100))
    (nutritional-info (string-ascii 200))
    (storage-conditions (string-ascii 100))
    (handling-instructions (string-ascii 150))
  )
  (begin
    (asserts! (product-exists product-id) ERR_PRODUCT_NOT_FOUND)
    (asserts! 
      (match (map-get? products { product-id: product-id })
        product-data (is-eq (get producer product-data) tx-sender)
        false
      )
      ERR_UNAUTHORIZED
    )
    
    (map-set product-metadata
      { product-id: product-id }
      {
        description: description,
        ingredients: ingredients,
        allergen-info: allergen-info,
        nutritional-info: nutritional-info,
        storage-conditions: storage-conditions,
        handling-instructions: handling-instructions
      }
    )
    (ok true)
  )
)

;; Update product status
(define-public (update-product-status (product-id uint) (new-status uint))
  (begin
    (asserts! (product-exists product-id) ERR_PRODUCT_NOT_FOUND)
    (asserts! (is-valid-status new-status) ERR_INVALID_STATUS)
    (asserts! (is-authorized-producer tx-sender) ERR_UNAUTHORIZED)
    
    (match (map-get? products { product-id: product-id })
      product-data (begin
                     (map-set products
                       { product-id: product-id }
                       (merge product-data 
                         { 
                           status: new-status,
                           updated-at: (get-current-timestamp)
                         }
                       )
                     )
                     (ok true)
                   )
      ERR_PRODUCT_NOT_FOUND
    )
  )
)

;; Add quality test record
(define-public (add-quality-test
    (product-id uint)
    (test-type (string-ascii 50))
    (test-result (string-ascii 100))
    (certification-body (string-ascii 100))
    (passed bool)
  )
  (let
    (
      (test-id (var-get next-test-id))
      (current-time (get-current-timestamp))
    )
    (begin
      (asserts! (product-exists product-id) ERR_PRODUCT_NOT_FOUND)
      (asserts! (is-authorized-producer tx-sender) ERR_UNAUTHORIZED)
      (asserts! (> (len test-type) u0) ERR_INVALID_INPUT)
      
      (map-set quality-tests
        { product-id: product-id, test-id: test-id }
        {
          test-type: test-type,
          test-result: test-result,
          test-date: current-time,
          tested-by: tx-sender,
          certification-body: certification-body,
          passed: passed
        }
      )
      
      (var-set next-test-id (+ test-id u1))
      (ok test-id)
    )
  )
)

;; Read-Only Functions

;; Get product information
(define-read-only (get-product (product-id uint))
  (map-get? products { product-id: product-id })
)

;; Get batch information
(define-read-only (get-batch (batch-id uint))
  (map-get? batches { batch-id: batch-id })
)

;; Get product metadata
(define-read-only (get-product-metadata (product-id uint))
  (map-get? product-metadata { product-id: product-id })
)

;; Get quality test record
(define-read-only (get-quality-test (product-id uint) (test-id uint))
  (map-get? quality-tests { product-id: product-id, test-id: test-id })
)

;; Check if producer is authorized
(define-read-only (is-producer-authorized (producer principal))
  (default-to false (map-get? authorized-producers producer))
)

;; Get total products registered
(define-read-only (get-total-products)
  (var-get total-products)
)

;; Get total batches created
(define-read-only (get-total-batches)
  (var-get total-batches)
)

;; Get next available product ID
(define-read-only (get-next-product-id)
  (var-get next-product-id)
)

;; Get next available batch ID
(define-read-only (get-next-batch-id)
  (var-get next-batch-id)
)

;; Get product status name
(define-read-only (get-status-name (status uint))
  (if (is-eq status STATUS_REGISTERED)
      "REGISTERED"
      (if (is-eq status STATUS_IN_TRANSIT)
          "IN_TRANSIT"
          (if (is-eq status STATUS_DELIVERED)
              "DELIVERED"
              (if (is-eq status STATUS_RECALLED)
                  "RECALLED"
                  (if (is-eq status STATUS_EXPIRED)
                      "EXPIRED"
                      "UNKNOWN"
                  )
              )
          )
      )
  )
)

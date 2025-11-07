(define-constant ERR_INVALID_INPUT (err u400))
(define-constant ERR_NOT_FOUND (err u401))
(define-constant ERR_UNAUTHORIZED (err u402))

(define-data-var contract-owner (optional principal) none)
(define-data-var next-doc-id uint u1)
(define-data-var total-docs uint u0)

(define-map documents
  { doc-id: uint }
  {
    product-id: uint,
    publisher: principal,
    doc-type: (string-ascii 50),
    content-hash: (buff 32),
    uri: (string-ascii 200),
    created-at: uint,
    revoked: bool,
    revoked-at: (optional uint),
  }
)

(define-private (is-contract-owner)
  (match (var-get contract-owner)
    owner (is-eq tx-sender owner)
    false
  )
)

(define-private (now)
  stacks-block-height
)

(define-private (doc-exists (doc-id uint))
  (is-some (map-get? documents { doc-id: doc-id }))
)

(define-public (set-owner)
  (begin
    (asserts! (is-none (var-get contract-owner)) ERR_UNAUTHORIZED)
    (var-set contract-owner (some tx-sender))
    (ok true)
  )
)

(define-public (publish-document
    (product-id uint)
    (doc-type (string-ascii 50))
    (content-hash (buff 32))
    (uri (string-ascii 200))
  )
  (let (
      (doc-id (var-get next-doc-id))
      (timestamp (now))
    )
    (begin
      (asserts! (> (len doc-type) u0) ERR_INVALID_INPUT)
      (asserts! (> (len uri) u0) ERR_INVALID_INPUT)

      (map-set documents { doc-id: doc-id } {
        product-id: product-id,
        publisher: tx-sender,
        doc-type: doc-type,
        content-hash: content-hash,
        uri: uri,
        created-at: timestamp,
        revoked: false,
        revoked-at: none,
      })

      (var-set next-doc-id (+ doc-id u1))
      (var-set total-docs (+ (var-get total-docs) u1))
      (ok doc-id)
    )
  )
)

(define-public (revoke-document (doc-id uint))
  (begin
    (asserts! (doc-exists doc-id) ERR_NOT_FOUND)

    (match (map-get? documents { doc-id: doc-id })
      doc-data (begin
        (asserts!
          (or
            (is-eq (get publisher doc-data) tx-sender)
            (is-contract-owner)
          )
          ERR_UNAUTHORIZED
        )
        (map-set documents { doc-id: doc-id }
          (merge doc-data {
            revoked: true,
            revoked-at: (some (now)),
          })
        )
        (ok true)
      )
      ERR_NOT_FOUND
    )
  )
)

(define-read-only (get-document (doc-id uint))
  (map-get? documents { doc-id: doc-id })
)

(define-read-only (get-total-docs)
  (var-get total-docs)
)

(define-read-only (get-next-doc-id)
  (var-get next-doc-id)
)

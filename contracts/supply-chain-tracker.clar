;; Supply Chain Tracker Contract
;; Manages product movement tracking, handler verification, and supply chain events
;; for the blockchain-based food safety traceability system

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_PRODUCT_NOT_FOUND (err u201))
(define-constant ERR_HANDLER_NOT_AUTHORIZED (err u202))
(define-constant ERR_INVALID_INPUT (err u203))
(define-constant ERR_MOVEMENT_NOT_FOUND (err u204))
(define-constant ERR_INVALID_TEMPERATURE (err u205))
(define-constant ERR_LOCATION_NOT_FOUND (err u206))
(define-constant ERR_INVALID_STATUS (err u207))

;; Movement Status Constants
(define-constant STATUS_PICKED_UP u1)
(define-constant STATUS_IN_TRANSIT u2)
(define-constant STATUS_ARRIVED u3)
(define-constant STATUS_DELIVERED u4)
(define-constant STATUS_DELAYED u5)
(define-constant STATUS_DAMAGED u6)
(define-constant STATUS_LOST u7)

;; Temperature Range Constants
(define-constant MIN_TEMP_FROZEN -18)
(define-constant MAX_TEMP_FROZEN -10)
(define-constant MIN_TEMP_CHILLED 0)
(define-constant MAX_TEMP_CHILLED 5)
(define-constant MIN_TEMP_AMBIENT 15)
(define-constant MAX_TEMP_AMBIENT 25)

;; Data Variables
(define-data-var next-movement-id uint u1)
(define-data-var next-location-id uint u1)
(define-data-var total-movements uint u0)
(define-data-var total-handlers uint u0)

;; Supply Chain Movement Records
(define-map supply-chain-movements
  { movement-id: uint }
  {
    product-id: uint,
    handler: principal,
    from-location: uint,
    to-location: uint,
    movement-type: (string-ascii 50),
    status: uint,
    timestamp: uint,
    temperature: int,
    humidity: uint,
    vehicle-id: (string-ascii 50),
    estimated-arrival: uint,
    actual-arrival: (optional uint),
    notes: (string-ascii 200),
    signature: (string-ascii 100)
  }
)

;; Location Registry
(define-map locations
  { location-id: uint }
  {
    name: (string-ascii 100),
    address: (string-ascii 200),
    location-type: (string-ascii 50),
    coordinates: (string-ascii 50),
    manager: principal,
    contact-info: (string-ascii 100),
    certification: (string-ascii 100),
    created-at: uint
  }
)

;; Authorized Handlers
(define-map authorized-handlers
  { handler: principal }
  {
    company-name: (string-ascii 100),
    handler-type: (string-ascii 50),
    certification: (string-ascii 100),
    contact-info: (string-ascii 100),
    authorized-by: principal,
    authorized-at: uint,
    active: bool
  }
)

;; Product Current Status
(define-map product-current-status
  { product-id: uint }
  {
    current-location: uint,
    current-handler: principal,
    last-movement: uint,
    status: uint,
    last-updated: uint,
    next-destination: (optional uint)
  }
)

;; Temperature Monitoring
(define-map temperature-logs
  { product-id: uint, log-id: uint }
  {
    temperature: int,
    humidity: uint,
    recorded-at: uint,
    recorded-by: principal,
    location: uint,
    sensor-id: (string-ascii 50),
    alert-triggered: bool
  }
)

(define-data-var next-log-id uint u1)

;; Quality Incidents
(define-map quality-incidents
  { incident-id: uint }
  {
    product-id: uint,
    movement-id: uint,
    incident-type: (string-ascii 50),
    description: (string-ascii 300),
    severity: uint,
    reported-by: principal,
    reported-at: uint,
    resolved: bool,
    resolution-notes: (optional (string-ascii 200))
  }
)

(define-data-var next-incident-id uint u1)

;; Private Functions

;; Check if caller is contract owner
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

;; Check if handler is authorized
(define-private (is-authorized-handler (handler principal))
  (match (map-get? authorized-handlers { handler: handler })
    handler-info (get active handler-info)
    false
  )
)

;; Validate movement status
(define-private (is-valid-movement-status (status uint))
  (and (>= status STATUS_PICKED_UP)
       (<= status STATUS_LOST))
)

;; Check if location exists
(define-private (location-exists (location-id uint))
  (is-some (map-get? locations { location-id: location-id }))
)

;; Check if movement exists
(define-private (movement-exists (movement-id uint))
  (is-some (map-get? supply-chain-movements { movement-id: movement-id }))
)

;; Validate temperature range
(define-private (is-valid-temperature (temp int) (product-category (string-ascii 50)))
  (if (is-eq product-category "frozen")
      (and (>= temp MIN_TEMP_FROZEN) (<= temp MAX_TEMP_FROZEN))
      (if (is-eq product-category "chilled")
          (and (>= temp MIN_TEMP_CHILLED) (<= temp MAX_TEMP_CHILLED))
          (and (>= temp MIN_TEMP_AMBIENT) (<= temp MAX_TEMP_AMBIENT))
      )
  )
)

;; Get current timestamp
(define-private (get-current-timestamp)
  stacks-block-height
)

;; Public Functions

;; Initialize contract
(define-public (initialize)
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (ok true)
  )
)

;; Register a new location
(define-public (register-location
    (name (string-ascii 100))
    (address (string-ascii 200))
    (location-type (string-ascii 50))
    (coordinates (string-ascii 50))
    (contact-info (string-ascii 100))
    (certification (string-ascii 100))
  )
  (let
    (
      (location-id (var-get next-location-id))
      (current-time (get-current-timestamp))
    )
    (begin
      (asserts! (> (len name) u0) ERR_INVALID_INPUT)
      (asserts! (> (len address) u0) ERR_INVALID_INPUT)
      (asserts! (> (len location-type) u0) ERR_INVALID_INPUT)
      
      (map-set locations
        { location-id: location-id }
        {
          name: name,
          address: address,
          location-type: location-type,
          coordinates: coordinates,
          manager: tx-sender,
          contact-info: contact-info,
          certification: certification,
          created-at: current-time
        }
      )
      
      (var-set next-location-id (+ location-id u1))
      (ok location-id)
    )
  )
)

;; Authorize a handler
(define-public (authorize-handler
    (handler principal)
    (company-name (string-ascii 100))
    (handler-type (string-ascii 50))
    (certification (string-ascii 100))
    (contact-info (string-ascii 100))
  )
  (let
    (
      (current-time (get-current-timestamp))
    )
    (begin
      (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
      (asserts! (> (len company-name) u0) ERR_INVALID_INPUT)
      (asserts! (> (len handler-type) u0) ERR_INVALID_INPUT)
      
      (map-set authorized-handlers
        { handler: handler }
        {
          company-name: company-name,
          handler-type: handler-type,
          certification: certification,
          contact-info: contact-info,
          authorized-by: tx-sender,
          authorized-at: current-time,
          active: true
        }
      )
      
      (var-set total-handlers (+ (var-get total-handlers) u1))
      (ok true)
    )
  )
)

;; Deactivate a handler
(define-public (deactivate-handler (handler principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (match (map-get? authorized-handlers { handler: handler })
      handler-info (begin
                     (map-set authorized-handlers
                       { handler: handler }
                       (merge handler-info { active: false })
                     )
                     (ok true)
                   )
      ERR_HANDLER_NOT_AUTHORIZED
    )
  )
)

;; Record a supply chain movement
(define-public (record-movement
    (product-id uint)
    (from-location uint)
    (to-location uint)
    (movement-type (string-ascii 50))
    (temperature int)
    (humidity uint)
    (vehicle-id (string-ascii 50))
    (estimated-arrival uint)
    (notes (string-ascii 200))
  )
  (let
    (
      (movement-id (var-get next-movement-id))
      (current-time (get-current-timestamp))
    )
    (begin
      (asserts! (is-authorized-handler tx-sender) ERR_HANDLER_NOT_AUTHORIZED)
      (asserts! (location-exists from-location) ERR_LOCATION_NOT_FOUND)
      (asserts! (location-exists to-location) ERR_LOCATION_NOT_FOUND)
      (asserts! (> (len movement-type) u0) ERR_INVALID_INPUT)
      (asserts! (< current-time estimated-arrival) ERR_INVALID_INPUT)
      
      (map-set supply-chain-movements
        { movement-id: movement-id }
        {
          product-id: product-id,
          handler: tx-sender,
          from-location: from-location,
          to-location: to-location,
          movement-type: movement-type,
          status: STATUS_PICKED_UP,
          timestamp: current-time,
          temperature: temperature,
          humidity: humidity,
          vehicle-id: vehicle-id,
          estimated-arrival: estimated-arrival,
          actual-arrival: none,
          notes: notes,
          signature: ""
        }
      )
      
      ;; Update product current status
      (map-set product-current-status
        { product-id: product-id }
        {
          current-location: from-location,
          current-handler: tx-sender,
          last-movement: movement-id,
          status: STATUS_PICKED_UP,
          last-updated: current-time,
          next-destination: (some to-location)
        }
      )
      
      (var-set next-movement-id (+ movement-id u1))
      (var-set total-movements (+ (var-get total-movements) u1))
      (ok movement-id)
    )
  )
)

;; Update movement status
(define-public (update-movement-status
    (movement-id uint)
    (new-status uint)
    (signature (string-ascii 100))
  )
  (let
    (
      (current-time (get-current-timestamp))
    )
    (begin
      (asserts! (movement-exists movement-id) ERR_MOVEMENT_NOT_FOUND)
      (asserts! (is-valid-movement-status new-status) ERR_INVALID_STATUS)
      
      (match (map-get? supply-chain-movements { movement-id: movement-id })
        movement-data (begin
                        (asserts! (is-eq (get handler movement-data) tx-sender) ERR_UNAUTHORIZED)
                        
                        (map-set supply-chain-movements
                          { movement-id: movement-id }
                          (merge movement-data 
                            { 
                              status: new-status,
                              signature: signature,
                              actual-arrival: (if (is-eq new-status STATUS_DELIVERED)
                                                  (some current-time)
                                                  (get actual-arrival movement-data)
                                              )
                            }
                          )
                        )
                        
                        ;; Update product status if delivered
                        (if (is-eq new-status STATUS_DELIVERED)
                            (map-set product-current-status
                              { product-id: (get product-id movement-data) }
                              {
                                current-location: (get to-location movement-data),
                                current-handler: tx-sender,
                                last-movement: movement-id,
                                status: new-status,
                                last-updated: current-time,
                                next-destination: none
                              }
                            )
                            true
                        )
                        
                        (ok true)
                      )
        ERR_MOVEMENT_NOT_FOUND
      )
    )
  )
)

;; Log temperature reading
(define-public (log-temperature
    (product-id uint)
    (temperature int)
    (humidity uint)
    (location uint)
    (sensor-id (string-ascii 50))
  )
  (let
    (
      (log-id (var-get next-log-id))
      (current-time (get-current-timestamp))
      (alert-needed (not (is-valid-temperature temperature "ambient")))
    )
    (begin
      (asserts! (is-authorized-handler tx-sender) ERR_HANDLER_NOT_AUTHORIZED)
      (asserts! (location-exists location) ERR_LOCATION_NOT_FOUND)
      
      (map-set temperature-logs
        { product-id: product-id, log-id: log-id }
        {
          temperature: temperature,
          humidity: humidity,
          recorded-at: current-time,
          recorded-by: tx-sender,
          location: location,
          sensor-id: sensor-id,
          alert-triggered: alert-needed
        }
      )
      
      (var-set next-log-id (+ log-id u1))
      (ok log-id)
    )
  )
)

;; Report a quality incident
(define-public (report-incident
    (product-id uint)
    (movement-id uint)
    (incident-type (string-ascii 50))
    (description (string-ascii 300))
    (severity uint)
  )
  (let
    (
      (incident-id (var-get next-incident-id))
      (current-time (get-current-timestamp))
    )
    (begin
      (asserts! (is-authorized-handler tx-sender) ERR_HANDLER_NOT_AUTHORIZED)
      (asserts! (> (len incident-type) u0) ERR_INVALID_INPUT)
      (asserts! (> (len description) u0) ERR_INVALID_INPUT)
      (asserts! (and (>= severity u1) (<= severity u5)) ERR_INVALID_INPUT)
      
      (map-set quality-incidents
        { incident-id: incident-id }
        {
          product-id: product-id,
          movement-id: movement-id,
          incident-type: incident-type,
          description: description,
          severity: severity,
          reported-by: tx-sender,
          reported-at: current-time,
          resolved: false,
          resolution-notes: none
        }
      )
      
      (var-set next-incident-id (+ incident-id u1))
      (ok incident-id)
    )
  )
)

;; Resolve an incident
(define-public (resolve-incident
    (incident-id uint)
    (resolution-notes (string-ascii 200))
  )
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    
    (match (map-get? quality-incidents { incident-id: incident-id })
      incident-data (begin
                      (map-set quality-incidents
                        { incident-id: incident-id }
                        (merge incident-data 
                          { 
                            resolved: true,
                            resolution-notes: (some resolution-notes)
                          }
                        )
                      )
                      (ok true)
                    )
      ERR_INVALID_INPUT
    )
  )
)

;; Read-Only Functions

;; Get movement information
(define-read-only (get-movement (movement-id uint))
  (map-get? supply-chain-movements { movement-id: movement-id })
)

;; Get location information
(define-read-only (get-location (location-id uint))
  (map-get? locations { location-id: location-id })
)

;; Get handler information
(define-read-only (get-handler (handler principal))
  (map-get? authorized-handlers { handler: handler })
)

;; Get product current status
(define-read-only (get-product-status (product-id uint))
  (map-get? product-current-status { product-id: product-id })
)

;; Get temperature log
(define-read-only (get-temperature-log (product-id uint) (log-id uint))
  (map-get? temperature-logs { product-id: product-id, log-id: log-id })
)

;; Get quality incident
(define-read-only (get-quality-incident (incident-id uint))
  (map-get? quality-incidents { incident-id: incident-id })
)

;; Check if handler is authorized
(define-read-only (is-handler-authorized (handler principal))
  (is-authorized-handler handler)
)

;; Get total movements
(define-read-only (get-total-movements)
  (var-get total-movements)
)

;; Get total handlers
(define-read-only (get-total-handlers)
  (var-get total-handlers)
)

;; Get next movement ID
(define-read-only (get-next-movement-id)
  (var-get next-movement-id)
)

;; Get next location ID
(define-read-only (get-next-location-id)
  (var-get next-location-id)
)

;; Get movement status name
(define-read-only (get-movement-status-name (status uint))
  (if (is-eq status STATUS_PICKED_UP)
      "PICKED_UP"
      (if (is-eq status STATUS_IN_TRANSIT)
          "IN_TRANSIT"
          (if (is-eq status STATUS_ARRIVED)
              "ARRIVED"
              (if (is-eq status STATUS_DELIVERED)
                  "DELIVERED"
                  (if (is-eq status STATUS_DELAYED)
                      "DELAYED"
                      (if (is-eq status STATUS_DAMAGED)
                          "DAMAGED"
                          (if (is-eq status STATUS_LOST)
                              "LOST"
                              "UNKNOWN"
                          )
                      )
                  )
              )
          )
      )
  )
)

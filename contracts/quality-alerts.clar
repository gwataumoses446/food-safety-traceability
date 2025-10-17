;; Quality Alerts Contract
;; Independent smart contract for automated food safety monitoring and alert management
;; Provides comprehensive alerting system for temperature violations, expiry warnings, and quality incidents

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u300))
(define-constant ERR_ALERT_NOT_FOUND (err u301))
(define-constant ERR_INVALID_INPUT (err u302))
(define-constant ERR_THRESHOLD_NOT_FOUND (err u303))
(define-constant ERR_SUBSCRIBER_NOT_FOUND (err u304))
(define-constant ERR_INVALID_PRIORITY (err u305))
(define-constant ERR_INVALID_ALERT_TYPE (err u306))
(define-constant ERR_DUPLICATE_THRESHOLD (err u307))

;; Alert Type Constants
(define-constant ALERT_TYPE_TEMPERATURE u1)
(define-constant ALERT_TYPE_EXPIRY u2)
(define-constant ALERT_TYPE_QUALITY u3)
(define-constant ALERT_TYPE_CONTAMINATION u4)
(define-constant ALERT_TYPE_RECALL u5)
(define-constant ALERT_TYPE_COMPLIANCE u6)

;; Alert Priority Constants
(define-constant PRIORITY_LOW u1)
(define-constant PRIORITY_MEDIUM u2)
(define-constant PRIORITY_HIGH u3)
(define-constant PRIORITY_CRITICAL u4)
(define-constant PRIORITY_EMERGENCY u5)

;; Alert Status Constants
(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_ACKNOWLEDGED u2)
(define-constant STATUS_RESOLVED u3)
(define-constant STATUS_DISMISSED u4)

;; Data Variables
(define-data-var next-alert-id uint u1)
(define-data-var next-threshold-id uint u1)
(define-data-var next-subscriber-id uint u1)
(define-data-var total-alerts uint u0)
(define-data-var total-active-alerts uint u0)
(define-data-var alert-system-active bool true)

;; Alert Records
(define-map quality-alerts
  { alert-id: uint }
  {
    product-id: uint,
    alert-type: uint,
    priority: uint,
    status: uint,
    title: (string-ascii 100),
    description: (string-ascii 300),
    triggered-value: int,
    threshold-value: int,
    location-id: uint,
    triggered-by: principal,
    created-at: uint,
    acknowledged-at: (optional uint),
    acknowledged-by: (optional principal),
    resolved-at: (optional uint),
    resolved-by: (optional principal),
    auto-generated: bool,
    escalation-count: uint,
    notification-sent: bool
  }
)

;; Alert Thresholds Configuration
(define-map alert-thresholds
  { threshold-id: uint }
  {
    alert-type: uint,
    product-category: (string-ascii 50),
    min-threshold: (optional int),
    max-threshold: (optional int),
    time-threshold: (optional uint),
    priority-level: uint,
    auto-escalate: bool,
    escalation-time: uint,
    notification-enabled: bool,
    created-by: principal,
    created-at: uint,
    active: bool
  }
)

;; Alert Subscribers (notification recipients)
(define-map alert-subscribers
  { subscriber-id: uint }
  {
    subscriber-address: principal,
    subscriber-name: (string-ascii 100),
    notification-types: (list 10 uint),
    priority-filter: uint,
    contact-method: (string-ascii 50),
    contact-details: (string-ascii 100),
    active: bool,
    subscribed-at: uint
  }
)

;; Alert History and Analytics
(define-map alert-analytics
  { date-key: uint }
  {
    total-alerts: uint,
    temperature-alerts: uint,
    expiry-alerts: uint,
    quality-alerts: uint,
    critical-alerts: uint,
    resolved-alerts: uint,
    average-resolution-time: uint
  }
)

;; Real-time Alert Dashboard
(define-map alert-dashboard
  { dashboard-key: (string-ascii 20) }
  {
    active-critical: uint,
    active-high: uint,
    active-medium: uint,
    active-low: uint,
    total-unacknowledged: uint,
    last-updated: uint
  }
)

;; Alert Escalation Queue
(define-map escalation-queue
  { alert-id: uint }
  {
    escalation-level: uint,
    next-escalation-time: uint,
    escalated-to: (list 5 principal),
    escalation-history: (string-ascii 200)
  }
)

;; Private Functions

;; Check if caller is contract owner
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

;; Validate alert type
(define-private (is-valid-alert-type (alert-type uint))
  (and (>= alert-type ALERT_TYPE_TEMPERATURE)
       (<= alert-type ALERT_TYPE_COMPLIANCE))
)

;; Validate priority level
(define-private (is-valid-priority (priority uint))
  (and (>= priority PRIORITY_LOW)
       (<= priority PRIORITY_EMERGENCY))
)

;; Check if alert exists
(define-private (alert-exists (alert-id uint))
  (is-some (map-get? quality-alerts { alert-id: alert-id }))
)

;; Check if threshold exists
(define-private (threshold-exists (threshold-id uint))
  (is-some (map-get? alert-thresholds { threshold-id: threshold-id }))
)

;; Get current timestamp
(define-private (get-current-timestamp)
  stacks-block-height
)

;; Calculate priority based on severity and type
(define-private (calculate-alert-priority (alert-type uint) (severity-value int))
  (if (is-eq alert-type ALERT_TYPE_CONTAMINATION)
      PRIORITY_EMERGENCY
      (if (is-eq alert-type ALERT_TYPE_RECALL)
          PRIORITY_CRITICAL
          (if (> severity-value 100)
              PRIORITY_HIGH
              (if (> severity-value 50)
                  PRIORITY_MEDIUM
                  PRIORITY_LOW
              )
          )
      )
  )
)

;; Update dashboard statistics
(define-private (update-dashboard-stats)
  (let
    (
      (current-time (get-current-timestamp))
    )
    (map-set alert-dashboard
      { dashboard-key: "main" }
      {
        active-critical: (var-get total-active-alerts),
        active-high: u0,
        active-medium: u0,
        active-low: u0,
        total-unacknowledged: (var-get total-active-alerts),
        last-updated: current-time
      }
    )
  )
)

;; Public Functions

;; Initialize the alerts system
(define-public (initialize)
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (map-set alert-dashboard
      { dashboard-key: "main" }
      {
        active-critical: u0,
        active-high: u0,
        active-medium: u0,
        active-low: u0,
        total-unacknowledged: u0,
        last-updated: (get-current-timestamp)
      }
    )
    (ok true)
  )
)

;; Create a new alert threshold configuration
(define-public (create-alert-threshold
    (alert-type uint)
    (product-category (string-ascii 50))
    (min-threshold (optional int))
    (max-threshold (optional int))
    (time-threshold (optional uint))
    (priority-level uint)
    (auto-escalate bool)
    (escalation-time uint)
  )
  (let
    (
      (threshold-id (var-get next-threshold-id))
      (current-time (get-current-timestamp))
    )
    (begin
      (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
      (asserts! (is-valid-alert-type alert-type) ERR_INVALID_ALERT_TYPE)
      (asserts! (is-valid-priority priority-level) ERR_INVALID_PRIORITY)
      (asserts! (> (len product-category) u0) ERR_INVALID_INPUT)
      
      (map-set alert-thresholds
        { threshold-id: threshold-id }
        {
          alert-type: alert-type,
          product-category: product-category,
          min-threshold: min-threshold,
          max-threshold: max-threshold,
          time-threshold: time-threshold,
          priority-level: priority-level,
          auto-escalate: auto-escalate,
          escalation-time: escalation-time,
          notification-enabled: true,
          created-by: tx-sender,
          created-at: current-time,
          active: true
        }
      )
      
      (var-set next-threshold-id (+ threshold-id u1))
      (ok threshold-id)
    )
  )
)

;; Subscribe to alert notifications
(define-public (subscribe-to-alerts
    (subscriber-name (string-ascii 100))
    (notification-types (list 10 uint))
    (priority-filter uint)
    (contact-method (string-ascii 50))
    (contact-details (string-ascii 100))
  )
  (let
    (
      (subscriber-id (var-get next-subscriber-id))
      (current-time (get-current-timestamp))
    )
    (begin
      (asserts! (> (len subscriber-name) u0) ERR_INVALID_INPUT)
      (asserts! (> (len contact-details) u0) ERR_INVALID_INPUT)
      (asserts! (is-valid-priority priority-filter) ERR_INVALID_PRIORITY)
      
      (map-set alert-subscribers
        { subscriber-id: subscriber-id }
        {
          subscriber-address: tx-sender,
          subscriber-name: subscriber-name,
          notification-types: notification-types,
          priority-filter: priority-filter,
          contact-method: contact-method,
          contact-details: contact-details,
          active: true,
          subscribed-at: current-time
        }
      )
      
      (var-set next-subscriber-id (+ subscriber-id u1))
      (ok subscriber-id)
    )
  )
)

;; Create a new quality alert
(define-public (create-alert
    (product-id uint)
    (alert-type uint)
    (title (string-ascii 100))
    (description (string-ascii 300))
    (triggered-value int)
    (threshold-value int)
    (location-id uint)
  )
  (let
    (
      (alert-id (var-get next-alert-id))
      (current-time (get-current-timestamp))
      (calculated-priority (calculate-alert-priority alert-type triggered-value))
    )
    (begin
      (asserts! (var-get alert-system-active) ERR_UNAUTHORIZED)
      (asserts! (is-valid-alert-type alert-type) ERR_INVALID_ALERT_TYPE)
      (asserts! (> (len title) u0) ERR_INVALID_INPUT)
      (asserts! (> (len description) u0) ERR_INVALID_INPUT)
      
      (map-set quality-alerts
        { alert-id: alert-id }
        {
          product-id: product-id,
          alert-type: alert-type,
          priority: calculated-priority,
          status: STATUS_ACTIVE,
          title: title,
          description: description,
          triggered-value: triggered-value,
          threshold-value: threshold-value,
          location-id: location-id,
          triggered-by: tx-sender,
          created-at: current-time,
          acknowledged-at: none,
          acknowledged-by: none,
          resolved-at: none,
          resolved-by: none,
          auto-generated: false,
          escalation-count: u0,
          notification-sent: false
        }
      )
      
      ;; Set up escalation if priority is critical or emergency
      (if (>= calculated-priority PRIORITY_CRITICAL)
          (map-set escalation-queue
            { alert-id: alert-id }
            {
              escalation-level: u1,
              next-escalation-time: (+ current-time u10), ;; 10 blocks for emergency escalation
              escalated-to: (list),
              escalation-history: "Created with high priority"
            }
          )
          true
      )
      
      (var-set next-alert-id (+ alert-id u1))
      (var-set total-alerts (+ (var-get total-alerts) u1))
      (var-set total-active-alerts (+ (var-get total-active-alerts) u1))
      (update-dashboard-stats)
      (ok alert-id)
    )
  )
)

;; Acknowledge an alert
(define-public (acknowledge-alert (alert-id uint))
  (let
    (
      (current-time (get-current-timestamp))
    )
    (begin
      (asserts! (alert-exists alert-id) ERR_ALERT_NOT_FOUND)
      
      (match (map-get? quality-alerts { alert-id: alert-id })
        alert-data (begin
                     (asserts! (is-eq (get status alert-data) STATUS_ACTIVE) ERR_INVALID_INPUT)
                     
                     (map-set quality-alerts
                       { alert-id: alert-id }
                       (merge alert-data 
                         { 
                           status: STATUS_ACKNOWLEDGED,
                           acknowledged-at: (some current-time),
                           acknowledged-by: (some tx-sender)
                         }
                       )
                     )
                     (ok true)
                   )
        ERR_ALERT_NOT_FOUND
      )
    )
  )
)

;; Resolve an alert
(define-public (resolve-alert (alert-id uint))
  (let
    (
      (current-time (get-current-timestamp))
    )
    (begin
      (asserts! (alert-exists alert-id) ERR_ALERT_NOT_FOUND)
      
      (match (map-get? quality-alerts { alert-id: alert-id })
        alert-data (begin
                     (asserts! (or (is-eq (get status alert-data) STATUS_ACTIVE)
                                   (is-eq (get status alert-data) STATUS_ACKNOWLEDGED)) ERR_INVALID_INPUT)
                     
                     (map-set quality-alerts
                       { alert-id: alert-id }
                       (merge alert-data 
                         { 
                           status: STATUS_RESOLVED,
                           resolved-at: (some current-time),
                           resolved-by: (some tx-sender)
                         }
                       )
                     )
                     
                     ;; Decrease active alerts count
                     (var-set total-active-alerts (- (var-get total-active-alerts) u1))
                     (update-dashboard-stats)
                     (ok true)
                   )
        ERR_ALERT_NOT_FOUND
      )
    )
  )
)

;; Auto-generate temperature alert
(define-public (auto-generate-temperature-alert
    (product-id uint)
    (current-temp int)
    (threshold-temp int)
    (location-id uint)
  )
  (let
    (
      (alert-id (var-get next-alert-id))
      (current-time (get-current-timestamp))
      (priority-level (if (> (- current-temp threshold-temp) 10) PRIORITY_CRITICAL PRIORITY_HIGH))
    )
    (begin
      (asserts! (var-get alert-system-active) ERR_UNAUTHORIZED)
      
      (map-set quality-alerts
        { alert-id: alert-id }
        {
          product-id: product-id,
          alert-type: ALERT_TYPE_TEMPERATURE,
          priority: priority-level,
          status: STATUS_ACTIVE,
          title: "Temperature Threshold Exceeded",
          description: "Product temperature exceeded safe storage limits",
          triggered-value: current-temp,
          threshold-value: threshold-temp,
          location-id: location-id,
          triggered-by: tx-sender,
          created-at: current-time,
          acknowledged-at: none,
          acknowledged-by: none,
          resolved-at: none,
          resolved-by: none,
          auto-generated: true,
          escalation-count: u0,
          notification-sent: false
        }
      )
      
      (var-set next-alert-id (+ alert-id u1))
      (var-set total-alerts (+ (var-get total-alerts) u1))
      (var-set total-active-alerts (+ (var-get total-active-alerts) u1))
      (update-dashboard-stats)
      (ok alert-id)
    )
  )
)

;; Bulk acknowledge alerts by type
(define-public (bulk-acknowledge-alerts (alert-type uint))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (asserts! (is-valid-alert-type alert-type) ERR_INVALID_ALERT_TYPE)
    ;; This would require iteration in a full implementation
    ;; For now, return success as a placeholder
    (ok true)
  )
)

;; Toggle alert system status
(define-public (toggle-alert-system (active bool))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (var-set alert-system-active active)
    (ok active)
  )
)

;; Read-Only Functions

;; Get alert information
(define-read-only (get-alert (alert-id uint))
  (map-get? quality-alerts { alert-id: alert-id })
)

;; Get alert threshold configuration
(define-read-only (get-alert-threshold (threshold-id uint))
  (map-get? alert-thresholds { threshold-id: threshold-id })
)

;; Get subscriber information
(define-read-only (get-subscriber (subscriber-id uint))
  (map-get? alert-subscribers { subscriber-id: subscriber-id })
)

;; Get dashboard statistics
(define-read-only (get-dashboard-stats)
  (map-get? alert-dashboard { dashboard-key: "main" })
)

;; Get escalation queue information
(define-read-only (get-escalation-info (alert-id uint))
  (map-get? escalation-queue { alert-id: alert-id })
)

;; Check if alert system is active
(define-read-only (is-alert-system-active)
  (var-get alert-system-active)
)

;; Get total alerts count
(define-read-only (get-total-alerts)
  (var-get total-alerts)
)

;; Get active alerts count
(define-read-only (get-active-alerts-count)
  (var-get total-active-alerts)
)

;; Get next alert ID
(define-read-only (get-next-alert-id)
  (var-get next-alert-id)
)

;; Get alert type name
(define-read-only (get-alert-type-name (alert-type uint))
  (if (is-eq alert-type ALERT_TYPE_TEMPERATURE)
      "TEMPERATURE"
      (if (is-eq alert-type ALERT_TYPE_EXPIRY)
          "EXPIRY"
          (if (is-eq alert-type ALERT_TYPE_QUALITY)
              "QUALITY"
              (if (is-eq alert-type ALERT_TYPE_CONTAMINATION)
                  "CONTAMINATION"
                  (if (is-eq alert-type ALERT_TYPE_RECALL)
                      "RECALL"
                      (if (is-eq alert-type ALERT_TYPE_COMPLIANCE)
                          "COMPLIANCE"
                          "UNKNOWN"
                      )
                  )
              )
          )
      )
  )
)

;; Get priority level name
(define-read-only (get-priority-name (priority uint))
  (if (is-eq priority PRIORITY_LOW)
      "LOW"
      (if (is-eq priority PRIORITY_MEDIUM)
          "MEDIUM"
          (if (is-eq priority PRIORITY_HIGH)
              "HIGH"
              (if (is-eq priority PRIORITY_CRITICAL)
                  "CRITICAL"
                  (if (is-eq priority PRIORITY_EMERGENCY)
                      "EMERGENCY"
                      "UNKNOWN"
                  )
              )
          )
      )
  )
)

;; Get alert status name
(define-read-only (get-status-name (status uint))
  (if (is-eq status STATUS_ACTIVE)
      "ACTIVE"
      (if (is-eq status STATUS_ACKNOWLEDGED)
          "ACKNOWLEDGED"
          (if (is-eq status STATUS_RESOLVED)
              "RESOLVED"
              (if (is-eq status STATUS_DISMISSED)
                  "DISMISSED"
                  "UNKNOWN"
              )
          )
      )
  )
)
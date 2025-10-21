;; title: device-tracker
;; version: 1.0.0
;; summary: Smart contract for tracking individual appliance energy usage patterns
;; description: Manages device registration, consumption logging, and efficiency calculations

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_DEVICE_NOT_FOUND (err u101))
(define-constant ERR_INVALID_DEVICE_DATA (err u102))
(define-constant ERR_DEVICE_ALREADY_EXISTS (err u103))
(define-constant ERR_INVALID_CONSUMPTION_DATA (err u104))
(define-constant ERR_INSUFFICIENT_HISTORY (err u105))

;; Device categories for classification
(define-constant CATEGORY_HVAC "hvac")
(define-constant CATEGORY_KITCHEN "kitchen")
(define-constant CATEGORY_LIGHTING "lighting")
(define-constant CATEGORY_ELECTRONICS "electronics")
(define-constant CATEGORY_OTHER "other")

;; data vars
;; Global record counter
(define-data-var record-counter uint u0)
(define-data-var total-devices uint u0)
(define-data-var total-energy-tracked uint u0)

;; data maps
;; Device registration and metadata
(define-map devices 
  { device-id: (string-ascii 50) }
  {
    name: (string-ascii 100),
    category: (string-ascii 20),
    rated-power: uint,
    efficiency-rating: uint,
    owner: principal,
    registration-block: uint,
    active: bool
  }
)

;; Energy consumption records
(define-map consumption-records
  { device-id: (string-ascii 50), record-id: uint }
  {
    power-consumption: uint,
    duration-minutes: uint,
    timestamp: uint,
    energy-kwh: uint,
    cost-estimate: uint
  }
)

;; Device consumption statistics
(define-map device-stats
  { device-id: (string-ascii 50) }
  {
    total-consumption-kwh: uint,
    total-records: uint,
    average-power: uint,
    peak-power: uint,
    last-updated: uint,
    monthly-consumption: uint,
    efficiency-score: uint
  }
)

;; User device counters
(define-map user-device-count
  { owner: principal }
  { count: uint }
)

;; public functions
;; Register a new energy monitoring device
(define-public (register-device 
  (device-id (string-ascii 50))
  (name (string-ascii 100))
  (category (string-ascii 20))
  (rated-power uint)
  (efficiency-rating uint)
)
  (begin
    ;; Validate inputs
    (asserts! (> (len device-id) u0) ERR_INVALID_DEVICE_DATA)
    (asserts! (> (len name) u0) ERR_INVALID_DEVICE_DATA)
    (asserts! (is-valid-category category) ERR_INVALID_DEVICE_DATA)
    (asserts! (and (> rated-power u0) (<= rated-power u10000)) ERR_INVALID_DEVICE_DATA)
    (asserts! (and (>= efficiency-rating u0) (<= efficiency-rating u100)) ERR_INVALID_DEVICE_DATA)
    
    ;; Check device doesn't already exist
    (asserts! (is-none (map-get? devices { device-id: device-id })) ERR_DEVICE_ALREADY_EXISTS)
    
    ;; Register the device
    (map-set devices
      { device-id: device-id }
      {
        name: name,
        category: category,
        rated-power: rated-power,
        efficiency-rating: efficiency-rating,
        owner: tx-sender,
        registration-block: stacks-block-height,
        active: true
      }
    )
    
    ;; Update user device count
    (let ((current-count (default-to u0 (get count (map-get? user-device-count { owner: tx-sender })))))
      (map-set user-device-count
        { owner: tx-sender }
        { count: (+ current-count u1) }
      )
    )
    
    ;; Update global counter
    (var-set total-devices (+ (var-get total-devices) u1))
    
    (ok device-id)
  )
)

;; Record energy consumption for a device
(define-public (record-consumption
  (device-id (string-ascii 50))
  (power-consumption uint)
  (duration-minutes uint)
)
  (let (
    (device (unwrap! (map-get? devices { device-id: device-id }) ERR_DEVICE_NOT_FOUND))
    (record-id (var-get record-counter))
    (energy-kwh (calculate-energy-kwh power-consumption duration-minutes))
    (cost-estimate (calculate-cost-estimate energy-kwh))
    (current-stats (map-get? device-stats { device-id: device-id }))
  )
    ;; Validate inputs
    (asserts! (> power-consumption u0) ERR_INVALID_CONSUMPTION_DATA)
    (asserts! (> duration-minutes u0) ERR_INVALID_CONSUMPTION_DATA)
    (asserts! (<= power-consumption u15000) ERR_INVALID_CONSUMPTION_DATA) ;; Max 15kW
    (asserts! (<= duration-minutes u1440) ERR_INVALID_CONSUMPTION_DATA) ;; Max 24 hours
    
    ;; Check device ownership or allow contract owner
    (asserts! (or (is-eq tx-sender (get owner device)) (is-eq tx-sender CONTRACT_OWNER)) ERR_UNAUTHORIZED)
    
    ;; Check device is active
    (asserts! (get active device) ERR_DEVICE_NOT_FOUND)
    
    ;; Record the consumption
    (map-set consumption-records
      { device-id: device-id, record-id: record-id }
      {
        power-consumption: power-consumption,
        duration-minutes: duration-minutes,
        timestamp: stacks-block-height,
        energy-kwh: energy-kwh,
        cost-estimate: cost-estimate
      }
    )
    
    ;; Update device statistics
    (map-set device-stats
      { device-id: device-id }
      (update-device-stats device-id power-consumption energy-kwh current-stats)
    )
    
    ;; Update global energy tracking
    (var-set total-energy-tracked (+ (var-get total-energy-tracked) energy-kwh))
    (var-set record-counter (+ record-id u1))
    
    (ok record-id)
  )
)

;; Deactivate a device
(define-public (deactivate-device (device-id (string-ascii 50)))
  (let ((device (unwrap! (map-get? devices { device-id: device-id }) ERR_DEVICE_NOT_FOUND)))
    (asserts! (is-eq tx-sender (get owner device)) ERR_UNAUTHORIZED)
    (map-set devices
      { device-id: device-id }
      (merge device { active: false })
    )
    (ok true)
  )
)

;; read only functions
;; Get device information
(define-read-only (get-device (device-id (string-ascii 50)))
  (map-get? devices { device-id: device-id })
)

;; Get device statistics
(define-read-only (get-device-stats (device-id (string-ascii 50)))
  (map-get? device-stats { device-id: device-id })
)

;; Get consumption record
(define-read-only (get-consumption-record (device-id (string-ascii 50)) (record-id uint))
  (map-get? consumption-records { device-id: device-id, record-id: record-id })
)

;; Get user's device count
(define-read-only (get-user-device-count (owner principal))
  (default-to u0 (get count (map-get? user-device-count { owner: owner })))
)

;; Calculate device efficiency score
(define-read-only (calculate-device-efficiency (device-id (string-ascii 50)))
  (let (
    (device (unwrap! (map-get? devices { device-id: device-id }) ERR_DEVICE_NOT_FOUND))
    (stats (unwrap! (map-get? device-stats { device-id: device-id }) ERR_INSUFFICIENT_HISTORY))
  )
    (ok (calculate-efficiency-score (get rated-power device) (get average-power stats)))
  )
)

;; Get global statistics
(define-read-only (get-global-stats)
  {
    total-devices: (var-get total-devices),
    total-records: (var-get record-counter),
    total-energy-tracked: (var-get total-energy-tracked)
  }
)

;; private functions
;; Calculate energy consumption in kWh from power and duration
(define-private (calculate-energy-kwh (power-watts uint) (duration-minutes uint))
  (/ (* power-watts duration-minutes) u60000) ;; Convert W*min to kWh
)

;; Estimate cost based on energy consumption (assuming $0.12 per kWh)
(define-private (calculate-cost-estimate (energy-kwh uint))
  (* energy-kwh u12) ;; Cost in cents
)

;; Calculate efficiency score based on rated vs actual power usage
(define-private (calculate-efficiency-score (rated-power uint) (avg-power uint))
  (if (> avg-power u0)
    (/ (* rated-power u100) avg-power)
    u0
  )
)

;; Validate device category
(define-private (is-valid-category (category (string-ascii 20)))
  (or
    (is-eq category CATEGORY_HVAC)
    (or
      (is-eq category CATEGORY_KITCHEN)
      (or
        (is-eq category CATEGORY_LIGHTING)
        (or
          (is-eq category CATEGORY_ELECTRONICS)
          (is-eq category CATEGORY_OTHER)
        )
      )
    )
  )
)

;; Update device statistics after new consumption record
(define-private (update-device-stats 
  (device-id (string-ascii 50)) 
  (power uint) 
  (energy-kwh uint)
  (current-stats (optional {
    total-consumption-kwh: uint,
    total-records: uint,
    average-power: uint,
    peak-power: uint,
    last-updated: uint,
    monthly-consumption: uint,
    efficiency-score: uint
  }))
)
  (let (
    (stats (default-to {
      total-consumption-kwh: u0,
      total-records: u0,
      average-power: u0,
      peak-power: u0,
      last-updated: u0,
      monthly-consumption: u0,
      efficiency-score: u0
    } current-stats))
    (new-total-records (+ (get total-records stats) u1))
    (new-total-consumption (+ (get total-consumption-kwh stats) energy-kwh))
    (new-peak-power (if (> power (get peak-power stats)) power (get peak-power stats)))
    (new-avg-power (/ (+ (* (get average-power stats) (get total-records stats)) power) new-total-records))
  )
    {
      total-consumption-kwh: new-total-consumption,
      total-records: new-total-records,
      average-power: new-avg-power,
      peak-power: new-peak-power,
      last-updated: stacks-block-height,
      monthly-consumption: (+ (get monthly-consumption stats) energy-kwh),
      efficiency-score: (calculate-efficiency-score 
        (default-to u0 (get rated-power (map-get? devices { device-id: device-id })))
        new-avg-power
      )
    }
  )
)

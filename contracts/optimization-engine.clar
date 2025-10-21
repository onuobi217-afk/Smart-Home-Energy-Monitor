;; title: optimization-engine
;; version: 1.0.0
;; summary: Analyzes energy usage data to generate personalized recommendations and optimization strategies
;; description: Pattern analysis, recommendation generation, savings calculation and tracking

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_USER_NOT_FOUND (err u201))
(define-constant ERR_INVALID_PARAMETERS (err u202))
(define-constant ERR_RECOMMENDATION_NOT_FOUND (err u203))
(define-constant ERR_INSUFFICIENT_DATA (err u204))
(define-constant ERR_INVALID_PREFERENCE (err u205))

;; Recommendation types
(define-constant REC_TYPE_SCHEDULE "schedule_optimization")
(define-constant REC_TYPE_EFFICIENCY "efficiency_improvement")
(define-constant REC_TYPE_REPLACEMENT "device_replacement")
(define-constant REC_TYPE_BEHAVIOR "behavior_change")
(define-constant REC_TYPE_AUTOMATION "automation_setup")

;; Priority levels
(define-constant PRIORITY_HIGH u3)
(define-constant PRIORITY_MEDIUM u2)
(define-constant PRIORITY_LOW u1)

;; Savings potential thresholds
(define-constant SAVINGS_HIGH u500) ;; $5.00 or more per month
(define-constant SAVINGS_MEDIUM u200) ;; $2.00-$5.00 per month
(define-constant SAVINGS_LOW u50) ;; $0.50-$2.00 per month

;; data vars
(define-data-var recommendation-counter uint u0)
(define-data-var total-recommendations uint u0)
(define-data-var total-savings-potential uint u0)

;; data maps
;; User preferences for optimization
(define-map user-preferences
  { user: principal }
  {
    energy-saving-priority: uint, ;; 1-5 scale
    cost-saving-priority: uint, ;; 1-5 scale
    convenience-priority: uint, ;; 1-5 scale
    environmental-priority: uint, ;; 1-5 scale
    automation-enabled: bool,
    notification-frequency: (string-ascii 20),
    max-investment: uint ;; Maximum willing to invest in improvements
  }
)

;; Generated recommendations
(define-map recommendations
  { user: principal, rec-id: uint }
  {
    recommendation-type: (string-ascii 30),
    title: (string-ascii 100),
    description: (string-ascii 500),
    device-id: (optional (string-ascii 50)),
    priority: uint,
    estimated-savings-monthly: uint,
    implementation-cost: uint,
    payback-period: uint, ;; in months
    created-at: uint,
    status: (string-ascii 20), ;; pending, implemented, dismissed
    difficulty: uint ;; 1-5 scale
  }
)

;; Optimization patterns detected
(define-map usage-patterns
  { user: principal, device-id: (string-ascii 50) }
  {
    peak-usage-hours: (list 24 uint),
    weekly-pattern: (list 7 uint), ;; Average daily consumption per weekday
    efficiency-trend: uint, ;; Improving (1), stable (2), declining (3)
    last-analysis: uint,
    anomalies-detected: uint,
    seasonal-factor: uint
  }
)

;; Implemented recommendations tracking
(define-map recommendation-results
  { user: principal, rec-id: uint }
  {
    implementation-date: uint,
    actual-savings: uint,
    satisfaction-score: uint, ;; 1-5 rating
    feedback: (string-ascii 200),
    verified: bool
  }
)

;; User optimization statistics
(define-map user-optimization-stats
  { user: principal }
  {
    total-recommendations: uint,
    implemented-count: uint,
    dismissed-count: uint,
    total-savings-achieved: uint,
    total-investment: uint,
    last-optimization-run: uint,
    optimization-score: uint ;; Overall efficiency score
  }
)

;; public functions
;; Set user optimization preferences
(define-public (set-user-preferences
  (energy-priority uint)
  (cost-priority uint)
  (convenience-priority uint)
  (environmental-priority uint)
  (automation-enabled bool)
  (notification-freq (string-ascii 20))
  (max-investment uint)
)
  (begin
    ;; Validate priorities (1-5 scale)
    (asserts! (and (>= energy-priority u1) (<= energy-priority u5)) ERR_INVALID_PREFERENCE)
    (asserts! (and (>= cost-priority u1) (<= cost-priority u5)) ERR_INVALID_PREFERENCE)
    (asserts! (and (>= convenience-priority u1) (<= convenience-priority u5)) ERR_INVALID_PREFERENCE)
    (asserts! (and (>= environmental-priority u1) (<= environmental-priority u5)) ERR_INVALID_PREFERENCE)
    (asserts! (<= max-investment u100000) ERR_INVALID_PREFERENCE) ;; Max $1000
    
    ;; Set preferences
    (map-set user-preferences
      { user: tx-sender }
      {
        energy-saving-priority: energy-priority,
        cost-saving-priority: cost-priority,
        convenience-priority: convenience-priority,
        environmental-priority: environmental-priority,
        automation-enabled: automation-enabled,
        notification-frequency: notification-freq,
        max-investment: max-investment
      }
    )
    (ok true)
  )
)

;; Generate optimization recommendations for a user
(define-public (generate-recommendations (user principal))
  (let (
    (preferences (map-get? user-preferences { user: user }))
    (current-rec-count (var-get recommendation-counter))
  )
    ;; Ensure user has set preferences
    (asserts! (is-some preferences) ERR_USER_NOT_FOUND)
    
    ;; Generate different types of recommendations
    (unwrap! (create-schedule-recommendation user current-rec-count) ERR_INVALID_PARAMETERS)
    (unwrap! (create-efficiency-recommendation user (+ current-rec-count u1)) ERR_INVALID_PARAMETERS)
    (unwrap! (create-automation-recommendation user (+ current-rec-count u2)) ERR_INVALID_PARAMETERS)
    
    ;; Update counters
    (var-set recommendation-counter (+ current-rec-count u3))
    (var-set total-recommendations (+ (var-get total-recommendations) u3))
    
    ;; Update user stats
    (let ((current-stats (map-get? user-optimization-stats { user: user })))
      (map-set user-optimization-stats
        { user: user }
        (merge (default-to {
          total-recommendations: u0,
          implemented-count: u0,
          dismissed-count: u0,
          total-savings-achieved: u0,
          total-investment: u0,
          last-optimization-run: u0,
          optimization-score: u50
        } current-stats) {
          total-recommendations: (+ (default-to u0 (get total-recommendations current-stats)) u3),
          last-optimization-run: stacks-block-height
        })
      )
    )
    
    (ok u3) ;; Return number of recommendations generated
  )
)

;; Mark recommendation as implemented
(define-public (implement-recommendation 
  (rec-id uint)
  (actual-investment uint)
  (satisfaction-score uint)
  (feedback (string-ascii 200))
)
  (let (
    (rec (unwrap! (map-get? recommendations { user: tx-sender, rec-id: rec-id }) ERR_RECOMMENDATION_NOT_FOUND))
  )
    ;; Validate inputs
    (asserts! (and (>= satisfaction-score u1) (<= satisfaction-score u5)) ERR_INVALID_PARAMETERS)
    (asserts! (<= actual-investment u50000) ERR_INVALID_PARAMETERS)
    
    ;; Update recommendation status
    (map-set recommendations
      { user: tx-sender, rec-id: rec-id }
      (merge rec { status: "implemented" })
    )
    
    ;; Record implementation details
    (map-set recommendation-results
      { user: tx-sender, rec-id: rec-id }
      {
        implementation-date: stacks-block-height,
        actual-savings: u0, ;; Will be updated over time
        satisfaction-score: satisfaction-score,
        feedback: feedback,
        verified: false
      }
    )
    
    ;; Update user stats
    (let ((current-stats (unwrap! (map-get? user-optimization-stats { user: tx-sender }) ERR_USER_NOT_FOUND)))
      (map-set user-optimization-stats
        { user: tx-sender }
        (merge current-stats {
          implemented-count: (+ (get implemented-count current-stats) u1),
          total-investment: (+ (get total-investment current-stats) actual-investment)
        })
      )
    )
    
    (ok true)
  )
)

;; Dismiss a recommendation
(define-public (dismiss-recommendation (rec-id uint))
  (let (
    (rec (unwrap! (map-get? recommendations { user: tx-sender, rec-id: rec-id }) ERR_RECOMMENDATION_NOT_FOUND))
  )
    ;; Update recommendation status
    (map-set recommendations
      { user: tx-sender, rec-id: rec-id }
      (merge rec { status: "dismissed" })
    )
    
    ;; Update user stats
    (let ((current-stats (unwrap! (map-get? user-optimization-stats { user: tx-sender }) ERR_USER_NOT_FOUND)))
      (map-set user-optimization-stats
        { user: tx-sender }
        (merge current-stats {
          dismissed-count: (+ (get dismissed-count current-stats) u1)
        })
      )
    )
    
    (ok true)
  )
)

;; read only functions
;; Get user preferences
(define-read-only (get-user-preferences (user principal))
  (map-get? user-preferences { user: user })
)

;; Get specific recommendation
(define-read-only (get-recommendation (user principal) (rec-id uint))
  (map-get? recommendations { user: user, rec-id: rec-id })
)

;; Get user optimization statistics
(define-read-only (get-user-stats (user principal))
  (map-get? user-optimization-stats { user: user })
)

;; Get recommendation results
(define-read-only (get-recommendation-results (user principal) (rec-id uint))
  (map-get? recommendation-results { user: user, rec-id: rec-id })
)

;; Get usage patterns for a device
(define-read-only (get-usage-patterns (user principal) (device-id (string-ascii 50)))
  (map-get? usage-patterns { user: user, device-id: device-id })
)

;; Calculate potential monthly savings for a user
(define-read-only (calculate-potential-savings (user principal))
  (let (
    (stats (map-get? user-optimization-stats { user: user }))
  )
    (match stats
      user-stats (ok (* (get total-recommendations user-stats) u100)) ;; Estimate $1 per recommendation
      (err ERR_USER_NOT_FOUND)
    )
  )
)

;; Get global optimization statistics
(define-read-only (get-global-optimization-stats)
  {
    total-recommendations: (var-get total-recommendations),
    total-savings-potential: (var-get total-savings-potential)
  }
)

;; private functions
;; Create schedule optimization recommendation
(define-private (create-schedule-recommendation (user principal) (rec-id uint))
  (let (
    (preferences (unwrap-panic (map-get? user-preferences { user: user })))
    (priority (if (>= (get energy-saving-priority preferences) u4) PRIORITY_HIGH PRIORITY_MEDIUM))
  )
    (map-set recommendations
      { user: user, rec-id: rec-id }
      {
        recommendation-type: REC_TYPE_SCHEDULE,
        title: "Optimize Peak Hour Usage",
        description: "Shift high-energy appliance usage to off-peak hours to reduce electricity costs by up to 30%. Consider running dishwasher, washing machine, and dryer during late evening or early morning hours.",
        device-id: none,
        priority: priority,
        estimated-savings-monthly: u250, ;; $2.50/month
        implementation-cost: u0,
        payback-period: u0,
        created-at: stacks-block-height,
        status: "pending",
        difficulty: u2
      }
    )
    (ok rec-id)
  )
)

;; Create efficiency improvement recommendation
(define-private (create-efficiency-recommendation (user principal) (rec-id uint))
  (let (
    (preferences (unwrap-panic (map-get? user-preferences { user: user })))
    (priority (if (>= (get cost-saving-priority preferences) u4) PRIORITY_HIGH PRIORITY_MEDIUM))
  )
    (map-set recommendations
      { user: user, rec-id: rec-id }
      {
        recommendation-type: REC_TYPE_EFFICIENCY,
        title: "Improve HVAC Efficiency",
        description: "Install programmable thermostat and seal air leaks to improve heating/cooling efficiency. Adjust temperature by 2-3 degrees when away from home to save up to 10% on energy bills.",
        device-id: none,
        priority: priority,
        estimated-savings-monthly: u800, ;; $8.00/month
        implementation-cost: u15000, ;; $150 investment
        payback-period: u19, ;; ~19 months
        created-at: stacks-block-height,
        status: "pending",
        difficulty: u3
      }
    )
    (ok rec-id)
  )
)

;; Create automation recommendation
(define-private (create-automation-recommendation (user principal) (rec-id uint))
  (let (
    (preferences (unwrap-panic (map-get? user-preferences { user: user })))
    (priority (if (get automation-enabled preferences) PRIORITY_HIGH PRIORITY_LOW))
  )
    (map-set recommendations
      { user: user, rec-id: rec-id }
      {
        recommendation-type: REC_TYPE_AUTOMATION,
        title: "Smart Lighting Automation",
        description: "Install motion sensors and smart switches to automatically turn off lights in unoccupied rooms. Smart lighting can reduce lighting costs by 40-60% through automated scheduling and occupancy detection.",
        device-id: none,
        priority: priority,
        estimated-savings-monthly: u180, ;; $1.80/month
        implementation-cost: u8000, ;; $80 investment
        payback-period: u44, ;; ~44 months
        created-at: stacks-block-height,
        status: "pending",
        difficulty: u4
      }
    )
    (ok rec-id)
  )
)

;; Calculate recommendation priority based on user preferences
(define-private (calculate-priority (savings uint) (cost uint) (prefs {
  energy-saving-priority: uint,
  cost-saving-priority: uint,
  convenience-priority: uint,
  environmental-priority: uint,
  automation-enabled: bool,
  notification-frequency: (string-ascii 20),
  max-investment: uint
}))
  (let (
    (savings-score (if (>= savings SAVINGS_HIGH) u3 (if (>= savings SAVINGS_MEDIUM) u2 u1)))
    (cost-score (if (<= cost (get max-investment prefs)) u3 u1))
    (priority-weight (+ (get energy-saving-priority prefs) (get cost-saving-priority prefs)))
  )
    (if (>= (* (+ savings-score cost-score) priority-weight) u20)
      PRIORITY_HIGH
      (if (>= (* (+ savings-score cost-score) priority-weight) u12)
        PRIORITY_MEDIUM
        PRIORITY_LOW
      )
    )
  )
)

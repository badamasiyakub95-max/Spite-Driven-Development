;; Petty Optimization Engine Contract
;; Tracks performance improvements made purely to win arguments

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-input (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-invalid-metrics (err u204))

;; Data Variables
(define-data-var optimization-counter uint u0)
(define-data-var total-optimizations uint u0)
(define-data-var total-improvement-percentage uint u0)

;; Data Maps
(define-map optimizations
  { optimization-id: uint }
  {
    optimizer: principal,
    metric-name: (string-ascii 100),
    before-value: uint,
    after-value: uint,
    improvement-percentage: uint,
    argument-context: (string-ascii 200),
    opponent-id: (buff 32),
    timestamp: uint,
    proof-data: (buff 32),
    bragging-rights: (string-ascii 50),
    verified: bool
  }
)

(define-map user-optimization-stats
  { user: principal }
  {
    total-optimizations: uint,
    best-improvement: uint,
    total-speedup: uint,
    arguments-won: uint
  }
)

(define-map opponent-records
  { opponent-id: (buff 32) }
  {
    times-proven-wrong: uint,
    total-improvement-against: uint
  }
)

(define-map metric-history
  { metric-name: (string-ascii 100) }
  {
    optimization-count: uint,
    best-improvement: uint,
    total-improvement: uint
  }
)

;; Read-only functions
(define-read-only (get-optimization (optimization-id uint))
  (ok (map-get? optimizations { optimization-id: optimization-id }))
)

(define-read-only (get-user-stats (user principal))
  (ok (default-to
    { total-optimizations: u0, best-improvement: u0, total-speedup: u0, arguments-won: u0 }
    (map-get? user-optimization-stats { user: user })
  ))
)

(define-read-only (get-opponent-stats (opponent-id (buff 32)))
  (ok (default-to
    { times-proven-wrong: u0, total-improvement-against: u0 }
    (map-get? opponent-records { opponent-id: opponent-id })
  ))
)

(define-read-only (get-metric-history (metric-name (string-ascii 100)))
  (ok (default-to
    { optimization-count: u0, best-improvement: u0, total-improvement: u0 }
    (map-get? metric-history { metric-name: metric-name })
  ))
)

(define-read-only (get-total-optimizations)
  (ok (var-get total-optimizations))
)

(define-read-only (calculate-improvement-percentage (before uint) (after uint))
  (if (is-eq before u0)
    (ok u0)
    (if (>= before after)
      (ok (/ (* (- before after) u100) before))
      (ok u0)
    )
  )
)

(define-read-only (calculate-speedup-factor (before uint) (after uint))
  (if (is-eq after u0)
    (ok u0)
    (ok (/ (* before u100) after))
  )
)

(define-read-only (get-bragging-rights (improvement-percentage uint))
  (ok
    (if (>= improvement-percentage u90)
      "Legendary"
      (if (>= improvement-percentage u75)
        "Epic"
        (if (>= improvement-percentage u50)
          "Impressive"
          (if (>= improvement-percentage u25)
            "Solid"
            "Modest"
          )
        )
      )
    )
  )
)

;; Public functions
(define-public (log-optimization
  (metric-name (string-ascii 100))
  (before-value uint)
  (after-value uint)
  (argument-context (string-ascii 200))
  (opponent-id (buff 32))
  (proof-data (buff 32))
)
  (let
    (
      (new-id (+ (var-get optimization-counter) u1))
      (improvement (unwrap! (calculate-improvement-percentage before-value after-value) err-invalid-metrics))
      (bragging-level (unwrap! (get-bragging-rights improvement) err-invalid-metrics))
    )
    ;; Validate inputs
    (asserts! (> (len metric-name) u0) err-invalid-input)
    (asserts! (> before-value u0) err-invalid-input)
    (asserts! (< after-value before-value) err-invalid-metrics)
    (asserts! (> (len argument-context) u0) err-invalid-input)
    
    ;; Store optimization record
    (map-set optimizations
      { optimization-id: new-id }
      {
        optimizer: tx-sender,
        metric-name: metric-name,
        before-value: before-value,
        after-value: after-value,
        improvement-percentage: improvement,
        argument-context: argument-context,
        opponent-id: opponent-id,
        timestamp: stacks-block-height,
        proof-data: proof-data,
        bragging-rights: bragging-level,
        verified: true
      }
    )
    
    ;; Update user stats
    (match (map-get? user-optimization-stats { user: tx-sender })
      existing-stats
        (map-set user-optimization-stats
          { user: tx-sender }
          {
            total-optimizations: (+ (get total-optimizations existing-stats) u1),
            best-improvement: (if (> improvement (get best-improvement existing-stats)) improvement (get best-improvement existing-stats)),
            total-speedup: (+ (get total-speedup existing-stats) improvement),
            arguments-won: (+ (get arguments-won existing-stats) u1)
          }
        )
      (map-set user-optimization-stats
        { user: tx-sender }
        { total-optimizations: u1, best-improvement: improvement, total-speedup: improvement, arguments-won: u1 }
      )
    )
    
    ;; Update opponent stats
    (match (map-get? opponent-records { opponent-id: opponent-id })
      existing-opponent
        (map-set opponent-records
          { opponent-id: opponent-id }
          {
            times-proven-wrong: (+ (get times-proven-wrong existing-opponent) u1),
            total-improvement-against: (+ (get total-improvement-against existing-opponent) improvement)
          }
        )
      (map-set opponent-records
        { opponent-id: opponent-id }
        { times-proven-wrong: u1, total-improvement-against: improvement }
      )
    )
    
    ;; Update metric history
    (match (map-get? metric-history { metric-name: metric-name })
      existing-metric
        (map-set metric-history
          { metric-name: metric-name }
          {
            optimization-count: (+ (get optimization-count existing-metric) u1),
            best-improvement: (if (> improvement (get best-improvement existing-metric)) improvement (get best-improvement existing-metric)),
            total-improvement: (+ (get total-improvement existing-metric) improvement)
          }
        )
      (map-set metric-history
        { metric-name: metric-name }
        { optimization-count: u1, best-improvement: improvement, total-improvement: improvement }
      )
    )
    
    ;; Update global counters
    (var-set optimization-counter new-id)
    (var-set total-optimizations (+ (var-get total-optimizations) u1))
    (var-set total-improvement-percentage (+ (var-get total-improvement-percentage) improvement))
    
    ;; Print event
    (print {
      event: "optimization-logged",
      optimization-id: new-id,
      optimizer: tx-sender,
      improvement: improvement,
      bragging-rights: bragging-level
    })
    
    (ok new-id)
  )
)

(define-public (verify-optimization (optimization-id uint))
  (let
    (
      (optimization (unwrap! (map-get? optimizations { optimization-id: optimization-id }) err-not-found))
    )
    ;; Only optimizer can verify
    (asserts! (is-eq tx-sender (get optimizer optimization)) err-unauthorized)
    
    (map-set optimizations
      { optimization-id: optimization-id }
      (merge optimization { verified: true })
    )
    (ok true)
  )
)

(define-public (broadcast-bragging-rights (optimization-id uint))
  (let
    (
      (optimization (unwrap! (map-get? optimizations { optimization-id: optimization-id }) err-not-found))
    )
    ;; Only optimizer can broadcast
    (asserts! (is-eq tx-sender (get optimizer optimization)) err-unauthorized)
    
    (print {
      event: "bragging-rights-claimed",
      optimization-id: optimization-id,
      optimizer: (get optimizer optimization),
      metric: (get metric-name optimization),
      improvement: (get improvement-percentage optimization),
      bragging-rights: (get bragging-rights optimization),
      before: (get before-value optimization),
      after: (get after-value optimization)
    })
    (ok true)
  )
)

;; Initialize contract
(begin
  (var-set optimization-counter u0)
  (var-set total-optimizations u0)
  (var-set total-improvement-percentage u0)
)

;; title: petty-optimization-engine
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;


;; Grudge-Based Prioritization Contract
;; Task queue management sorted by who said it couldn't be done

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-not-found (err u301))
(define-constant err-invalid-input (err u302))
(define-constant err-unauthorized (err u303))
(define-constant err-already-completed (err u304))
(define-constant err-invalid-grudge-level (err u305))

;; Data Variables
(define-data-var task-counter uint u0)
(define-data-var total-tasks uint u0)
(define-data-var completed-tasks uint u0)

;; Data Maps
(define-map tasks
  { task-id: uint }
  {
    creator: principal,
    title: (string-ascii 150),
    description: (string-ascii 300),
    doubter-id: (buff 32),
    grudge-level: uint,
    priority-score: uint,
    created-at: uint,
    completed-at: (optional uint),
    vindication-notes: (optional (string-ascii 200)),
    status: (string-ascii 20),
    effort-estimate: uint
  }
)

(define-map user-task-stats
  { user: principal }
  {
    tasks-created: uint,
    tasks-completed: uint,
    average-grudge-level: uint,
    total-vindications: uint
  }
)

(define-map doubter-task-count
  { doubter-id: (buff 32) }
  {
    tasks-against-them: uint,
    tasks-completed: uint,
    average-priority: uint
  }
)

(define-map priority-queue
  { priority-score: uint }
  { task-count: uint }
)

;; Read-only functions
(define-read-only (get-task (task-id uint))
  (ok (map-get? tasks { task-id: task-id }))
)

(define-read-only (get-user-stats (user principal))
  (ok (default-to
    { tasks-created: u0, tasks-completed: u0, average-grudge-level: u0, total-vindications: u0 }
    (map-get? user-task-stats { user: user })
  ))
)

(define-read-only (get-doubter-stats (doubter-id (buff 32)))
  (ok (default-to
    { tasks-against-them: u0, tasks-completed: u0, average-priority: u0 }
    (map-get? doubter-task-count { doubter-id: doubter-id })
  ))
)

(define-read-only (get-total-tasks)
  (ok (var-get total-tasks))
)

(define-read-only (get-completed-tasks)
  (ok (var-get completed-tasks))
)

(define-read-only (get-completion-rate)
  (let
    (
      (total (var-get total-tasks))
      (completed (var-get completed-tasks))
    )
    (if (is-eq total u0)
      (ok u0)
      (ok (/ (* completed u100) total))
    )
  )
)

(define-read-only (calculate-priority-score (grudge-level uint) (effort-estimate uint) (time-passed uint))
  (let
    (
      (base-priority (* grudge-level u10))
      (effort-factor (if (> effort-estimate u0) (/ u100 effort-estimate) u10))
      (time-bonus (/ time-passed u10))
    )
    (ok (+ base-priority (+ effort-factor time-bonus)))
  )
)

(define-read-only (get-priority-level (priority-score uint))
  (ok
    (if (>= priority-score u100)
      "Critical"
      (if (>= priority-score u75)
        "High"
        (if (>= priority-score u50)
          "Medium"
          (if (>= priority-score u25)
            "Low"
            "Minimal"
          )
        )
      )
    )
  )
)

;; Public functions
(define-public (create-task
  (title (string-ascii 150))
  (description (string-ascii 300))
  (doubter-id (buff 32))
  (grudge-level uint)
  (effort-estimate uint)
)
  (let
    (
      (new-id (+ (var-get task-counter) u1))
      (current-time stacks-block-height)
      (priority (unwrap! (calculate-priority-score grudge-level effort-estimate u0) err-invalid-input))
    )
    ;; Validate inputs
    (asserts! (> (len title) u0) err-invalid-input)
    (asserts! (> (len description) u0) err-invalid-input)
    (asserts! (and (>= grudge-level u1) (<= grudge-level u10)) err-invalid-grudge-level)
    (asserts! (> effort-estimate u0) err-invalid-input)
    
    ;; Create task
    (map-set tasks
      { task-id: new-id }
      {
        creator: tx-sender,
        title: title,
        description: description,
        doubter-id: doubter-id,
        grudge-level: grudge-level,
        priority-score: priority,
        created-at: current-time,
        completed-at: none,
        vindication-notes: none,
        status: "pending",
        effort-estimate: effort-estimate
      }
    )
    
    ;; Update user stats
    (match (map-get? user-task-stats { user: tx-sender })
      existing-stats
        (let
          (
            (new-task-count (+ (get tasks-created existing-stats) u1))
            (current-avg (get average-grudge-level existing-stats))
            (new-avg (/ (+ (* current-avg (get tasks-created existing-stats)) grudge-level) new-task-count))
          )
          (map-set user-task-stats
            { user: tx-sender }
            {
              tasks-created: new-task-count,
              tasks-completed: (get tasks-completed existing-stats),
              average-grudge-level: new-avg,
              total-vindications: (get total-vindications existing-stats)
            }
          )
        )
      (map-set user-task-stats
        { user: tx-sender }
        { tasks-created: u1, tasks-completed: u0, average-grudge-level: grudge-level, total-vindications: u0 }
      )
    )
    
    ;; Update doubter stats
    (match (map-get? doubter-task-count { doubter-id: doubter-id })
      existing-doubter
        (let
          (
            (new-count (+ (get tasks-against-them existing-doubter) u1))
            (current-avg (get average-priority existing-doubter))
            (new-avg (/ (+ (* current-avg (get tasks-against-them existing-doubter)) priority) new-count))
          )
          (map-set doubter-task-count
            { doubter-id: doubter-id }
            {
              tasks-against-them: new-count,
              tasks-completed: (get tasks-completed existing-doubter),
              average-priority: new-avg
            }
          )
        )
      (map-set doubter-task-count
        { doubter-id: doubter-id }
        { tasks-against-them: u1, tasks-completed: u0, average-priority: priority }
      )
    )
    
    ;; Update priority queue
    (match (map-get? priority-queue { priority-score: priority })
      existing-count
        (map-set priority-queue
          { priority-score: priority }
          { task-count: (+ (get task-count existing-count) u1) }
        )
      (map-set priority-queue
        { priority-score: priority }
        { task-count: u1 }
      )
    )
    
    ;; Update counters
    (var-set task-counter new-id)
    (var-set total-tasks (+ (var-get total-tasks) u1))
    
    ;; Print event
    (print {
      event: "task-created",
      task-id: new-id,
      creator: tx-sender,
      grudge-level: grudge-level,
      priority: priority
    })
    
    (ok new-id)
  )
)

(define-public (complete-task (task-id uint) (vindication-notes (string-ascii 200)))
  (let
    (
      (task (unwrap! (map-get? tasks { task-id: task-id }) err-not-found))
      (current-time stacks-block-height)
    )
    ;; Validate
    (asserts! (is-eq tx-sender (get creator task)) err-unauthorized)
    (asserts! (is-eq (get status task) "pending") err-already-completed)
    
    ;; Update task
    (map-set tasks
      { task-id: task-id }
      (merge task {
        completed-at: (some current-time),
        vindication-notes: (some vindication-notes),
        status: "completed"
      })
    )
    
    ;; Update user stats
    (match (map-get? user-task-stats { user: tx-sender })
      existing-stats
        (map-set user-task-stats
          { user: tx-sender }
          (merge existing-stats {
            tasks-completed: (+ (get tasks-completed existing-stats) u1),
            total-vindications: (+ (get total-vindications existing-stats) u1)
          })
        )
      false
    )
    
    ;; Update doubter stats
    (match (map-get? doubter-task-count { doubter-id: (get doubter-id task) })
      existing-doubter
        (map-set doubter-task-count
          { doubter-id: (get doubter-id task) }
          (merge existing-doubter {
            tasks-completed: (+ (get tasks-completed existing-doubter) u1)
          })
        )
      false
    )
    
    ;; Update global counter
    (var-set completed-tasks (+ (var-get completed-tasks) u1))
    
    ;; Print event
    (print {
      event: "task-completed",
      task-id: task-id,
      creator: tx-sender,
      vindication: vindication-notes
    })
    
    (ok true)
  )
)

(define-public (update-task-priority (task-id uint) (new-grudge-level uint))
  (let
    (
      (task (unwrap! (map-get? tasks { task-id: task-id }) err-not-found))
      (time-passed (- stacks-block-height (get created-at task)))
      (new-priority (unwrap! (calculate-priority-score new-grudge-level (get effort-estimate task) time-passed) err-invalid-input))
    )
    ;; Validate
    (asserts! (is-eq tx-sender (get creator task)) err-unauthorized)
    (asserts! (is-eq (get status task) "pending") err-already-completed)
    (asserts! (and (>= new-grudge-level u1) (<= new-grudge-level u10)) err-invalid-grudge-level)
    
    ;; Update task
    (map-set tasks
      { task-id: task-id }
      (merge task {
        grudge-level: new-grudge-level,
        priority-score: new-priority
      })
    )
    
    (ok new-priority)
  )
)

;; Initialize contract
(begin
  (var-set task-counter u0)
  (var-set total-tasks u0)
  (var-set completed-tasks u0)
)

;; title: grudge-based-prioritization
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


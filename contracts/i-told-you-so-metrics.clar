;; I-Told-You-So Metrics Contract
;; Tracks and broadcasts vindication moments when developers prove doubters wrong

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-unauthorized (err u104))

;; Data Variables
(define-data-var vindication-counter uint u0)
(define-data-var total-vindications uint u0)

;; Data Maps
(define-map vindications
  { vindication-id: uint }
  {
    creator: principal,
    achievement-title: (string-ascii 100),
    doubt-context: (string-ascii 200),
    doubter-id: (buff 32),
    timestamp: uint,
    vindication-score: uint,
    proof-hash: (buff 32),
    status: (string-ascii 20)
  }
)

(define-map user-vindication-count
  { user: principal }
  { count: uint, total-score: uint }
)

(define-map doubter-records
  { doubter-id: (buff 32) }
  { times-wrong: uint, total-impact: uint }
)

;; Read-only functions
(define-read-only (get-vindication (vindication-id uint))
  (ok (map-get? vindications { vindication-id: vindication-id }))
)

(define-read-only (get-user-stats (user principal))
  (ok (default-to 
    { count: u0, total-score: u0 }
    (map-get? user-vindication-count { user: user })
  ))
)

(define-read-only (get-doubter-stats (doubter-id (buff 32)))
  (ok (default-to
    { times-wrong: u0, total-impact: u0 }
    (map-get? doubter-records { doubter-id: doubter-id })
  ))
)

(define-read-only (get-total-vindications)
  (ok (var-get total-vindications))
)

(define-read-only (get-vindication-counter)
  (ok (var-get vindication-counter))
)

(define-read-only (calculate-vindication-score (doubt-severity uint) (time-to-prove uint))
  (ok (* doubt-severity (/ u1000 (+ time-to-prove u1))))
)

;; Public functions
(define-public (record-vindication 
  (achievement-title (string-ascii 100))
  (doubt-context (string-ascii 200))
  (doubter-id (buff 32))
  (proof-hash (buff 32))
  (doubt-severity uint)
)
  (let
    (
      (new-id (+ (var-get vindication-counter) u1))
      (current-block stacks-block-height)
      (base-score (* doubt-severity u10))
      (vindication-score (if (> doubt-severity u0) base-score u50))
    )
    ;; Validate inputs
    (asserts! (> (len achievement-title) u0) err-invalid-input)
    (asserts! (> (len doubt-context) u0) err-invalid-input)
    (asserts! (<= doubt-severity u10) err-invalid-input)
    
    ;; Store vindication record
    (map-set vindications
      { vindication-id: new-id }
      {
        creator: tx-sender,
        achievement-title: achievement-title,
        doubt-context: doubt-context,
        doubter-id: doubter-id,
        timestamp: current-block,
        vindication-score: vindication-score,
        proof-hash: proof-hash,
        status: "verified"
      }
    )
    
    ;; Update user stats
    (match (map-get? user-vindication-count { user: tx-sender })
      existing-stats
        (map-set user-vindication-count
          { user: tx-sender }
          {
            count: (+ (get count existing-stats) u1),
            total-score: (+ (get total-score existing-stats) vindication-score)
          }
        )
      (map-set user-vindication-count
        { user: tx-sender }
        { count: u1, total-score: vindication-score }
      )
    )
    
    ;; Update doubter stats
    (match (map-get? doubter-records { doubter-id: doubter-id })
      existing-doubter
        (map-set doubter-records
          { doubter-id: doubter-id }
          {
            times-wrong: (+ (get times-wrong existing-doubter) u1),
            total-impact: (+ (get total-impact existing-doubter) vindication-score)
          }
        )
      (map-set doubter-records
        { doubter-id: doubter-id }
        { times-wrong: u1, total-impact: vindication-score }
      )
    )
    
    ;; Update counters
    (var-set vindication-counter new-id)
    (var-set total-vindications (+ (var-get total-vindications) u1))
    
    (ok new-id)
  )
)

(define-public (update-vindication-status 
  (vindication-id uint)
  (new-status (string-ascii 20))
)
  (let
    (
      (vindication (unwrap! (map-get? vindications { vindication-id: vindication-id }) err-not-found))
    )
    ;; Only creator can update
    (asserts! (is-eq tx-sender (get creator vindication)) err-unauthorized)
    
    (map-set vindications
      { vindication-id: vindication-id }
      (merge vindication { status: new-status })
    )
    (ok true)
  )
)

(define-public (broadcast-vindication (vindication-id uint))
  (let
    (
      (vindication (unwrap! (map-get? vindications { vindication-id: vindication-id }) err-not-found))
    )
    ;; Only creator can broadcast
    (asserts! (is-eq tx-sender (get creator vindication)) err-unauthorized)
    
    ;; Print event for off-chain listeners
    (print {
      event: "vindication-broadcast",
      vindication-id: vindication-id,
      creator: (get creator vindication),
      achievement: (get achievement-title vindication),
      score: (get vindication-score vindication),
      timestamp: (get timestamp vindication)
    })
    (ok true)
  )
)

(define-public (increment-vindication-score (vindication-id uint) (bonus-points uint))
  (let
    (
      (vindication (unwrap! (map-get? vindications { vindication-id: vindication-id }) err-not-found))
      (creator (get creator vindication))
      (current-score (get vindication-score vindication))
      (new-score (+ current-score bonus-points))
    )
    ;; Only creator can add bonus points
    (asserts! (is-eq tx-sender creator) err-unauthorized)
    (asserts! (<= bonus-points u100) err-invalid-input)
    
    ;; Update vindication score
    (map-set vindications
      { vindication-id: vindication-id }
      (merge vindication { vindication-score: new-score })
    )
    
    ;; Update user total score
    (match (map-get? user-vindication-count { user: creator })
      existing-stats
        (map-set user-vindication-count
          { user: creator }
          (merge existing-stats { total-score: (+ (get total-score existing-stats) bonus-points) })
        )
      false
    )
    
    (ok new-score)
  )
)

;; Initialize contract
(begin
  (var-set vindication-counter u0)
  (var-set total-vindications u0)
)

;; title: i-told-you-so-metrics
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


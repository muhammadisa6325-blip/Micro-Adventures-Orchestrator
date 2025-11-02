;; questline-generator
;; Synthesizes location-aware tasks with escalating stakes

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-QUEST-NOT-FOUND (err u101))
(define-constant ERR-QUEST-ALREADY-COMPLETED (err u102))
(define-constant ERR-QUEST-ALREADY-ACTIVE (err u103))
(define-constant ERR-INVALID-DIFFICULTY (err u104))
(define-constant ERR-INVALID-LOCATION (err u105))

;; Data Variables
(define-data-var quest-nonce uint u0)
(define-data-var total-quests-created uint u0)
(define-data-var total-quests-completed uint u0)

;; Data Maps
(define-map quests
  { quest-id: uint }
  {
    creator: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    location-lat: int,
    location-lon: int,
    difficulty: uint,
    xp-reward: uint,
    loot-reward: uint,
    active: bool,
    created-at: uint,
    completed-at: (optional uint)
  }
)

(define-map user-quests
  { user: principal, quest-id: uint }
  {
    status: (string-ascii 20),
    started-at: uint,
    completed-at: (optional uint),
    verified: bool
  }
)

(define-map user-stats
  { user: principal }
  {
    total-quests: uint,
    completed-quests: uint,
    total-xp: uint,
    level: uint,
    current-streak: uint
  }
)

(define-map location-quests
  { location-lat: int, location-lon: int }
  { quest-count: uint }
)

;; Private Functions
(define-private (calculate-xp-reward (difficulty uint))
  (+ u50 (* difficulty u25))
)

(define-private (calculate-loot-reward (difficulty uint) (user-level uint))
  (+ (* difficulty u10) (* user-level u5))
)

(define-private (get-user-level (total-xp uint))
  (/ total-xp u100)
)

(define-private (validate-difficulty (difficulty uint))
  (and (>= difficulty u1) (<= difficulty u10))
)

(define-private (validate-coordinates (lat int) (lon int))
  (and 
    (and (>= lat -90000000) (<= lat 90000000))
    (and (>= lon -180000000) (<= lon 180000000))
  )
)

;; Public Functions
(define-public (create-quest 
  (title (string-ascii 100))
  (description (string-ascii 500))
  (location-lat int)
  (location-lon int)
  (difficulty uint)
  )
  (let
    (
      (quest-id (+ (var-get quest-nonce) u1))
      (xp-reward (calculate-xp-reward difficulty))
      (loot-reward (calculate-loot-reward difficulty u1))
    )
    (asserts! (validate-difficulty difficulty) ERR-INVALID-DIFFICULTY)
    (asserts! (validate-coordinates location-lat location-lon) ERR-INVALID-LOCATION)
    
    (map-set quests
      { quest-id: quest-id }
      {
        creator: tx-sender,
        title: title,
        description: description,
        location-lat: location-lat,
        location-lon: location-lon,
        difficulty: difficulty,
        xp-reward: xp-reward,
        loot-reward: loot-reward,
        active: true,
        created-at: stacks-block-height,
        completed-at: none
      }
    )
    
    (map-set location-quests
      { location-lat: location-lat, location-lon: location-lon }
      { quest-count: (+ (default-to u0 (get quest-count (map-get? location-quests { location-lat: location-lat, location-lon: location-lon }))) u1) }
    )
    
    (var-set quest-nonce quest-id)
    (var-set total-quests-created (+ (var-get total-quests-created) u1))
    (ok quest-id)
  )
)

(define-public (start-quest (quest-id uint))
  (let
    (
      (quest (unwrap! (map-get? quests { quest-id: quest-id }) ERR-QUEST-NOT-FOUND))
      (existing-user-quest (map-get? user-quests { user: tx-sender, quest-id: quest-id }))
    )
    (asserts! (get active quest) ERR-QUEST-NOT-FOUND)
    (asserts! (is-none existing-user-quest) ERR-QUEST-ALREADY-ACTIVE)
    
    (map-set user-quests
      { user: tx-sender, quest-id: quest-id }
      {
        status: "active",
        started-at: stacks-block-height,
        completed-at: none,
        verified: false
      }
    )
    
    (let
      (
        (current-stats (default-to 
          { total-quests: u0, completed-quests: u0, total-xp: u0, level: u1, current-streak: u0 }
          (map-get? user-stats { user: tx-sender })
        ))
      )
      (map-set user-stats
        { user: tx-sender }
        (merge current-stats { total-quests: (+ (get total-quests current-stats) u1) })
      )
    )
    (ok true)
  )
)

(define-public (complete-quest (quest-id uint))
  (let
    (
      (quest (unwrap! (map-get? quests { quest-id: quest-id }) ERR-QUEST-NOT-FOUND))
      (user-quest (unwrap! (map-get? user-quests { user: tx-sender, quest-id: quest-id }) ERR-QUEST-NOT-FOUND))
    )
    (asserts! (is-eq (get status user-quest) "active") ERR-QUEST-ALREADY-COMPLETED)
    (asserts! (get active quest) ERR-QUEST-NOT-FOUND)
    
    (map-set user-quests
      { user: tx-sender, quest-id: quest-id }
      (merge user-quest {
        status: "completed",
        completed-at: (some stacks-block-height),
        verified: true
      })
    )
    
    (let
      (
        (current-stats (unwrap! (map-get? user-stats { user: tx-sender }) ERR-NOT-AUTHORIZED))
        (new-xp (+ (get total-xp current-stats) (get xp-reward quest)))
      )
      (map-set user-stats
        { user: tx-sender }
        {
          total-quests: (get total-quests current-stats),
          completed-quests: (+ (get completed-quests current-stats) u1),
          total-xp: new-xp,
          level: (get-user-level new-xp),
          current-streak: (+ (get current-streak current-stats) u1)
        }
      )
    )
    
    (var-set total-quests-completed (+ (var-get total-quests-completed) u1))
    (ok true)
  )
)

(define-public (deactivate-quest (quest-id uint))
  (let
    (
      (quest (unwrap! (map-get? quests { quest-id: quest-id }) ERR-QUEST-NOT-FOUND))
    )
    (asserts! (is-eq (get creator quest) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get active quest) ERR-QUEST-NOT-FOUND)
    
    (map-set quests
      { quest-id: quest-id }
      (merge quest { active: false, completed-at: (some stacks-block-height) })
    )
    (ok true)
  )
)

;; Read-Only Functions
(define-read-only (get-quest (quest-id uint))
  (ok (map-get? quests { quest-id: quest-id }))
)

(define-read-only (get-user-quest (user principal) (quest-id uint))
  (ok (map-get? user-quests { user: user, quest-id: quest-id }))
)

(define-read-only (get-user-stats (user principal))
  (ok (map-get? user-stats { user: user }))
)

(define-read-only (get-location-quest-count (location-lat int) (location-lon int))
  (ok (map-get? location-quests { location-lat: location-lat, location-lon: location-lon }))
)

(define-read-only (get-total-quests-created)
  (ok (var-get total-quests-created))
)

(define-read-only (get-total-quests-completed)
  (ok (var-get total-quests-completed))
)

(define-read-only (get-quest-nonce)
  (ok (var-get quest-nonce))
)

;; title: questline-generator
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


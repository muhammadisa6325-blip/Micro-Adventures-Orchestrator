;; reward-balancing-engine
;; Tunes dopamine drops to maintain healthy engagement

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-USER-NOT-FOUND (err u201))
(define-constant ERR-INVALID-MULTIPLIER (err u202))
(define-constant ERR-COOLDOWN-ACTIVE (err u203))
(define-constant ERR-DAILY-LIMIT-REACHED (err u204))
(define-constant ERR-INVALID-REWARD (err u205))

;; Reward Configuration Constants
(define-constant BASE-XP-MULTIPLIER u100)
(define-constant BASE-LOOT-MULTIPLIER u100)
(define-constant MAX-DAILY-QUESTS u10)
(define-constant COOLDOWN-BLOCKS u144) ;; ~24 hours at 10 min blocks
(define-constant STREAK-BONUS-THRESHOLD u3)
(define-constant MAX-STREAK-MULTIPLIER u150)

;; Data Variables
(define-data-var global-xp-multiplier uint u100)
(define-data-var global-loot-multiplier uint u100)
(define-data-var total-rewards-distributed uint u0)
(define-data-var health-score uint u100)

;; Data Maps
(define-map user-rewards
  { user: principal }
  {
    total-xp-earned: uint,
    total-loot-earned: uint,
    last-reward-block: uint,
    daily-quest-count: uint,
    last-reset-block: uint,
    engagement-score: uint,
    streak-multiplier: uint
  }
)

(define-map reward-history
  { user: principal, reward-id: uint }
  {
    xp-amount: uint,
    loot-amount: uint,
    multiplier-applied: uint,
    block-height: uint,
    quest-id: uint
  }
)

(define-map daily-stats
  { date: uint }
  {
    total-rewards: uint,
    active-users: uint,
    average-engagement: uint
  }
)

(define-map user-cooldowns
  { user: principal }
  { last-claim: uint, cooldown-until: uint }
)

(define-map reward-nonce
  { user: principal }
  { nonce: uint }
)

;; Private Functions
(define-private (calculate-engagement-score (daily-count uint) (streak uint))
  (let
    (
      (base-score (* daily-count u10))
      (streak-bonus (if (>= streak STREAK-BONUS-THRESHOLD) (* streak u5) u0))
    )
    (+ base-score streak-bonus)
  )
)

(define-private (calculate-streak-multiplier (streak uint))
  (let
    (
      (multiplier (+ BASE-XP-MULTIPLIER (* streak u10)))
    )
    (if (> multiplier MAX-STREAK-MULTIPLIER)
      MAX-STREAK-MULTIPLIER
      multiplier
    )
  )
)

(define-private (should-reset-daily-count (last-reset uint) (current-block uint))
  (> (- current-block last-reset) COOLDOWN-BLOCKS)
)

(define-private (calculate-health-adjusted-reward (base-reward uint) (health uint))
  (/ (* base-reward health) u100)
)

(define-private (is-cooldown-active (user principal))
  (let
    (
      (cooldown-data (map-get? user-cooldowns { user: user }))
    )
    (match cooldown-data
      cd (> (get cooldown-until cd) stacks-block-height)
      false
    )
  )
)

;; Public Functions
(define-public (distribute-reward 
  (user principal)
  (base-xp uint)
  (base-loot uint)
  (quest-id uint)
  (user-streak uint)
  )
  (let
    (
      (user-data (default-to
        {
          total-xp-earned: u0,
          total-loot-earned: u0,
          last-reward-block: u0,
          daily-quest-count: u0,
          last-reset-block: u0,
          engagement-score: u0,
          streak-multiplier: BASE-XP-MULTIPLIER
        }
        (map-get? user-rewards { user: user })
      ))
      (should-reset (should-reset-daily-count (get last-reset-block user-data) stacks-block-height))
      (current-daily-count (if should-reset u0 (get daily-quest-count user-data)))
      (streak-mult (calculate-streak-multiplier user-streak))
      (global-xp-mult (var-get global-xp-multiplier))
      (global-loot-mult (var-get global-loot-multiplier))
      (health (var-get health-score))
    )
    (asserts! (not (is-cooldown-active user)) ERR-COOLDOWN-ACTIVE)
    (asserts! (< current-daily-count MAX-DAILY-QUESTS) ERR-DAILY-LIMIT-REACHED)
    (asserts! (and (> base-xp u0) (> base-loot u0)) ERR-INVALID-REWARD)
    
    (let
      (
        (xp-with-multiplier (/ (* base-xp streak-mult global-xp-mult) u10000))
        (loot-with-multiplier (/ (* base-loot streak-mult global-loot-mult) u10000))
        (final-xp (calculate-health-adjusted-reward xp-with-multiplier health))
        (final-loot (calculate-health-adjusted-reward loot-with-multiplier health))
        (new-engagement (calculate-engagement-score (+ current-daily-count u1) user-streak))
        (reward-id (default-to u0 (get nonce (map-get? reward-nonce { user: user }))))
      )
      (map-set user-rewards
        { user: user }
        {
          total-xp-earned: (+ (get total-xp-earned user-data) final-xp),
          total-loot-earned: (+ (get total-loot-earned user-data) final-loot),
          last-reward-block: stacks-block-height,
          daily-quest-count: (+ current-daily-count u1),
          last-reset-block: (if should-reset stacks-block-height (get last-reset-block user-data)),
          engagement-score: new-engagement,
          streak-multiplier: streak-mult
        }
      )
      
      (map-set reward-history
        { user: user, reward-id: (+ reward-id u1) }
        {
          xp-amount: final-xp,
          loot-amount: final-loot,
          multiplier-applied: streak-mult,
          block-height: stacks-block-height,
          quest-id: quest-id
        }
      )
      
      (map-set reward-nonce
        { user: user }
        { nonce: (+ reward-id u1) }
      )
      
      (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) u1))
      (ok { xp: final-xp, loot: final-loot, multiplier: streak-mult })
    )
  )
)

(define-public (set-cooldown (user principal) (blocks uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set user-cooldowns
      { user: user }
      { last-claim: stacks-block-height, cooldown-until: (+ stacks-block-height blocks) }
    )
    (ok true)
  )
)

(define-public (adjust-global-multipliers (xp-mult uint) (loot-mult uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= xp-mult u50) (<= xp-mult u200)) ERR-INVALID-MULTIPLIER)
    (asserts! (and (>= loot-mult u50) (<= loot-mult u200)) ERR-INVALID-MULTIPLIER)
    (var-set global-xp-multiplier xp-mult)
    (var-set global-loot-multiplier loot-mult)
    (ok true)
  )
)

(define-public (update-health-score (new-score uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (and (>= new-score u0) (<= new-score u200)) ERR-INVALID-MULTIPLIER)
    (var-set health-score new-score)
    (ok true)
  )
)

(define-public (reset-daily-count (user principal))
  (let
    (
      (user-data (unwrap! (map-get? user-rewards { user: user }) ERR-USER-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender user) ERR-NOT-AUTHORIZED)
    (asserts! (should-reset-daily-count (get last-reset-block user-data) stacks-block-height) ERR-COOLDOWN-ACTIVE)
    
    (map-set user-rewards
      { user: user }
      (merge user-data {
        daily-quest-count: u0,
        last-reset-block: stacks-block-height
      })
    )
    (ok true)
  )
)

;; Read-Only Functions
(define-read-only (get-user-rewards (user principal))
  (ok (map-get? user-rewards { user: user }))
)

(define-read-only (get-reward-history (user principal) (reward-id uint))
  (ok (map-get? reward-history { user: user, reward-id: reward-id }))
)

(define-read-only (get-global-multipliers)
  (ok { xp: (var-get global-xp-multiplier), loot: (var-get global-loot-multiplier) })
)

(define-read-only (get-health-score)
  (ok (var-get health-score))
)

(define-read-only (get-total-rewards-distributed)
  (ok (var-get total-rewards-distributed))
)

(define-read-only (get-user-cooldown (user principal))
  (ok (map-get? user-cooldowns { user: user }))
)

(define-read-only (get-daily-stats (date uint))
  (ok (map-get? daily-stats { date: date }))
)

(define-read-only (can-claim-reward (user principal))
  (ok (not (is-cooldown-active user)))
)

;; title: reward-balancing-engine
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


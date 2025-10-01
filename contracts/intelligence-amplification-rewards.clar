;; title: intelligence-amplification-rewards
;; version: 1.0.0
;; summary: Automated reward distribution system for cognitive contributions
;; description: Smart contract managing token distribution, contribution-based incentives, and performance multipliers

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u2001))
(define-constant ERR-INSUFFICIENT-BALANCE (err u2002))
(define-constant ERR-INVALID-AMOUNT (err u2003))
(define-constant ERR-REWARD-POOL-EMPTY (err u2004))
(define-constant ERR-CONTRIBUTION-NOT-FOUND (err u2005))
(define-constant ERR-ALREADY-CLAIMED (err u2006))
(define-constant ERR-STAKING-PERIOD-ACTIVE (err u2007))
(define-constant ERR-INVALID-MULTIPLIER (err u2008))
(define-constant ERR-GOVERNANCE-LOCKED (err u2009))

;; Token constants
(define-constant TOKEN-NAME "Intelligence Amplification Token")
(define-constant TOKEN-SYMBOL "IAT")
(define-constant TOKEN-DECIMALS u6)
(define-constant TOTAL-SUPPLY u1000000000000) ;; 1 million tokens with 6 decimals

;; Reward constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant BASE-REWARD-AMOUNT u1000000) ;; 1 IAT
(define-constant PERFORMANCE-MULTIPLIER-MAX u5000000) ;; 5x max
(define-constant STAKING-BONUS-RATE u1200) ;; 20% bonus for staking
(define-constant MIN-STAKE-PERIOD u144) ;; ~24 hours in blocks
(define-constant GOVERNANCE-QUORUM u600000000) ;; 60% of total supply
(define-constant REWARD-DECAY-RATE u9950) ;; 0.5% decay per epoch

;; Data variables
(define-data-var total-supply uint TOTAL-SUPPLY)
(define-data-var token-uri (optional (string-utf8 256)) none)
(define-data-var reward-pool-balance uint u100000000000) ;; 100k tokens
(define-data-var current-epoch uint u1)
(define-data-var epoch-start-block uint u1)
(define-data-var base-reward-rate uint BASE-REWARD-AMOUNT)
(define-data-var total-staked uint u0)
(define-data-var governance-active bool false)

;; Token balances
(define-map token-balances principal uint)

;; Reward tracking
(define-map contribution-rewards
  { contribution-id: uint }
  {
    participant: principal,
    base-reward: uint,
    performance-multiplier: uint,
    staking-bonus: uint,
    total-reward: uint,
    claimed: bool,
    claim-block: uint,
    epoch: uint
  }
)

;; Staking system
(define-map stakes
  { participant: principal }
  {
    amount: uint,
    stake-block: uint,
    unlock-block: uint,
    accumulated-rewards: uint,
    multiplier-level: uint,
    is-active: bool
  }
)

;; Performance metrics
(define-map performance-history
  { participant: principal, epoch: uint }
  {
    contributions-count: uint,
    average-score: uint,
    consistency-rating: uint,
    collaboration-bonus: uint,
    epoch-multiplier: uint
  }
)

;; Governance proposals
(define-map governance-proposals
  { proposal-id: uint }
  {
    proposer: principal,
    title: (string-ascii 64),
    description: (string-ascii 256),
    parameter-name: (string-ascii 32),
    new-value: uint,
    votes-for: uint,
    votes-against: uint,
    voting-end-block: uint,
    executed: bool
  }
)

;; Voting records
(define-map votes
  { proposal-id: uint, voter: principal }
  {
    vote: bool,
    voting-power: uint,
    block-height: uint
  }
)

;; Pool and distribution tracking
(define-map epoch-distributions
  { epoch: uint }
  {
    total-distributed: uint,
    participants-count: uint,
    average-reward: uint,
    pool-remaining: uint,
    distribution-complete: bool
  }
)

;; SIP-010 Implementation
(define-public (transfer (amount uint) (sender principal) (recipient principal) (memo (optional (buff 34))))
  (begin
    (asserts! (or (is-eq tx-sender sender) (is-eq contract-caller sender)) ERR-UNAUTHORIZED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (let ((sender-balance (get-balance sender)))
      (asserts! (>= sender-balance amount) ERR-INSUFFICIENT-BALANCE)
      (try! (ft-transfer? iat-token amount sender recipient))
      (print memo)
      (ok true)
    )
  )
)

(define-read-only (get-name)
  (ok TOKEN-NAME)
)

(define-read-only (get-symbol)
  (ok TOKEN-SYMBOL)
)

(define-read-only (get-decimals)
  (ok TOKEN-DECIMALS)
)

(define-read-only (get-balance (who principal))
  (default-to u0 (map-get? token-balances who))
)

(define-read-only (get-total-supply)
  (ok (var-get total-supply))
)

(define-read-only (get-token-uri)
  (ok (var-get token-uri))
)

;; Define the fungible token
(define-fungible-token iat-token)

;; Initialize token balances
(map-set token-balances CONTRACT-OWNER TOTAL-SUPPLY)

;; Public function: Calculate and distribute rewards
(define-public (distribute-contribution-reward (contribution-id uint) (participant principal) (base-score uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (> base-score u0) ERR-INVALID-AMOUNT)
    (asserts! (is-none (map-get? contribution-rewards {contribution-id: contribution-id})) ERR-ALREADY-CLAIMED)
    
    (let (
      (performance-mult (calculate-performance-multiplier participant base-score))
      (staking-bonus (calculate-staking-bonus participant))
      (base-reward (var-get base-reward-rate))
      (total-reward (+ (* base-reward (/ performance-mult u1000)) staking-bonus))
    )
      (asserts! (<= total-reward (var-get reward-pool-balance)) ERR-REWARD-POOL-EMPTY)
      
      (map-set contribution-rewards
        {contribution-id: contribution-id}
        {
          participant: participant,
          base-reward: base-reward,
          performance-multiplier: performance-mult,
          staking-bonus: staking-bonus,
          total-reward: total-reward,
          claimed: false,
          claim-block: u0,
          epoch: (var-get current-epoch)
        })
      
      (update-performance-metrics participant base-score)
      (var-set reward-pool-balance (- (var-get reward-pool-balance) total-reward))
      (ok total-reward)
    )
  )
)

;; Public function: Claim rewards
(define-public (claim-reward (contribution-id uint))
  (let (
    (reward-data (unwrap! (map-get? contribution-rewards {contribution-id: contribution-id}) ERR-CONTRIBUTION-NOT-FOUND))
    (participant (get participant reward-data))
  )
    (asserts! (is-eq tx-sender participant) ERR-UNAUTHORIZED)
    (asserts! (not (get claimed reward-data)) ERR-ALREADY-CLAIMED)
    
    (let ((reward-amount (get total-reward reward-data)))
      (try! (ft-mint? iat-token reward-amount participant))
      
      (map-set contribution-rewards
        {contribution-id: contribution-id}
        (merge reward-data {
          claimed: true,
          claim-block: stacks-block-height
        }))
      
      (map-set token-balances participant (+ (get-balance participant) reward-amount))
      (ok reward-amount)
    )
  )
)

;; Public function: Stake tokens for multipliers
(define-public (stake-tokens (amount uint) (duration-blocks uint))
  (begin
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (>= duration-blocks MIN-STAKE-PERIOD) ERR-INVALID-AMOUNT)
    (asserts! (>= (get-balance tx-sender) amount) ERR-INSUFFICIENT-BALANCE)
    
    (let (
      (current-stake (default-to {amount: u0, stake-block: u0, unlock-block: u0, accumulated-rewards: u0, multiplier-level: u0, is-active: false}
                                  (map-get? stakes {participant: tx-sender})))
      (new-unlock-block (+ stacks-block-height duration-blocks))
      (multiplier-level (calculate-staking-multiplier amount duration-blocks))
    )
      (asserts! (not (get is-active current-stake)) ERR-STAKING-PERIOD-ACTIVE)
      
      (try! (ft-burn? iat-token amount tx-sender))
      
      (map-set stakes
        {participant: tx-sender}
        {
          amount: amount,
          stake-block: stacks-block-height,
          unlock-block: new-unlock-block,
          accumulated-rewards: u0,
          multiplier-level: multiplier-level,
          is-active: true
        })
      
      (var-set total-staked (+ (var-get total-staked) amount))
      (map-set token-balances tx-sender (- (get-balance tx-sender) amount))
      (ok multiplier-level)
    )
  )
)

;; Public function: Unstake tokens
(define-public (unstake-tokens)
  (let (
    (stake-data (unwrap! (map-get? stakes {participant: tx-sender}) ERR-CONTRIBUTION-NOT-FOUND))
  )
    (asserts! (get is-active stake-data) ERR-CONTRIBUTION-NOT-FOUND)
    (asserts! (>= stacks-block-height (get unlock-block stake-data)) ERR-STAKING-PERIOD-ACTIVE)
    
    (let (
      (stake-amount (get amount stake-data))
      (accumulated-rewards (get accumulated-rewards stake-data))
      (total-return (+ stake-amount accumulated-rewards))
    )
      (try! (ft-mint? iat-token total-return tx-sender))
      
      (map-set stakes
        {participant: tx-sender}
        (merge stake-data {is-active: false}))
      
      (var-set total-staked (- (var-get total-staked) stake-amount))
      (map-set token-balances tx-sender (+ (get-balance tx-sender) total-return))
      (ok total-return)
    )
  )
)

;; Public function: Create governance proposal
(define-public (create-proposal (title (string-ascii 64)) (description (string-ascii 256)) (parameter (string-ascii 32)) (new-value uint))
  (let (
    (proposal-id (+ (var-get current-epoch) (get-balance tx-sender)))
    (voting-end (+ stacks-block-height u1008)) ;; ~1 week
  )
    (asserts! (>= (get-balance tx-sender) u1000000) ERR-UNAUTHORIZED) ;; Minimum 1 IAT to propose
    
    (map-set governance-proposals
      {proposal-id: proposal-id}
      {
        proposer: tx-sender,
        title: title,
        description: description,
        parameter-name: parameter,
        new-value: new-value,
        votes-for: u0,
        votes-against: u0,
        voting-end-block: voting-end,
        executed: false
      })
    
    (ok proposal-id)
  )
)

;; Public function: Vote on proposal
(define-public (vote-proposal (proposal-id uint) (support bool))
  (let (
    (proposal-data (unwrap! (map-get? governance-proposals {proposal-id: proposal-id}) ERR-CONTRIBUTION-NOT-FOUND))
    (voting-power (get-balance tx-sender))
    (stake-data (map-get? stakes {participant: tx-sender}))
  )
    (asserts! (> voting-power u0) ERR-UNAUTHORIZED)
    (asserts! (< stacks-block-height (get voting-end-block proposal-data)) ERR-GOVERNANCE-LOCKED)
    (asserts! (is-none (map-get? votes {proposal-id: proposal-id, voter: tx-sender})) ERR-ALREADY-CLAIMED)
    
    (let (
      (adjusted-power (if (is-some stake-data)
                         (/ (* voting-power u1200) u1000) ;; 20% bonus for stakers
                         voting-power))
      (new-votes-for (if support 
                        (+ (get votes-for proposal-data) adjusted-power)
                        (get votes-for proposal-data)))
      (new-votes-against (if (not support)
                           (+ (get votes-against proposal-data) adjusted-power)
                           (get votes-against proposal-data)))
    )
      (map-set votes
        {proposal-id: proposal-id, voter: tx-sender}
        {
          vote: support,
          voting-power: adjusted-power,
          block-height: stacks-block-height
        })
      
      (map-set governance-proposals
        {proposal-id: proposal-id}
        (merge proposal-data {
          votes-for: new-votes-for,
          votes-against: new-votes-against
        }))
      
      (ok adjusted-power)
    )
  )
)

;; Read-only functions
(define-read-only (get-contribution-reward (contribution-id uint))
  (map-get? contribution-rewards {contribution-id: contribution-id})
)

(define-read-only (get-stake-info (participant principal))
  (map-get? stakes {participant: participant})
)

(define-read-only (get-performance-metrics (participant principal) (epoch uint))
  (map-get? performance-history {participant: participant, epoch: epoch})
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? governance-proposals {proposal-id: proposal-id})
)

(define-read-only (get-system-stats)
  {
    total-supply: (var-get total-supply),
    reward-pool: (var-get reward-pool-balance),
    current-epoch: (var-get current-epoch),
    total-staked: (var-get total-staked),
    base-reward-rate: (var-get base-reward-rate)
  }
)

;; Private function: Calculate performance multiplier
(define-private (calculate-performance-multiplier (participant principal) (base-score uint))
  (let (
    (current-epoch-val (var-get current-epoch))
    (history (map-get? performance-history {participant: participant, epoch: current-epoch-val}))
  )
    (match history
      metrics-data
        (let (
          (avg-score (get average-score metrics-data))
          (consistency (get consistency-rating metrics-data))
          (collaboration (get collaboration-bonus metrics-data))
        )
          (let ((calculated-multiplier (+ u1000 ;; Base 1x
                                          (* (/ base-score u100) u10) ;; Score component
                                          (* consistency u5) ;; Consistency bonus
                                          collaboration))) ;; Collaboration bonus
            (if (> calculated-multiplier u5000) u5000 calculated-multiplier))) ;; Max 5x multiplier
      u1000 ;; Default 1x for new participants
    )
  )
)

;; Private function: Calculate staking bonus
(define-private (calculate-staking-bonus (participant principal))
  (match (map-get? stakes {participant: participant})
    stake-data
      (if (get is-active stake-data)
          (let (
            (stake-amount (get amount stake-data))
            (multiplier (get multiplier-level stake-data))
          )
            (/ (* stake-amount multiplier) u10000))
          u0)
    u0
  )
)

;; Private function: Calculate staking multiplier
(define-private (calculate-staking-multiplier (amount uint) (duration uint))
  (let (
    (amount-factor (/ amount u1000000)) ;; Per IAT staked
    (duration-factor (/ duration MIN-STAKE-PERIOD)) ;; Duration bonus
  )
    (let ((calculated-multiplier (+ u1000 (* amount-factor u100) (* duration-factor u50))))
      (if (> calculated-multiplier u2000) u2000 calculated-multiplier)) ;; Max 2x multiplier
  )
)

;; Private function: Update performance metrics
(define-private (update-performance-metrics (participant principal) (score uint))
  (let (
    (current-epoch-val (var-get current-epoch))
    (current-metrics (default-to {contributions-count: u0, average-score: u0, consistency-rating: u0, collaboration-bonus: u0, epoch-multiplier: u1000}
                                  (map-get? performance-history {participant: participant, epoch: current-epoch-val})))
    (new-count (+ (get contributions-count current-metrics) u1))
    (new-average (/ (+ (* (get average-score current-metrics) (get contributions-count current-metrics)) score) new-count))
    (consistency (calculate-consistency-rating participant score))
  )
    (map-set performance-history
      {participant: participant, epoch: current-epoch-val}
      {
        contributions-count: new-count,
        average-score: new-average,
        consistency-rating: consistency,
        collaboration-bonus: (get collaboration-bonus current-metrics),
        epoch-multiplier: (calculate-epoch-multiplier new-average consistency)
      })
    true
  )
)

;; Private function: Calculate consistency rating
(define-private (calculate-consistency-rating (participant principal) (current-score uint))
  (let (
    (epoch-metrics (map-get? performance-history {participant: participant, epoch: (var-get current-epoch)}))
  )
    (match epoch-metrics
      data
        (let (
          (avg-score (get average-score data))
          (variance (if (> current-score avg-score)
                       (- current-score avg-score)
                       (- avg-score current-score)))
        )
          (let ((calculated-consistency (- u1000 (* variance u10))))
            (if (< calculated-consistency u100) u100 calculated-consistency)))
      u500 ;; Default consistency for new participants
    )
  )
)

;; Private function: Calculate epoch multiplier
(define-private (calculate-epoch-multiplier (average-score uint) (consistency uint))
  (let (
    (combined-score (/ (+ (* average-score u7) (* consistency u3)) u10))
  )
    (+ u1000 (/ combined-score u10))
  )
)


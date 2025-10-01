;; title: cognitive-contribution-oracle
;; version: 1.0.0
;; summary: Brain activity monitoring and AI model integration for cognitive contribution measurement
;; description: Oracle contract that measures, validates, and tracks cognitive contributions in the collective intelligence network

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u1001))
(define-constant ERR-INVALID-CONTRIBUTION (err u1002))
(define-constant ERR-PARTICIPANT-NOT-FOUND (err u1003))
(define-constant ERR-INVALID-METRICS (err u1004))
(define-constant ERR-SESSION-EXPIRED (err u1005))
(define-constant ERR-INSUFFICIENT-DATA (err u1006))
(define-constant ERR-CALIBRATION-FAILED (err u1007))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MIN-CONTRIBUTION-THRESHOLD u100)
(define-constant MAX-CONTRIBUTION-SCORE u10000)
(define-constant SESSION-TIMEOUT-BLOCKS u144) ;; ~24 hours
(define-constant CALIBRATION-SAMPLES u10)
(define-constant QUALITY-THRESHOLD u750)

;; Data variables
(define-data-var total-participants uint u0)
(define-data-var total-contributions uint u0)
(define-data-var network-baseline uint u1000)
(define-data-var oracle-status bool true)
(define-data-var last-calibration-block uint u0)

;; Participant profile structure
(define-map participants
  { participant: principal }
  {
    cognitive-score: uint,
    total-contributions: uint,
    last-active-block: uint,
    calibration-complete: bool,
    baseline-metrics: uint,
    reputation-score: uint,
    session-count: uint,
    quality-rating: uint
  }
)

;; Cognitive contribution records
(define-map contributions
  { contribution-id: uint }
  {
    participant: principal,
    timestamp: uint,
    cognitive-load: uint,
    attention-score: uint,
    creativity-index: uint,
    problem-complexity: uint,
    collaboration-factor: uint,
    validation-status: (string-ascii 20),
    ai-integration-score: uint,
    final-score: uint
  }
)

;; Session tracking
(define-map active-sessions
  { participant: principal }
  {
    session-id: uint,
    start-block: uint,
    current-score: uint,
    measurements-count: uint,
    is-active: bool
  }
)

;; Brain activity measurements
(define-map brain-metrics
  { participant: principal, measurement-id: uint }
  {
    alpha-waves: uint,
    beta-waves: uint,
    gamma-waves: uint,
    focus-index: uint,
    stress-level: uint,
    cognitive-load: uint,
    timestamp: uint
  }
)

;; AI model integration data
(define-map ai-integration
  { model-id: (string-ascii 64) }
  {
    accuracy-score: uint,
    processing-time: uint,
    integration-quality: uint,
    last-updated: uint,
    is-active: bool
  }
)

;; Public function: Register new participant
(define-public (register-participant)
  (let 
    ((participant tx-sender))
    (asserts! (is-none (map-get? participants {participant: participant})) ERR-UNAUTHORIZED)
    (map-set participants 
      {participant: participant}
      {
        cognitive-score: u0,
        total-contributions: u0,
        last-active-block: stacks-block-height,
        calibration-complete: false,
        baseline-metrics: u0,
        reputation-score: u1000,
        session-count: u0,
        quality-rating: u500
      })
    (var-set total-participants (+ (var-get total-participants) u1))
    (ok participant)
  )
)

;; Public function: Start cognitive session
(define-public (start-session)
  (let 
    ((participant tx-sender)
     (session-id (+ (var-get total-contributions) u1)))
    (asserts! (is-some (map-get? participants {participant: participant})) ERR-PARTICIPANT-NOT-FOUND)
    (map-set active-sessions
      {participant: participant}
      {
        session-id: session-id,
        start-block: stacks-block-height,
        current-score: u0,
        measurements-count: u0,
        is-active: true
      })
    (ok session-id)
  )
)

;; Public function: Record brain activity measurement
(define-public (record-brain-metrics (alpha uint) (beta uint) (gamma uint) (focus uint) (stress uint) (load uint))
  (let 
    ((participant tx-sender)
     (session-data (unwrap! (map-get? active-sessions {participant: participant}) ERR-PARTICIPANT-NOT-FOUND))
     (measurement-id (+ (get measurements-count session-data) u1)))
    (asserts! (get is-active session-data) ERR-SESSION-EXPIRED)
    (asserts! (<= (- stacks-block-height (get start-block session-data)) SESSION-TIMEOUT-BLOCKS) ERR-SESSION-EXPIRED)
    (asserts! (and (> alpha u0) (> beta u0) (> gamma u0)) ERR-INVALID-METRICS)
    
    (map-set brain-metrics
      {participant: participant, measurement-id: measurement-id}
      {
        alpha-waves: alpha,
        beta-waves: beta,
        gamma-waves: gamma,
        focus-index: focus,
        stress-level: stress,
        cognitive-load: load,
        timestamp: stacks-block-height
      })
    
    (map-set active-sessions
      {participant: participant}
      {session-id: (get session-id session-data),
       start-block: (get start-block session-data),
       current-score: (get current-score session-data),
       measurements-count: measurement-id,
       is-active: true})
    
    (ok measurement-id)
  )
)

;; Public function: Submit cognitive contribution
(define-public (submit-contribution (cognitive-load uint) (attention uint) (creativity uint) (complexity uint) (collaboration uint))
  (let 
    ((participant tx-sender)
     (contribution-id (+ (var-get total-contributions) u1))
     (participant-data (unwrap! (map-get? participants {participant: participant}) ERR-PARTICIPANT-NOT-FOUND))
     (session-data (unwrap! (map-get? active-sessions {participant: participant}) ERR-PARTICIPANT-NOT-FOUND)))
    
    (asserts! (get is-active session-data) ERR-SESSION-EXPIRED)
    (asserts! (> (get measurements-count session-data) u0) ERR-INSUFFICIENT-DATA)
    (asserts! (and (>= cognitive-load MIN-CONTRIBUTION-THRESHOLD) 
                   (>= attention MIN-CONTRIBUTION-THRESHOLD)
                   (>= creativity u1)) ERR-INVALID-CONTRIBUTION)
    
    (let ((ai-score (calculate-ai-integration-score participant))
          (final-score (calculate-contribution-score cognitive-load attention creativity complexity collaboration)))
      
      (map-set contributions
        {contribution-id: contribution-id}
        {
          participant: participant,
          timestamp: stacks-block-height,
          cognitive-load: cognitive-load,
          attention-score: attention,
          creativity-index: creativity,
          problem-complexity: complexity,
          collaboration-factor: collaboration,
          validation-status: "pending",
          ai-integration-score: ai-score,
          final-score: final-score
        })
      
      (update-participant-metrics participant final-score)
      (var-set total-contributions contribution-id)
      (ok contribution-id)
    )
  )
)

;; Public function: Validate contribution
(define-public (validate-contribution (contribution-id uint) (validation-result (string-ascii 20)))
  (let 
    ((contribution-data (unwrap! (map-get? contributions {contribution-id: contribution-id}) ERR-INVALID-CONTRIBUTION)))
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER) (is-eq tx-sender (get participant contribution-data))) ERR-UNAUTHORIZED)
    
    (map-set contributions
      {contribution-id: contribution-id}
      (merge contribution-data {validation-status: validation-result}))
    
    (if (is-eq validation-result "validated")
      (update-network-baseline (get final-score contribution-data))
      true)
    
    (ok true)
  )
)

;; Read-only function: Get participant profile
(define-read-only (get-participant-profile (participant principal))
  (map-get? participants {participant: participant})
)

;; Read-only function: Get contribution details
(define-read-only (get-contribution (contribution-id uint))
  (map-get? contributions {contribution-id: contribution-id})
)

;; Read-only function: Get active session
(define-read-only (get-active-session (participant principal))
  (map-get? active-sessions {participant: participant})
)

;; Read-only function: Get brain metrics
(define-read-only (get-brain-metrics (participant principal) (measurement-id uint))
  (map-get? brain-metrics {participant: participant, measurement-id: measurement-id})
)

;; Read-only function: Get network statistics
(define-read-only (get-network-stats)
  {
    total-participants: (var-get total-participants),
    total-contributions: (var-get total-contributions),
    network-baseline: (var-get network-baseline),
    oracle-status: (var-get oracle-status)
  }
)

;; Private function: Calculate contribution score
(define-private (calculate-contribution-score (cognitive uint) (attention uint) (creativity uint) (complexity uint) (collaboration uint))
  (let 
    ((base-score (+ (* cognitive u3) (* attention u2) (* creativity u2)))
     (complexity-bonus (* complexity u1))
     (collaboration-bonus (* collaboration u1))
     (total-score (+ base-score complexity-bonus collaboration-bonus)))
    (if (> total-score MAX-CONTRIBUTION-SCORE)
        MAX-CONTRIBUTION-SCORE
        total-score)
  )
)

;; Private function: Calculate AI integration score
(define-private (calculate-ai-integration-score (participant principal))
  (let 
    ((participant-data (unwrap-panic (map-get? participants {participant: participant})))
     (reputation (get reputation-score participant-data))
     (quality (get quality-rating participant-data)))
    (/ (+ (* reputation u6) (* quality u4)) u10)
  )
)

;; Private function: Update participant metrics
(define-private (update-participant-metrics (participant principal) (score uint))
  (let 
    ((current-data (unwrap-panic (map-get? participants {participant: participant})))
     (new-total (+ (get total-contributions current-data) u1))
     (new-cognitive-score (/ (+ (* (get cognitive-score current-data) (get total-contributions current-data)) score) new-total))
     (new-reputation (calculate-reputation-update (get reputation-score current-data) score))
     (new-quality (calculate-quality-update (get quality-rating current-data) score)))
    
    (map-set participants
      {participant: participant}
      (merge current-data {
        cognitive-score: new-cognitive-score,
        total-contributions: new-total,
        last-active-block: stacks-block-height,
        reputation-score: new-reputation,
        quality-rating: new-quality
      }))
    true
  )
)

;; Private function: Update network baseline
(define-private (update-network-baseline (score uint))
  (let 
    ((current-baseline (var-get network-baseline))
     (total-contribs (var-get total-contributions))
     (new-baseline (/ (+ (* current-baseline (- total-contribs u1)) score) total-contribs)))
    (var-set network-baseline new-baseline)
    true
  )
)

;; Private function: Calculate reputation update
(define-private (calculate-reputation-update (current-rep uint) (score uint))
  (let 
    ((baseline (var-get network-baseline))
     (performance-ratio (/ (* score u1000) baseline)))
    (if (> performance-ratio u1000)
        (if (> (+ current-rep u50) u2000) u2000 (+ current-rep u50))
        (if (< (- current-rep u25) u500) u500 (- current-rep u25)))
  )
)

;; Private function: Calculate quality update
(define-private (calculate-quality-update (current-quality uint) (score uint))
  (let 
    ((quality-threshold QUALITY-THRESHOLD)
     (adjustment (/ score u100)))
    (if (> score quality-threshold)
        (if (> (+ current-quality adjustment) u1000) u1000 (+ current-quality adjustment))
        (if (< (- current-quality (/ adjustment u2)) u100) u100 (- current-quality (/ adjustment u2))))
  )
)

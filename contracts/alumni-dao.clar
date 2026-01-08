;; Cross-Border School Alumni Funding DAO
;; A single-contract, STX-based funding and voting system for school projects.
;; - Alumni abroad fund proposals and vote digitally.
;; - No traits and no cross-contract calls.
;; - Simple, transparent logic with STX held in-contract until approval.

;; --------------------
;; Errors
;; --------------------
(define-constant ERR-NO-ADMIN u100)
(define-constant ERR-UNAUTHORIZED u101)
(define-constant ERR-INVALID-QUORUM u102)
(define-constant ERR-INVALID-PERIOD u103)
(define-constant ERR-NOT-ALUMNI u104)
(define-constant ERR-NOT-FOUND u105)
(define-constant ERR-FINALIZED u106)
(define-constant ERR-NOT-ENDED u107)
(define-constant ERR-ALREADY-VOTED u108)
(define-constant ERR-NO-CONTRIBUTION u109)
(define-constant ERR-APPROVED u111)
(define-constant ERR-CANCELED u112)
(define-constant ERR-ZERO-AMOUNT u113)
(define-constant ERR-GOAL-ZERO u114)
(define-constant ERR-NOT-PROPOSER u115)
(define-constant ERR-HAS-FUNDS u116)
(define-constant ERR-ONGOING u117)

;; --------------------
;; Configuration
;; --------------------
;; Optional admin. Must be initialized once with (init-admin).
(define-data-var admin (optional principal) none)

;; Default quorum (percentage 0-100). Example: 60 => 60% yes-weight required.
(define-data-var quorum uint u60)

;; Default voting period in blocks.
(define-data-var voting-period uint u144)

;; Incrementing proposal id counter.
(define-data-var next-id uint u1)

;; --------------------
;; Data structures
;; --------------------
;; Proposals keyed by id.
(define-map proposals
  { id: uint }
  {
    proposer: principal,
    beneficiary: principal,
    title: (string-utf8 64),
    description: (string-utf8 256),
    goal: uint,
    start-block: uint,
    end-block: uint,
    approved: bool,
    canceled: bool,
    finalized: bool,
    released: uint,
    total-contributed: uint,
    yes-weight: uint,
    no-weight: uint
  }
)

;; Alumni registry
(define-map alumni { who: principal } { active: bool })

;; Contribution per (proposal, contributor)
(define-map contributions { id: uint, who: principal } { amount: uint })

;; Vote flag per (proposal, voter)
(define-map voted { id: uint, who: principal } { flag: bool })

;; --------------------
;; Helpers
;; --------------------
(define-read-only (is-admin (p principal))
  (match (var-get admin)
    admin-p (is-eq p admin-p)
    false
  )
)

(define-read-only (admin-set?)
  (is-some (var-get admin))
)

(define-private (assert-admin)
  (begin
    (if (is-none (var-get admin)) (err ERR-NO-ADMIN)
      (if (is-eq (some tx-sender) (var-get admin)) (ok true) (err ERR-UNAUTHORIZED))
    )
  )
)

(define-read-only (is-alumni (p principal))
  (default-to false (get active (map-get? alumni { who: p })))
)

(define-read-only (contract-principal)
  (as-contract tx-sender)
)

(define-read-only (get-proposal (id uint))
  (map-get? proposals { id: id })
)

(define-read-only (get-contribution (id uint) (who principal))
  (default-to u0 (get amount (map-get? contributions { id: id, who: who })))
)

(define-read-only (get-params)
  { quorum: (var-get quorum), voting-period: (var-get voting-period), admin: (var-get admin) }
)

;; --------------------
;; Admin functions
;; --------------------
(define-public (init-admin)
  (if (is-none (var-get admin))
      (begin (var-set admin (some tx-sender)) (ok true))
      (err ERR-UNAUTHORIZED))
)

(define-public (set-admin (new principal))
  (begin
    (unwrap! (assert-admin) (err ERR-UNAUTHORIZED))
    (var-set admin (some new))
    (ok true)
  )
)

(define-public (set-alumni (who principal) (active bool))
  (begin
    (unwrap! (assert-admin) (err ERR-UNAUTHORIZED))
    (map-set alumni { who: who } { active: active })
    (ok active)
  )
)

(define-public (set-quorum (q uint))
  (begin
    (unwrap! (assert-admin) (err ERR-UNAUTHORIZED))
    (if (or (< q u1) (> q u100)) (err ERR-INVALID-QUORUM)
      (begin (var-set quorum q) (ok q))
    )
  )
)

(define-public (set-voting-period (blocks uint))
  (begin
    (unwrap! (assert-admin) (err ERR-UNAUTHORIZED))
    (if (is-eq blocks u0) (err ERR-INVALID-PERIOD)
      (begin (var-set voting-period blocks) (ok blocks))
    )
  )
)

;; --------------------
;; Proposal lifecycle
;; --------------------
(define-public (propose
    (title (string-utf8 64))
    (desc (string-utf8 256))
    (beneficiary principal)
    (goal uint)
    (period uint)  ;; 0 => use default
  )
  (begin
    (if (is-eq goal u0) (err ERR-GOAL-ZERO)
      (let
        (
          (id (var-get next-id))
          (dur (if (is-eq period u0) (var-get voting-period) period))
          (end dur)
        )
        (begin
          (map-set proposals { id: id }
            {
              proposer: tx-sender,
              beneficiary: beneficiary,
              title: title,
              description: desc,
              goal: goal,
              start-block: u0,
              end-block: end,
              approved: false,
              canceled: false,
              finalized: false,
              released: u0,
              total-contributed: u0,
              yes-weight: u0,
              no-weight: u0
            }
          )
          (var-set next-id (+ id u1))
          (ok id)
        )
      )
    )
  )
)

(define-public (cancel (id uint))
  (let ((p? (map-get? proposals { id: id })))
    (match p?
      p
      (begin
        (if (not (is-eq tx-sender (get proposer p))) (err ERR-UNAUTHORIZED)
          (if (get finalized p) (err ERR-FINALIZED)
            (if (not (is-eq (get total-contributed p) u0)) (err ERR-HAS-FUNDS)
              (begin
                (map-set proposals { id: id } (merge p { canceled: true }))
                (ok true)
              )
            )
          )
        )
      )
      (err ERR-NOT-FOUND)
    )
  )
)

;; --------------------
;; Funding and voting
;; --------------------
(define-public (contribute (id uint) (amount uint))
  (if (is-eq amount u0) (err ERR-ZERO-AMOUNT)
    (let ((p? (map-get? proposals { id: id })))
      (match p?
        p
        (if (or (get finalized p) (get canceled p)) (err ERR-FINALIZED)
          (let
            (
              (cp (as-contract tx-sender))
              (prev (default-to u0 (get amount (map-get? contributions { id: id, who: tx-sender }))))
              (new (+ prev amount))
              (new-total (+ (get total-contributed p) amount))
            )
            (begin
              (unwrap! (stx-transfer? amount tx-sender cp) (err ERR-ZERO-AMOUNT))
              (map-set contributions { id: id, who: tx-sender } { amount: new })
              (map-set proposals { id: id } (merge p { total-contributed: new-total }))
              (ok new)
            )
          )
        )
        (err ERR-NOT-FOUND)
      )
    )
  )
)

(define-public (vote (id uint) (approve bool))
  (let ((p? (map-get? proposals { id: id })))
    (match p?
      p
      (begin
        (if (or (get finalized p) (get canceled p)) (err ERR-FINALIZED)
          (if (not (is-alumni tx-sender)) (err ERR-NOT-ALUMNI)
            (let (
                  (has (is-some (map-get? voted { id: id, who: tx-sender })))
                  (power (default-to u0 (get amount (map-get? contributions { id: id, who: tx-sender }))))
                 )
              (if has (err ERR-ALREADY-VOTED)
                (if (is-eq power u0) (err ERR-NO-CONTRIBUTION)
                  (let (
                        (yes (get yes-weight p))
                        (no (get no-weight p))
                        (yes2 (if approve (+ yes power) yes))
                        (no2 (if approve no (+ no power)))
                       )
                    (begin
                      (map-set voted { id: id, who: tx-sender } { flag: true })
                      (map-set proposals { id: id } (merge p { yes-weight: yes2, no-weight: no2 }))
                      (ok approve)
                    )
                  )
                )
              )
            )
          )
        )
      )
      (err ERR-NOT-FOUND)
    )
  )
)

(define-public (finalize (id uint))
  (let ((p? (map-get? proposals { id: id })))
    (match p?
      p
      (begin
        (if (get finalized p) (err ERR-FINALIZED)
          (if (get canceled p) (err ERR-CANCELED)
            (let (
                  (total (get total-contributed p))
                  (yes (get yes-weight p))
                  (no (get no-weight p))
                  (q (var-get quorum))
                 )
              (let ((pass (and (>= (* yes u100) (* q total)) (>= yes no))))
                (if pass
                  (let (
                        (to-release (if (<= total (get goal p)) total (get goal p)))
                        (benef (get beneficiary p))
                       )
                    (begin
                      (unwrap! (as-contract (stx-transfer? to-release tx-sender benef)) (err ERR-ZERO-AMOUNT))
                      (map-set proposals { id: id } (merge p { finalized: true, approved: true, released: to-release }))
                      (ok true)
                    )
                  )
                  (begin
                    (map-set proposals { id: id } (merge p { finalized: true, approved: false }))
                    (ok false)
                  )
                )
              )
            )
          )
        )
      )
      (err ERR-NOT-FOUND)
    )
  )
)

(define-public (refund (id uint))
  (let
    (
      (p? (map-get? proposals { id: id }))
    )
    (match p?
      p
      (if (not (get finalized p)) (err ERR-ONGOING)
        (if (get approved p) (err ERR-APPROVED)
          (let ((amt (default-to u0 (get amount (map-get? contributions { id: id, who: tx-sender })))))
            (if (is-eq amt u0) (err ERR-NO-CONTRIBUTION)
              (let ((new-total (- (get total-contributed p) amt)))
                (begin
                  (map-delete contributions { id: id, who: tx-sender })
                  (map-set proposals { id: id } (merge p { total-contributed: new-total }))
                  (unwrap! (as-contract (stx-transfer? amt tx-sender tx-sender)) (err ERR-ZERO-AMOUNT))
                  (ok amt)
                )
              )
            )
          )
        )
      )
      (err ERR-NOT-FOUND)
    )
  )
)

;; --------------------
;; Views
;; --------------------
(define-read-only (get-votes (id uint))
  (let ((p? (map-get? proposals { id: id })))
    (match p? p { yes: (get yes-weight p), no: (get no-weight p) } { yes: u0, no: u0 })
  )
)

(define-read-only (get-status (id uint))
  (let ((p? (map-get? proposals { id: id })))
    (match p?
      p
      {
        exists: true,
        approved: (get approved p),
        finalized: (get finalized p),
        canceled: (get canceled p),
        start: (get start-block p),
        end: (get end-block p),
        goal: (get goal p),
        raised: (get total-contributed p),
        released: (get released p)
      }
      { exists: false, approved: false, finalized: false, canceled: false, start: u0, end: u0, goal: u0, raised: u0, released: u0 }
    )
  )
)

;; --------------------
;; Notes
;; --------------------
;; - Voting power is snapshotted at time of voting based on the contributor's
;;   contributed amount. Adding more funds after voting will not increase prior votes.
;; - Finalization releases up to the funding goal; excess stays in contract unless
;;   you extend the design. This keeps the core simple.
;; - Refunds are available only if a proposal is finalized and not approved.
;; - Admin must be set via init-admin exactly once, then can be updated with set-admin.
;; - No traits and no cross-contract calls: only native STX transfers are used.

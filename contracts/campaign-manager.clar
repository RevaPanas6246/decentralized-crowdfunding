;; campaign-manager contract
;; Creates campaigns, collects contributions, and automates refunds if goals aren't met

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-campaign-not-found (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-campaign-ended (err u104))
(define-constant err-campaign-active (err u105))
(define-constant err-goal-not-met (err u106))
(define-constant err-goal-met (err u107))
(define-constant err-already-claimed (err u108))
(define-constant err-no-contribution (err u109))
(define-constant err-invalid-deadline (err u110))
(define-constant err-already-refunded (err u111))

;; Campaign Status
(define-constant status-active u0)
(define-constant status-successful u1)
(define-constant status-failed u2)
(define-constant status-cancelled u3)

;; Data Variables
(define-data-var campaign-nonce uint u0)
(define-data-var total-campaigns uint u0)
(define-data-var total-funded-amount uint u0)

;; Data Maps
(define-map campaigns
    uint
    {
        creator: principal,
        title: (string-ascii 100),
        description: (string-ascii 500),
        goal-amount: uint,
        raised-amount: uint,
        deadline: uint,
        status: uint,
        created-at: uint,
        contributor-count: uint,
        funds-claimed: bool
    }
)

(define-map contributions
    { campaign-id: uint, contributor: principal }
    {
        amount: uint,
        contributed-at: uint,
        refunded: bool
    }
)

(define-map contributor-campaigns
    { contributor: principal, index: uint }
    uint
)

(define-map contributor-campaign-count
    principal
    uint
)

(define-map creator-campaigns
    { creator: principal, index: uint }
    uint
)

(define-map creator-campaign-count
    principal
    uint
)

;; Private Functions
(define-private (is-creator (campaign-id uint) (caller principal))
    (match (map-get? campaigns campaign-id)
        campaign-data (is-eq (get creator campaign-data) caller)
        false
    )
)

(define-private (is-campaign-ended (campaign-id uint))
    (match (map-get? campaigns campaign-id)
        campaign-data (>= stacks-block-height (get deadline campaign-data))
        false
    )
)

(define-private (is-goal-met (campaign-id uint))
    (match (map-get? campaigns campaign-id)
        campaign-data (>= (get raised-amount campaign-data) (get goal-amount campaign-data))
        false
    )
)

;; Public Functions

;; Create new campaign
(define-public (create-campaign
    (title (string-ascii 100))
    (description (string-ascii 500))
    (goal-amount uint)
    (duration uint)
)
    (let
        (
            (campaign-id (var-get campaign-nonce))
            (deadline (+ stacks-block-height duration))
            (creator-count (default-to u0 (map-get? creator-campaign-count tx-sender)))
        )
        (asserts! (> goal-amount u0) err-invalid-amount)
        (asserts! (> duration u0) err-invalid-deadline)
        
        (map-set campaigns campaign-id {
            creator: tx-sender,
            title: title,
            description: description,
            goal-amount: goal-amount,
            raised-amount: u0,
            deadline: deadline,
            status: status-active,
            created-at: stacks-block-height,
            contributor-count: u0,
            funds-claimed: false
        })
        
        ;; Update creator mapping
        (map-set creator-campaigns
            { creator: tx-sender, index: creator-count }
            campaign-id
        )
        (map-set creator-campaign-count tx-sender (+ creator-count u1))
        
        (var-set campaign-nonce (+ campaign-id u1))
        (var-set total-campaigns (+ (var-get total-campaigns) u1))
        (ok campaign-id)
    )
)

;; Contribute to campaign
(define-public (contribute (campaign-id uint) (amount uint))
    (let
        (
            (campaign (unwrap! (map-get? campaigns campaign-id) err-campaign-not-found))
            (existing-contribution (map-get? contributions { campaign-id: campaign-id, contributor: tx-sender }))
            (contributor-count (default-to u0 (map-get? contributor-campaign-count tx-sender)))
        )
        (asserts! (> amount u0) err-invalid-amount)
        (asserts! (is-eq (get status campaign) status-active) err-campaign-ended)
        (asserts! (< stacks-block-height (get deadline campaign)) err-campaign-ended)
        
        ;; Transfer STX to contract
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        
        ;; Update or create contribution
        (match existing-contribution
            existing
            (map-set contributions
                { campaign-id: campaign-id, contributor: tx-sender }
                (merge existing {
                    amount: (+ (get amount existing) amount)
                })
            )
            (begin
                (map-set contributions
                    { campaign-id: campaign-id, contributor: tx-sender }
                    {
                        amount: amount,
                        contributed-at: stacks-block-height,
                        refunded: false
                    }
                )
                ;; Update contributor mapping for new contributor
                (map-set contributor-campaigns
                    { contributor: tx-sender, index: contributor-count }
                    campaign-id
                )
                (map-set contributor-campaign-count tx-sender (+ contributor-count u1))
                ;; Increment contributor count
                (map-set campaigns campaign-id (merge campaign {
                    contributor-count: (+ (get contributor-count campaign) u1)
                }))
            )
        )
        
        ;; Update campaign raised amount
        (map-set campaigns campaign-id (merge campaign {
            raised-amount: (+ (get raised-amount campaign) amount)
        }))
        
        (var-set total-funded-amount (+ (var-get total-funded-amount) amount))
        (ok true)
    )
)

;; Claim funds (only if goal met)
(define-public (claim-funds (campaign-id uint))
    (let
        (
            (campaign (unwrap! (map-get? campaigns campaign-id) err-campaign-not-found))
        )
        (asserts! (is-creator campaign-id tx-sender) err-not-authorized)
        (asserts! (is-campaign-ended campaign-id) err-campaign-active)
        (asserts! (is-goal-met campaign-id) err-goal-not-met)
        (asserts! (not (get funds-claimed campaign)) err-already-claimed)
        
        ;; Transfer funds to creator
        (try! (as-contract (stx-transfer? (get raised-amount campaign) tx-sender (get creator campaign))))
        
        ;; Update campaign status
        (map-set campaigns campaign-id (merge campaign {
            status: status-successful,
            funds-claimed: true
        }))
        
        (ok true)
    )
)

;; Request refund (only if goal not met)
(define-public (request-refund (campaign-id uint))
    (let
        (
            (campaign (unwrap! (map-get? campaigns campaign-id) err-campaign-not-found))
            (contribution (unwrap! (map-get? contributions { campaign-id: campaign-id, contributor: tx-sender }) err-no-contribution))
        )
        (asserts! (is-campaign-ended campaign-id) err-campaign-active)
        (asserts! (not (is-goal-met campaign-id)) err-goal-met)
        (asserts! (not (get refunded contribution)) err-already-refunded)
        
        ;; Transfer refund to contributor
        (try! (as-contract (stx-transfer? (get amount contribution) tx-sender tx-sender)))
        
        ;; Mark contribution as refunded
        (map-set contributions
            { campaign-id: campaign-id, contributor: tx-sender }
            (merge contribution { refunded: true })
        )
        
        ;; Update campaign status if first refund
        (if (is-eq (get status campaign) status-active)
            (map-set campaigns campaign-id (merge campaign {
                status: status-failed
            }))
            true
        )
        
        (ok true)
    )
)

;; Cancel campaign (only creator, only if no contributions)
(define-public (cancel-campaign (campaign-id uint))
    (let
        (
            (campaign (unwrap! (map-get? campaigns campaign-id) err-campaign-not-found))
        )
        (asserts! (is-creator campaign-id tx-sender) err-not-authorized)
        (asserts! (is-eq (get status campaign) status-active) err-campaign-ended)
        (asserts! (is-eq (get raised-amount campaign) u0) err-invalid-amount)
        
        (map-set campaigns campaign-id (merge campaign {
            status: status-cancelled
        }))
        (ok true)
    )
)

;; Update campaign status (callable by anyone after deadline)
(define-public (finalize-campaign (campaign-id uint))
    (let
        (
            (campaign (unwrap! (map-get? campaigns campaign-id) err-campaign-not-found))
        )
        (asserts! (is-campaign-ended campaign-id) err-campaign-active)
        (asserts! (is-eq (get status campaign) status-active) err-campaign-ended)
        
        (if (is-goal-met campaign-id)
            (map-set campaigns campaign-id (merge campaign {
                status: status-successful
            }))
            (map-set campaigns campaign-id (merge campaign {
                status: status-failed
            }))
        )
        (ok true)
    )
)

;; Read-only Functions

(define-read-only (get-campaign (campaign-id uint))
    (map-get? campaigns campaign-id)
)

(define-read-only (get-contribution (campaign-id uint) (contributor principal))
    (map-get? contributions { campaign-id: campaign-id, contributor: contributor })
)

(define-read-only (get-campaign-progress (campaign-id uint))
    (match (map-get? campaigns campaign-id)
        campaign-data
        (ok {
            raised: (get raised-amount campaign-data),
            goal: (get goal-amount campaign-data),
            percentage: (/ (* (get raised-amount campaign-data) u100) (get goal-amount campaign-data)),
            time-left: (if (> (get deadline campaign-data) stacks-block-height)
                (- (get deadline campaign-data) stacks-block-height)
                u0
            ),
            status: (get status campaign-data)
        })
        err-campaign-not-found
    )
)

(define-read-only (is-campaign-successful (campaign-id uint))
    (ok (and
        (is-campaign-ended campaign-id)
        (is-goal-met campaign-id)
    ))
)

(define-read-only (get-creator-campaign (creator principal) (index uint))
    (map-get? creator-campaigns { creator: creator, index: index })
)

(define-read-only (get-creator-campaign-count (creator principal))
    (ok (default-to u0 (map-get? creator-campaign-count creator)))
)

(define-read-only (get-contributor-campaign (contributor principal) (index uint))
    (map-get? contributor-campaigns { contributor: contributor, index: index })
)

(define-read-only (get-contributor-campaign-count (contributor principal))
    (ok (default-to u0 (map-get? contributor-campaign-count contributor)))
)

(define-read-only (get-total-campaigns)
    (ok (var-get total-campaigns))
)

(define-read-only (get-total-funded-amount)
    (ok (var-get total-funded-amount))
)


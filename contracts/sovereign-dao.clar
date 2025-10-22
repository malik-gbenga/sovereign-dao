;; Title: SovereignDAO - Decentralized Governance for Bitcoin Layer 2
;;
;; Summary:
;; SovereignDAO empowers Bitcoin holders with trustless, on-chain governance
;; capabilities built natively on Stacks. This protocol enables democratic
;; decision-making, transparent treasury operations, and community-driven
;; fund allocation while maintaining Bitcoin's core principles of 
;; decentralization and censorship resistance.
;;
;; Description:
;; Built exclusively for the Stacks blockchain, SovereignDAO represents the
;; evolution of Bitcoin governance. The protocol introduces sophisticated
;; mechanisms for collective decision-making without sacrificing security or
;; decentralization. Members participate in proposal voting, delegate their
;; influence strategically, and receive proportional returns from successful
;; treasury investments. Advanced safety features including emergency controls,
;; configurable parameters, and multi-tier validation ensure the protocol
;; remains resilient under all conditions. SovereignDAO transforms how Bitcoin
;; communities coordinate, allocate resources, and build sustainable ecosystems
;; on Layer 2.
;;
;; Core Capabilities:
;; - On-chain voting with STX-backed voting power
;; - Flexible delegation for optimized governance participation
;; - Multi-signature emergency controls for critical situations
;; - Adaptive governance parameters for evolving requirements
;; - Proportional return distribution from treasury investments
;; - Time-locked proposal execution for security
;; - Complete transparency with immutable audit trails
;; - Anti-plutocracy mechanisms for fair representation
;;

;; ERROR CODES

(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ALREADY-VOTED (err u101))
(define-constant ERR-PROPOSAL-EXPIRED (err u102))
(define-constant ERR-INSUFFICIENT-FUNDS (err u103))
(define-constant ERR-INVALID-AMOUNT (err u104))
(define-constant ERR-PROPOSAL-NOT-ACTIVE (err u105))
(define-constant ERR-QUORUM-NOT-REACHED (err u106))
(define-constant ERR-NO-DELEGATE (err u110))
(define-constant ERR-INVALID-DELEGATE (err u111))
(define-constant ERR-EMERGENCY-ACTIVE (err u112))
(define-constant ERR-NOT-EMERGENCY (err u113))
(define-constant ERR-INVALID-PARAMETER (err u114))
(define-constant ERR-NO-RETURNS (err u115))

;; STATE VARIABLES

(define-data-var dao-admin principal tx-sender)
(define-data-var minimum-quorum uint u500)           ;; 50% in basis points
(define-data-var voting-period uint u144)             ;; ~1 day in blocks
(define-data-var proposal-count uint u0)
(define-data-var treasury-balance uint u0)
(define-data-var emergency-state bool false)

;; GOVERNANCE CONFIGURATION

(define-data-var dao-parameters
    {
        proposal-fee: uint,
        min-proposal-amount: uint,
        max-proposal-amount: uint,
        voting-delay: uint,
        voting-period: uint,
        timelock-period: uint,
        quorum-threshold: uint,
        super-majority: uint
    }
    {
        proposal-fee: u100000,              ;; 0.1 STX submission fee
        min-proposal-amount: u1000000,      ;; 1 STX minimum
        max-proposal-amount: u1000000000,   ;; 1000 STX maximum
        voting-delay: u100,                 ;; blocks before voting opens
        voting-period: u144,                ;; ~1 day voting window
        timelock-period: u72,               ;; ~12 hours execution delay
        quorum-threshold: u500,             ;; 50% participation required
        super-majority: u667                ;; 66.7% approval threshold
    }
)

;; DATA STRUCTURES

;; Member Registry
(define-map members 
    principal 
    {
        voting-power: uint,
        joined-block: uint,
        total-contributed: uint,
        last-withdrawal: uint
    }
)

;; Proposal Storage
(define-map proposals 
    uint 
    {
        id: uint,
        proposer: principal,
        title: (string-ascii 100),
        description: (string-utf8 1000),
        amount: uint,
        target: principal,
        start-block: uint,
        end-block: uint,
        yes-votes: uint,
        no-votes: uint,
        status: (string-ascii 20),
        executed: bool
    }
)

;; Vote Records
(define-map votes 
    {proposal-id: uint, voter: principal} 
    {
        amount: uint,
        support: bool
    }
)

;; Emergency Admin Registry
(define-map emergency-admins principal bool)

;; Delegation System
(define-map delegations
    principal
    {
        delegate: principal,
        amount: uint,
        expiry: uint
    }
)

;; Return Distribution Pools
(define-map return-pools
    uint
    {
        total-amount: uint,
        distributed-amount: uint,
        distribution-start: uint,
        distribution-end: uint,
        claims: (list 200 principal)
    }
)

;; Claim Tracking
(define-map member-claims
    {member: principal, pool-id: uint}
    {
        amount: uint,
        claimed: bool
    }
)

;; EMERGENCY CONTROLS

(define-public (set-emergency-state (state bool))
    (begin
        (asserts! (is-emergency-admin tx-sender) ERR-NOT-AUTHORIZED)
        (var-set emergency-state state)
        (ok true)
    )
)

(define-public (add-emergency-admin (admin principal))
    (begin
        (asserts! (is-eq tx-sender (var-get dao-admin)) ERR-NOT-AUTHORIZED)
        (asserts! (not (is-eq admin (as-contract tx-sender))) ERR-INVALID-PARAMETER)
        (map-set emergency-admins admin true)
        (ok true)
    )
)

;; DELEGATION MECHANISM

(define-public (delegate-votes (delegate-to principal) (amount uint) (expiry uint))
    (let
        (
            (caller tx-sender)
            (member-info (unwrap! (get-member-info caller) ERR-NOT-AUTHORIZED))
        )
        (asserts! (not (is-eq delegate-to caller)) ERR-INVALID-DELEGATE)
        (asserts! (is-some (get-member-info delegate-to)) ERR-INVALID-DELEGATE)
        (asserts! (>= (get voting-power member-info) amount) ERR-INSUFFICIENT-FUNDS)
        (asserts! (> expiry stacks-block-height) ERR-INVALID-PARAMETER)
        
        (map-set delegations
            caller
            {
                delegate: delegate-to,
                amount: amount,
                expiry: expiry
            }
        )
        
        (map-set members
            caller
            (merge member-info {
                voting-power: (- (get voting-power member-info) amount)
            })
        )
        (ok true)
    )
)
;; CityFi Token - Blockchain Local Economy Token
;; A comprehensive smart contract for strengthening city trade ecosystems
;; Features: Token minting, local business rewards, loyalty programs, community governance

;; =============================================================================
;; CONSTANTS AND ERROR CODES
;; =============================================================================

;; Token constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant TOKEN_NAME "CityFi Token")
(define-constant TOKEN_SYMBOL "CITY")
(define-constant TOKEN_DECIMALS u8)
(define-constant INITIAL_SUPPLY u1000000000) ;; 1 billion tokens with 8 decimals
(define-constant MAX_SUPPLY u10000000000) ;; 10 billion max supply

;; Error codes
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_BALANCE (err u101))
(define-constant ERR_TRANSFER_FAILED (err u102))
(define-constant ERR_MINT_LIMIT_EXCEEDED (err u103))
(define-constant ERR_BUSINESS_NOT_VERIFIED (err u104))
(define-constant ERR_INVALID_AMOUNT (err u105))
(define-constant ERR_ALREADY_EXISTS (err u106))
(define-constant ERR_NOT_FOUND (err u107))
(define-constant ERR_EXPIRED (err u108))
(define-constant ERR_ALREADY_CLAIMED (err u109))
(define-constant ERR_INSUFFICIENT_STAKE (err u110))

;; Business verification levels
(define-constant BUSINESS_UNVERIFIED u0)
(define-constant BUSINESS_BASIC u1)
(define-constant BUSINESS_PREMIUM u2)
(define-constant BUSINESS_COMMUNITY_PARTNER u3)

;; Reward multipliers (basis points, 10000 = 100%)
(define-constant BASIC_REWARD_MULTIPLIER u100)     ;; 1%
(define-constant PREMIUM_REWARD_MULTIPLIER u200)   ;; 2%
(define-constant PARTNER_REWARD_MULTIPLIER u300)   ;; 3%

;; =============================================================================
;; DATA MAPS AND VARIABLES
;; =============================================================================

;; Token balances
(define-map token-balances principal uint)
(define-map token-allowances {owner: principal, spender: principal} uint)

;; Total supply tracking
(define-data-var total-supply uint u0)
(define-data-var circulating-supply uint u0)

;; Business registry
(define-map businesses 
  principal
  {
    name: (string-ascii 100),
    category: (string-ascii 50),
    verification-level: uint,
    registration-block: uint,
    total-rewards-issued: uint,
    active: bool
  }
)

;; Local economy metrics
(define-map user-stats
  principal
  {
    total-spent: uint,
    total-earned: uint,
    loyalty-points: uint,
    last-activity-block: uint,
    preferred-businesses: (list 10 principal)
  }
)

;; Loyalty programs
(define-map loyalty-programs
  {business: principal, program-id: uint}
  {
    name: (string-ascii 100),
    reward-rate: uint, ;; tokens per unit spent
    minimum-spend: uint,
    expiry-block: uint,
    active: bool,
    total-participants: uint
  }
)

;; Community governance
(define-map governance-proposals
  uint
  {
    proposer: principal,
    title: (string-ascii 200),
    description: (string-ascii 500),
    votes-for: uint,
    votes-against: uint,
    expiry-block: uint,
    executed: bool,
    proposal-type: uint ;; 1=mint, 2=burn, 3=parameter-change
  }
)

(define-map user-votes {user: principal, proposal-id: uint} bool)
(define-data-var proposal-counter uint u0)

;; City economy rewards pool
(define-data-var rewards-pool uint u0)
(define-data-var community-treasury uint u0)

;; Staking for governance participation
(define-map user-stakes principal uint)
(define-data-var total-staked uint u0)
(define-data-var minimum-stake-for-voting uint u10000) ;; 100 CITY tokens

;; =============================================================================
;; PRIVATE FUNCTIONS
;; =============================================================================

(define-private (get-balance (user principal))
  (default-to u0 (map-get? token-balances user))
)

(define-private (set-balance (user principal) (new-balance uint))
  (map-set token-balances user new-balance)
)

(define-private (calculate-loyalty-reward (amount uint) (business principal))
  (let (
    (business-info (map-get? businesses business))
    (verification-level (get verification-level (unwrap! business-info u0)))
  )
    (if (is-eq verification-level BUSINESS_BASIC)
      (/ (* amount BASIC_REWARD_MULTIPLIER) u10000)
      (if (is-eq verification-level BUSINESS_PREMIUM)
        (/ (* amount PREMIUM_REWARD_MULTIPLIER) u10000)
        (if (is-eq verification-level BUSINESS_COMMUNITY_PARTNER)
          (/ (* amount PARTNER_REWARD_MULTIPLIER) u10000)
          u0
        )
      )
    )
  )
)

(define-private (update-user-activity (user principal) (amount uint) (business principal))
  (let (
    (current-stats (default-to 
      {total-spent: u0, total-earned: u0, loyalty-points: u0, 
       last-activity-block: u0, preferred-businesses: (list)}
      (map-get? user-stats user)
    ))
  )
    (map-set user-stats user
      (merge current-stats {
        total-spent: (+ (get total-spent current-stats) amount),
        last-activity-block: stacks-block-height,
        loyalty-points: (+ (get loyalty-points current-stats) (/ amount u100))
      })
    )
    (ok true)
  )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - TOKEN OPERATIONS
;; =============================================================================

(define-public (initialize)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set total-supply INITIAL_SUPPLY)
    (var-set circulating-supply INITIAL_SUPPLY)
    (set-balance CONTRACT_OWNER INITIAL_SUPPLY)
    (ok true)
  )
)

(define-public (transfer (amount uint) (recipient principal))
  (let (
    (sender-balance (get-balance tx-sender))
  )
    (asserts! (>= sender-balance amount) ERR_INSUFFICIENT_BALANCE)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    
    (set-balance tx-sender (- sender-balance amount))
    (set-balance recipient (+ (get-balance recipient) amount))
    
    (print {action: "transfer", sender: tx-sender, recipient: recipient, amount: amount})
    (ok true)
  )
)

(define-public (mint (amount uint) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (<= (+ (var-get total-supply) amount) MAX_SUPPLY) ERR_MINT_LIMIT_EXCEEDED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    
    (var-set total-supply (+ (var-get total-supply) amount))
    (var-set circulating-supply (+ (var-get circulating-supply) amount))
    (set-balance recipient (+ (get-balance recipient) amount))
    
    (print {action: "mint", recipient: recipient, amount: amount})
    (ok true)
  )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - BUSINESS OPERATIONS
;; =============================================================================

(define-public (register-business (name (string-ascii 100)) (category (string-ascii 50)))
  (begin
    (asserts! (is-none (map-get? businesses tx-sender)) ERR_ALREADY_EXISTS)
    (asserts! (> (len name) u0) ERR_INVALID_AMOUNT)
    
    (map-set businesses tx-sender {
      name: name,
      category: category,
      verification-level: BUSINESS_UNVERIFIED,
      registration-block: stacks-block-height,
      total-rewards-issued: u0,
      active: true
    })
    
    (print {action: "business-registered", business: tx-sender, name: name, category: category})
    (ok true)
  )
)

(define-public (verify-business (business principal) (verification-level uint))
  (let (
    (business-info (unwrap! (map-get? businesses business) ERR_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (<= verification-level BUSINESS_COMMUNITY_PARTNER) ERR_INVALID_AMOUNT)
    
    (map-set businesses business
      (merge business-info {verification-level: verification-level})
    )
    
    (print {action: "business-verified", business: business, level: verification-level})
    (ok true)
  )
)

(define-public (process-local-purchase (customer principal) (amount uint))
  (let (
    (business-info (unwrap! (map-get? businesses tx-sender) ERR_BUSINESS_NOT_VERIFIED))
    (customer-balance (get-balance customer))
    (reward-amount (calculate-loyalty-reward amount tx-sender))
  )
    (asserts! (get active business-info) ERR_BUSINESS_NOT_VERIFIED)
    (asserts! (>= customer-balance amount) ERR_INSUFFICIENT_BALANCE)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    
    ;; Transfer payment from customer to business
    (set-balance customer (- customer-balance amount))
    (set-balance tx-sender (+ (get-balance tx-sender) amount))
    
    ;; Issue loyalty rewards if business is verified
    (if (> reward-amount u0)
      (begin
        (set-balance customer (+ (get-balance customer) reward-amount))
        (var-set rewards-pool (- (var-get rewards-pool) reward-amount))
      )
      true
    )
    
    ;; Update user activity stats
    (unwrap-panic (update-user-activity customer amount tx-sender))
    
    ;; Update business stats
    (map-set businesses tx-sender
      (merge business-info {
        total-rewards-issued: (+ (get total-rewards-issued business-info) reward-amount)
      })
    )
    
    (print {
      action: "local-purchase",
      customer: customer,
      business: tx-sender,
      amount: amount,
      reward: reward-amount
    })
    (ok reward-amount)
  )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - LOYALTY PROGRAMS
;; =============================================================================

(define-public (create-loyalty-program 
  (program-id uint) 
  (name (string-ascii 100)) 
  (reward-rate uint) 
  (minimum-spend uint) 
  (duration-blocks uint)
)
  (let (
    (business-info (unwrap! (map-get? businesses tx-sender) ERR_BUSINESS_NOT_VERIFIED))
  )
    (asserts! (get active business-info) ERR_BUSINESS_NOT_VERIFIED)
    (asserts! (>= (get verification-level business-info) BUSINESS_BASIC) ERR_BUSINESS_NOT_VERIFIED)
    (asserts! (> reward-rate u0) ERR_INVALID_AMOUNT)
    
    (map-set loyalty-programs {business: tx-sender, program-id: program-id} {
      name: name,
      reward-rate: reward-rate,
      minimum-spend: minimum-spend,
      expiry-block: (+ stacks-block-height duration-blocks),
      active: true,
      total-participants: u0
    })
    
    (print {action: "loyalty-program-created", business: tx-sender, program-id: program-id})
    (ok true)
  )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - COMMUNITY GOVERNANCE
;; =============================================================================

(define-public (stake-for-governance (amount uint))
  (let (
    (user-balance (get-balance tx-sender))
    (current-stake (default-to u0 (map-get? user-stakes tx-sender)))
  )
    (asserts! (>= user-balance amount) ERR_INSUFFICIENT_BALANCE)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    
    (set-balance tx-sender (- user-balance amount))
    (map-set user-stakes tx-sender (+ current-stake amount))
    (var-set total-staked (+ (var-get total-staked) amount))
    
    (print {action: "governance-stake", user: tx-sender, amount: amount})
    (ok true)
  )
)

(define-public (create-proposal 
  (title (string-ascii 200)) 
  (description (string-ascii 500)) 
  (proposal-type uint)
)
  (let (
    (user-stake (default-to u0 (map-get? user-stakes tx-sender)))
    (proposal-id (+ (var-get proposal-counter) u1))
  )
    (asserts! (>= user-stake (var-get minimum-stake-for-voting)) ERR_INSUFFICIENT_STAKE)
    (asserts! (> (len title) u0) ERR_INVALID_AMOUNT)
    
    (map-set governance-proposals proposal-id {
      proposer: tx-sender,
      title: title,
      description: description,
      votes-for: u0,
      votes-against: u0,
      expiry-block: (+ stacks-block-height u1440), ;; ~24 hours assuming 1 minute blocks
      executed: false,
      proposal-type: proposal-type
    })
    
    (var-set proposal-counter proposal-id)
    
    (print {action: "proposal-created", proposer: tx-sender, proposal-id: proposal-id})
    (ok proposal-id)
  )
)

(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
  (let (
    (proposal (unwrap! (map-get? governance-proposals proposal-id) ERR_NOT_FOUND))
    (user-stake (default-to u0 (map-get? user-stakes tx-sender)))
    (has-voted (is-some (map-get? user-votes {user: tx-sender, proposal-id: proposal-id})))
  )
    (asserts! (>= user-stake (var-get minimum-stake-for-voting)) ERR_INSUFFICIENT_STAKE)
    (asserts! (not has-voted) ERR_ALREADY_CLAIMED)
    (asserts! (< stacks-block-height (get expiry-block proposal)) ERR_EXPIRED)
    
    (map-set user-votes {user: tx-sender, proposal-id: proposal-id} true)
    
    (if vote-for
      (map-set governance-proposals proposal-id
        (merge proposal {votes-for: (+ (get votes-for proposal) user-stake)})
      )
      (map-set governance-proposals proposal-id
        (merge proposal {votes-against: (+ (get votes-against proposal) user-stake)})
      )
    )
    
    (print {action: "vote-cast", voter: tx-sender, proposal-id: proposal-id, vote-for: vote-for})
    (ok true)
  )
)

;; =============================================================================
;; READ-ONLY FUNCTIONS
;; =============================================================================

(define-read-only (get-token-info)
  {
    name: TOKEN_NAME,
    symbol: TOKEN_SYMBOL,
    decimals: TOKEN_DECIMALS,
    total-supply: (var-get total-supply),
    circulating-supply: (var-get circulating-supply)
  }
)

(define-read-only (get-balance-of (user principal))
  (get-balance user)
)

(define-read-only (get-business-info (business principal))
  (map-get? businesses business)
)

(define-read-only (get-user-stats (user principal))
  (map-get? user-stats user)
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? governance-proposals proposal-id)
)

(define-read-only (get-total-staked)
  (var-get total-staked)
)

(define-read-only (get-user-stake (user principal))
  (default-to u0 (map-get? user-stakes user))
)

(define-read-only (get-rewards-pool)
  (var-get rewards-pool)
)

(define-read-only (get-community-treasury)
  (var-get community-treasury)
)

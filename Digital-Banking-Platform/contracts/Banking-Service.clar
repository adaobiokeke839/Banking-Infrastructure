;; Digital Banking Platform - Decentralized Banking Operations Contract
;; This smart contract implements a complete digital banking system on the Stacks blockchain,
;; providing secure account management, transaction processing, daily withdrawal limits,
;; multi-level security controls, and comprehensive administrative oversight capabilities.

;; Error codes for transaction failures and validation issues
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-INSUFFICIENT-FUNDS (err u101))
(define-constant ERR-INVALID-TRANSACTION-AMOUNT (err u102))
(define-constant ERR-DAILY-WITHDRAWAL-LIMIT-EXCEEDED (err u103))
(define-constant ERR-BANKING-SYSTEM-OFFLINE (err u104))
(define-constant ERR-CUSTOMER-ACCOUNT-NOT-EXISTS (err u106))
(define-constant ERR-CUSTOMER-ACCOUNT-ALREADY-EXISTS (err u107))
(define-constant ERR-SELF-TRANSFER-NOT-ALLOWED (err u108))
(define-constant ERR-TRANSACTION-FEE-TOO-HIGH (err u109))
(define-constant ERR-LIMIT-BELOW-MINIMUM-THRESHOLD (err u110))
(define-constant ERR-LIMIT-EXCEEDS-MAXIMUM-THRESHOLD (err u111))
(define-constant ERR-CUSTOMER-ACCOUNT-IS-LOCKED (err u112))
(define-constant ERR-INVALID-SECURITY-CODE (err u113))
(define-constant ERR-MAX-UNLOCK-ATTEMPTS-REACHED (err u114))
(define-constant ERR-SECURITY-ATTEMPT-LIMIT-OUT-OF-BOUNDS (err u116))
(define-constant ERR-ACCOUNT-FREEZE-ACTIVE (err u118))
(define-constant ERR-MAINTENANCE-MODE-ACTIVE (err u119))
(define-constant ERR-INVALID-SECURITY-LEVEL (err u120))

;; System configuration and operational parameters
(define-constant contract-owner tx-sender)
(define-constant micro-stx-conversion-factor u1000000)
(define-constant base-transaction-fee micro-stx-conversion-factor)
(define-constant initial-daily-withdrawal-cap (* u1000 micro-stx-conversion-factor))
(define-constant max-allowed-transaction-fee (* u10 micro-stx-conversion-factor))
(define-constant min-withdrawal-limit-threshold micro-stx-conversion-factor)
(define-constant max-withdrawal-limit-threshold (* u10000 micro-stx-conversion-factor))
(define-constant blocks-per-day u144)
(define-constant min-allowed-security-attempts u1)
(define-constant max-allowed-security-attempts u10)
(define-constant default-security-attempt-limit u3)
(define-constant min-deposit-amount (* u1 micro-stx-conversion-factor))
(define-constant min-withdrawal-amount (* u1 micro-stx-conversion-factor))
(define-constant min-transfer-amount (* u1 micro-stx-conversion-factor))
(define-constant max-single-transaction-amount (* u100000 micro-stx-conversion-factor))
(define-constant unset-security-hash 0x0000000000000000000000000000000000000000000000000000000000000000)
(define-constant percentage-fee-divisor u100)

;; System-wide state management variables
(define-data-var is-system-online bool true)
(define-data-var is-maintenance-active bool false)
(define-data-var current-withdrawal-fee uint base-transaction-fee)
(define-data-var current-daily-withdrawal-limit uint initial-daily-withdrawal-cap)
(define-data-var total-platform-deposits uint u0)
(define-data-var total-platform-withdrawals uint u0)
(define-data-var total-platform-transfers uint u0)
(define-data-var global-transaction-counter uint u0)
(define-data-var max-security-unlock-attempts uint default-security-attempt-limit)
(define-data-var total-registered-users uint u0)
(define-data-var total-active-accounts uint u0)
(define-data-var total-locked-accounts uint u0)
(define-data-var is-emergency-pause-enabled bool false)
(define-data-var minimum-account-balance-requirement uint u0)

;; Data maps for storing user information and transaction history
(define-map account-balance-ledger principal uint)
(define-map daily-withdrawal-tracker { user-address: principal, day-index: uint } uint)
(define-map registered-user-directory principal bool)
(define-map user-security-settings principal { 
  account-locked: bool, 
  failed-unlock-attempts: uint, 
  security-hash: (buff 32), 
  security-tier: uint, 
  last-login-block: uint, 
  account-created-block: uint 
})
(define-map transaction-history-log uint { 
  tx-id: uint, 
  user-address: principal, 
  operation-type: (string-ascii 30), 
  amount: uint, 
  timestamp: uint, 
  block-number: uint, 
  fee-charged: uint, 
  recipient-address: (optional principal), 
  status: (string-ascii 20) 
})
(define-map user-activity-metrics principal { 
  account-tier: (string-ascii 20), 
  total-deposits: uint, 
  total-withdrawals: uint, 
  total-sent-transfers: uint, 
  total-received-transfers: uint, 
  created-at-block: uint, 
  last-active-block: uint, 
  is-identity-verified: bool, 
  is-account-suspended: bool 
})

;; Helper function to calculate the current day index based on blockchain height
(define-private (get-day-index)
  (/ block-height blocks-per-day))

;; Calculate transaction fee as percentage of amount, capped at current withdrawal fee
(define-private (calculate-transaction-fee (amount uint))
  (let ((percentage-based-fee (/ (* amount percentage-fee-divisor) u10000)))
    (if (> percentage-based-fee (var-get current-withdrawal-fee))
        (var-get current-withdrawal-fee)
        percentage-based-fee)))

;; Check if user account is currently locked
(define-private (is-account-locked (user-address principal))
  (match (map-get? user-security-settings user-address)
    security-data (get account-locked security-data)
    false))

;; Check if user account is currently suspended by admin
(define-private (is-account-suspended (user-address principal))
  (match (map-get? user-activity-metrics user-address)
    activity-data (get is-account-suspended activity-data)
    false))

;; Get the number of failed unlock attempts for a user
(define-private (get-failed-unlock-attempts (user-address principal))
  (match (map-get? user-security-settings user-address)
    security-data (get failed-unlock-attempts security-data)
    u0))

;; Verify if user is registered in the system
(define-private (is-user-registered (user-address principal))
  (default-to false (map-get? registered-user-directory user-address)))

;; Get total amount withdrawn by user today
(define-private (get-todays-withdrawal-total (user-address principal))
  (default-to u0 (map-get? daily-withdrawal-tracker { user-address: user-address, day-index: (get-day-index) })))

;; Update daily withdrawal tracking for a user
(define-private (record-daily-withdrawal (user-address principal) (amount uint))
  (let ((current-day (get-day-index))
        (current-total (get-todays-withdrawal-total user-address)))
    (map-set daily-withdrawal-tracker { user-address: user-address, day-index: current-day } (+ current-total amount))))

;; Create a new transaction record in the ledger
(define-private (log-transaction (user-address principal) (tx-type (string-ascii 30)) (amount uint) (fee uint) (recipient (optional principal)))
  (let ((next-tx-id (+ (var-get global-transaction-counter) u1)))
    (map-set transaction-history-log next-tx-id
      { tx-id: next-tx-id, user-address: user-address, operation-type: tx-type, amount: amount, timestamp: block-height, block-number: block-height, fee-charged: fee, recipient-address: recipient, status: "completed" })
    (var-set global-transaction-counter next-tx-id)
    next-tx-id))

;; Update the last active block for a user
(define-private (update-last-activity (user-address principal))
  (match (map-get? user-activity-metrics user-address)
    metrics (map-set user-activity-metrics user-address (merge metrics { last-active-block: block-height }))
    false))

;; Validate that transaction amount is within acceptable bounds
(define-private (is-valid-transaction-amount (amount uint))
  (and (>= amount min-deposit-amount) (<= amount max-single-transaction-amount)))

;; Check if system is not in maintenance mode
(define-private (is-system-operational)
  (not (var-get is-maintenance-active)))

;; Public function to create a new user account
(define-public (create-new-account)
  (begin
    (asserts! (var-get is-system-online) ERR-BANKING-SYSTEM-OFFLINE)
    (asserts! (is-system-operational) ERR-MAINTENANCE-MODE-ACTIVE)
    (asserts! (not (is-user-registered tx-sender)) ERR-CUSTOMER-ACCOUNT-ALREADY-EXISTS)
    (map-set registered-user-directory tx-sender true)
    (map-set account-balance-ledger tx-sender u0)
    (map-set user-security-settings tx-sender { 
      account-locked: false, 
      failed-unlock-attempts: u0, 
      security-hash: unset-security-hash, 
      security-tier: u1, 
      last-login-block: block-height, 
      account-created-block: block-height 
    })
    (map-set user-activity-metrics tx-sender { 
      account-tier: "standard", 
      total-deposits: u0, 
      total-withdrawals: u0, 
      total-sent-transfers: u0, 
      total-received-transfers: u0, 
      created-at-block: block-height, 
      last-active-block: block-height, 
      is-identity-verified: false, 
      is-account-suspended: false 
    })
    (var-set total-registered-users (+ (var-get total-registered-users) u1))
    (var-set total-active-accounts (+ (var-get total-active-accounts) u1))
    (log-transaction tx-sender "account-creation" u0 u0 none)
    (ok true)))

;; Enable account security with hash and protection level
(define-public (enable-account-security (hash-credential (buff 32)) (security-level uint))
  (begin
    (asserts! (is-user-registered tx-sender) ERR-CUSTOMER-ACCOUNT-NOT-EXISTS)
    (asserts! (not (is-account-locked tx-sender)) ERR-CUSTOMER-ACCOUNT-IS-LOCKED)
    (asserts! (not (is-account-suspended tx-sender)) ERR-ACCOUNT-FREEZE-ACTIVE)
    (asserts! (not (is-eq hash-credential unset-security-hash)) ERR-INVALID-SECURITY-CODE)
    (asserts! (and (>= security-level u1) (<= security-level u5)) ERR-INVALID-SECURITY-LEVEL)
    (let ((current-settings (unwrap-panic (map-get? user-security-settings tx-sender))))
      (map-set user-security-settings tx-sender (merge current-settings { 
        account-locked: true, 
        failed-unlock-attempts: u0, 
        security-hash: hash-credential, 
        security-tier: security-level, 
        last-login-block: block-height 
      })))
    (var-set total-locked-accounts (+ (var-get total-locked-accounts) u1))
    (var-set total-active-accounts (- (var-get total-active-accounts) u1))
    (update-last-activity tx-sender)
    (log-transaction tx-sender "security-enabled" u0 u0 none)
    (ok true)))

;; Unlock account with correct security credential
(define-public (unlock-account (provided-credential (buff 32)))
  (begin
    (asserts! (is-user-registered tx-sender) ERR-CUSTOMER-ACCOUNT-NOT-EXISTS)
    (asserts! (is-account-locked tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (not (is-account-suspended tx-sender)) ERR-ACCOUNT-FREEZE-ACTIVE)
    (let ((current-settings (unwrap-panic (map-get? user-security-settings tx-sender)))
          (stored-hash (get security-hash current-settings))
          (attempts (get failed-unlock-attempts current-settings))
          (max-attempts (var-get max-security-unlock-attempts)))
      (asserts! (< attempts max-attempts) ERR-MAX-UNLOCK-ATTEMPTS-REACHED)
      (if (is-eq provided-credential stored-hash)
        (begin
          (map-set user-security-settings tx-sender (merge current-settings { 
            account-locked: false, 
            failed-unlock-attempts: u0, 
            security-hash: unset-security-hash, 
            last-login-block: block-height 
          }))
          (var-set total-locked-accounts (- (var-get total-locked-accounts) u1))
          (var-set total-active-accounts (+ (var-get total-active-accounts) u1))
          (update-last-activity tx-sender)
          (log-transaction tx-sender "account-unlocked" u0 u0 none)
          (ok true))
        (begin
          (map-set user-security-settings tx-sender (merge current-settings { 
            failed-unlock-attempts: (+ attempts u1), 
            last-login-block: block-height 
          }))
          ERR-INVALID-SECURITY-CODE)))))

;; Deposit funds into user account
(define-public (deposit-funds (amount uint))
  (begin
    (asserts! (var-get is-system-online) ERR-BANKING-SYSTEM-OFFLINE)
    (asserts! (is-system-operational) ERR-MAINTENANCE-MODE-ACTIVE)
    (asserts! (not (var-get is-emergency-pause-enabled)) ERR-BANKING-SYSTEM-OFFLINE)
    (asserts! (is-valid-transaction-amount amount) ERR-INVALID-TRANSACTION-AMOUNT)
    (asserts! (is-user-registered tx-sender) ERR-CUSTOMER-ACCOUNT-NOT-EXISTS)
    (asserts! (not (is-account-locked tx-sender)) ERR-CUSTOMER-ACCOUNT-IS-LOCKED)
    (asserts! (not (is-account-suspended tx-sender)) ERR-ACCOUNT-FREEZE-ACTIVE)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (let ((current-balance (default-to u0 (map-get? account-balance-ledger tx-sender)))
          (current-metrics (unwrap-panic (map-get? user-activity-metrics tx-sender))))
      (map-set account-balance-ledger tx-sender (+ current-balance amount))
      (map-set user-activity-metrics tx-sender (merge current-metrics { 
        total-deposits: (+ (get total-deposits current-metrics) amount), 
        last-active-block: block-height 
      }))
      (var-set total-platform-deposits (+ (var-get total-platform-deposits) amount))
      (log-transaction tx-sender "funds-deposited" amount u0 none)
      (ok amount))))

;; Withdraw funds from user account with fee
(define-public (withdraw-funds (amount uint))
  (begin
    (asserts! (var-get is-system-online) ERR-BANKING-SYSTEM-OFFLINE)
    (asserts! (is-system-operational) ERR-MAINTENANCE-MODE-ACTIVE)
    (asserts! (not (var-get is-emergency-pause-enabled)) ERR-BANKING-SYSTEM-OFFLINE)
    (asserts! (is-valid-transaction-amount amount) ERR-INVALID-TRANSACTION-AMOUNT)
    (asserts! (is-user-registered tx-sender) ERR-CUSTOMER-ACCOUNT-NOT-EXISTS)
    (asserts! (not (is-account-locked tx-sender)) ERR-CUSTOMER-ACCOUNT-IS-LOCKED)
    (asserts! (not (is-account-suspended tx-sender)) ERR-ACCOUNT-FREEZE-ACTIVE)
    (let ((current-balance (default-to u0 (map-get? account-balance-ledger tx-sender)))
          (fee (calculate-transaction-fee amount))
          (total-deduction (+ amount fee))
          (todays-total (get-todays-withdrawal-total tx-sender))
          (daily-limit (var-get current-daily-withdrawal-limit))
          (current-metrics (unwrap-panic (map-get? user-activity-metrics tx-sender))))
      (asserts! (>= current-balance total-deduction) ERR-INSUFFICIENT-FUNDS)
      (asserts! (<= (+ todays-total amount) daily-limit) ERR-DAILY-WITHDRAWAL-LIMIT-EXCEEDED)
      (asserts! (>= (- current-balance total-deduction) (var-get minimum-account-balance-requirement)) ERR-INSUFFICIENT-FUNDS)
      (map-set account-balance-ledger tx-sender (- current-balance total-deduction))
      (record-daily-withdrawal tx-sender amount)
      (map-set user-activity-metrics tx-sender (merge current-metrics { 
        total-withdrawals: (+ (get total-withdrawals current-metrics) amount), 
        last-active-block: block-height 
      }))
      (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
      (var-set total-platform-withdrawals (+ (var-get total-platform-withdrawals) amount))
      (log-transaction tx-sender "funds-withdrawn" amount fee none)
      (ok amount))))

;; Transfer funds between user accounts
(define-public (transfer-funds (recipient principal) (amount uint))
  (begin
    (asserts! (var-get is-system-online) ERR-BANKING-SYSTEM-OFFLINE)
    (asserts! (is-system-operational) ERR-MAINTENANCE-MODE-ACTIVE)
    (asserts! (not (var-get is-emergency-pause-enabled)) ERR-BANKING-SYSTEM-OFFLINE)
    (asserts! (is-valid-transaction-amount amount) ERR-INVALID-TRANSACTION-AMOUNT)
    (asserts! (is-user-registered tx-sender) ERR-CUSTOMER-ACCOUNT-NOT-EXISTS)
    (asserts! (is-user-registered recipient) ERR-CUSTOMER-ACCOUNT-NOT-EXISTS)
    (asserts! (not (is-eq tx-sender recipient)) ERR-SELF-TRANSFER-NOT-ALLOWED)
    (asserts! (not (is-account-locked tx-sender)) ERR-CUSTOMER-ACCOUNT-IS-LOCKED)
    (asserts! (not (is-account-locked recipient)) ERR-CUSTOMER-ACCOUNT-IS-LOCKED)
    (asserts! (not (is-account-suspended tx-sender)) ERR-ACCOUNT-FREEZE-ACTIVE)
    (asserts! (not (is-account-suspended recipient)) ERR-ACCOUNT-FREEZE-ACTIVE)
    (let ((sender-balance (default-to u0 (map-get? account-balance-ledger tx-sender)))
          (recipient-balance (default-to u0 (map-get? account-balance-ledger recipient)))
          (sender-metrics (unwrap-panic (map-get? user-activity-metrics tx-sender)))
          (recipient-metrics (unwrap-panic (map-get? user-activity-metrics recipient))))
      (asserts! (>= sender-balance amount) ERR-INSUFFICIENT-FUNDS)
      (asserts! (>= (- sender-balance amount) (var-get minimum-account-balance-requirement)) ERR-INSUFFICIENT-FUNDS)
      (map-set account-balance-ledger tx-sender (- sender-balance amount))
      (map-set account-balance-ledger recipient (+ recipient-balance amount))
      (map-set user-activity-metrics tx-sender (merge sender-metrics { 
        total-sent-transfers: (+ (get total-sent-transfers sender-metrics) amount), 
        last-active-block: block-height 
      }))
      (map-set user-activity-metrics recipient (merge recipient-metrics { 
        total-received-transfers: (+ (get total-received-transfers recipient-metrics) amount), 
        last-active-block: block-height 
      }))
      (var-set total-platform-transfers (+ (var-get total-platform-transfers) amount))
      (log-transaction tx-sender "funds-sent" amount u0 (some recipient))
      (log-transaction recipient "funds-received" amount u0 (some tx-sender))
      (ok amount))))

;; Admin function to toggle system online/offline status
(define-public (set-system-status (status bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (var-set is-system-online status)
    (log-transaction contract-owner "system-status-updated" (if status u1 u0) u0 none)
    (ok status)))

;; Admin function to enable or disable maintenance mode
(define-public (set-maintenance-mode (status bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (var-set is-maintenance-active status)
    (log-transaction contract-owner "maintenance-mode-updated" (if status u1 u0) u0 none)
    (ok status)))

;; Admin function to update withdrawal fee
(define-public (set-withdrawal-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (<= new-fee max-allowed-transaction-fee) ERR-TRANSACTION-FEE-TOO-HIGH)
    (var-set current-withdrawal-fee new-fee)
    (log-transaction contract-owner "withdrawal-fee-updated" new-fee u0 none)
    (ok new-fee)))

;; Admin function to update daily withdrawal limit
(define-public (set-daily-withdrawal-limit (new-limit uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (>= new-limit min-withdrawal-limit-threshold) ERR-LIMIT-BELOW-MINIMUM-THRESHOLD)
    (asserts! (<= new-limit max-withdrawal-limit-threshold) ERR-LIMIT-EXCEEDS-MAXIMUM-THRESHOLD)
    (var-set current-daily-withdrawal-limit new-limit)
    (log-transaction contract-owner "daily-limit-updated" new-limit u0 none)
    (ok new-limit)))

;; Admin function to force unlock a locked account
(define-public (admin-unlock-account (user-address principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-user-registered user-address) ERR-CUSTOMER-ACCOUNT-NOT-EXISTS)
    (let ((current-settings (unwrap-panic (map-get? user-security-settings user-address))))
      (map-set user-security-settings user-address (merge current-settings { 
        account-locked: false, 
        failed-unlock-attempts: u0, 
        security-hash: unset-security-hash, 
        last-login-block: block-height 
      })))
    (if (is-account-locked user-address)
        (begin
          (var-set total-locked-accounts (- (var-get total-locked-accounts) u1))
          (var-set total-active-accounts (+ (var-get total-active-accounts) u1)))
        true)
    (log-transaction user-address "admin-emergency-unlock" u0 u0 none)
    (ok true)))

;; Admin function to set maximum security unlock attempts
(define-public (set-max-unlock-attempts (new-limit uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (and (>= new-limit min-allowed-security-attempts) (<= new-limit max-allowed-security-attempts)) ERR-SECURITY-ATTEMPT-LIMIT-OUT-OF-BOUNDS)
    (var-set max-security-unlock-attempts new-limit)
    (log-transaction contract-owner "unlock-limit-updated" new-limit u0 none)
    (ok new-limit)))

;; Admin function to withdraw contract funds in emergency
(define-public (emergency-withdraw (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (> amount u0) ERR-INVALID-TRANSACTION-AMOUNT)
    (asserts! (<= amount (stx-get-balance (as-contract tx-sender))) ERR-INSUFFICIENT-FUNDS)
    (try! (as-contract (stx-transfer? amount tx-sender contract-owner)))
    (log-transaction contract-owner "emergency-fund-recovery" amount u0 none)
    (ok amount)))

;; Admin function to suspend or unsuspend user accounts
(define-public (set-account-suspension (user-address principal) (suspend bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-user-registered user-address) ERR-CUSTOMER-ACCOUNT-NOT-EXISTS)
    (let ((current-metrics (unwrap-panic (map-get? user-activity-metrics user-address))))
      (map-set user-activity-metrics user-address (merge current-metrics { is-account-suspended: suspend })))
    (log-transaction user-address (if suspend "account-frozen" "account-unfrozen") u0 u0 none)
    (ok suspend)))

;; Admin function to set minimum account balance requirement
(define-public (set-minimum-balance (new-minimum uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (<= new-minimum (* u100 micro-stx-conversion-factor)) ERR-LIMIT-EXCEEDS-MAXIMUM-THRESHOLD)
    (var-set minimum-account-balance-requirement new-minimum)
    (log-transaction contract-owner "minimum-balance-updated" new-minimum u0 none)
    (ok new-minimum)))

;; Admin function to enable or disable emergency pause
(define-public (set-emergency-pause (pause-enabled bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
    (var-set is-emergency-pause-enabled pause-enabled)
    (log-transaction contract-owner "emergency-pause-toggled" (if pause-enabled u1 u0) u0 none)
    (ok pause-enabled)))
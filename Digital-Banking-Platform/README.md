# Digital Banking Platform Smart Contract

## Overview

A comprehensive decentralized banking system built on the Stacks blockchain that provides secure account management, transaction processing, daily withdrawal limits, multi-level security controls, and administrative oversight capabilities.

## Features

### Core Banking Operations
- Account creation and registration
- Deposit funds into accounts
- Withdraw funds with configurable fees
- Transfer funds between registered users
- Real-time balance management

### Security Features
- Multi-level account security (5 security tiers)
- Hash-based credential protection
- Account locking and unlocking mechanism
- Configurable failed attempt limits (1-10 attempts)
- Emergency admin unlock capability
- Account suspension system

### Transaction Management
- Daily withdrawal limits
- Transaction fee calculation (percentage-based, capped)
- Complete transaction history logging
- Activity metrics tracking per user
- Prevention of self-transfers

### Administrative Controls
- System online/offline toggle
- Maintenance mode
- Emergency pause functionality
- Withdrawal fee adjustment
- Daily withdrawal limit configuration
- Minimum balance requirements
- Emergency fund recovery

## Constants and Configuration

### System Parameters
- **Micro-STX Conversion**: 1,000,000 micro-STX = 1 STX
- **Base Transaction Fee**: 1 STX
- **Initial Daily Withdrawal Cap**: 1,000 STX
- **Max Transaction Fee**: 10 STX
- **Min Withdrawal Limit**: 1 STX
- **Max Withdrawal Limit**: 10,000 STX
- **Blocks Per Day**: 144
- **Default Security Attempts**: 3
- **Min/Max Security Attempts**: 1-10
- **Min Transaction Amount**: 1 STX
- **Max Single Transaction**: 100,000 STX

## Error Codes

| Code | Error | Description |
|------|-------|-------------|
| 100 | ERR-UNAUTHORIZED-ACCESS | User lacks permission for operation |
| 101 | ERR-INSUFFICIENT-FUNDS | Account balance too low |
| 102 | ERR-INVALID-TRANSACTION-AMOUNT | Transaction amount out of bounds |
| 103 | ERR-DAILY-WITHDRAWAL-LIMIT-EXCEEDED | Daily limit reached |
| 104 | ERR-BANKING-SYSTEM-OFFLINE | System is offline |
| 106 | ERR-CUSTOMER-ACCOUNT-NOT-EXISTS | Account does not exist |
| 107 | ERR-CUSTOMER-ACCOUNT-ALREADY-EXISTS | Account already registered |
| 108 | ERR-SELF-TRANSFER-NOT-ALLOWED | Cannot transfer to own account |
| 109 | ERR-TRANSACTION-FEE-TOO-HIGH | Fee exceeds maximum |
| 110 | ERR-LIMIT-BELOW-MINIMUM-THRESHOLD | Limit too low |
| 111 | ERR-LIMIT-EXCEEDS-MAXIMUM-THRESHOLD | Limit too high |
| 112 | ERR-CUSTOMER-ACCOUNT-IS-LOCKED | Account is locked |
| 113 | ERR-INVALID-SECURITY-CODE | Security credential incorrect |
| 114 | ERR-MAX-UNLOCK-ATTEMPTS-REACHED | Too many failed attempts |
| 116 | ERR-SECURITY-ATTEMPT-LIMIT-OUT-OF-BOUNDS | Attempt limit invalid |
| 118 | ERR-ACCOUNT-FREEZE-ACTIVE | Account is suspended |
| 119 | ERR-MAINTENANCE-MODE-ACTIVE | System in maintenance |
| 120 | ERR-INVALID-SECURITY-LEVEL | Security level out of range |

## Public Functions

### User Functions

#### create-new-account
Creates a new user account in the banking system.

**Returns**: `(ok true)` on success

**Requirements**:
- System must be online
- Not in maintenance mode
- User must not already be registered

---

#### enable-account-security
Enables security protection on the account with a hash credential.

**Parameters**:
- `hash-credential`: (buff 32) - Security hash
- `security-level`: uint - Security tier (1-5)

**Returns**: `(ok true)` on success

**Requirements**:
- User must be registered
- Account must not be locked or suspended
- Valid security level (1-5)
- Non-zero hash credential

---

#### unlock-account
Unlocks a secured account with the correct credential.

**Parameters**:
- `provided-credential`: (buff 32) - The security hash to verify

**Returns**: `(ok true)` on success

**Requirements**:
- User must be registered
- Account must be locked
- Must not exceed maximum unlock attempts
- Credential must match stored hash

---

#### deposit-funds
Deposits STX tokens into the user's account.

**Parameters**:
- `amount`: uint - Amount to deposit (in micro-STX)

**Returns**: `(ok amount)` on success

**Requirements**:
- System online and operational
- Valid transaction amount
- User registered
- Account not locked or suspended

---

#### withdraw-funds
Withdraws STX tokens from the user's account with fee deduction.

**Parameters**:
- `amount`: uint - Amount to withdraw (in micro-STX)

**Returns**: `(ok amount)` on success

**Requirements**:
- System online and operational
- Sufficient balance (including fees)
- Within daily withdrawal limit
- Account not locked or suspended
- Maintains minimum balance requirement

---

#### transfer-funds
Transfers funds from the caller's account to another registered user.

**Parameters**:
- `recipient`: principal - Recipient's address
- `amount`: uint - Amount to transfer (in micro-STX)

**Returns**: `(ok amount)` on success

**Requirements**:
- Both sender and recipient registered
- Sender has sufficient balance
- Recipient is not the sender
- Neither account locked or suspended
- Maintains minimum balance requirement

---

### Administrative Functions

All administrative functions require the caller to be the contract owner.

#### set-system-status
Toggles the banking system online or offline.

**Parameters**:
- `status`: bool - true for online, false for offline

---

#### set-maintenance-mode
Enables or disables maintenance mode.

**Parameters**:
- `status`: bool - true to enable, false to disable

---

#### set-withdrawal-fee
Updates the withdrawal transaction fee.

**Parameters**:
- `new-fee`: uint - New fee amount (max 10 STX)

---

#### set-daily-withdrawal-limit
Updates the daily withdrawal limit for all users.

**Parameters**:
- `new-limit`: uint - New limit (1-10,000 STX)

---

#### admin-unlock-account
Force unlocks a user account (emergency use).

**Parameters**:
- `user-address`: principal - Address of account to unlock

---

#### set-max-unlock-attempts
Sets the maximum number of failed unlock attempts allowed.

**Parameters**:
- `new-limit`: uint - New attempt limit (1-10)

---

#### emergency-withdraw
Withdraws contract funds in emergency situations.

**Parameters**:
- `amount`: uint - Amount to withdraw

---

#### set-account-suspension
Suspends or unsuspends a user account.

**Parameters**:
- `user-address`: principal - User to suspend/unsuspend
- `suspend`: bool - true to suspend, false to unsuspend

---

#### set-minimum-balance
Sets the minimum balance requirement for accounts.

**Parameters**:
- `new-minimum`: uint - New minimum balance (max 100 STX)

---

#### set-emergency-pause
Enables or disables emergency pause mode.

**Parameters**:
- `pause-enabled`: bool - true to pause, false to resume

---

## Data Structures

### Account Balance Ledger
Maps user addresses to their current balance.

### Daily Withdrawal Tracker
Tracks withdrawal amounts per user per day.

### User Security Settings
Stores security configuration including:
- Lock status
- Failed unlock attempts
- Security hash
- Security tier
- Last login block
- Account creation block

### Transaction History Log
Records all transactions with:
- Transaction ID
- User address
- Operation type
- Amount
- Timestamp
- Block number
- Fee charged
- Recipient address (if applicable)
- Status

### User Activity Metrics
Tracks comprehensive user activity:
- Account tier
- Total deposits/withdrawals
- Total sent/received transfers
- Creation and last active blocks
- Identity verification status
- Suspension status

## Security Considerations

1. **Owner Privileges**: The contract owner has significant administrative control. Ensure the owner key is properly secured.

2. **Account Locking**: Users can lock themselves out after maximum failed attempts. Admin intervention required.

3. **Daily Limits**: Withdrawal limits reset every 144 blocks (approximately 24 hours).

4. **Emergency Controls**: Multiple emergency mechanisms exist for crisis situations.

5. **Minimum Balance**: Enforced minimum balance prevents account drainage below threshold.

## Usage Examples

### Creating an Account
```clarity
(contract-call? .banking-platform create-new-account)
```

### Depositing Funds
```clarity
(contract-call? .banking-platform deposit-funds u5000000) ;; 5 STX
```

### Withdrawing Funds
```clarity
(contract-call? .banking-platform withdraw-funds u2000000) ;; 2 STX
```

### Transferring to Another User
```clarity
(contract-call? .banking-platform transfer-funds 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM u1000000) ;; 1 STX
```

### Enabling Account Security
```clarity
(contract-call? .banking-platform enable-account-security 0x1234... u3)
```

## Development and Testing

### Prerequisites
- Stacks blockchain development environment
- Clarity CLI tools
- Understanding of Stacks transactions
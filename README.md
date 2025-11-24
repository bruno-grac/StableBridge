# StableBridge

An AMM pool for Bitcoin-backed stablecoins, ensuring cross-chain liquidity and stable synthetic derivatives on Stacks.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage](#usage)
- [Contract Functions](#contract-functions)
- [Deployment](#deployment)
- [Security](#security)
- [License](#license)

## Overview

StableBridge is a decentralized Automated Market Maker (AMM) protocol built on the Stacks blockchain. It enables seamless swapping between STX and Bitcoin-backed synthetic stablecoins while providing cross-chain bridge functionality for transferring assets across different blockchain networks.

The protocol uses a constant product formula (x * y = k) for price discovery and liquidity provision, similar to Uniswap V2, but optimized for stablecoin trading pairs.

## Features

### Core AMM Functionality
- **Liquidity Provision**: Users can provide liquidity by depositing STX and stable tokens in balanced proportions
- **Token Swaps**: Bidirectional swapping between STX and synthetic stablecoins with 0.3% swap fee
- **LP Tokens**: Liquidity providers receive fungible LP tokens representing their share of the pool

### Cross-Chain Bridge
- **Bridge Requests**: Create requests to transfer synthetic stablecoins to other chains
- **Request Tracking**: Track bridge request status (pending/completed) with unique request IDs
- **Oracle Integration**: Price oracle support for accurate cross-chain valuations

### Synthetic Stablecoin
- **Minting**: Contract owner can mint synthetic stablecoins representing Bitcoin-backed assets
- **Burning**: Users can burn tokens for bridge withdrawals
- **Balance Tracking**: Query token balances for any account

### Protocol Features
- **Fee Collection**: 0.05% protocol fee on swaps for sustainable development
- **Emergency Controls**: Pool pause/unpause functionality for security
- **Slippage Protection**: Minimum output parameters on all swap and liquidity operations

## Technical Specifications

### Blockchain
- **Network**: Stacks
- **Language**: Clarity
- **Version**: 1.0.0

### Token Standards
- **LP Token**: `stablebridge-lp` (fungible token)
- **Synthetic Stablecoin**: `stable-synth` (fungible token)

### Fee Structure
- **Swap Fee**: 0.3% (30 basis points)
- **Protocol Fee**: 0.05% (5 basis points)
- **Basis Points**: 10,000 = 100%

### Precision
- **Calculation Precision**: 1,000,000 (6 decimals)
- **Oracle Price**: Micro-units (6 decimals)

### Error Codes
| Code | Constant | Description |
|------|----------|-------------|
| u100 | err-owner-only | Caller is not contract owner |
| u101 | err-not-enough-balance | Insufficient balance |
| u102 | err-invalid-amount | Invalid amount (zero or negative) |
| u103 | err-pool-empty | Pool has no liquidity |
| u104 | err-slippage-exceeded | Output below minimum specified |
| u105 | err-zero-liquidity | Would result in zero liquidity |
| u106 | err-already-initialized | Pool already initialized |
| u107 | err-not-initialized | Pool not yet initialized |
| u108 | err-transfer-failed | Token transfer failed |
| u109 | err-insufficient-liquidity | Not enough liquidity for swap |
| u110 | err-deadline-expired | Transaction deadline passed |

## Installation

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) (v1.0.0 or higher)
- [Node.js](https://nodejs.org/) (v16 or higher)
- [npm](https://www.npmjs.com/) or [yarn](https://yarnpkg.com/)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/StableBridge.git
cd StableBridge
```

2. Install dependencies:
```bash
cd StableBridge_contract
npm install
```

3. Check the contract syntax:
```bash
clarinet check
```

4. Run tests:
```bash
clarinet test
```

Or using Vitest:
```bash
npm test
```

## Usage

### Initializing the Pool

Only the contract owner can initialize the pool with initial liquidity:

```clarity
(contract-call? .StableBridge initialize-pool u1000000 u1000000)
```

### Adding Liquidity

Provide liquidity to earn LP tokens and trading fees:

```clarity
;; Add 100 STX and 100 stable tokens, expecting at least 95 LP tokens
(contract-call? .StableBridge add-liquidity u100000000 u100000000 u95000000)
```

### Removing Liquidity

Withdraw your liquidity by burning LP tokens:

```clarity
;; Remove liquidity with 100 LP tokens, expecting at least 95 of each token
(contract-call? .StableBridge remove-liquidity u100000000 u95000000 u95000000)
```

### Swapping Tokens

Swap STX for stable tokens:

```clarity
;; Swap 10 STX for stable tokens, expecting at least 9.5 stable
(contract-call? .StableBridge swap-stx-for-stable u10000000 u9500000)
```

Swap stable tokens for STX:

```clarity
;; Swap 10 stable for STX, expecting at least 9.5 STX
(contract-call? .StableBridge swap-stable-for-stx u10000000 u9500000)
```

### Cross-Chain Bridge

Create a bridge request:

```clarity
;; Bridge 100 stable tokens to Ethereum
(contract-call? .StableBridge create-bridge-request u100000000 "ethereum")
```

### Querying Pool State

Get current reserves:

```clarity
(contract-call? .StableBridge get-pool-reserves)
;; Returns: {stx-reserve: uint, stable-reserve: uint, lp-supply: uint}
```

Get spot price:

```clarity
(contract-call? .StableBridge get-spot-price)
;; Returns: uint (stable per STX with 6 decimal precision)
```

Calculate swap output:

```clarity
(contract-call? .StableBridge get-stx-to-stable-output u10000000)
;; Returns: uint (expected stable output)
```

## Contract Functions

### Public Functions

#### Pool Management

| Function | Parameters | Description |
|----------|------------|-------------|
| `initialize-pool` | `stx-amount`, `stable-amount` | Initialize pool with initial liquidity (owner only) |
| `add-liquidity` | `stx-amount`, `stable-amount`, `min-lp-tokens` | Add liquidity and receive LP tokens |
| `remove-liquidity` | `lp-tokens`, `min-stx`, `min-stable` | Remove liquidity by burning LP tokens |

#### Swaps

| Function | Parameters | Description |
|----------|------------|-------------|
| `swap-stx-for-stable` | `stx-amount`, `min-stable-out` | Swap STX for stable tokens |
| `swap-stable-for-stx` | `stable-amount`, `min-stx-out` | Swap stable tokens for STX |

#### Bridge Operations

| Function | Parameters | Description |
|----------|------------|-------------|
| `create-bridge-request` | `amount`, `target-chain` | Create cross-chain transfer request |
| `complete-bridge-request` | `request-id` | Mark bridge request as completed (owner only) |

#### Token Operations

| Function | Parameters | Description |
|----------|------------|-------------|
| `mint-stable` | `amount`, `recipient` | Mint synthetic stablecoins (owner only) |
| `burn-stable` | `amount` | Burn synthetic stablecoins |

#### Admin Functions

| Function | Parameters | Description |
|----------|------------|-------------|
| `update-oracle-price` | `new-price` | Update price oracle (owner only) |
| `set-pool-paused` | `paused` | Pause/unpause pool (owner only) |
| `withdraw-protocol-fees` | `recipient` | Withdraw accumulated protocol fees (owner only) |

### Read-Only Functions

| Function | Parameters | Returns |
|----------|------------|---------|
| `get-pool-reserves` | none | Pool reserves and LP supply |
| `get-lp-position` | `provider` | LP position details |
| `get-bridge-request` | `request-id` | Bridge request details |
| `get-stx-to-stable-output` | `stx-amount` | Expected stable output |
| `get-stable-to-stx-output` | `stable-amount` | Expected STX output |
| `get-spot-price` | none | Current spot price |
| `get-pool-status` | none | Pool initialization and pause status |
| `get-stable-balance` | `account` | Stable token balance |
| `get-lp-balance` | `account` | LP token balance |

## Deployment

### Local Development

1. Start Clarinet console:
```bash
cd StableBridge_contract
clarinet console
```

2. Deploy and test functions interactively in the REPL.

### Testnet Deployment

1. Configure your deployment settings in `settings/Testnet.toml`

2. Deploy using Clarinet:
```bash
clarinet deployments generate --testnet
clarinet deployments apply -p deployments/default.testnet-plan.yaml
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`

2. Ensure sufficient STX for deployment fees

3. Deploy to mainnet:
```bash
clarinet deployments generate --mainnet
clarinet deployments apply -p deployments/default.mainnet-plan.yaml
```

### Post-Deployment

After deployment:

1. Initialize the pool with initial liquidity
2. Set the oracle price
3. Verify all read-only functions return expected values
4. Test with small amounts before full operation

## Security

### Access Control
- Administrative functions are restricted to the contract owner
- Pool can be paused in case of emergency
- Bridge request completion requires owner authorization

### Slippage Protection
- All swap and liquidity functions accept minimum output parameters
- Transactions revert if slippage exceeds specified limits
- Protects users from sandwich attacks and large price movements

### Audit Recommendations
- Smart contract auditing recommended before mainnet deployment
- Conduct thorough testing on testnet
- Monitor oracle price feeds for manipulation

### Known Considerations
- **Impermanent Loss**: Liquidity providers may experience impermanent loss during price volatility
- **Oracle Dependency**: Bridge functionality relies on accurate oracle price feeds
- **Front-running**: Standard DEX front-running risks apply; use appropriate slippage settings

### Best Practices
- Always use slippage protection (set realistic minimum output values)
- Verify transaction parameters before signing
- Start with small amounts when testing
- Monitor pool reserves and spot prices before large trades

### Emergency Procedures
- Contract owner can pause the pool to prevent further operations
- Protocol fees can be withdrawn to a secure address
- Bridge requests can be managed individually

## Data Structures

### Liquidity Provider Record
```clarity
{
    lp-tokens: uint,
    stx-deposited: uint,
    stable-deposited: uint,
    rewards-claimed: uint
}
```

### Bridge Request Record
```clarity
{
    sender: principal,
    amount: uint,
    target-chain: (string-ascii 20),
    status: (string-ascii 10),
    timestamp: uint
}
```

## Contributing

1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass with `clarinet test`
5. Submit a pull request

## License

This project is licensed under the MIT License. See the LICENSE file for details.

## Resources

- [Stacks Documentation](https://docs.stacks.co/)
- [Clarity Language Reference](https://docs.stacks.co/clarity)
- [Clarinet Documentation](https://docs.hiro.so/clarinet)
- [Stacks Explorer](https://explorer.stacks.co/)

## Support

For questions and support:
- Open an issue on GitHub
- Join the Stacks Discord community
- Review existing documentation and examples

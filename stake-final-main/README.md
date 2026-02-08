# sXLM Protocol

The first liquid staking protocol on Stellar. Stake XLM, receive sXLM, earn yield from DeFi.

---

## Introduction

sXLM Protocol introduces liquid staking to the Stellar ecosystem for the first time. Users can deposit XLM and receive sXLM tokens in return. These sXLM tokens represent the staked position and accrue yield over time through integration with Soroswap, the leading AMM on Stellar.

Unlike traditional staking where assets are locked, sXLM tokens remain fully liquid and transferable. Users can trade, transfer, or use sXLM in other DeFi protocols while continuing to earn yield on their underlying XLM.

---

## Live Deployment

The protocol is deployed and operational on Stellar Testnet.

### Contract Addresses

| Contract | Address | Explorer |
|----------|---------|----------|
| Vault | CCPQCPQYS3ILXSSZ6QHV2IFZV3VOE4LGQM2RDQY7OE3QOXFJLBSLTEF2 | [View on Stellar Expert](https://stellar.expert/explorer/testnet/contract/CCPQCPQYS3ILXSSZ6QHV2IFZV3VOE4LGQM2RDQY7OE3QOXFJLBSLTEF2) |
| sXLM Token | CDVDH7B7PMKDWTL2XG65NMTUXRAMCOVWUU2NWJMO2RHU444GRCQR6UW5 | [View on Stellar Expert](https://stellar.expert/explorer/testnet/contract/CDVDH7B7PMKDWTL2XG65NMTUXRAMCOVWUU2NWJMO2RHU444GRCQR6UW5) |
| Yield Strategy | CABQXPUO34ZPJ3BVUMQA3VDJBSZIOEA3QAPXYLJEE43I5F24S56YMMYB | [View on Stellar Expert](https://stellar.expert/explorer/testnet/contract/CABQXPUO34ZPJ3BVUMQA3VDJBSZIOEA3QAPXYLJEE43I5F24S56YMMYB) |

### Integration Addresses

| Protocol | Contract | Address |
|----------|----------|---------|
| Soroswap | Router | CCJUD55AG6W5HAI5LRVNKAE5WDP5XGZBUDS5WNTIVDU7O264UZZE7BRD |
| Soroswap | XLM/USDC Pair | CCBX3NZTCQLQFSPG7HBOKL4P2RVPOPVFHDNRTOSCCJWBTPL2GHEH7RQS |
| Stellar | XLM SAC | CDLZFC3SYJYDZT7K67VZ75HPJVIEUVNIXF47ZG2FB2RMQQVU2HHGCYSC |

---

## Key Features

Liquid Staking: Deposit XLM and receive sXLM tokens that can be freely transferred and traded while earning yield.

Real Yield: Yield is generated from actual DeFi activity through Soroswap LP positions, not inflationary rewards.

No Lock-up: Withdraw staked XLM at any time without waiting periods or penalties.

Composability: sXLM tokens follow the SEP-41 standard and can be integrated into other Stellar DeFi protocols.

On-Chain Strategy: Yield generation logic is deployed as a smart contract, enabling trustless and permissionless yield harvesting.

---

## Protocol Architecture

```
                                Soroswap AMM
                               (XLM/USDC Pool)
                                     |
                                     |
                              Yield Strategy
                                 Contract
                                     |
                                     |
    User Wallet <-----> Vault Contract <-----> sXLM Token
                              |
                              |
                         XLM Deposits
```

The protocol consists of three core smart contracts:

Vault Contract: The central contract that manages all deposits and withdrawals. It holds XLM, calculates exchange rates, and coordinates with the sXLM token contract for minting and burning.

sXLM Token Contract: A SEP-41 compliant token that represents staked XLM. The token is fully transferable and can only be minted or burned by the vault contract.

Yield Strategy Contract: Manages the protocol's position in Soroswap's XLM/USDC liquidity pool. It handles depositing liquidity, harvesting trading fees, and returning yield to the vault.

---

## How It Works

### Staking Process

1. User calls deposit() on the vault contract with XLM amount
2. Vault transfers XLM from user to itself
3. Vault calculates sXLM to mint based on current exchange rate
4. Vault instructs sXLM token contract to mint tokens to user
5. User receives sXLM tokens representing their stake

### Yield Generation

1. Protocol deposits XLM to Soroswap XLM/USDC liquidity pool
2. LP position earns 0.3% fee on all trades in the pool
3. Yield harvester removes liquidity and calculates profit
4. Profit is added to vault's total assets
5. Exchange rate increases, benefiting all sXLM holders

### Unstaking Process

1. User calls withdraw() on vault with sXLM amount
2. Vault calculates XLM to return based on current exchange rate
3. Vault instructs sXLM token contract to burn user's tokens
4. Vault transfers XLM (principal + yield) to user

---

## Mathematics

### Exchange Rate

The exchange rate determines how much XLM each sXLM token is worth.

```
exchange_rate = total_assets / total_supply

total_assets  = All XLM held by the vault including accrued yield
total_supply  = Total sXLM tokens in circulation
```

### Deposit Calculation

When a user deposits XLM, they receive sXLM based on the current exchange rate.

```
sxlm_received = xlm_deposited / exchange_rate
```

Example:
```
User deposits:    100 XLM
Exchange rate:    1.25
sXLM received:    100 / 1.25 = 80 sXLM
```

### Withdrawal Calculation

When a user withdraws, they receive XLM based on the current exchange rate.

```
xlm_received = sxlm_burned * exchange_rate
```

Example:
```
User burns:       80 sXLM
Exchange rate:    1.50 (increased due to yield)
XLM received:     80 * 1.50 = 120 XLM
Profit:           120 - 100 = 20 XLM
```

### Yield Distribution

Yield is distributed to all holders proportionally through the exchange rate mechanism.

```
Before yield addition:
    total_assets:   1000 XLM
    total_supply:   1000 sXLM
    exchange_rate:  1.00

After adding 100 XLM yield:
    total_assets:   1100 XLM
    total_supply:   1000 sXLM (unchanged)
    exchange_rate:  1.10

Result: Every sXLM holder's position is now worth 10% more
```

### APY Estimation

```
Soroswap LP fee:          0.3% per trade
Average daily volume:     Variable based on market activity
LP share of fees:         Proportional to liquidity provided

Estimated APY range:      15% - 40%
```

---

## Smart Contract Functions

### Vault Contract

```
initialize(sxlm_token, admin, xlm_token)
    Initializes the vault with required token addresses.
    Can only be called once.

deposit(user, amount) returns shares
    Deposits XLM and mints sXLM to the user.
    Requires user authorization.
    Returns the number of sXLM tokens minted.

withdraw(user, shares) returns amount
    Burns sXLM and returns XLM to the user.
    Requires user authorization.
    Returns the amount of XLM withdrawn.

add_yield(amount)
    Adds yield to the vault, increasing the exchange rate.
    Restricted to admin.

get_exchange_rate() returns rate
    Returns the current exchange rate with 7 decimal precision.

get_total_assets() returns amount
    Returns the total XLM held by the vault.
```

### sXLM Token Contract

```
initialize(minter, admin)
    Initializes the token with the vault as the authorized minter.

mint(to, amount)
    Mints new sXLM tokens.
    Restricted to vault contract.

burn(from, amount)
    Burns sXLM tokens.
    Restricted to vault contract.

transfer(from, to, amount)
    Transfers sXLM between addresses.
    Requires sender authorization.

balance(address) returns amount
    Returns the sXLM balance of an address.

total_supply() returns amount
    Returns the total sXLM tokens in circulation.
```

### Yield Strategy Contract

```
initialize(admin, vault, router, xlm_token, usdc_token, lp_pair)
    Initializes the strategy with Soroswap integration addresses.

deposit(from, amount) returns liquidity
    Deposits XLM into the Soroswap liquidity pool.
    Swaps 50% of XLM to USDC and provides liquidity.
    Returns LP tokens received.

withdraw(to) returns amount
    Withdraws all liquidity from Soroswap.
    Converts all assets back to XLM.
    Returns total XLM withdrawn.

harvest() returns yield
    Harvests trading fees from the LP position.
    Calculates profit over deposited amount.
    Returns yield to vault.
    Re-establishes LP position.

get_lp_balance() returns amount
    Returns current LP token balance.

get_total_deposited() returns amount
    Returns total XLM deposited into strategy.
```

---

## Installation

### Prerequisites

```
Rust (latest stable)
wasm32-unknown-unknown target
Stellar CLI v25 or higher
Node.js v18 or higher
Freighter wallet extension
```

### Build from Source

```
git clone https://github.com/yourusername/sxlm-protocol
cd sxlm-protocol

rustup target add wasm32-unknown-unknown

cargo build --release --target wasm32-unknown-unknown

cd frontend
npm install
```

---

## Running the Protocol

### Start Frontend

```
cd frontend
npm run dev
```

Access the application at http://localhost:3000

### Start Yield Bot

```
./scripts/real-yield-bot.sh
```

The yield bot harvests fees from Soroswap every 30 seconds and adds yield to the vault.

### Monitor Status

```
./scripts/admin.sh status
```

Displays current exchange rate, total assets, and sXLM supply.

---

## Administration Scripts

### Protocol Status

```
./scripts/admin.sh status
```

### Add Yield Manually

```
./scripts/admin.sh yield <xlm_amount>
```

### Check Address Balance

```
./scripts/check-balance.sh <stellar_address>
```

### Soroswap LP Management

```
./scripts/soroswap-lp.sh status
./scripts/soroswap-lp.sh add <xlm_amount>
./scripts/soroswap-lp.sh remove
```

### On-Chain Yield Strategy

```
./scripts/onchain-yield.sh status
./scripts/onchain-yield.sh deposit <xlm_amount>
./scripts/onchain-yield.sh harvest
./scripts/onchain-yield.sh withdraw
```

---

## Project Structure

```
sxlm-protocol/
    contracts/
        sxlm-token/
            src/lib.rs
            Cargo.toml
        vault/
            src/lib.rs
            Cargo.toml
        yield-strategy/
            src/lib.rs
            Cargo.toml
    frontend/
        src/
            app/page.tsx
            lib/stellar.ts
            components/
        package.json
    scripts/
        admin.sh
        real-yield-bot.sh
        check-balance.sh
        soroswap-lp.sh
        onchain-yield.sh
    deployments/
        testnet.json
    Cargo.toml
    README.md
```

---

## Security Considerations

The protocol implements several security measures:

Reentrancy Protection: All state-changing functions include guards against reentrancy attacks.

Access Control: Minting and burning of sXLM tokens is restricted to the vault contract. Yield addition is restricted to the admin address.

Minimum Amounts: Deposits and withdrawals enforce minimum amounts to prevent dust attacks.

Pausability: The protocol can be paused in case of emergencies.

---

## Technology Stack

Smart Contracts: Rust, Soroban SDK

Frontend: Next.js, TypeScript, Tailwind CSS

Wallet Integration: Freighter API

DeFi Integration: Soroswap AMM

Blockchain: Stellar Network (Soroban)

---

## License

MIT License

---

## Links

Protocol Frontend: http://localhost:3000 (local deployment)

Vault Contract: https://stellar.expert/explorer/testnet/contract/CCPQCPQYS3ILXSSZ6QHV2IFZV3VOE4LGQM2RDQY7OE3QOXFJLBSLTEF2

sXLM Token: https://stellar.expert/explorer/testnet/contract/CDVDH7B7PMKDWTL2XG65NMTUXRAMCOVWUU2NWJMO2RHU444GRCQR6UW5

Yield Strategy: https://stellar.expert/explorer/testnet/contract/CABQXPUO34ZPJ3BVUMQA3VDJBSZIOEA3QAPXYLJEE43I5F24S56YMMYB

Soroswap: https://testnet.soroswap.finance

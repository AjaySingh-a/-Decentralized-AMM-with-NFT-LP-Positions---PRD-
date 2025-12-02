# Decentralized AMM with NFT LP Positions

A Sui Move implementation of an Automated Market Maker (AMM) with NFT-based liquidity provider positions using the constant product formula (x * y = k).

## Project Structure

```
AMM/
├── Move.toml              # Package configuration
├── sources/               # Smart contract source files
│   ├── liquidity_pool.move    # Core AMM logic with x*y=k formula
│   ├── stable_swap_pool.move  # StableSwap pool with amplification
│   ├── lp_position.move       # NFT LP position management
│   ├── pool_factory.move      # Pool creation and registry
│   ├── token_a.move           # TokenA custom coin
│   └── token_b.move           # TokenB custom coin
├── tests/                 # Test files
│   ├── liquidity_pool_test.move
│   ├── stable_swap_pool_test.move
│   ├── lp_position_test.move
│   └── pool_factory_test.move
└── README.md             # This file
```

## Features

- **Constant Product AMM**: Implements x * y = k formula for swaps
- **StableSwap Pool**: Optimized AMM for stablecoin pairs with amplification coefficient
- **NFT LP Positions**: Each liquidity position is represented as an NFT
- **Fee Distribution**: Automatic fee accumulation and claiming mechanism
- **Slippage Protection**: Minimum output validation for swaps and liquidity operations
- **Pool Factory**: Centralized pool creation and management
- **Multiple Fee Tiers**: Support for 0.05%, 0.3%, and 1% fee rates

## Core Modules

### 1. `liquidity_pool.move`
Core AMM implementation with:
- Pool creation and management
- Add/remove liquidity operations
- Swap execution (A→B and B→A)
- Fee accumulation
- Reserve tracking

### 2. `lp_position.move`
NFT-based LP position management:
- Position creation (minting)
- LP share tracking
- Fee accumulation per position
- Fee claiming
- Position updates and burning

### 3. `pool_factory.move`
Pool factory for:
- Creating new pools
- Pool registry and lookup
- Fee tier management

### 4. `stable_swap_pool.move`
StableSwap pool implementation:
- Amplification coefficient for lower slippage
- Optimized for stablecoin pairs
- Same NFT position system
- Fee distribution mechanism

## Building the Project

### Prerequisites

1. Install Sui CLI:
   ```bash
   cargo install --locked --git https://github.com/MystenLabs/sui.git --branch devnet sui
   ```

2. Verify installation:
   ```bash
   sui --version
   ```

### Build Commands

1. **Build the project:**
   ```bash
   sui move build
   ```

2. **Run tests:**
   ```bash
   sui move test
   ```

3. **Run specific test:**
   ```bash
   sui move test --filter test_name
   ```

## Testnet Deployment

### 1. Set Up Sui Testnet Environment

```bash
# Create a new wallet (if you don't have one)
sui client new-address ed25519

# Switch to testnet
sui client switch --env testnet

# Request testnet SUI tokens
sui client faucet
```

### 2. Publish the Package

```bash
# Publish to testnet
sui client publish --gas-budget 100000000

# Save the package ID from the output
# Example: Package ID: 0x1234567890abcdef...
```

### 3. Interact with the Contracts

After publishing, you'll receive:
- **Package ID**: The published package identifier
- **Object IDs**: IDs for created objects (factory, pools, positions)

#### Create a Pool Factory

```bash
sui client call --package <PACKAGE_ID> \
  --module pool_factory \
  --function create_factory \
  --gas-budget 10000000
```

#### Create a Pool

```bash
sui client call --package <PACKAGE_ID> \
  --module pool_factory \
  --function create_pool \
  --args <FACTORY_ID> <TOKEN_A_ID> <TOKEN_B_ID> 30 \
  --gas-budget 10000000
```

#### Add Liquidity

```bash
sui client call --package <PACKAGE_ID> \
  --module liquidity_pool \
  --function add_liquidity \
  --args <POOL_ID> <COIN_A> <COIN_B> 0 \
  --gas-budget 10000000
```

#### Execute a Swap

```bash
# Swap token A to token B
sui client call --package <PACKAGE_ID> \
  --module liquidity_pool \
  --function swap_a_to_b \
  --args <POOL_ID> <COIN_IN> <MIN_AMOUNT_OUT> \
  --gas-budget 10000000
```

#### Claim Fees

```bash
sui client call --package <PACKAGE_ID> \
  --module lp_position \
  --function claim_fees \
  --args <POSITION_ID> \
  --gas-budget 10000000
```

### 4. View Objects

```bash
# View pool details
sui client object <POOL_ID>

# View LP position
sui client object <POSITION_ID>

# View factory
sui client object <FACTORY_ID>
```

## Testing

### Run All Tests

```bash
sui move test
```

### Test Coverage

The test suite includes:

- **Pool Creation**: Verify pool initialization
- **Add Liquidity**: Test initial and subsequent liquidity additions
- **Remove Liquidity**: Test partial and full liquidity removal
- **Swaps**: Test A→B and B→A swaps with fee calculation
- **Fee Distribution**: Verify fee accumulation and claiming
- **LP Position Management**: Test NFT creation, updates, and burning
- **Error Cases**: Test invalid inputs and edge cases

### Expected Test Output

```
Running Move unit tests
[ PASS    ] amm::liquidity_pool_test::test_create_pool
[ PASS    ] amm::liquidity_pool_test::test_add_initial_liquidity
[ PASS    ] amm::liquidity_pool_test::test_add_liquidity_after_initial
[ PASS    ] amm::liquidity_pool_test::test_swap_a_to_b
[ PASS    ] amm::liquidity_pool_test::test_remove_liquidity
[ PASS    ] amm::liquidity_pool_test::test_fee_distribution
[ PASS    ] amm::lp_position_test::test_create_position
[ PASS    ] amm::lp_position_test::test_update_lp_share
[ PASS    ] amm::lp_position_test::test_add_fees
[ PASS    ] amm::lp_position_test::test_claim_fees
[ PASS    ] amm::pool_factory_test::test_create_factory
[ PASS    ] amm::pool_factory_test::test_create_pool
[ PASS    ] amm::pool_factory_test::test_create_multiple_pools
[ PASS    ] amm::stable_swap_pool_test::test_create_stable_pool
[ PASS    ] amm::stable_swap_pool_test::test_add_liquidity_stable_pool
[ PASS    ] amm::stable_swap_pool_test::test_swap_stable_pool_a_to_b
[ PASS    ] amm::stable_swap_pool_test::test_swap_stable_pool_b_to_a
[ PASS    ] amm::stable_swap_pool_test::test_remove_liquidity_stable_pool
[ PASS    ] amm::stable_swap_pool_test::test_distribute_fees_stable_pool
[ PASS    ] amm::stable_swap_pool_test::test_invalid_amplification_zero
[ PASS    ] amm::stable_swap_pool_test::test_slippage_protection_stable_pool

Test result: OK. Total tests: 24; passed: 24
```

## Key Functions

### Pool Factory

- `create_factory(ctx)`: Create a new pool factory
- `create_pool(factory, token_a, token_b, fee_rate, ctx)`: Create a new liquidity pool

### Liquidity Pool

- `create_pool(token_a, token_b, fee_rate, ctx)`: Create a pool instance
- `add_liquidity(pool, coin_a, coin_b, min_lp_shares, ctx)`: Add liquidity and mint LP NFT
- `remove_liquidity(pool, position, lp_shares, min_a, min_b, ctx)`: Remove liquidity and burn NFT
- `swap_a_to_b(pool, coin_in, min_out, ctx)`: Swap token A for token B
- `swap_b_to_a(pool, coin_in, min_out, ctx)`: Swap token B for token A
- `distribute_fees(pool, position)`: Distribute accumulated fees to LP position

### LP Position

- `create(pool_id, lp_share, ctx)`: Create new LP position NFT
- `update_lp_share(position, new_share)`: Update LP share amount
- `add_fees(position, fees_a, fees_b)`: Add claimable fees
- `claim_fees(position)`: Claim and reset accumulated fees
- `destroy(position)`: Burn position NFT

### StableSwap Pool

- `create_stable_pool(token_a, token_b, amplification, fee_bps, ctx)`: Create stable swap pool
- `add_liquidity(pool, coin_a, coin_b, min_lp_shares, ctx)`: Add liquidity to stable pool
- `remove_liquidity(pool, position, lp_shares, min_a, min_b, ctx)`: Remove liquidity
- `swap_a_to_b(pool, coin_in, min_out, ctx)`: Swap token A for token B in stable pool
- `swap_b_to_a(pool, coin_in, min_out, ctx)`: Swap token B for token A in stable pool
- `distribute_fees(pool, position)`: Distribute accumulated fees to LP position

## Mathematical Formulas

### Constant Product Formula
```
x * y = k
```

Where:
- `x` = reserve of token A
- `y` = reserve of token B
- `k` = constant product

### Swap Calculation
```
amount_out = (amount_in_after_fee * reserve_out) / (reserve_in + amount_in_after_fee)
```

### LP Share Calculation
- **Initial**: `shares = sqrt(amount_a * amount_b)`
- **Subsequent**: `shares = (amount_a * total_shares) / reserve_a`

### StableSwap Formula
StableSwap uses an amplification coefficient (A) to create a flatter curve:
- **Invariant**: `D = (A * n² * sum(x_i)) / (A * n² + 1)`
- **Amplification**: Higher A = flatter curve = lower slippage for balanced pairs
- **Typical Values**: A = 100-1000 for stablecoin pairs

## Security Considerations

- All operations validate minimum amounts (slippage protection)
- Fee rates are restricted to predefined values (5, 30, 100 basis points)
- Liquidity ratios are enforced with 0.5% tolerance
- Reserve updates maintain constant product invariant

## Gas Optimization

- Efficient reserve tracking
- Minimal storage operations
- Event emission for off-chain indexing
- Batch operations where possible

## PRD Deliverables Status

### ✅ Smart Contracts (All Implemented)
- [x] **PoolFactory** - Pool creation and registry
- [x] **LiquidityPool** - Constant product AMM (x*y=k)
- [x] **StableSwapPool** - Optimized AMM for stablecoin pairs
- [x] **LPPositionNFT** - NFT-based LP positions
- [x] **FeeDistributor** - Integrated fee distribution mechanism
- [x] **SlippageProtection** - Integrated slippage protection

### ✅ Testing (24/24 Tests Passing)
- [x] Comprehensive test suite
- [x] AMM mathematical verification
- [x] Integration test scenarios
- [x] Edge case handling
- [x] Error condition testing

## Limitations & Future Enhancements

Current implementation uses SUI for both tokens in the demo. For production:

1. **Multi-token Support**: Extend to support arbitrary token types
2. **Auto-compounding**: Automatic fee reinvestment
3. **Price Oracle**: Integration with price feeds
4. **Liquidity Mining**: Additional reward mechanisms
5. **Governance**: DAO-based protocol upgrades

## License

This project is provided as-is for educational and assessment purposes.

## Support

For issues or questions, refer to the Sui documentation:
- [Sui Documentation](https://docs.sui.io/)
- [Sui Move Book](https://move-language.github.io/move/)
- [Sui Discord](https://discord.gg/sui)


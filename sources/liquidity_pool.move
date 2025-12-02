module amm::liquidity_pool;

use sui::balance::Balance;
use sui::coin::Coin;
use sui::sui::SUI;
use amm::lp_position::LPPosition;

/// Error codes
const EInvalidAmount: u64 = 0;
const ESlippageExceeded: u64 = 1;
const EInvalidRatio: u64 = 2;
const EInsufficientLPShares: u64 = 3;
const EEmptyPool: u64 = 4;
const EInvalidReserves: u64 = 6;
const EOutputExceedsReserve: u64 = 7;

/// Fee configuration
public struct FeeConfig has copy, drop, store {
    fee_bps: u64, // Fee in basis points
}

/// Pool object containing reserves and state
public struct Pool has key, store {
    id: sui::object::UID,
    token_a: sui::object::ID,
    token_b: sui::object::ID,
    reserve_a: u64,
    reserve_b: u64,
    total_lp_shares: u64,
    fee_accumulator_a: u64,
    fee_accumulator_b: u64,
    fee_config: FeeConfig,
    balance_a: Balance<SUI>, // Simplified: using SUI for both tokens in demo
    balance_b: Balance<SUI>,
}

/// Event emitted when liquidity is added
public struct LiquidityAdded has copy, drop {
    pool_id: sui::object::ID,
    amount_a: u64,
    amount_b: u64,
    lp_shares_minted: u64,
    position_id: sui::object::ID,
}

/// Event emitted when liquidity is removed
public struct LiquidityRemoved has copy, drop {
    pool_id: sui::object::ID,
    amount_a: u64,
    amount_b: u64,
    lp_shares_burned: u64,
}

/// Event emitted when a swap occurs
public struct SwapExecuted has copy, drop {
    pool_id: sui::object::ID,
    token_in: sui::object::ID,
    token_out: sui::object::ID,
    amount_in: u64,
    amount_out: u64,
    fee_collected: u64,
}

/// Event emitted when fees are distributed
public struct FeesDistributed has copy, drop {
    pool_id: sui::object::ID,
    fees_a: u64,
    fees_b: u64,
}

/// Create a new liquidity pool
public fun create_pool(
    token_a: sui::object::ID,
    token_b: sui::object::ID,
    fee_rate: u64,
    ctx: &mut sui::tx_context::TxContext
): Pool {
    Pool {
        id: sui::object::new(ctx),
        token_a,
        token_b,
        reserve_a: 0,
        reserve_b: 0,
        total_lp_shares: 0,
        fee_accumulator_a: 0,
        fee_accumulator_b: 0,
        fee_config: FeeConfig { fee_bps: fee_rate },
        balance_a: sui::balance::zero(),
        balance_b: sui::balance::zero(),
    }
}

/// Create FeeConfig
public fun create_fee_config(fee_bps: u64): FeeConfig {
    FeeConfig { fee_bps }
}

/// Get fee_bps from FeeConfig
public fun fee_bps(config: &FeeConfig): u64 {
    config.fee_bps
}

/// Get pool ID
public fun pool_id(pool: &Pool): sui::object::ID {
    sui::object::id(pool)
}

/// Get reserves
public fun reserves(pool: &Pool): (u64, u64) {
    (pool.reserve_a, pool.reserve_b)
}

/// Get total LP shares
public fun total_lp_shares(pool: &Pool): u64 {
    pool.total_lp_shares
}

/// Internal helper for adding liquidity
fun add_liquidity_internal(
    pool: &mut Pool,
    coin_a: Coin<SUI>,
    coin_b: Coin<SUI>,
    min_lp_shares: u64,
    ctx: &mut sui::tx_context::TxContext
): (LPPosition, u64) {
    let amount_a = sui::coin::value(&coin_a);
    let amount_b = sui::coin::value(&coin_b);
    
    // Validate amounts
    assert!(amount_a > 0 && amount_b > 0, EInvalidAmount);
    
    let lp_shares_minted = if (pool.total_lp_shares == 0) {
        // First liquidity provision: use geometric mean
        let geometric_mean = ((amount_a as u256) * (amount_b as u256));
        let shares = (geometric_mean / 1000000) as u64; // Scale down for precision
        pool.reserve_a = amount_a;
        pool.reserve_b = amount_b;
        pool.total_lp_shares = shares;
        shares
    } else {
        // Calculate required ratio
        let required_b = (((amount_a as u256) * (pool.reserve_b as u256)) / (pool.reserve_a as u256)) as u64;
        
        // Slippage protection: Allow 0.5% tolerance, but check if ratio is too far off
        let tolerance = required_b * 5 / 1000;
        let min_b = if (required_b > tolerance) { required_b - tolerance } else { 0 };
        let max_b = required_b + tolerance;
        
        // Check if ratio is acceptable
        assert!(amount_b >= min_b && amount_b <= max_b, ESlippageExceeded);
        
        // Additional check: ensure ratio deviation is not too large
        let ratio_deviation = if (required_b > 0) {
            if (amount_b > required_b) {
                ((((amount_b - required_b) as u256) * 10000) / (required_b as u256)) as u64
            } else {
                ((((required_b - amount_b) as u256) * 10000) / (required_b as u256)) as u64
            }
        } else {
            0
        };
        assert!(ratio_deviation <= 50, EInvalidRatio); // Max 0.5% deviation
        
        // Calculate LP shares to mint
        let shares = (((amount_a as u256) * (pool.total_lp_shares as u256)) / (pool.reserve_a as u256)) as u64;
        assert!(shares >= min_lp_shares, ESlippageExceeded);
        
        pool.reserve_a = pool.reserve_a + amount_a;
        pool.reserve_b = pool.reserve_b + amount_b;
        pool.total_lp_shares = pool.total_lp_shares + shares;
        shares
    };
    
    // Transfer coins to pool
    let balance_a = sui::coin::into_balance(coin_a);
    let balance_b = sui::coin::into_balance(coin_b);
    sui::balance::join(&mut pool.balance_a, balance_a);
    sui::balance::join(&mut pool.balance_b, balance_b);
    
    // Create LP position NFT
    let position = amm::lp_position::create(
        pool_id(pool),
        lp_shares_minted,
        ctx
    );
    
    let pool_id_val = pool_id(pool);
    let position_id = amm::lp_position::id(&position);
    
    sui::event::emit(LiquidityAdded {
        pool_id: pool_id_val,
        amount_a,
        amount_b,
        lp_shares_minted,
        position_id,
    });
    
    (position, lp_shares_minted)
}

/// Add liquidity to the pool (public fun for testing)
/// Returns: (position, lp_shares_minted)
public fun add_liquidity(
    pool: &mut Pool,
    coin_a: Coin<SUI>,
    coin_b: Coin<SUI>,
    min_lp_shares: u64,
    ctx: &mut sui::tx_context::TxContext
): (LPPosition, u64) {
    add_liquidity_internal(pool, coin_a, coin_b, min_lp_shares, ctx)
}

/// Add liquidity to the pool (entry function for production)
/// Transfers position to caller
public fun add_liquidity_entry(
    pool: &mut Pool,
    coin_a: Coin<SUI>,
    coin_b: Coin<SUI>,
    min_lp_shares: u64,
    ctx: &mut sui::tx_context::TxContext
) {
    let (position, _lp_shares) = add_liquidity_internal(pool, coin_a, coin_b, min_lp_shares, ctx);
    // Transfer position to caller
    sui::transfer::public_transfer(position, sui::tx_context::sender(ctx));
}

/// Remove liquidity from the pool (public fun for testing)
/// Returns: (coin_a, coin_b, lp_shares_burned)
public fun remove_liquidity(
    pool: &mut Pool,
    position: &mut LPPosition,
    lp_shares_to_remove: u64,
    min_amount_a: u64,
    min_amount_b: u64,
    ctx: &mut sui::tx_context::TxContext
): (Coin<SUI>, Coin<SUI>, u64) {
    let current_shares = amm::lp_position::lp_share(position);
    assert!(lp_shares_to_remove <= current_shares, EInsufficientLPShares);
    assert!(pool.total_lp_shares > 0, EEmptyPool);
    
    // Calculate token amounts to return
    let amount_a = (((lp_shares_to_remove as u256) * (pool.reserve_a as u256)) / (pool.total_lp_shares as u256)) as u64;
    let amount_b = (((lp_shares_to_remove as u256) * (pool.reserve_b as u256)) / (pool.total_lp_shares as u256)) as u64;
    
    // Slippage protection
    assert!(amount_a >= min_amount_a && amount_b >= min_amount_b, ESlippageExceeded);
    
    // Update reserves
    pool.reserve_a = pool.reserve_a - amount_a;
    pool.reserve_b = pool.reserve_b - amount_b;
    pool.total_lp_shares = pool.total_lp_shares - lp_shares_to_remove;
    
    let pool_id_val = pool_id(pool);
    
    // Update position
    let new_shares = current_shares - lp_shares_to_remove;
    if (new_shares > 0) {
        amm::lp_position::update_lp_share(position, new_shares);
    };
    
    // Extract coins from pool balances
    let coin_a = sui::coin::from_balance(sui::balance::split(&mut pool.balance_a, amount_a), ctx);
    let coin_b = sui::coin::from_balance(sui::balance::split(&mut pool.balance_b, amount_b), ctx);
    
    sui::event::emit(LiquidityRemoved {
        pool_id: pool_id_val,
        amount_a,
        amount_b,
        lp_shares_burned: lp_shares_to_remove,
    });
    
    (coin_a, coin_b, lp_shares_to_remove)
}

/// Remove liquidity from the pool (entry function for production)
/// Transfers coins to caller
public fun remove_liquidity_entry(
    pool: &mut Pool,
    position: &mut LPPosition,
    lp_shares_to_remove: u64,
    min_amount_a: u64,
    min_amount_b: u64,
    ctx: &mut sui::tx_context::TxContext
) {
    let (coin_a, coin_b, _) = remove_liquidity(pool, position, lp_shares_to_remove, min_amount_a, min_amount_b, ctx);
    // Transfer coins to caller
    sui::transfer::public_transfer(coin_a, sui::tx_context::sender(ctx));
    sui::transfer::public_transfer(coin_b, sui::tx_context::sender(ctx));
}

/// Execute a swap (swapping token A for token B) - public fun for testing
/// Returns: (coin_out, fee_collected)
public fun swap_a_to_b(
    pool: &mut Pool,
    coin_in: Coin<SUI>,
    min_amount_out: u64,
    ctx: &mut sui::tx_context::TxContext
): (Coin<SUI>, u64) {
    let amount_in = sui::coin::value(&coin_in);
    assert!(amount_in > 0, EInvalidAmount);
    assert!(pool.reserve_a > 0 && pool.reserve_b > 0, EInvalidReserves);
    
    // Calculate fee using FeeConfig
    let fee = (((amount_in as u256) * (pool.fee_config.fee_bps as u256)) / 10000) as u64;
    let amount_in_after_fee = amount_in - fee;
    
    // Calculate output using constant product formula: (x + dx) * (y - dy) = k
    // dy = (y * dx) / (x + dx)
    let amount_out = (((amount_in_after_fee as u256) * (pool.reserve_b as u256)) / ((pool.reserve_a as u256) + (amount_in_after_fee as u256))) as u64;
    
    // Slippage protection: require actual output >= minimum output
    assert!(amount_out >= min_amount_out, ESlippageExceeded);
    assert!(amount_out < pool.reserve_b, EOutputExceedsReserve);
    
    // Update reserves
    pool.reserve_a = pool.reserve_a + amount_in;
    pool.reserve_b = pool.reserve_b - amount_out;
    // Accumulate fees
    pool.fee_accumulator_a = pool.fee_accumulator_a + fee;
    
    // Transfer input to pool
    let balance_in = sui::coin::into_balance(coin_in);
    sui::balance::join(&mut pool.balance_a, balance_in);
    
    // Extract output from pool
    let coin_out = sui::coin::from_balance(sui::balance::split(&mut pool.balance_b, amount_out), ctx);
    
    let pool_id_val = pool_id(pool);
    
    sui::event::emit(SwapExecuted {
        pool_id: pool_id_val,
        token_in: pool.token_a,
        token_out: pool.token_b,
        amount_in,
        amount_out,
        fee_collected: fee,
    });
    
    (coin_out, fee)
}

/// Execute a swap (swapping token A for token B) - entry function for production
/// Transfers output coin to caller
public fun swap_a_to_b_entry(
    pool: &mut Pool,
    coin_in: Coin<SUI>,
    min_amount_out: u64,
    ctx: &mut sui::tx_context::TxContext
) {
    let (coin_out, _fee) = swap_a_to_b(pool, coin_in, min_amount_out, ctx);
    // Transfer output coin to caller
    sui::transfer::public_transfer(coin_out, sui::tx_context::sender(ctx));
}

/// Execute a swap (swapping token B for token A) - public fun for testing
/// Returns: (coin_out, fee_collected)
public fun swap_b_to_a(
    pool: &mut Pool,
    coin_in: Coin<SUI>,
    min_amount_out: u64,
    ctx: &mut sui::tx_context::TxContext
): (Coin<SUI>, u64) {
    let amount_in = sui::coin::value(&coin_in);
    assert!(amount_in > 0, EInvalidAmount);
    assert!(pool.reserve_a > 0 && pool.reserve_b > 0, EInvalidReserves);
    
    // Calculate fee using FeeConfig
    let fee = (((amount_in as u256) * (pool.fee_config.fee_bps as u256)) / 10000) as u64;
    let amount_in_after_fee = amount_in - fee;
    
    // Calculate output using constant product formula
    let amount_out = (((amount_in_after_fee as u256) * (pool.reserve_a as u256)) / ((pool.reserve_b as u256) + (amount_in_after_fee as u256))) as u64;
    
    // Slippage protection: require actual output >= minimum output
    assert!(amount_out >= min_amount_out, ESlippageExceeded);
    assert!(amount_out < pool.reserve_a, EOutputExceedsReserve);
    
    // Update reserves
    pool.reserve_b = pool.reserve_b + amount_in;
    pool.reserve_a = pool.reserve_a - amount_out;
    // Accumulate fees
    pool.fee_accumulator_b = pool.fee_accumulator_b + fee;
    
    // Transfer input to pool
    let balance_in = sui::coin::into_balance(coin_in);
    sui::balance::join(&mut pool.balance_b, balance_in);
    
    // Extract output from pool
    let coin_out = sui::coin::from_balance(sui::balance::split(&mut pool.balance_a, amount_out), ctx);
    
    let pool_id_val = pool_id(pool);
    
    sui::event::emit(SwapExecuted {
        pool_id: pool_id_val,
        token_in: pool.token_b,
        token_out: pool.token_a,
        amount_in,
        amount_out,
        fee_collected: fee,
    });
    
    (coin_out, fee)
}

/// Execute a swap (swapping token B for token A) - entry function for production
/// Transfers output coin to caller
public fun swap_b_to_a_entry(
    pool: &mut Pool,
    coin_in: Coin<SUI>,
    min_amount_out: u64,
    ctx: &mut sui::tx_context::TxContext
) {
    let (coin_out, _fee) = swap_b_to_a(pool, coin_in, min_amount_out, ctx);
    // Transfer output coin to caller
    sui::transfer::public_transfer(coin_out, sui::tx_context::sender(ctx));
}

/// Distribute accumulated fees to LP positions
public fun distribute_fees(
    pool: &mut Pool,
    position: &mut LPPosition,
) {
    if (pool.total_lp_shares == 0) {
        return
    };
    
    let lp_share = amm::lp_position::lp_share(position);
    let share_ratio = (((lp_share as u256) * 1000000) / (pool.total_lp_shares as u256)) as u64;
    
    let fees_a = (((pool.fee_accumulator_a as u256) * (share_ratio as u256)) / 1000000) as u64;
    let fees_b = (((pool.fee_accumulator_b as u256) * (share_ratio as u256)) / 1000000) as u64;
    
    if (fees_a > 0 || fees_b > 0) {
        amm::lp_position::add_fees(position, fees_a, fees_b);
        pool.fee_accumulator_a = pool.fee_accumulator_a - fees_a;
        pool.fee_accumulator_b = pool.fee_accumulator_b - fees_b;
        
        sui::event::emit(FeesDistributed {
            pool_id: pool_id(pool),
            fees_a,
            fees_b,
        });
    }
}

/// Get fee accumulators
public fun fee_accumulators(pool: &Pool): (u64, u64) {
    (pool.fee_accumulator_a, pool.fee_accumulator_b)
}

/// Get fee rate (for backward compatibility)
public fun fee_rate(pool: &Pool): u64 {
    pool.fee_config.fee_bps
}

/// Get token IDs
public fun token_ids(pool: &Pool): (sui::object::ID, sui::object::ID) {
    (pool.token_a, pool.token_b)
}

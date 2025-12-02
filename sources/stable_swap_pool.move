module amm::stable_swap_pool;

use sui::balance::Balance;
use sui::coin::Coin;
use sui::sui::SUI;
use amm::lp_position::LPPosition;

/// Error codes
const EInvalidAmount: u64 = 0;
const ESlippageExceeded: u64 = 1;
const EInsufficientLPShares: u64 = 3;
const EEmptyPool: u64 = 4;
const EInvalidReserves: u64 = 6;
const EOutputExceedsReserve: u64 = 7;
const EInvalidAmplification: u64 = 8;

/// StableSwap pool with amplification coefficient for lower slippage
public struct StableSwapPool has key, store {
    id: sui::object::UID,
    token_a: sui::object::ID,
    token_b: sui::object::ID,
    reserve_a: u64,
    reserve_b: u64,
    total_lp_shares: u64,
    fee_accumulator_a: u64,
    fee_accumulator_b: u64,
    amplification: u64, // Amplification coefficient (A) - typically 100-1000
    fee_bps: u64, // Fee in basis points
    balance_a: Balance<SUI>,
    balance_b: Balance<SUI>,
}

/// Event emitted when liquidity is added to stable swap pool
public struct StableLiquidityAdded has copy, drop {
    pool_id: sui::object::ID,
    amount_a: u64,
    amount_b: u64,
    lp_shares_minted: u64,
    position_id: sui::object::ID,
}

/// Event emitted when liquidity is removed from stable swap pool
public struct StableLiquidityRemoved has copy, drop {
    pool_id: sui::object::ID,
    amount_a: u64,
    amount_b: u64,
    lp_shares_burned: u64,
}

/// Event emitted when a swap occurs in stable swap pool
public struct StableSwapExecuted has copy, drop {
    pool_id: sui::object::ID,
    token_in: sui::object::ID,
    token_out: sui::object::ID,
    amount_in: u64,
    amount_out: u64,
    fee_collected: u64,
}

/// Event emitted when fees are distributed in stable swap pool
public struct StableFeesDistributed has copy, drop {
    pool_id: sui::object::ID,
    fees_a: u64,
    fees_b: u64,
}

/// Create a new stable swap pool
/// amplification: Amplification coefficient (typically 100-1000, higher = flatter curve)
/// fee_bps: Fee in basis points (e.g., 5 for 0.05%)
public fun create_stable_pool(
    token_a: sui::object::ID,
    token_b: sui::object::ID,
    amplification: u64,
    fee_bps: u64,
    ctx: &mut sui::tx_context::TxContext
): StableSwapPool {
    // Validate amplification (must be between 1 and 10000)
    assert!(amplification >= 1 && amplification <= 10000, EInvalidAmplification);
    
    StableSwapPool {
        id: sui::object::new(ctx),
        token_a,
        token_b,
        reserve_a: 0,
        reserve_b: 0,
        total_lp_shares: 0,
        fee_accumulator_a: 0,
        fee_accumulator_b: 0,
        amplification,
        fee_bps,
        balance_a: sui::balance::zero(),
        balance_b: sui::balance::zero(),
    }
}

/// Get pool ID
public fun pool_id(pool: &StableSwapPool): sui::object::ID {
    sui::object::id(pool)
}

/// Get reserves
public fun reserves(pool: &StableSwapPool): (u64, u64) {
    (pool.reserve_a, pool.reserve_b)
}

/// Get total LP shares
public fun total_lp_shares(pool: &StableSwapPool): u64 {
    pool.total_lp_shares
}

/// Get amplification coefficient
public fun amplification(pool: &StableSwapPool): u64 {
    pool.amplification
}

/// Calculate invariant D for stable swap (simplified 2-token version)
/// D = (A * n^n * sum(x_i) + D) / (A * n^n + 1)
/// For 2 tokens: D ≈ (A * 4 * (x + y) + D) / (A * 4 + 1)
/// Simplified: D = (A * 4 * (x + y)) / (A * 4 + 1) when balanced
fun calculate_invariant(
    reserve_a: u64,
    reserve_b: u64,
    amplification: u64
): u256 {
    let sum = (reserve_a as u256) + (reserve_b as u256);
    let a = amplification as u256;
    let n_squared = 4; // n=2, n^n = 4
    
    // Simplified invariant: D = (A * n^2 * sum) / (A * n^2 + 1)
    // For better precision, we use: D ≈ (A * n^2 * sum) / (A * n^2 + 1) * precision_factor
    let numerator = a * n_squared * sum;
    let denominator = a * n_squared + 1;
    numerator / denominator
}

/// Calculate output amount for stable swap
/// Uses amplification to create flatter curve when reserves are balanced
fun calculate_stable_swap_output(
    amount_in: u64,
    reserve_in: u64,
    reserve_out: u64,
    amplification: u64
): u64 {
    if (reserve_in == 0 || reserve_out == 0) {
        return 0
    };
    
    // Calculate invariant before swap
    let d_before = calculate_invariant(reserve_in, reserve_out, amplification);
    
    // Calculate new reserve_in
    let new_reserve_in = reserve_in + amount_in;
    
    // Calculate new reserve_out to maintain invariant
    // D = (A * 4 * (x + y)) / (A * 4 + 1)
    // Solving for y: y = (D * (A * 4 + 1)) / (A * 4) - x
    let a = amplification as u256;
    let n_squared = 4;
    let denominator = a * n_squared;
    let numerator = d_before * (denominator + 1);
    let sum_after = numerator / denominator;
    
    // Calculate new reserve_out
    let new_reserve_out = if (sum_after > (new_reserve_in as u256)) {
        (sum_after - (new_reserve_in as u256)) as u64
    } else {
        0
    };
    
    // Output is the difference
    if (reserve_out > new_reserve_out) {
        reserve_out - new_reserve_out
    } else {
        0
    }
}

/// Internal helper for adding liquidity to stable pool
fun add_liquidity_internal(
    pool: &mut StableSwapPool,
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
        let shares = (geometric_mean / 1000000) as u64;
        pool.reserve_a = amount_a;
        pool.reserve_b = amount_b;
        pool.total_lp_shares = shares;
        shares
    } else {
        // For stable pools, we allow more flexible ratios due to amplification
        // Calculate required ratio with amplification consideration
        let required_b = (((amount_a as u256) * (pool.reserve_b as u256)) / (pool.reserve_a as u256)) as u64;
        
        // Stable pools have looser tolerance (1% instead of 0.5%) due to amplification
        let tolerance = required_b * 10 / 1000; // 1% tolerance
        let min_b = if (required_b > tolerance) { required_b - tolerance } else { 0 };
        let max_b = required_b + tolerance;
        
        // Check if ratio is acceptable
        assert!(amount_b >= min_b && amount_b <= max_b, ESlippageExceeded);
        
        // Calculate LP shares to mint (proportional to reserve increase)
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
    
    sui::event::emit(StableLiquidityAdded {
        pool_id: pool_id_val,
        amount_a,
        amount_b,
        lp_shares_minted,
        position_id,
    });
    
    (position, lp_shares_minted)
}

/// Add liquidity to stable swap pool (public fun for testing)
/// Returns: (position, lp_shares_minted)
public fun add_liquidity(
    pool: &mut StableSwapPool,
    coin_a: Coin<SUI>,
    coin_b: Coin<SUI>,
    min_lp_shares: u64,
    ctx: &mut sui::tx_context::TxContext
): (LPPosition, u64) {
    add_liquidity_internal(pool, coin_a, coin_b, min_lp_shares, ctx)
}

/// Add liquidity to stable swap pool (entry function for production)
/// Transfers position to caller
public fun add_liquidity_entry(
    pool: &mut StableSwapPool,
    coin_a: Coin<SUI>,
    coin_b: Coin<SUI>,
    min_lp_shares: u64,
    ctx: &mut sui::tx_context::TxContext
) {
    let (position, _lp_shares) = add_liquidity_internal(pool, coin_a, coin_b, min_lp_shares, ctx);
    sui::transfer::public_transfer(position, sui::tx_context::sender(ctx));
}

/// Remove liquidity from stable swap pool (public fun for testing)
/// Returns: (coin_a, coin_b, lp_shares_burned)
public fun remove_liquidity(
    pool: &mut StableSwapPool,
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
    
    sui::event::emit(StableLiquidityRemoved {
        pool_id: pool_id_val,
        amount_a,
        amount_b,
        lp_shares_burned: lp_shares_to_remove,
    });
    
    (coin_a, coin_b, lp_shares_to_remove)
}

/// Remove liquidity from stable swap pool (entry function for production)
/// Transfers coins to caller
public fun remove_liquidity_entry(
    pool: &mut StableSwapPool,
    position: &mut LPPosition,
    lp_shares_to_remove: u64,
    min_amount_a: u64,
    min_amount_b: u64,
    ctx: &mut sui::tx_context::TxContext
) {
    let (coin_a, coin_b, _) = remove_liquidity(pool, position, lp_shares_to_remove, min_amount_a, min_amount_b, ctx);
    sui::transfer::public_transfer(coin_a, sui::tx_context::sender(ctx));
    sui::transfer::public_transfer(coin_b, sui::tx_context::sender(ctx));
}

/// Execute a swap in stable pool (swapping token A for token B) - public fun for testing
/// Returns: (coin_out, fee_collected)
public fun swap_a_to_b(
    pool: &mut StableSwapPool,
    coin_in: Coin<SUI>,
    min_amount_out: u64,
    ctx: &mut sui::tx_context::TxContext
): (Coin<SUI>, u64) {
    let amount_in = sui::coin::value(&coin_in);
    assert!(amount_in > 0, EInvalidAmount);
    assert!(pool.reserve_a > 0 && pool.reserve_b > 0, EInvalidReserves);
    
    // Calculate fee
    let fee = (((amount_in as u256) * (pool.fee_bps as u256)) / 10000) as u64;
    let amount_in_after_fee = amount_in - fee;
    
    // Calculate output using stable swap formula with amplification
    let amount_out = calculate_stable_swap_output(
        amount_in_after_fee,
        pool.reserve_a,
        pool.reserve_b,
        pool.amplification
    );
    
    // Fallback to constant product if stable swap calculation fails
    let amount_out_final = if (amount_out == 0 || amount_out >= pool.reserve_b) {
        // Use constant product as fallback
        (((amount_in_after_fee as u256) * (pool.reserve_b as u256)) / ((pool.reserve_a as u256) + (amount_in_after_fee as u256))) as u64
    } else {
        amount_out
    };
    
    // Slippage protection
    assert!(amount_out_final >= min_amount_out, ESlippageExceeded);
    assert!(amount_out_final < pool.reserve_b, EOutputExceedsReserve);
    
    // Update reserves
    pool.reserve_a = pool.reserve_a + amount_in;
    pool.reserve_b = pool.reserve_b - amount_out_final;
    pool.fee_accumulator_a = pool.fee_accumulator_a + fee;
    
    // Transfer input to pool
    let balance_in = sui::coin::into_balance(coin_in);
    sui::balance::join(&mut pool.balance_a, balance_in);
    
    // Extract output from pool
    let coin_out = sui::coin::from_balance(sui::balance::split(&mut pool.balance_b, amount_out_final), ctx);
    
    let pool_id_val = pool_id(pool);
    
    sui::event::emit(StableSwapExecuted {
        pool_id: pool_id_val,
        token_in: pool.token_a,
        token_out: pool.token_b,
        amount_in,
        amount_out: amount_out_final,
        fee_collected: fee,
    });
    
    (coin_out, fee)
}

/// Execute a swap in stable pool (swapping token A for token B) - entry function for production
/// Transfers output coin to caller
public fun swap_a_to_b_entry(
    pool: &mut StableSwapPool,
    coin_in: Coin<SUI>,
    min_amount_out: u64,
    ctx: &mut sui::tx_context::TxContext
) {
    let (coin_out, _fee) = swap_a_to_b(pool, coin_in, min_amount_out, ctx);
    sui::transfer::public_transfer(coin_out, sui::tx_context::sender(ctx));
}

/// Execute a swap in stable pool (swapping token B for token A) - public fun for testing
/// Returns: (coin_out, fee_collected)
public fun swap_b_to_a(
    pool: &mut StableSwapPool,
    coin_in: Coin<SUI>,
    min_amount_out: u64,
    ctx: &mut sui::tx_context::TxContext
): (Coin<SUI>, u64) {
    let amount_in = sui::coin::value(&coin_in);
    assert!(amount_in > 0, EInvalidAmount);
    assert!(pool.reserve_a > 0 && pool.reserve_b > 0, EInvalidReserves);
    
    // Calculate fee
    let fee = (((amount_in as u256) * (pool.fee_bps as u256)) / 10000) as u64;
    let amount_in_after_fee = amount_in - fee;
    
    // Calculate output using stable swap formula with amplification
    let amount_out = calculate_stable_swap_output(
        amount_in_after_fee,
        pool.reserve_b,
        pool.reserve_a,
        pool.amplification
    );
    
    // Fallback to constant product if stable swap calculation fails
    let amount_out_final = if (amount_out == 0 || amount_out >= pool.reserve_a) {
        // Use constant product as fallback
        (((amount_in_after_fee as u256) * (pool.reserve_a as u256)) / ((pool.reserve_b as u256) + (amount_in_after_fee as u256))) as u64
    } else {
        amount_out
    };
    
    // Slippage protection
    assert!(amount_out_final >= min_amount_out, ESlippageExceeded);
    assert!(amount_out_final < pool.reserve_a, EOutputExceedsReserve);
    
    // Update reserves
    pool.reserve_b = pool.reserve_b + amount_in;
    pool.reserve_a = pool.reserve_a - amount_out_final;
    pool.fee_accumulator_b = pool.fee_accumulator_b + fee;
    
    // Transfer input to pool
    let balance_in = sui::coin::into_balance(coin_in);
    sui::balance::join(&mut pool.balance_b, balance_in);
    
    // Extract output from pool
    let coin_out = sui::coin::from_balance(sui::balance::split(&mut pool.balance_a, amount_out_final), ctx);
    
    let pool_id_val = pool_id(pool);
    
    sui::event::emit(StableSwapExecuted {
        pool_id: pool_id_val,
        token_in: pool.token_b,
        token_out: pool.token_a,
        amount_in,
        amount_out: amount_out_final,
        fee_collected: fee,
    });
    
    (coin_out, fee)
}

/// Execute a swap in stable pool (swapping token B for token A) - entry function for production
/// Transfers output coin to caller
public fun swap_b_to_a_entry(
    pool: &mut StableSwapPool,
    coin_in: Coin<SUI>,
    min_amount_out: u64,
    ctx: &mut sui::tx_context::TxContext
) {
    let (coin_out, _fee) = swap_b_to_a(pool, coin_in, min_amount_out, ctx);
    sui::transfer::public_transfer(coin_out, sui::tx_context::sender(ctx));
}

/// Distribute accumulated fees to LP positions in stable pool
public fun distribute_fees(
    pool: &mut StableSwapPool,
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
        
        sui::event::emit(StableFeesDistributed {
            pool_id: pool_id(pool),
            fees_a,
            fees_b,
        });
    }
}

/// Get fee accumulators
public fun fee_accumulators(pool: &StableSwapPool): (u64, u64) {
    (pool.fee_accumulator_a, pool.fee_accumulator_b)
}

/// Get fee rate
public fun fee_rate(pool: &StableSwapPool): u64 {
    pool.fee_bps
}

/// Get token IDs
public fun token_ids(pool: &StableSwapPool): (sui::object::ID, sui::object::ID) {
    (pool.token_a, pool.token_b)
}


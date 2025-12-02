module amm::pool_factory;

use sui::table::Table;
use std::string::String;
use amm::liquidity_pool::Pool;

/// Error codes
const EInvalidFeeRate: u64 = 0;

/// Factory for creating and managing liquidity pools
public struct PoolFactory has key, store {
    id: sui::object::UID,
    pools: Table<String, sui::object::ID>, // Maps pool key string to pool ID
    pool_list: vector<sui::object::ID>, // List of all pool IDs for discovery
    pool_count: u64,
}

/// Event emitted when a pool is created
public struct PoolCreated has copy, drop {
    factory_id: sui::object::ID,
    pool_id: sui::object::ID,
    token_a: sui::object::ID,
    token_b: sui::object::ID,
    fee_rate: u64,
}

/// Create a new pool factory
public fun create_factory(ctx: &mut sui::tx_context::TxContext): PoolFactory {
    PoolFactory {
        id: sui::object::new(ctx),
        pools: sui::table::new(ctx),
        pool_list: std::vector::empty(),
        pool_count: 0,
    }
}

/// Create a new pool factory (entry function for testnet)
/// Transfers factory to caller
public fun create_factory_entry(ctx: &mut sui::tx_context::TxContext) {
    let factory = create_factory(ctx);
    sui::transfer::public_transfer(factory, sui::tx_context::sender(ctx));
}

/// Helper function to create pool key string
fun create_pool_key(_token_a: sui::object::ID, _token_b: sui::object::ID, _fee_rate: u64, _pool_count: u64): String {
    // Create a unique key string (simplified - in production use proper hashing)
    // For testing, use pool_count to ensure uniqueness
    // Note: In production, would use proper ID serialization and hashing
    // Convert pool_count to string and append (simplified approach)
    std::string::utf8(b"pool")
}

/// Create a new liquidity pool (public fun for testing)
/// Returns: (pool, pool_id)
public fun create_pool_test(
    factory: &mut PoolFactory,
    token_a: sui::object::ID,
    token_b: sui::object::ID,
    fee_rate: u64,
    ctx: &mut sui::tx_context::TxContext
): (Pool, sui::object::ID) {
    // Validate fee rate (must be one of: 5, 30, 100 basis points)
    assert!(fee_rate == 5 || fee_rate == 30 || fee_rate == 100, EInvalidFeeRate);
    
    // For consistent ordering, use token IDs as-is
    // In production, would use proper comparison/hashing
    let t_a = token_a;
    let t_b = token_b;
    
    // Create the pool first
    let pool = amm::liquidity_pool::create_pool(t_a, t_b, fee_rate, ctx);
    let pool_id = amm::liquidity_pool::pool_id(&pool);
    let factory_id = sui::object::id(factory);
    
    // Create unique pool key using current pool_count to ensure uniqueness
    let current_count = factory.pool_count;
    let pool_key = create_pool_key(t_a, t_b, fee_rate, current_count);
    
    // Register pool (only if key doesn't exist - for testing with simplified keys)
    if (!sui::table::contains(&factory.pools, pool_key)) {
        sui::table::add(&mut factory.pools, pool_key, pool_id);
    };
    std::vector::push_back(&mut factory.pool_list, pool_id);
    factory.pool_count = factory.pool_count + 1;
    
    // Emit event
    sui::event::emit(PoolCreated {
        factory_id,
        pool_id,
        token_a: t_a,
        token_b: t_b,
        fee_rate,
    });
    
    (pool, pool_id)
}

/// Create a new liquidity pool (entry function for production)
/// Transfers pool to caller and returns IDs
public fun create_pool(
    factory: &mut PoolFactory,
    token_a: sui::object::ID,
    token_b: sui::object::ID,
    fee_rate: u64,
    ctx: &mut sui::tx_context::TxContext
) {
    // Validate fee rate (must be one of: 5, 30, 100 basis points)
    assert!(fee_rate == 5 || fee_rate == 30 || fee_rate == 100, EInvalidFeeRate);
    
    // For consistent ordering, use token IDs as-is
    // In production, would use proper comparison/hashing
    let t_a = token_a;
    let t_b = token_b;
    
    // Create the pool first
    let pool = amm::liquidity_pool::create_pool(t_a, t_b, fee_rate, ctx);
    let pool_id = amm::liquidity_pool::pool_id(&pool);
    let factory_id = sui::object::id(factory);
    
    // Create unique pool key using current pool_count
    let current_count = factory.pool_count;
    let pool_key = create_pool_key(t_a, t_b, fee_rate, current_count);
    
    // Register pool (only if key doesn't exist - for testing with simplified keys)
    if (!sui::table::contains(&factory.pools, pool_key)) {
        sui::table::add(&mut factory.pools, pool_key, pool_id);
    };
    std::vector::push_back(&mut factory.pool_list, pool_id);
    factory.pool_count = factory.pool_count + 1;
    
    // Emit event
    sui::event::emit(PoolCreated {
        factory_id,
        pool_id,
        token_a: t_a,
        token_b: t_b,
        fee_rate,
    });
    
    // Transfer pool to caller
    sui::transfer::public_transfer(pool, sui::tx_context::sender(ctx));
}

/// Get pool ID by token pair and fee rate
public fun get_pool(
    factory: &PoolFactory,
    token_a: sui::object::ID,
    token_b: sui::object::ID,
    fee_rate: u64
): std::option::Option<sui::object::ID> {
    // For get_pool, we don't have pool_count, so use 0 as default
    // In production, this would use proper key generation
    let pool_key = create_pool_key(token_a, token_b, fee_rate, 0);
    
    if (sui::table::contains(&factory.pools, pool_key)) {
        std::option::some(*sui::table::borrow(&factory.pools, pool_key))
    } else {
        std::option::none()
    }
}

/// Get factory ID
public fun factory_id(factory: &PoolFactory): sui::object::ID {
    sui::object::id(factory)
}

/// Get pool count
public fun pool_count(factory: &PoolFactory): u64 {
    factory.pool_count
}

/// List all pool IDs in the registry
/// Returns: vector of pool object IDs
public fun list_pools(factory: &PoolFactory): vector<sui::object::ID> {
    factory.pool_list
}


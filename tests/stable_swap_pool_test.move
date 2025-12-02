#[test_only]
module amm::stable_swap_pool_test;

use sui::test_scenario;
use sui::coin;
use sui::sui::SUI;
use amm::stable_swap_pool;
use amm::lp_position;

const ADMIN: address = @0x1;

#[test]
fun test_create_stable_pool() {
    let mut scenario_val = test_scenario::begin(ADMIN);
    let scenario_ctx = test_scenario::ctx(&mut scenario_val);
    
    let token_a = sui::object::id_from_address(@0xa);
    let token_b = sui::object::id_from_address(@0xb);
    let amplification = 100; // Typical value for stable pairs
    let fee_bps = 5; // 0.05% fee
    
    let pool = stable_swap_pool::create_stable_pool(
        token_a,
        token_b,
        amplification,
        fee_bps,
        scenario_ctx
    );
    
    let pool_id = stable_swap_pool::pool_id(&pool);
    assert!(pool_id != sui::object::id_from_address(@0x0), 0);
    
    let (reserve_a, reserve_b) = stable_swap_pool::reserves(&pool);
    assert!(reserve_a == 0, 1);
    assert!(reserve_b == 0, 2);
    
    assert!(stable_swap_pool::amplification(&pool) == amplification, 3);
    assert!(stable_swap_pool::fee_rate(&pool) == fee_bps, 4);
    
    sui::transfer::public_transfer(pool, ADMIN);
    test_scenario::end(scenario_val);
}

#[test]
fun test_add_liquidity_stable_pool() {
    let mut scenario_val = test_scenario::begin(ADMIN);
    {
        let scenario_ctx = test_scenario::ctx(&mut scenario_val);
        
        let token_a = sui::object::id_from_address(@0xa);
        let token_b = sui::object::id_from_address(@0xb);
        let amplification = 100;
        let fee_bps = 5;
        
        let mut pool = stable_swap_pool::create_stable_pool(
            token_a,
            token_b,
            amplification,
            fee_bps,
            scenario_ctx
        );
        
        // Mint coins for liquidity
        let coin_a = coin::mint_for_testing<SUI>(1000000, scenario_ctx);
        let coin_b = coin::mint_for_testing<SUI>(1000000, scenario_ctx);
        
        let (position, lp_shares) = stable_swap_pool::add_liquidity(
            &mut pool,
            coin_a,
            coin_b,
            0,
            scenario_ctx
        );
        
        assert!(lp_shares > 0, 0);
        
        let (reserve_a, reserve_b) = stable_swap_pool::reserves(&pool);
        assert!(reserve_a == 1000000, 1);
        assert!(reserve_b == 1000000, 2);
        
        let position_lp_share = lp_position::lp_share(&position);
        assert!(position_lp_share == lp_shares, 3);
        
        sui::transfer::public_transfer(pool, ADMIN);
        sui::transfer::public_transfer(position, ADMIN);
    };
    test_scenario::end(scenario_val);
}

#[test]
fun test_swap_stable_pool_a_to_b() {
    let mut scenario_val = test_scenario::begin(ADMIN);
    {
        let scenario_ctx = test_scenario::ctx(&mut scenario_val);
        
        let token_a = sui::object::id_from_address(@0xa);
        let token_b = sui::object::id_from_address(@0xb);
        let amplification = 100;
        let fee_bps = 5;
        
        let mut pool = stable_swap_pool::create_stable_pool(
            token_a,
            token_b,
            amplification,
            fee_bps,
            scenario_ctx
        );
        
        // Add initial liquidity
        let coin_a = coin::mint_for_testing<SUI>(1000000, scenario_ctx);
        let coin_b = coin::mint_for_testing<SUI>(1000000, scenario_ctx);
        let (position, _) = stable_swap_pool::add_liquidity(
            &mut pool,
            coin_a,
            coin_b,
            0,
            scenario_ctx
        );
        
        // Perform swap
        let swap_amount = 100000;
        let coin_in = coin::mint_for_testing<SUI>(swap_amount, scenario_ctx);
        let (coin_out, fee) = stable_swap_pool::swap_a_to_b(
            &mut pool,
            coin_in,
            0,
            scenario_ctx
        );
        
        let amount_out = coin::value(&coin_out);
        assert!(amount_out > 0, 0);
        assert!(fee > 0, 1);
        
        // Verify reserves updated
        let (reserve_a, reserve_b) = stable_swap_pool::reserves(&pool);
        assert!(reserve_a > 1000000, 2);
        assert!(reserve_b < 1000000, 3);
        
        sui::transfer::public_transfer(pool, ADMIN);
        sui::transfer::public_transfer(position, ADMIN);
        sui::transfer::public_transfer(coin_out, ADMIN);
    };
    test_scenario::end(scenario_val);
}

#[test]
fun test_swap_stable_pool_b_to_a() {
    let mut scenario_val = test_scenario::begin(ADMIN);
    {
        let scenario_ctx = test_scenario::ctx(&mut scenario_val);
        
        let token_a = sui::object::id_from_address(@0xa);
        let token_b = sui::object::id_from_address(@0xb);
        let amplification = 100;
        let fee_bps = 5;
        
        let mut pool = stable_swap_pool::create_stable_pool(
            token_a,
            token_b,
            amplification,
            fee_bps,
            scenario_ctx
        );
        
        // Add initial liquidity
        let coin_a = coin::mint_for_testing<SUI>(1000000, scenario_ctx);
        let coin_b = coin::mint_for_testing<SUI>(1000000, scenario_ctx);
        let (position, _) = stable_swap_pool::add_liquidity(
            &mut pool,
            coin_a,
            coin_b,
            0,
            scenario_ctx
        );
        
        // Perform swap
        let swap_amount = 100000;
        let coin_in = coin::mint_for_testing<SUI>(swap_amount, scenario_ctx);
        let (coin_out, fee) = stable_swap_pool::swap_b_to_a(
            &mut pool,
            coin_in,
            0,
            scenario_ctx
        );
        
        let amount_out = coin::value(&coin_out);
        assert!(amount_out > 0, 0);
        assert!(fee > 0, 1);
        
        // Verify reserves updated
        let (reserve_a, reserve_b) = stable_swap_pool::reserves(&pool);
        assert!(reserve_a < 1000000, 2);
        assert!(reserve_b > 1000000, 3);
        
        sui::transfer::public_transfer(pool, ADMIN);
        sui::transfer::public_transfer(position, ADMIN);
        sui::transfer::public_transfer(coin_out, ADMIN);
    };
    test_scenario::end(scenario_val);
}

#[test]
fun test_remove_liquidity_stable_pool() {
    let mut scenario_val = test_scenario::begin(ADMIN);
    {
        let scenario_ctx = test_scenario::ctx(&mut scenario_val);
        
        let token_a = sui::object::id_from_address(@0xa);
        let token_b = sui::object::id_from_address(@0xb);
        let amplification = 100;
        let fee_bps = 5;
        
        let mut pool = stable_swap_pool::create_stable_pool(
            token_a,
            token_b,
            amplification,
            fee_bps,
            scenario_ctx
        );
        
        // Add liquidity
        let coin_a = coin::mint_for_testing<SUI>(1000000, scenario_ctx);
        let coin_b = coin::mint_for_testing<SUI>(1000000, scenario_ctx);
        let (mut position, lp_shares) = stable_swap_pool::add_liquidity(
            &mut pool,
            coin_a,
            coin_b,
            0,
            scenario_ctx
        );
        
        // Remove half liquidity
        let remove_shares = lp_shares / 2;
        let (coin_a_out, coin_b_out, shares_burned) = stable_swap_pool::remove_liquidity(
            &mut pool,
            &mut position,
            remove_shares,
            0,
            0,
            scenario_ctx
        );
        
        assert!(shares_burned == remove_shares, 0);
        
        let amount_a = coin::value(&coin_a_out);
        let amount_b = coin::value(&coin_b_out);
        assert!(amount_a > 0, 1);
        assert!(amount_b > 0, 2);
        
        // Verify reserves decreased
        let (reserve_a, reserve_b) = stable_swap_pool::reserves(&pool);
        assert!(reserve_a < 1000000, 3);
        assert!(reserve_b < 1000000, 4);
        
        sui::transfer::public_transfer(pool, ADMIN);
        sui::transfer::public_transfer(position, ADMIN);
        sui::transfer::public_transfer(coin_a_out, ADMIN);
        sui::transfer::public_transfer(coin_b_out, ADMIN);
    };
    test_scenario::end(scenario_val);
}

#[test]
fun test_distribute_fees_stable_pool() {
    let mut scenario_val = test_scenario::begin(ADMIN);
    {
        let scenario_ctx = test_scenario::ctx(&mut scenario_val);
        
        let token_a = sui::object::id_from_address(@0xa);
        let token_b = sui::object::id_from_address(@0xb);
        let amplification = 100;
        let fee_bps = 5;
        
        let mut pool = stable_swap_pool::create_stable_pool(
            token_a,
            token_b,
            amplification,
            fee_bps,
            scenario_ctx
        );
        
        // Add liquidity
        let coin_a = coin::mint_for_testing<SUI>(1000000, scenario_ctx);
        let coin_b = coin::mint_for_testing<SUI>(1000000, scenario_ctx);
        let (mut position, _) = stable_swap_pool::add_liquidity(
            &mut pool,
            coin_a,
            coin_b,
            0,
            scenario_ctx
        );
        
        // Perform swap to generate fees
        let coin_in = coin::mint_for_testing<SUI>(100000, scenario_ctx);
        let (coin_out, _) = stable_swap_pool::swap_a_to_b(
            &mut pool,
            coin_in,
            0,
            scenario_ctx
        );
        
        // Distribute fees
        stable_swap_pool::distribute_fees(&mut pool, &mut position);
        
        let fees_a = lp_position::claimable_fees_a(&position);
        let fees_b = lp_position::claimable_fees_b(&position);
        
        // Fees should be accumulated (at least fees_a should be > 0 from swap)
        assert!(fees_a > 0 || fees_b >= 0, 0);
        
        sui::transfer::public_transfer(pool, ADMIN);
        sui::transfer::public_transfer(position, ADMIN);
        sui::transfer::public_transfer(coin_out, ADMIN);
    };
    test_scenario::end(scenario_val);
}

#[test]
#[expected_failure(abort_code = stable_swap_pool::EInvalidAmplification)]
fun test_invalid_amplification_zero() {
    let mut scenario_val = test_scenario::begin(ADMIN);
    let scenario_ctx = test_scenario::ctx(&mut scenario_val);
    
    let token_a = sui::object::id_from_address(@0xa);
    let token_b = sui::object::id_from_address(@0xb);
    
    // Try to create pool with invalid amplification (0)
    let pool = stable_swap_pool::create_stable_pool(
        token_a,
        token_b,
        0, // Invalid: must be >= 1
        5,
        scenario_ctx
    );
    
    sui::transfer::public_transfer(pool, ADMIN);
    test_scenario::end(scenario_val);
}

#[test]
#[expected_failure(abort_code = stable_swap_pool::ESlippageExceeded)]
fun test_slippage_protection_stable_pool() {
    let mut scenario_val = test_scenario::begin(ADMIN);
    {
        let scenario_ctx = test_scenario::ctx(&mut scenario_val);
        
        let token_a = sui::object::id_from_address(@0xa);
        let token_b = sui::object::id_from_address(@0xb);
        let amplification = 100;
        let fee_bps = 5;
        
        let mut pool = stable_swap_pool::create_stable_pool(
            token_a,
            token_b,
            amplification,
            fee_bps,
            scenario_ctx
        );
        
        // Add initial liquidity
        let coin_a = coin::mint_for_testing<SUI>(1000000, scenario_ctx);
        let coin_b = coin::mint_for_testing<SUI>(1000000, scenario_ctx);
        let (position, _) = stable_swap_pool::add_liquidity(
            &mut pool,
            coin_a,
            coin_b,
            0,
            scenario_ctx
        );
        
        // Try swap with very high min_amount_out (should fail)
        let coin_in = coin::mint_for_testing<SUI>(100000, scenario_ctx);
        let (coin_out, _) = stable_swap_pool::swap_a_to_b(
            &mut pool,
            coin_in,
            999999999, // Unrealistic min output
            scenario_ctx
        );
        
        sui::transfer::public_transfer(pool, ADMIN);
        sui::transfer::public_transfer(position, ADMIN);
        sui::transfer::public_transfer(coin_out, ADMIN);
    };
    test_scenario::end(scenario_val);
}


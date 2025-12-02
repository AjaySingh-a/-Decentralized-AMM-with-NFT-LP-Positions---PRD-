#[test_only]
module amm::liquidity_pool_test;

use sui::test_scenario;
use sui::coin;
use sui::sui::SUI;
use amm::liquidity_pool;
use amm::lp_position;

const ADMIN: address = @0x1;

#[test]
fun test_create_pool() {
    let mut scenario = test_scenario::begin(ADMIN);
    let ctx = test_scenario::ctx(&mut scenario);
    
    let token_a = sui::object::id_from_address(@0xAAA);
    let token_b = sui::object::id_from_address(@0xBBB);
    let fee_rate = 30; // 0.3%
    
    let pool = liquidity_pool::create_pool(token_a, token_b, fee_rate, ctx);
    let _pool_id = liquidity_pool::pool_id(&pool);
    
    // Verify pool state
    let (reserve_a, reserve_b) = liquidity_pool::reserves(&pool);
    assert!(reserve_a == 0, 0);
    assert!(reserve_b == 0, 1);
    assert!(liquidity_pool::total_lp_shares(&pool) == 0, 2);
    assert!(liquidity_pool::fee_rate(&pool) == fee_rate, 3);
    
    sui::transfer::public_transfer(pool, ADMIN);
    test_scenario::end(scenario);
}

#[test]
fun test_add_initial_liquidity() {
    let mut scenario = test_scenario::begin(ADMIN);
    {
        let ctx = test_scenario::ctx(&mut scenario);
        let token_a = sui::object::id_from_address(@0xAAA);
        let token_b = sui::object::id_from_address(@0xBBB);
        let fee_rate = 30;
        
        let mut pool = liquidity_pool::create_pool(token_a, token_b, fee_rate, ctx);
        
        // Create test coins
        let coin_a = coin::mint_for_testing<SUI>(1000000, ctx);
        let coin_b = coin::mint_for_testing<SUI>(2000000, ctx);
        
        let (position, lp_shares) = liquidity_pool::add_liquidity(
            &mut pool,
            coin_a,
            coin_b,
            0u64,
            ctx
        );
        
        // Verify LP shares were minted
        assert!(lp_shares > 0, 0);
        assert!(lp_position::lp_share(&position) == lp_shares, 1);
        
        // Verify reserves updated
        let (reserve_a, reserve_b) = liquidity_pool::reserves(&pool);
        assert!(reserve_a == 1000000, 2);
        assert!(reserve_b == 2000000, 3);
        assert!(liquidity_pool::total_lp_shares(&pool) == lp_shares, 4);
        
        sui::transfer::public_transfer(pool, ADMIN);
        sui::transfer::public_transfer(position, ADMIN);
    };
    test_scenario::end(scenario);
}

#[test]
fun test_add_liquidity_after_initial() {
    let mut scenario = test_scenario::begin(ADMIN);
    {
        let ctx = test_scenario::ctx(&mut scenario);
        let token_a = sui::object::id_from_address(@0xAAA);
        let token_b = sui::object::id_from_address(@0xBBB);
        let fee_rate = 30;
        
        let mut pool = liquidity_pool::create_pool(token_a, token_b, fee_rate, ctx);
        
        // Add initial liquidity
        let coin_a1 = coin::mint_for_testing<SUI>(1000000, ctx);
        let coin_b1 = coin::mint_for_testing<SUI>(2000000, ctx);
        let (position1, _) = liquidity_pool::add_liquidity(&mut pool, coin_a1, coin_b1, 0u64, ctx);
        
        // Add more liquidity maintaining ratio
        let coin_a2 = coin::mint_for_testing<SUI>(500000, ctx);
        let coin_b2 = coin::mint_for_testing<SUI>(1000000, ctx);
        let (position2, lp_shares2) = liquidity_pool::add_liquidity(&mut pool, coin_a2, coin_b2, 0u64, ctx);
        
        // Verify new shares were minted
        assert!(lp_shares2 > 0, 0);
        
        // Verify reserves updated
        let (reserve_a, reserve_b) = liquidity_pool::reserves(&pool);
        assert!(reserve_a == 1500000, 1);
        assert!(reserve_b == 3000000, 2);
        
        transfer::public_transfer(pool, ADMIN);
        transfer::public_transfer(position1, ADMIN);
        transfer::public_transfer(position2, ADMIN);
    };
    test_scenario::end(scenario);
}

#[test]
#[expected_failure(abort_code = amm::liquidity_pool::ESlippageExceeded)]
fun test_add_liquidity_wrong_ratio() {
    let mut scenario = test_scenario::begin(ADMIN);
    {
        let ctx = test_scenario::ctx(&mut scenario);
        let token_a = sui::object::id_from_address(@0xAAA);
        let token_b = sui::object::id_from_address(@0xBBB);
        let fee_rate = 30;
        
        let mut pool = liquidity_pool::create_pool(token_a, token_b, fee_rate, ctx);
        
        // Add initial liquidity
        let coin_a1 = coin::mint_for_testing<SUI>(1000000, ctx);
        let coin_b1 = coin::mint_for_testing<SUI>(2000000, ctx);
        let (position1, _) = liquidity_pool::add_liquidity(&mut pool, coin_a1, coin_b1, 0u64, ctx);
        
        // Try to add liquidity with wrong ratio (should fail)
        let coin_a2 = coin::mint_for_testing<SUI>(500000, ctx);
        let coin_b2 = coin::mint_for_testing<SUI>(500000, ctx); // Wrong ratio
        let (position2, _) = liquidity_pool::add_liquidity(&mut pool, coin_a2, coin_b2, 0u64, ctx);
        
        transfer::public_transfer(pool, ADMIN);
        transfer::public_transfer(position1, ADMIN);
        transfer::public_transfer(position2, ADMIN);
    };
    test_scenario::end(scenario);
}

#[test]
fun test_swap_a_to_b() {
    let mut scenario = test_scenario::begin(ADMIN);
    {
        let ctx = test_scenario::ctx(&mut scenario);
        let token_a = sui::object::id_from_address(@0xAAA);
        let token_b = sui::object::id_from_address(@0xBBB);
        let fee_rate = 30;
        
        let mut pool = liquidity_pool::create_pool(token_a, token_b, fee_rate, ctx);
        
        // Add initial liquidity
        let coin_a1 = coin::mint_for_testing<SUI>(1000000, ctx);
        let coin_b1 = coin::mint_for_testing<SUI>(2000000, ctx);
        let (position, _) = liquidity_pool::add_liquidity(&mut pool, coin_a1, coin_b1, 0u64, ctx);
        
        // Perform swap
        let coin_in = coin::mint_for_testing<SUI>(100000, ctx);
        let (coin_out, fee) = liquidity_pool::swap_a_to_b(&mut pool, coin_in, 0u64, ctx);
        
        // Verify fee was collected
        assert!(fee > 0, 0);
        
        // Verify output received
        let amount_out = coin::value(&coin_out);
        assert!(amount_out > 0, 1);
        
        // Verify reserves changed
        let (reserve_a, reserve_b) = liquidity_pool::reserves(&pool);
        assert!(reserve_a > 1000000, 2);
        assert!(reserve_b < 2000000, 3);
        
        sui::transfer::public_transfer(pool, ADMIN);
        sui::transfer::public_transfer(position, ADMIN);
        sui::transfer::public_transfer(coin_out, ADMIN);
    };
    test_scenario::end(scenario);
}

#[test]
fun test_remove_liquidity() {
    let mut scenario = test_scenario::begin(ADMIN);
    {
        let ctx = test_scenario::ctx(&mut scenario);
        let token_a = sui::object::id_from_address(@0xAAA);
        let token_b = sui::object::id_from_address(@0xBBB);
        let fee_rate = 30;
        
        let mut pool = liquidity_pool::create_pool(token_a, token_b, fee_rate, ctx);
        
        // Add initial liquidity
        let coin_a1 = coin::mint_for_testing<SUI>(1000000, ctx);
        let coin_b1 = coin::mint_for_testing<SUI>(2000000, ctx);
        let (mut position, _shares) = liquidity_pool::add_liquidity(&mut pool, coin_a1, coin_b1, 0u64, ctx);
        
        let initial_shares = lp_position::lp_share(&position);
        
        // Remove half liquidity
        let shares_to_remove = initial_shares / 2;
        let (coin_a_out, coin_b_out, shares_burned) = liquidity_pool::remove_liquidity(
            &mut pool,
            &mut position,
            shares_to_remove,
            0u64,
            0u64,
            ctx
        );
        
        assert!(shares_burned == shares_to_remove, 0);
        
        // Verify position updated
        let remaining_shares = lp_position::lp_share(&position);
        assert!(remaining_shares == initial_shares - shares_to_remove, 1);
        
        // Verify reserves decreased
        let (reserve_a, reserve_b) = liquidity_pool::reserves(&pool);
        assert!(reserve_a < 1000000, 2);
        assert!(reserve_b < 2000000, 3);
        
        sui::transfer::public_transfer(pool, ADMIN);
        sui::transfer::public_transfer(position, ADMIN);
        sui::transfer::public_transfer(coin_a_out, ADMIN);
        sui::transfer::public_transfer(coin_b_out, ADMIN);
    };
    test_scenario::end(scenario);
}

#[test]
fun test_fee_distribution() {
    let mut scenario = test_scenario::begin(ADMIN);
    {
        let ctx = test_scenario::ctx(&mut scenario);
        let token_a = sui::object::id_from_address(@0xAAA);
        let token_b = sui::object::id_from_address(@0xBBB);
        let fee_rate = 30;
        
        let mut pool = liquidity_pool::create_pool(token_a, token_b, fee_rate, ctx);
        
        // Add initial liquidity
        let coin_a1 = coin::mint_for_testing<SUI>(1000000, ctx);
        let coin_b1 = coin::mint_for_testing<SUI>(2000000, ctx);
        let (mut position, _shares) = liquidity_pool::add_liquidity(&mut pool, coin_a1, coin_b1, 0u64, ctx);
        
        // Perform swap to generate fees
        let coin_in = coin::mint_for_testing<SUI>(100000, ctx);
        let (coin_out, _) = liquidity_pool::swap_a_to_b(&mut pool, coin_in, 0u64, ctx);
        
        // Distribute fees
        liquidity_pool::distribute_fees(&mut pool, &mut position);
        
        // Verify fees were added to position
        let fees_a = lp_position::claimable_fees_a(&position);
        let fees_b = lp_position::claimable_fees_b(&position);
        assert!(fees_a > 0 || fees_b > 0, 0);
        
        sui::transfer::public_transfer(pool, ADMIN);
        sui::transfer::public_transfer(position, ADMIN);
        sui::transfer::public_transfer(coin_out, ADMIN);
    };
    test_scenario::end(scenario);
}


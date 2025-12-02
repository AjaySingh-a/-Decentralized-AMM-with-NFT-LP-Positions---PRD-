#[test_only]
module amm::pool_factory_test;

use sui::test_scenario;
use amm::pool_factory;

const ADMIN: address = @0x1;

#[test]
fun test_create_factory() {
    let mut scenario = test_scenario::begin(ADMIN);
    {
        let ctx = test_scenario::ctx(&mut scenario);
        
        let factory = pool_factory::create_factory(ctx);
        
        assert!(pool_factory::pool_count(&factory) == 0, 0);
        
        transfer::public_transfer(factory, ADMIN);
    };
    test_scenario::end(scenario);
}

#[test]
fun test_create_pool() {
    let mut scenario = test_scenario::begin(ADMIN);
    {
        let ctx = test_scenario::ctx(&mut scenario);
        
        let mut factory = pool_factory::create_factory(ctx);
        let token_a = sui::object::id_from_address(@0xAAA);
        let token_b = sui::object::id_from_address(@0xBBB);
        let fee_rate = 30;
        
        let (pool, _pool_id) = pool_factory::create_pool_test(
            &mut factory,
            token_a,
            token_b,
            fee_rate,
            ctx
        );
        
        assert!(pool_factory::pool_count(&factory) == 1, 0);
        
        transfer::public_transfer(factory, ADMIN);
        transfer::public_transfer(pool, ADMIN);
    };
    test_scenario::end(scenario);
}

#[test]
#[expected_failure(abort_code = pool_factory::EInvalidFeeRate)]
fun test_create_pool_invalid_fee_rate() {
    let mut scenario = test_scenario::begin(ADMIN);
    {
        let ctx = test_scenario::ctx(&mut scenario);
        
        let mut factory = pool_factory::create_factory(ctx);
        let token_a = sui::object::id_from_address(@0xAAA);
        let token_b = sui::object::id_from_address(@0xBBB);
        let invalid_fee_rate = 50; // Not one of 5, 30, 100
        
        let (pool, _) = pool_factory::create_pool_test(
            &mut factory,
            token_a,
            token_b,
            invalid_fee_rate,
            ctx
        );
        
        transfer::public_transfer(factory, ADMIN);
        transfer::public_transfer(pool, ADMIN);
    };
    test_scenario::end(scenario);
}

#[test]
fun test_create_multiple_pools() {
    let mut scenario = test_scenario::begin(ADMIN);
    {
        let ctx = test_scenario::ctx(&mut scenario);
        
        let mut factory = pool_factory::create_factory(ctx);
        
        // Create first pool
        let token_a1 = sui::object::id_from_address(@0xAAA);
        let token_b1 = sui::object::id_from_address(@0xBBB);
        let (pool1, _) = pool_factory::create_pool_test(&mut factory, token_a1, token_b1, 30, ctx);
        
        // Create second pool with different tokens
        let token_a2 = sui::object::id_from_address(@0xCCC);
        let token_b2 = sui::object::id_from_address(@0xDDD);
        let (pool2, _) = pool_factory::create_pool_test(&mut factory, token_a2, token_b2, 30, ctx);
        
        assert!(pool_factory::pool_count(&factory) == 2, 0);
        
        transfer::public_transfer(factory, ADMIN);
        transfer::public_transfer(pool1, ADMIN);
        transfer::public_transfer(pool2, ADMIN);
    };
    test_scenario::end(scenario);
}


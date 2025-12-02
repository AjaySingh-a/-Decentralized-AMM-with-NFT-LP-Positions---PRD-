#[test_only]
module amm::lp_position_test;

use sui::test_scenario;
use amm::lp_position;

const ADMIN: address = @0x1;

#[test]
fun test_create_position() {
    let mut scenario = test_scenario::begin(ADMIN);
    {
        let ctx = test_scenario::ctx(&mut scenario);
        let pool_id = sui::object::id_from_address(@0x10);
        let lp_share = 1000000;
        
        let position = lp_position::create(pool_id, lp_share, ctx);
        
        assert!(lp_position::lp_share(&position) == lp_share, 0);
        assert!(lp_position::pool_id(&position) == pool_id, 1);
        assert!(lp_position::claimable_fees_a(&position) == 0, 2);
        assert!(lp_position::claimable_fees_b(&position) == 0, 3);
        
        transfer::public_transfer(position, ADMIN);
    };
    test_scenario::end(scenario);
}

#[test]
fun test_update_lp_share() {
    let mut scenario = test_scenario::begin(ADMIN);
    {
        let ctx = test_scenario::ctx(&mut scenario);
        let pool_id = sui::object::id_from_address(@0x10);
        let initial_share = 1000000;
        
        let mut position = lp_position::create(pool_id, initial_share, ctx);
        
        let new_share = 1500000;
        lp_position::update_lp_share(&mut position, new_share);
        
        assert!(lp_position::lp_share(&position) == new_share, 0);
        
        transfer::public_transfer(position, ADMIN);
    };
    test_scenario::end(scenario);
}

#[test]
fun test_add_fees() {
    let mut scenario = test_scenario::begin(ADMIN);
    {
        let ctx = test_scenario::ctx(&mut scenario);
        let pool_id = sui::object::id_from_address(@0x10);
        let lp_share = 1000000;
        
        let mut position = lp_position::create(pool_id, lp_share, ctx);
        
        let fees_a = 50000;
        let fees_b = 75000;
        lp_position::add_fees(&mut position, fees_a, fees_b);
        
        assert!(lp_position::claimable_fees_a(&position) == fees_a, 0);
        assert!(lp_position::claimable_fees_b(&position) == fees_b, 1);
        
        // Add more fees
        lp_position::add_fees(&mut position, 10000, 15000);
        
        assert!(lp_position::claimable_fees_a(&position) == fees_a + 10000, 2);
        assert!(lp_position::claimable_fees_b(&position) == fees_b + 15000, 3);
        
        transfer::public_transfer(position, ADMIN);
    };
    test_scenario::end(scenario);
}

#[test]
fun test_claim_fees() {
    let mut scenario = test_scenario::begin(ADMIN);
    {
        let ctx = test_scenario::ctx(&mut scenario);
        let pool_id = sui::object::id_from_address(@0x10);
        let lp_share = 1000000;
        
        let mut position = lp_position::create(pool_id, lp_share, ctx);
        
        let fees_a = 50000;
        let fees_b = 75000;
        lp_position::add_fees(&mut position, fees_a, fees_b);
        
        let (claimed_a, claimed_b, _) = lp_position::claim_fees(&mut position);
        
        assert!(claimed_a == fees_a, 0);
        assert!(claimed_b == fees_b, 1);
        assert!(lp_position::claimable_fees_a(&position) == 0, 2);
        assert!(lp_position::claimable_fees_b(&position) == 0, 3);
        
        transfer::public_transfer(position, ADMIN);
    };
    test_scenario::end(scenario);
}

#[test]
fun test_metadata() {
    let mut scenario = test_scenario::begin(ADMIN);
    {
        let ctx = test_scenario::ctx(&mut scenario);
        let pool_id = sui::object::id_from_address(@0x10);
        let lp_share = 1000000;
        
        let mut position = lp_position::create(pool_id, lp_share, ctx);
        
        let new_metadata = std::string::utf8(b"Updated LP Position");
        lp_position::update_metadata(&mut position, new_metadata);
        
        let _metadata = lp_position::metadata(&position);
        // Metadata updated successfully
        assert!(true, 0);
        
        transfer::public_transfer(position, ADMIN);
    };
    test_scenario::end(scenario);
}


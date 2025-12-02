module amm::lp_position;

use std::string::String;

/// NFT representing a liquidity provider position
public struct LPPosition has key, store {
    id: sui::object::UID,
    pool_id: sui::object::ID,
    lp_share: u64,
    claimable_fees_a: u64,
    claimable_fees_b: u64,
    metadata: String,
}

/// Event emitted when LP position is created
public struct PositionCreated has copy, drop {
    position_id: sui::object::ID,
    pool_id: sui::object::ID,
    lp_share: u64,
}

/// Event emitted when fees are claimed
public struct FeesClaimed has copy, drop {
    position_id: sui::object::ID,
    fees_a: u64,
    fees_b: u64,
}

/// Event emitted when position is updated
public struct PositionUpdated has copy, drop {
    position_id: sui::object::ID,
    lp_share: u64,
    claimable_fees_a: u64,
    claimable_fees_b: u64,
}

/// Create a new LP position NFT
public fun create(
    pool_id: sui::object::ID,
    lp_share: u64,
    ctx: &mut sui::tx_context::TxContext
): LPPosition {
    let metadata = std::string::utf8(b"LP Position NFT");
    let position = LPPosition {
        id: sui::object::new(ctx),
        pool_id,
        lp_share,
        claimable_fees_a: 0,
        claimable_fees_b: 0,
        metadata,
    };
    
    sui::event::emit(PositionCreated {
        position_id: sui::object::id(&position),
        pool_id,
        lp_share,
    });
    
    position
}

/// Get the LP share amount
public fun lp_share(position: &LPPosition): u64 {
    position.lp_share
}

/// Get the pool ID
public fun pool_id(position: &LPPosition): sui::object::ID {
    position.pool_id
}

/// Get claimable fees for token A
public fun claimable_fees_a(position: &LPPosition): u64 {
    position.claimable_fees_a
}

/// Get claimable fees for token B
public fun claimable_fees_b(position: &LPPosition): u64 {
    position.claimable_fees_b
}

/// Update LP share (when adding/removing liquidity)
public fun update_lp_share(position: &mut LPPosition, new_share: u64) {
    position.lp_share = new_share;
    sui::event::emit(PositionUpdated {
        position_id: sui::object::id(position),
        lp_share: new_share,
        claimable_fees_a: position.claimable_fees_a,
        claimable_fees_b: position.claimable_fees_b,
    });
}

/// Add claimable fees to position
public fun add_fees(position: &mut LPPosition, fees_a: u64, fees_b: u64) {
    position.claimable_fees_a = position.claimable_fees_a + fees_a;
    position.claimable_fees_b = position.claimable_fees_b + fees_b;
    sui::event::emit(PositionUpdated {
        position_id: sui::object::id(position),
        lp_share: position.lp_share,
        claimable_fees_a: position.claimable_fees_a,
        claimable_fees_b: position.claimable_fees_b,
    });
}

/// Claim fees and reset claimable amounts
/// Returns: (fees_a, fees_b, position_id)
public fun claim_fees(position: &mut LPPosition): (u64, u64, sui::object::ID) {
    let fees_a = position.claimable_fees_a;
    let fees_b = position.claimable_fees_b;
    let position_id = sui::object::id(position);
    
    position.claimable_fees_a = 0;
    position.claimable_fees_b = 0;
    
    sui::event::emit(FeesClaimed {
        position_id,
        fees_a,
        fees_b,
    });
    
    (fees_a, fees_b, position_id)
}

/// Get position ID
public fun id(position: &LPPosition): sui::object::ID {
    sui::object::id(position)
}

/// Update metadata
public fun update_metadata(position: &mut LPPosition, new_metadata: String) {
    position.metadata = new_metadata;
}

/// Get metadata
public fun metadata(position: &LPPosition): String {
    position.metadata
}

/// Destroy position (called when liquidity is fully removed)
public fun destroy(position: LPPosition) {
    let LPPosition {
        id,
        pool_id: _,
        lp_share: _,
        claimable_fees_a: _,
        claimable_fees_b: _,
        metadata: _,
    } = position;
    sui::object::delete(id);
}


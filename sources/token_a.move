module amm::token_a;

use sui::coin::{Coin, TreasuryCap};

const NAME: vector<u8> = b"TokenA";
const SYMBOL: vector<u8> = b"TKNA";
const DECIMALS: u8 = 6;

public struct TokenA has drop {}

/// One-time witness for TokenA
public struct TOKEN_A has drop {}

/// Initialize TokenA - returns TreasuryCap automatically to caller
/// This is called automatically on first publish, or manually after upgrade
#[allow(deprecated_usage)]
fun init(witness: TOKEN_A, ctx: &mut sui::tx_context::TxContext) {
    let (treasury_cap, metadata) = sui::coin::create_currency(
        witness,
        DECIMALS,
        SYMBOL,
        NAME,
        b"Test token A for AMM demo",
        std::option::none(),
        ctx,
    );
    sui::transfer::public_freeze_object(metadata);
    // TreasuryCap is automatically transferred to package publisher
    sui::transfer::public_transfer(treasury_cap, sui::tx_context::sender(ctx));
}

public fun mint(
    cap: &mut TreasuryCap<TokenA>,
    amount: u64,
    recipient: address,
    ctx: &mut sui::tx_context::TxContext
) {
    let coin = sui::coin::mint(cap, amount, ctx);
    sui::transfer::public_transfer(coin, recipient);
}

public entry fun mint_entry(
    mut cap: TreasuryCap<TokenA>,
    amount: u64,
    recipient: address,
    ctx: &mut sui::tx_context::TxContext
) {
    let coin = sui::coin::mint(&mut cap, amount, ctx);
    sui::transfer::public_transfer(coin, recipient);
    sui::transfer::public_transfer(cap, sui::tx_context::sender(ctx));
}

public fun burn(
    cap: &mut TreasuryCap<TokenA>,
    coin: Coin<TokenA>
) {
    sui::coin::burn(cap, coin);
}

public fun transfer_token(
    coin: Coin<TokenA>,
    recipient: address
) {
    sui::transfer::public_transfer(coin, recipient);
}


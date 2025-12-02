#!/bin/bash

# Sui Testnet Deployment Script for Decentralized AMM
# Usage: ./deploy.sh

set -e  # Exit on error

echo "🚀 Starting Sui Testnet Deployment for Decentralized AMM"
echo "=================================================="

# Step 1: Verify Network
echo ""
echo "📡 Step 1: Verifying Network Configuration"
echo "-------------------------------------------"
sui client active-env
ACTIVE_ADDRESS=$(sui client active-address)
echo "Active Address: $ACTIVE_ADDRESS"

# Step 2: Check Gas Balance
echo ""
echo "💰 Step 2: Checking Gas Balance"
echo "--------------------------------"
sui client gas

# Step 3: Request Faucet (if needed)
echo ""
echo "💧 Step 3: Requesting Testnet SUI (if needed)"
echo "---------------------------------------------"
read -p "Do you need to request SUI from faucet? (y/n) " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    sui client faucet
fi

# Step 4: Build and Test
echo ""
echo "🔨 Step 4: Building Package"
echo "---------------------------"
sui move build

echo ""
echo "🧪 Step 5: Running Tests"
echo "------------------------"
sui move test

# Step 6: Publish Package
echo ""
echo "📦 Step 6: Publishing Package to Testnet"
echo "-----------------------------------------"
echo "Publishing package (this may take a minute)..."
PUBLISH_OUTPUT=$(sui client publish --gas-budget 100000000 --json)

# Extract Package ID
PACKAGE_ID=$(echo $PUBLISH_OUTPUT | jq -r '.objectChanges[] | select(.type == "published") | .packageId')
echo "✅ Package Published!"
echo "📦 PACKAGE_ID = $PACKAGE_ID"

# Extract Treasury Caps
TREASURY_CAP_A=$(echo $PUBLISH_OUTPUT | jq -r '.objectChanges[] | select(.objectType | contains("token_a::TreasuryCap")) | .objectId' | head -1)
TREASURY_CAP_B=$(echo $PUBLISH_OUTPUT | jq -r '.objectChanges[] | select(.objectType | contains("token_b::TreasuryCap")) | .objectId' | head -1)

echo "🪙 TREASURY_CAP_A = $TREASURY_CAP_A"
echo "🪙 TREASURY_CAP_B = $TREASURY_CAP_B"

# Step 7: Create Factory
echo ""
echo "🏭 Step 7: Creating Pool Factory"
echo "--------------------------------"
FACTORY_OUTPUT=$(sui client call \
  --package $PACKAGE_ID \
  --module pool_factory \
  --function create_factory_entry \
  --gas-budget 10000000 \
  --json)

FACTORY_ID=$(echo $FACTORY_OUTPUT | jq -r '.objectChanges[] | select(.type == "created") | .objectId' | head -1)
echo "✅ Factory Created!"
echo "🏭 FACTORY_ID = $FACTORY_ID"

# Step 8: Mint Tokens
echo ""
echo "🪙 Step 8: Minting Test Tokens"
echo "-------------------------------"
echo "Minting 1,000,000 TokenA..."
sui client call \
  --package $PACKAGE_ID \
  --module token_a \
  --function mint \
  --args $TREASURY_CAP_A 1000000 $ACTIVE_ADDRESS \
  --gas-budget 10000000

echo "Minting 2,000,000 TokenB..."
sui client call \
  --package $PACKAGE_ID \
  --module token_b \
  --function mint \
  --args $TREASURY_CAP_B 2000000 $ACTIVE_ADDRESS \
  --gas-budget 10000000

# Get Coin Object IDs
echo ""
echo "📋 Getting Coin Object IDs..."
COIN_OBJECTS=$(sui client objects --json)
COIN_A_ID=$(echo $COIN_OBJECTS | jq -r '.[] | select(.data.type | contains("token_a::TokenA")) | .data.objectId' | head -1)
COIN_B_ID=$(echo $COIN_OBJECTS | jq -r '.[] | select(.data.type | contains("token_b::TokenB")) | .data.objectId' | head -1)

echo "🪙 COIN_A_ID = $COIN_A_ID"
echo "🪙 COIN_B_ID = $COIN_B_ID"

# Step 9: Create Pool
echo ""
echo "🏊 Step 9: Creating Liquidity Pool"
echo "-----------------------------------"
echo "Note: You may need to adjust token ID parameters based on your implementation"
echo "Creating pool with 0.3% fee (30 basis points)..."

# Note: This may need adjustment based on actual function signature
POOL_OUTPUT=$(sui client call \
  --package $PACKAGE_ID \
  --module pool_factory \
  --function create_pool \
  --args $FACTORY_ID $COIN_A_ID $COIN_B_ID 30 \
  --gas-budget 10000000 \
  --json 2>/dev/null || echo "{}")

POOL_ID=$(echo $POOL_OUTPUT | jq -r '.objectChanges[] | select(.type == "created") | .objectId' | head -1)

if [ -z "$POOL_ID" ] || [ "$POOL_ID" == "null" ]; then
    echo "⚠️  Pool creation may have failed. Check the output above."
    echo "You may need to create the pool manually with correct token IDs."
else
    echo "✅ Pool Created!"
    echo "🏊 POOL_ID = $POOL_ID"
fi

# Step 10: Add Liquidity
echo ""
echo "💧 Step 10: Adding Initial Liquidity"
echo "-------------------------------------"
if [ ! -z "$POOL_ID" ] && [ "$POOL_ID" != "null" ]; then
    LIQUIDITY_OUTPUT=$(sui client call \
      --package $PACKAGE_ID \
      --module liquidity_pool \
      --function add_liquidity_entry \
      --args $POOL_ID $COIN_A_ID $COIN_B_ID 0 \
      --gas-budget 10000000 \
      --json 2>/dev/null || echo "{}")
    
    POSITION_ID=$(echo $LIQUIDITY_OUTPUT | jq -r '.objectChanges[] | select(.type == "created") | .objectId' | head -1)
    
    if [ ! -z "$POSITION_ID" ] && [ "$POSITION_ID" != "null" ]; then
        echo "✅ Liquidity Added!"
        echo "🎫 POSITION_ID = $POSITION_ID"
    else
        echo "⚠️  Liquidity addition may have failed. Check the output above."
    fi
else
    echo "⚠️  Skipping liquidity addition - pool not created"
fi

# Summary
echo ""
echo "=================================================="
echo "✅ Deployment Summary"
echo "=================================================="
echo "PACKAGE_ID = $PACKAGE_ID"
echo "TREASURY_CAP_A = $TREASURY_CAP_A"
echo "TREASURY_CAP_B = $TREASURY_CAP_B"
echo "FACTORY_ID = $FACTORY_ID"
if [ ! -z "$POOL_ID" ] && [ "$POOL_ID" != "null" ]; then
    echo "POOL_ID = $POOL_ID"
fi
if [ ! -z "$POSITION_ID" ] && [ "$POSITION_ID" != "null" ]; then
    echo "POSITION_ID = $POSITION_ID"
fi
echo "COIN_A_ID = $COIN_A_ID"
echo "COIN_B_ID = $COIN_B_ID"
echo ""
echo "🎉 Deployment Complete!"
echo ""
echo "Next Steps:"
echo "1. Verify objects on Sui Explorer: https://suiexplorer.com/?network=testnet"
echo "2. Perform swaps using the commands in DEPLOYMENT_GUIDE.md"
echo "3. View pool state and reserves"


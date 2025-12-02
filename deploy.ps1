# Sui Testnet Deployment Script for Decentralized AMM (PowerShell)
# Usage: .\deploy.ps1

Write-Host "🚀 Starting Sui Testnet Deployment for Decentralized AMM" -ForegroundColor Cyan
Write-Host "==================================================" -ForegroundColor Cyan

# Step 1: Verify Network
Write-Host ""
Write-Host "📡 Step 1: Verifying Network Configuration" -ForegroundColor Yellow
Write-Host "-------------------------------------------"
sui client active-env
$ACTIVE_ADDRESS = sui client active-address
Write-Host "Active Address: $ACTIVE_ADDRESS" -ForegroundColor Green

# Step 2: Check Gas Balance
Write-Host ""
Write-Host "💰 Step 2: Checking Gas Balance" -ForegroundColor Yellow
Write-Host "--------------------------------"
sui client gas

# Step 3: Request Faucet (if needed)
Write-Host ""
Write-Host "💧 Step 3: Requesting Testnet SUI (if needed)" -ForegroundColor Yellow
Write-Host "---------------------------------------------"
$response = Read-Host "Do you need to request SUI from faucet? (y/n)"
if ($response -eq "y" -or $response -eq "Y") {
    sui client faucet
}

# Step 4: Build and Test
Write-Host ""
Write-Host "🔨 Step 4: Building Package" -ForegroundColor Yellow
Write-Host "---------------------------"
sui move build

Write-Host ""
Write-Host "🧪 Step 5: Running Tests" -ForegroundColor Yellow
Write-Host "------------------------"
sui move test

# Step 6: Publish Package
Write-Host ""
Write-Host "📦 Step 6: Publishing Package to Testnet" -ForegroundColor Yellow
Write-Host "-----------------------------------------"
Write-Host "Publishing package (this may take a minute)..." -ForegroundColor Gray
$PUBLISH_OUTPUT = sui client publish --gas-budget 100000000 --json | ConvertFrom-Json

# Extract Package ID
$PACKAGE_ID = ($PUBLISH_OUTPUT.objectChanges | Where-Object { $_.type -eq "published" }).packageId
Write-Host "✅ Package Published!" -ForegroundColor Green
Write-Host "📦 PACKAGE_ID = $PACKAGE_ID" -ForegroundColor Cyan

# Extract Treasury Caps
$TREASURY_CAP_A = ($PUBLISH_OUTPUT.objectChanges | Where-Object { $_.objectType -like "*token_a::TreasuryCap*" }).objectId | Select-Object -First 1
$TREASURY_CAP_B = ($PUBLISH_OUTPUT.objectChanges | Where-Object { $_.objectType -like "*token_b::TreasuryCap*" }).objectId | Select-Object -First 1

Write-Host "🪙 TREASURY_CAP_A = $TREASURY_CAP_A" -ForegroundColor Cyan
Write-Host "🪙 TREASURY_CAP_B = $TREASURY_CAP_B" -ForegroundColor Cyan

# Step 7: Create Factory
Write-Host ""
Write-Host "🏭 Step 7: Creating Pool Factory" -ForegroundColor Yellow
Write-Host "--------------------------------"
$FACTORY_OUTPUT = sui client call `
  --package $PACKAGE_ID `
  --module pool_factory `
  --function create_factory_entry `
  --gas-budget 10000000 `
  --json | ConvertFrom-Json

$FACTORY_ID = ($FACTORY_OUTPUT.objectChanges | Where-Object { $_.type -eq "created" }).objectId | Select-Object -First 1
Write-Host "✅ Factory Created!" -ForegroundColor Green
Write-Host "🏭 FACTORY_ID = $FACTORY_ID" -ForegroundColor Cyan

# Step 8: Mint Tokens
Write-Host ""
Write-Host "🪙 Step 8: Minting Test Tokens" -ForegroundColor Yellow
Write-Host "-------------------------------"
Write-Host "Minting 1,000,000 TokenA..." -ForegroundColor Gray
sui client call `
  --package $PACKAGE_ID `
  --module token_a `
  --function mint `
  --args $TREASURY_CAP_A 1000000 $ACTIVE_ADDRESS `
  --gas-budget 10000000

Write-Host "Minting 2,000,000 TokenB..." -ForegroundColor Gray
sui client call `
  --package $PACKAGE_ID `
  --module token_b `
  --function mint `
  --args $TREASURY_CAP_B 2000000 $ACTIVE_ADDRESS `
  --gas-budget 10000000

# Get Coin Object IDs
Write-Host ""
Write-Host "📋 Getting Coin Object IDs..." -ForegroundColor Yellow
$COIN_OBJECTS = sui client objects --json | ConvertFrom-Json
$COIN_A_ID = ($COIN_OBJECTS | Where-Object { $_.data.type -like "*token_a::TokenA*" }).data.objectId | Select-Object -First 1
$COIN_B_ID = ($COIN_OBJECTS | Where-Object { $_.data.type -like "*token_b::TokenB*" }).data.objectId | Select-Object -First 1

Write-Host "🪙 COIN_A_ID = $COIN_A_ID" -ForegroundColor Cyan
Write-Host "🪙 COIN_B_ID = $COIN_B_ID" -ForegroundColor Cyan

# Step 9: Create Pool
Write-Host ""
Write-Host "🏊 Step 9: Creating Liquidity Pool" -ForegroundColor Yellow
Write-Host "-----------------------------------"
Write-Host "Note: You may need to adjust token ID parameters based on your implementation" -ForegroundColor Gray
Write-Host "Creating pool with 0.3% fee (30 basis points)..." -ForegroundColor Gray

try {
    $POOL_OUTPUT = sui client call `
      --package $PACKAGE_ID `
      --module pool_factory `
      --function create_pool `
      --args $FACTORY_ID $COIN_A_ID $COIN_B_ID 30 `
      --gas-budget 10000000 `
      --json | ConvertFrom-Json
    
    $POOL_ID = ($POOL_OUTPUT.objectChanges | Where-Object { $_.type -eq "created" }).objectId | Select-Object -First 1
    
    if ($POOL_ID) {
        Write-Host "✅ Pool Created!" -ForegroundColor Green
        Write-Host "🏊 POOL_ID = $POOL_ID" -ForegroundColor Cyan
    } else {
        Write-Host "⚠️  Pool creation may have failed. Check the output above." -ForegroundColor Yellow
    }
} catch {
    Write-Host "⚠️  Pool creation failed. You may need to create the pool manually with correct token IDs." -ForegroundColor Yellow
    $POOL_ID = $null
}

# Step 10: Add Liquidity
Write-Host ""
Write-Host "💧 Step 10: Adding Initial Liquidity" -ForegroundColor Yellow
Write-Host "-------------------------------------"
if ($POOL_ID) {
    try {
        $LIQUIDITY_OUTPUT = sui client call `
          --package $PACKAGE_ID `
          --module liquidity_pool `
          --function add_liquidity_entry `
          --args $POOL_ID $COIN_A_ID $COIN_B_ID 0 `
          --gas-budget 10000000 `
          --json | ConvertFrom-Json
        
        $POSITION_ID = ($LIQUIDITY_OUTPUT.objectChanges | Where-Object { $_.type -eq "created" }).objectId | Select-Object -First 1
        
        if ($POSITION_ID) {
            Write-Host "✅ Liquidity Added!" -ForegroundColor Green
            Write-Host "🎫 POSITION_ID = $POSITION_ID" -ForegroundColor Cyan
        } else {
            Write-Host "⚠️  Liquidity addition may have failed. Check the output above." -ForegroundColor Yellow
        }
    } catch {
        Write-Host "⚠️  Liquidity addition failed. Check the output above." -ForegroundColor Yellow
        $POSITION_ID = $null
    }
} else {
    Write-Host "⚠️  Skipping liquidity addition - pool not created" -ForegroundColor Yellow
    $POSITION_ID = $null
}

# Summary
Write-Host ""
Write-Host "==================================================" -ForegroundColor Cyan
Write-Host "✅ Deployment Summary" -ForegroundColor Green
Write-Host "==================================================" -ForegroundColor Cyan
Write-Host "PACKAGE_ID = $PACKAGE_ID" -ForegroundColor White
Write-Host "TREASURY_CAP_A = $TREASURY_CAP_A" -ForegroundColor White
Write-Host "TREASURY_CAP_B = $TREASURY_CAP_B" -ForegroundColor White
Write-Host "FACTORY_ID = $FACTORY_ID" -ForegroundColor White
if ($POOL_ID) {
    Write-Host "POOL_ID = $POOL_ID" -ForegroundColor White
}
if ($POSITION_ID) {
    Write-Host "POSITION_ID = $POSITION_ID" -ForegroundColor White
}
Write-Host "COIN_A_ID = $COIN_A_ID" -ForegroundColor White
Write-Host "COIN_B_ID = $COIN_B_ID" -ForegroundColor White
Write-Host ""
Write-Host "🎉 Deployment Complete!" -ForegroundColor Green
Write-Host ""
Write-Host "Next Steps:" -ForegroundColor Yellow
Write-Host "1. Verify objects on Sui Explorer: https://suiexplorer.com/?network=testnet"
Write-Host "2. Perform swaps using the commands in DEPLOYMENT_GUIDE.md"
Write-Host "3. View pool state and reserves"


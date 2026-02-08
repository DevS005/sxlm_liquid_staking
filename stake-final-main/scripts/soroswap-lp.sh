#!/bin/bash

# Soroswap Real LP Integration
# Adds vault XLM to real Soroswap XLM/USDC pool

# Contract Addresses
VAULT="CCPQCPQYS3ILXSSZ6QHV2IFZV3VOE4LGQM2RDQY7OE3QOXFJLBSLTEF2"
SOROSWAP_ROUTER="CCJUD55AG6W5HAI5LRVNKAE5WDP5XGZBUDS5WNTIVDU7O264UZZE7BRD"
SOROSWAP_FACTORY="CDP3HMUH6SMS3S7NPGNDJLULCOXXEPSHY4JKUKMBNQMATHDHWXRRJTBY"
XLM_TOKEN="CDLZFC3SYJYDZT7K67VZ75HPJVIEUVNIXF47ZG2FB2RMQQVU2HHGCYSC"
USDC_TOKEN="CBIELTK6YBZJU5UP2WWQEUCYKLPU6AUNZ2BQ4WWFEIE3USCIHMXQDAMA"
LP_PAIR="CCBX3NZTCQLQFSPG7HBOKL4P2RVPOPVFHDNRTOSCCJWBTPL2GHEH7RQS"
DEPLOYER=$(stellar keys address deployer)

# Get deadline (1 hour from now)
get_deadline() {
    echo $(($(date +%s) + 3600))
}

show_status() {
    echo ""
    echo "=== Soroswap LP Status ==="

    # Get LP token balance
    LP_BALANCE=$(stellar contract invoke \
        --id $LP_PAIR \
        --source-account deployer \
        --network testnet \
        -- balance --id $DEPLOYER 2>&1 | grep -oE '"[0-9]+"' | tr -d '"')

    # Get pool reserves
    RESERVES=$(stellar contract invoke \
        --id $LP_PAIR \
        --source-account deployer \
        --network testnet \
        -- get_reserves 2>&1)

    echo "LP Token Balance: $((LP_BALANCE / 10000000)) LP"
    echo "Pool Reserves: $RESERVES"
    echo ""
}

add_liquidity() {
    XLM_AMOUNT=$1
    if [ -z "$XLM_AMOUNT" ]; then
        echo "Usage: ./soroswap-lp.sh add <xlm_amount>"
        exit 1
    fi

    STROOPS=$((XLM_AMOUNT * 10000000))

    echo ""
    echo "=== Adding Liquidity to Soroswap ==="
    echo "XLM Amount: $XLM_AMOUNT XLM"
    echo ""

    # First swap half XLM to USDC
    HALF_XLM=$((STROOPS / 2))

    echo "1. Swapping $((HALF_XLM / 10000000)) XLM to USDC..."

    SWAP_RESULT=$(stellar contract invoke \
        --id $SOROSWAP_ROUTER \
        --source-account deployer \
        --network testnet \
        --send=yes \
        -- swap_exact_tokens_for_tokens \
        --amount_in $HALF_XLM \
        --amount_out_min 0 \
        --path '["'$XLM_TOKEN'","'$USDC_TOKEN'"]' \
        --to $DEPLOYER \
        --deadline $(get_deadline) 2>&1)

    echo "Swap result: $SWAP_RESULT"

    # Get USDC balance
    USDC_BALANCE=$(stellar contract invoke \
        --id $USDC_TOKEN \
        --source-account deployer \
        --network testnet \
        -- balance --id $DEPLOYER 2>&1 | grep -oE '"[0-9]+"' | tr -d '"')

    echo "2. USDC received: $((USDC_BALANCE / 10000000)) USDC"

    # Add liquidity with remaining XLM and USDC
    echo "3. Adding liquidity to XLM/USDC pool..."

    ADD_RESULT=$(stellar contract invoke \
        --id $SOROSWAP_ROUTER \
        --source-account deployer \
        --network testnet \
        --send=yes \
        -- add_liquidity \
        --token_a $XLM_TOKEN \
        --token_b $USDC_TOKEN \
        --amount_a_desired $HALF_XLM \
        --amount_b_desired $USDC_BALANCE \
        --amount_a_min 0 \
        --amount_b_min 0 \
        --to $DEPLOYER \
        --deadline $(get_deadline) 2>&1)

    echo "Add liquidity result: $ADD_RESULT"
    echo ""

    show_status
}

remove_liquidity() {
    LP_AMOUNT=$1

    # Get current LP balance if not specified
    if [ -z "$LP_AMOUNT" ]; then
        LP_AMOUNT=$(stellar contract invoke \
            --id $LP_PAIR \
            --source-account deployer \
            --network testnet \
            -- balance --id $DEPLOYER 2>&1 | grep -oE '"[0-9]+"' | tr -d '"')
    else
        LP_AMOUNT=$((LP_AMOUNT * 10000000))
    fi

    if [ "$LP_AMOUNT" -eq 0 ] || [ -z "$LP_AMOUNT" ]; then
        echo "No LP tokens to remove"
        exit 1
    fi

    echo ""
    echo "=== Removing Liquidity from Soroswap ==="
    echo "LP Amount: $((LP_AMOUNT / 10000000)) LP"
    echo ""

    # Remove liquidity
    echo "1. Removing liquidity..."

    REMOVE_RESULT=$(stellar contract invoke \
        --id $SOROSWAP_ROUTER \
        --source-account deployer \
        --network testnet \
        --send=yes \
        -- remove_liquidity \
        --token_a $XLM_TOKEN \
        --token_b $USDC_TOKEN \
        --liquidity $LP_AMOUNT \
        --amount_a_min 0 \
        --amount_b_min 0 \
        --to $DEPLOYER \
        --deadline $(get_deadline) 2>&1)

    echo "Remove result: $REMOVE_RESULT"

    # Get USDC balance
    USDC_BALANCE=$(stellar contract invoke \
        --id $USDC_TOKEN \
        --source-account deployer \
        --network testnet \
        -- balance --id $DEPLOYER 2>&1 | grep -oE '"[0-9]+"' | tr -d '"')

    if [ "$USDC_BALANCE" -gt 0 ]; then
        echo ""
        echo "2. Swapping $((USDC_BALANCE / 10000000)) USDC back to XLM..."

        SWAP_RESULT=$(stellar contract invoke \
            --id $SOROSWAP_ROUTER \
            --source-account deployer \
            --network testnet \
            --send=yes \
            -- swap_exact_tokens_for_tokens \
            --amount_in $USDC_BALANCE \
            --amount_out_min 0 \
            --path '["'$USDC_TOKEN'","'$XLM_TOKEN'"]' \
            --to $DEPLOYER \
            --deadline $(get_deadline) 2>&1)

        echo "Swap result: $SWAP_RESULT"
    fi

    echo ""
    echo "=== Liquidity Removed ==="
    show_status
}

harvest_and_add_yield() {
    echo ""
    echo "=== Harvesting Soroswap Fees ==="

    # Get current LP balance
    LP_BALANCE=$(stellar contract invoke \
        --id $LP_PAIR \
        --source-account deployer \
        --network testnet \
        -- balance --id $DEPLOYER 2>&1 | grep -oE '"[0-9]+"' | tr -d '"')

    if [ -z "$LP_BALANCE" ] || [ "$LP_BALANCE" -eq 0 ]; then
        echo "No LP position. Add liquidity first."
        exit 1
    fi

    echo "LP Balance: $((LP_BALANCE / 10000000)) LP"

    # Get XLM balance before
    XLM_BEFORE=$(stellar contract invoke \
        --id $XLM_TOKEN \
        --source-account deployer \
        --network testnet \
        -- balance --id $DEPLOYER 2>&1 | grep -oE '"[0-9]+"' | tr -d '"')

    # Remove all liquidity
    remove_liquidity

    # Get XLM balance after
    XLM_AFTER=$(stellar contract invoke \
        --id $XLM_TOKEN \
        --source-account deployer \
        --network testnet \
        -- balance --id $DEPLOYER 2>&1 | grep -oE '"[0-9]+"' | tr -d '"')

    # Calculate yield (fees earned)
    YIELD=$((XLM_AFTER - XLM_BEFORE))

    if [ "$YIELD" -gt 0 ]; then
        echo ""
        echo "=== Adding $((YIELD / 10000000)) XLM yield to vault ==="

        stellar contract invoke \
            --id $VAULT \
            --source-account deployer \
            --network testnet \
            --send=yes \
            -- add_yield --amount $YIELD 2>&1 | grep -E "(Success|Event)"
    else
        echo "No yield to harvest (or loss due to IL)"
    fi

    echo ""
    echo "=== Harvest Complete ==="
}

case "$1" in
    status)
        show_status
        ;;
    add)
        add_liquidity $2
        ;;
    remove)
        remove_liquidity $2
        ;;
    harvest)
        harvest_and_add_yield
        ;;
    *)
        echo ""
        echo "Soroswap LP Commands:"
        echo "---------------------"
        echo "./soroswap-lp.sh status          - Show LP position"
        echo "./soroswap-lp.sh add <xlm>       - Add XLM to Soroswap LP"
        echo "./soroswap-lp.sh remove [lp]     - Remove liquidity"
        echo "./soroswap-lp.sh harvest         - Harvest fees and add yield"
        echo ""
        ;;
esac

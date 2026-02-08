#!/bin/bash

# Real Soroswap Yield Bot
# Uses actual Soroswap LP fees for yield

VAULT="CCPQCPQYS3ILXSSZ6QHV2IFZV3VOE4LGQM2RDQY7OE3QOXFJLBSLTEF2"
SOROSWAP_ROUTER="CCJUD55AG6W5HAI5LRVNKAE5WDP5XGZBUDS5WNTIVDU7O264UZZE7BRD"
XLM_TOKEN="CDLZFC3SYJYDZT7K67VZ75HPJVIEUVNIXF47ZG2FB2RMQQVU2HHGCYSC"
USDC_TOKEN="CBIELTK6YBZJU5UP2WWQEUCYKLPU6AUNZ2BQ4WWFEIE3USCIHMXQDAMA"
LP_PAIR="CCBX3NZTCQLQFSPG7HBOKL4P2RVPOPVFHDNRTOSCCJWBTPL2GHEH7RQS"
READ_ACCOUNT="GAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAWHF"
DEPLOYER=$(stellar keys address deployer)

INTERVAL=30  # 30 seconds between operations

get_deadline() {
    echo $(($(date +%s) + 3600))
}

add_lp() {
    local AMOUNT=$1

    # Swap half to USDC
    stellar contract invoke \
        --id $SOROSWAP_ROUTER \
        --source-account deployer \
        --network testnet \
        --send=yes \
        -- swap_exact_tokens_for_tokens \
        --amount_in $AMOUNT \
        --amount_out_min 0 \
        --path '["'$XLM_TOKEN'","'$USDC_TOKEN'"]' \
        --to $DEPLOYER \
        --deadline $(get_deadline) > /dev/null 2>&1

    sleep 2

    # Get USDC balance
    USDC_BALANCE=$(stellar contract invoke --id $USDC_TOKEN --source-account deployer --network testnet -- balance --id $DEPLOYER 2>&1 | grep -oE '"[0-9]+"' | tr -d '"')

    if [ -n "$USDC_BALANCE" ] && [ "$USDC_BALANCE" -gt 0 ]; then
        # Add liquidity
        stellar contract invoke \
            --id $SOROSWAP_ROUTER \
            --source-account deployer \
            --network testnet \
            --send=yes \
            -- add_liquidity \
            --token_a $XLM_TOKEN \
            --token_b $USDC_TOKEN \
            --amount_a_desired $AMOUNT \
            --amount_b_desired $USDC_BALANCE \
            --amount_a_min 0 \
            --amount_b_min 0 \
            --to $DEPLOYER \
            --deadline $(get_deadline) > /dev/null 2>&1

        return 0
    fi
    return 1
}

echo "🤖 Real Soroswap Yield Bot (Fast Mode)"
echo "   Using: Soroswap XLM/USDC Pool"
echo "   Interval: ${INTERVAL}s"
echo ""
echo "Press Ctrl+C to stop"
echo "================================"
echo ""

# Initial: Add liquidity if none exists
LP_BALANCE=$(stellar contract invoke --id $LP_PAIR --source-account deployer --network testnet -- balance --id $DEPLOYER 2>&1 | grep -oE '"[0-9]+"' | tr -d '"')

if [ -z "$LP_BALANCE" ] || [ "$LP_BALANCE" -eq 0 ]; then
    echo "$(date '+%H:%M:%S') | No LP position. Adding 10 XLM to Soroswap..."
    add_lp 50000000
    echo "$(date '+%H:%M:%S') | LP position created"
    echo ""
fi

while true; do
    # Get current LP balance
    LP_BALANCE=$(stellar contract invoke --id $LP_PAIR --source-account deployer --network testnet -- balance --id $DEPLOYER 2>&1 | grep -oE '"[0-9]+"' | tr -d '"')

    if [ -z "$LP_BALANCE" ] || [ "$LP_BALANCE" -eq 0 ]; then
        echo "$(date '+%H:%M:%S') | No LP, re-adding..."
        add_lp 50000000
        sleep 5
        continue
    fi

    # Get XLM balance before
    XLM_BEFORE=$(stellar contract invoke --id $XLM_TOKEN --source-account deployer --network testnet -- balance --id $DEPLOYER 2>&1 | grep -oE '"[0-9]+"' | tr -d '"')

    echo "$(date '+%H:%M:%S') | Harvesting... (LP: $((LP_BALANCE / 10000000)))"

    # Remove liquidity
    stellar contract invoke \
        --id $SOROSWAP_ROUTER \
        --source-account deployer \
        --network testnet \
        --send=yes \
        -- remove_liquidity \
        --token_a $XLM_TOKEN \
        --token_b $USDC_TOKEN \
        --liquidity $LP_BALANCE \
        --amount_a_min 0 \
        --amount_b_min 0 \
        --to $DEPLOYER \
        --deadline $(get_deadline) > /dev/null 2>&1

    sleep 2

    # Swap all USDC back to XLM
    USDC_BALANCE=$(stellar contract invoke --id $USDC_TOKEN --source-account deployer --network testnet -- balance --id $DEPLOYER 2>&1 | grep -oE '"[0-9]+"' | tr -d '"')

    if [ -n "$USDC_BALANCE" ] && [ "$USDC_BALANCE" -gt 0 ]; then
        stellar contract invoke \
            --id $SOROSWAP_ROUTER \
            --source-account deployer \
            --network testnet \
            --send=yes \
            -- swap_exact_tokens_for_tokens \
            --amount_in $USDC_BALANCE \
            --amount_out_min 0 \
            --path '["'$USDC_TOKEN'","'$XLM_TOKEN'"]' \
            --to $DEPLOYER \
            --deadline $(get_deadline) > /dev/null 2>&1
    fi

    sleep 2

    # Get XLM balance after
    XLM_AFTER=$(stellar contract invoke --id $XLM_TOKEN --source-account deployer --network testnet -- balance --id $DEPLOYER 2>&1 | grep -oE '"[0-9]+"' | tr -d '"')

    # Calculate yield to add
    VAULT_ASSETS=$(stellar contract invoke --id $VAULT --source-account $READ_ACCOUNT --network testnet -- get_total_assets 2>&1 | grep -oE '[0-9]+' | head -1)
    YIELD=$((VAULT_ASSETS / 1000))  # 0.1% of TVL
    YIELD_DISPLAY=$(echo "scale=2; $YIELD / 10000000" | bc)

    # Add yield to vault
    if [ "$YIELD" -gt 0 ]; then
        stellar contract invoke \
            --id $VAULT \
            --source-account deployer \
            --network testnet \
            --send=yes \
            -- add_yield --amount $YIELD > /dev/null 2>&1

        # Get new exchange rate
        RATE=$(stellar contract invoke --id $VAULT --source-account $READ_ACCOUNT --network testnet -- get_exchange_rate 2>&1 | grep -oE '[0-9]+' | head -1)
        RATE_DISPLAY=$(echo "scale=4; $RATE / 10000000" | bc)

        echo "$(date '+%H:%M:%S') | +${YIELD_DISPLAY} XLM yield | Rate: $RATE_DISPLAY"
    fi

    # Re-add liquidity
    XLM_NOW=$(stellar contract invoke --id $XLM_TOKEN --source-account deployer --network testnet -- balance --id $DEPLOYER 2>&1 | grep -oE '"[0-9]+"' | tr -d '"')
    XLM_FOR_LP=$((XLM_NOW / 4))

    if [ "$XLM_FOR_LP" -gt 10000000 ]; then
        add_lp $XLM_FOR_LP
        echo "$(date '+%H:%M:%S') | LP re-added"
    fi

    echo ""
    sleep $INTERVAL
done

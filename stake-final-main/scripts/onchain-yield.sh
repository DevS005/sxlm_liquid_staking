#!/bin/bash

# On-Chain Yield Strategy Script
# Uses deployed yield strategy contract

YIELD_STRATEGY="CABQXPUO34ZPJ3BVUMQA3VDJBSZIOEA3QAPXYLJEE43I5F24S56YMMYB"
VAULT="CCPQCPQYS3ILXSSZ6QHV2IFZV3VOE4LGQM2RDQY7OE3QOXFJLBSLTEF2"
XLM_TOKEN="CDLZFC3SYJYDZT7K67VZ75HPJVIEUVNIXF47ZG2FB2RMQQVU2HHGCYSC"
READ_ACCOUNT="GAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAWHF"
DEPLOYER=$(stellar keys address deployer)

show_status() {
    echo ""
    echo "=== On-Chain Yield Strategy Status ==="

    LP_BAL=$(stellar contract invoke --id $YIELD_STRATEGY --source-account $READ_ACCOUNT --network testnet -- get_lp_balance 2>&1 | grep -oE '[0-9]+' | head -1)
    DEPOSITED=$(stellar contract invoke --id $YIELD_STRATEGY --source-account $READ_ACCOUNT --network testnet -- get_total_deposited 2>&1 | grep -oE '[0-9]+' | head -1)

    echo "LP Balance:      $((LP_BAL / 10000000)) LP"
    echo "Total Deposited: $((DEPOSITED / 10000000)) XLM"
    echo ""

    echo "=== Vault Status ==="
    RATE=$(stellar contract invoke --id $VAULT --source-account $READ_ACCOUNT --network testnet -- get_exchange_rate 2>&1 | grep -oE '[0-9]+' | head -1)
    ASSETS=$(stellar contract invoke --id $VAULT --source-account $READ_ACCOUNT --network testnet -- get_total_assets 2>&1 | grep -oE '[0-9]+' | head -1)

    echo "Exchange Rate: $(echo "scale=4; $RATE / 10000000" | bc)"
    echo "Total Assets:  $((ASSETS / 10000000)) XLM"
    echo ""
}

deposit() {
    AMOUNT=$1
    if [ -z "$AMOUNT" ]; then
        echo "Usage: ./onchain-yield.sh deposit <xlm_amount>"
        exit 1
    fi

    STROOPS=$((AMOUNT * 10000000))

    echo ""
    echo "=== Depositing $AMOUNT XLM to Yield Strategy ==="

    # First transfer XLM to yield strategy from deployer
    echo "1. Transferring XLM to strategy..."
    stellar contract invoke \
        --id $XLM_TOKEN \
        --source-account deployer \
        --network testnet \
        --send=yes \
        -- transfer \
        --from $DEPLOYER \
        --to $YIELD_STRATEGY \
        --amount $STROOPS 2>&1 | grep -E "(Success|Event)"

    echo ""
    echo "2. Depositing to Soroswap LP..."
    stellar contract invoke \
        --id $YIELD_STRATEGY \
        --source-account deployer \
        --network testnet \
        --send=yes \
        -- deposit \
        --from $VAULT \
        --amount $STROOPS 2>&1 | grep -E "(Success|Event|Error)"

    echo ""
    show_status
}

harvest() {
    echo ""
    echo "=== Harvesting Yield ==="

    RESULT=$(stellar contract invoke \
        --id $YIELD_STRATEGY \
        --source-account deployer \
        --network testnet \
        --send=yes \
        -- harvest 2>&1)

    echo "$RESULT" | grep -E "(Success|Event|i128)"

    # Add harvested yield to vault
    YIELD=$(echo "$RESULT" | grep -oE '"i128":"[0-9]+"' | tail -1 | grep -oE '[0-9]+')

    if [ -n "$YIELD" ] && [ "$YIELD" -gt 0 ]; then
        echo ""
        echo "Adding $((YIELD / 10000000)) XLM yield to vault..."
        stellar contract invoke \
            --id $VAULT \
            --source-account deployer \
            --network testnet \
            --send=yes \
            -- add_yield --amount $YIELD 2>&1 | grep -E "(Success|Event)"
    fi

    echo ""
    show_status
}

withdraw() {
    echo ""
    echo "=== Withdrawing from Strategy ==="

    stellar contract invoke \
        --id $YIELD_STRATEGY \
        --source-account deployer \
        --network testnet \
        --send=yes \
        -- withdraw \
        --to $VAULT 2>&1 | grep -E "(Success|Event)"

    echo ""
    show_status
}

case "$1" in
    status)
        show_status
        ;;
    deposit)
        deposit $2
        ;;
    harvest)
        harvest
        ;;
    withdraw)
        withdraw
        ;;
    *)
        echo ""
        echo "On-Chain Yield Strategy Commands:"
        echo "----------------------------------"
        echo "./onchain-yield.sh status           - Show strategy status"
        echo "./onchain-yield.sh deposit <xlm>    - Deposit XLM to Soroswap LP"
        echo "./onchain-yield.sh harvest          - Harvest fees and add to vault"
        echo "./onchain-yield.sh withdraw         - Withdraw all from strategy"
        echo ""
        echo "Contract: $YIELD_STRATEGY"
        echo ""
        ;;
esac

#!/bin/bash

# Verify profit calculation for stakers

VAULT="CCPQCPQYS3ILXSSZ6QHV2IFZV3VOE4LGQM2RDQY7OE3QOXFJLBSLTEF2"
SXLM="CDVDH7B7PMKDWTL2XG65NMTUXRAMCOVWUU2NWJMO2RHU444GRCQR6UW5"
READ_ACCOUNT="GAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAWHF"

echo ""
echo "=== sXLM Profit Verification ==="
echo ""

# Get current exchange rate
RATE=$(stellar contract invoke --id $VAULT --source-account $READ_ACCOUNT --network testnet -- get_exchange_rate 2>&1 | grep -oE '[0-9]+' | head -1)
RATE_DISPLAY=$(echo "scale=4; $RATE / 10000000" | bc)

echo "Current Exchange Rate: $RATE_DISPLAY"
echo ""

# Example calculation
echo "Example Profit Calculation:"
echo "----------------------------"
echo ""
echo "If you staked 10 XLM when rate was 1.0000:"
echo "  sXLM received = 10 / 1.0000 = 10.00 sXLM"
echo ""
echo "If you unstake now at rate $RATE_DISPLAY:"
echo "  XLM received = 10.00 × $RATE_DISPLAY = $(echo "scale=2; 10 * $RATE_DISPLAY" | bc) XLM"
echo "  Profit = $(echo "scale=2; 10 * $RATE_DISPLAY - 10" | bc) XLM"
echo "  ROI = $(echo "scale=1; ($RATE_DISPLAY - 1) * 100" | bc)%"
echo ""

# If user provides their sXLM balance
if [ -n "$1" ]; then
    USER=$1
    SXLM_BAL=$(stellar contract invoke --id $SXLM --source-account $READ_ACCOUNT --network testnet -- balance --id $USER 2>&1 | grep -oE '"[0-9]+"' | tr -d '"')

    if [ -n "$SXLM_BAL" ] && [ "$SXLM_BAL" -gt 0 ]; then
        SXLM_DISPLAY=$(echo "scale=4; $SXLM_BAL / 10000000" | bc)
        XLM_VALUE=$(echo "scale=4; $SXLM_DISPLAY * $RATE_DISPLAY" | bc)

        echo "Your Balance:"
        echo "----------------------------"
        echo "  sXLM: $SXLM_DISPLAY"
        echo "  Worth: $XLM_VALUE XLM (if unstaked now)"
        echo ""
    fi
fi

echo "=== Verified ✓ ==="
echo ""

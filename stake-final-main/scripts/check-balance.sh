#!/bin/bash

# Check any address balance and profit

VAULT="CCPQCPQYS3ILXSSZ6QHV2IFZV3VOE4LGQM2RDQY7OE3QOXFJLBSLTEF2"
SXLM="CDVDH7B7PMKDWTL2XG65NMTUXRAMCOVWUU2NWJMO2RHU444GRCQR6UW5"
XLM_TOKEN="CDLZFC3SYJYDZT7K67VZ75HPJVIEUVNIXF47ZG2FB2RMQQVU2HHGCYSC"
READ_ACCOUNT="GAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAWHF"

USER=$1

if [ -z "$USER" ]; then
    echo ""
    echo "Usage: ./check-balance.sh <stellar_address>"
    echo ""
    echo "Example:"
    echo "  ./check-balance.sh GABCD...XYZ"
    echo ""
    exit 1
fi

echo ""
echo "=== Balance Check ==="
echo "Address: $USER"
echo ""

# Get exchange rate
RATE=$(stellar contract invoke --id $VAULT --source-account $READ_ACCOUNT --network testnet -- get_exchange_rate 2>&1 | grep -oE '[0-9]+' | head -1)
RATE_DISPLAY=$(echo "scale=4; $RATE / 10000000" | bc)

# Get XLM balance
XLM_BAL=$(stellar contract invoke --id $XLM_TOKEN --source-account $READ_ACCOUNT --network testnet -- balance --id $USER 2>&1 | grep -oE '"[0-9]+"' | tr -d '"')
XLM_DISPLAY=$(echo "scale=4; ${XLM_BAL:-0} / 10000000" | bc)

# Get sXLM balance
SXLM_BAL=$(stellar contract invoke --id $SXLM --source-account $READ_ACCOUNT --network testnet -- balance --id $USER 2>&1 | grep -oE '"[0-9]+"' | tr -d '"')
SXLM_DISPLAY=$(echo "scale=4; ${SXLM_BAL:-0} / 10000000" | bc)

# Calculate sXLM value in XLM
SXLM_VALUE=$(echo "scale=4; $SXLM_DISPLAY * $RATE_DISPLAY" | bc)

echo "Balances:"
echo "  XLM:  $XLM_DISPLAY"
echo "  sXLM: $SXLM_DISPLAY"
echo ""
echo "Current Rate: $RATE_DISPLAY"
echo ""
echo "sXLM Value:"
echo "  $SXLM_DISPLAY sXLM = $SXLM_VALUE XLM"
echo ""
echo "=== Done ==="
echo ""

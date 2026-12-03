#!/usr/bin/env bash
# Creates a monthly cost budget that emails at 50% and 100% of BUDGET_USD. Budgets are free.
# Usage: BUDGET_EMAIL=you@example.com scripts/budget.sh
source "$(dirname "$0")/lib.sh"
need aws

: "${BUDGET_EMAIL:?set BUDGET_EMAIL to the address that should receive alerts}"
account_id=$(aws sts get-caller-identity --query Account --output text)

notification() {
  printf '{"Notification":{"NotificationType":"ACTUAL","ComparisonOperator":"GREATER_THAN","Threshold":%s,"ThresholdType":"PERCENTAGE"},"Subscribers":[{"SubscriptionType":"EMAIL","Address":"%s"}]}' "$1" "$BUDGET_EMAIL"
}

aws budgets create-budget --account-id "$account_id" \
  --budget "{\"BudgetName\":\"$PROJECT_TAG\",\"BudgetLimit\":{\"Amount\":\"$BUDGET_USD\",\"Unit\":\"USD\"},\"TimeUnit\":\"MONTHLY\",\"BudgetType\":\"COST\"}" \
  --notifications-with-subscribers "[$(notification 50),$(notification 100)]"
echo "budget $PROJECT_TAG created at \$$BUDGET_USD a month for the whole account"

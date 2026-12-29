#!/usr/bin/env bash
# Create a daily Firestore backup schedule.
# Official docs require the Blaze plan. This script does not claim a schedule exists.
# reel-studio-92d42 is still on Spark, so this command will fail until Blaze is enabled.
set -euo pipefail

PROJECT_ID="${FIREBASE_PROJECT_ID:-reel-studio-92d42}"

firebase firestore:backups:schedules:create \
  --database '(default)' \
  --recurrence DAILY \
  --retention 7w \
  --project "$PROJECT_ID"

echo "List schedules with: firebase firestore:backups:schedules:list --database '(default)' --project $PROJECT_ID"
echo "Restore creates a new database: firebase firestore:databases:restore --backup BACKUP_NAME --database NEW_DATABASE_ID"

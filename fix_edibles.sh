#!/bin/bash
set -euo pipefail

PROJECT_ID="terpene-butler"
BASE_URL="https://firestore.googleapis.com/v1/projects/$PROJECT_ID/databases/(default)/documents/products"

echo "🔧 Patching Firestore edible documents via REST API..."

# TINCTURE
curl -X PATCH "$BASE_URL/gold-reserve-tincture" \
  -H "Authorization: Bearer $(gcloud auth print-access-token)" \
  -H "Content-Type: application/json" \
  -d '{
    "fields": {
      "enabled": {"booleanValue": true},
      "type": {"stringValue": "edible"},
      "form": {"stringValue": "tincture"},
      "heroAiPath": {"stringValue": "app_images/edibles/tincture/hero_ai.png"},
      "useAiImage": {"booleanValue": true}
    }
  }'

# BEVERAGE
curl -X PATCH "$BASE_URL/amber-elixir-beverage" \
  -H "Authorization: Bearer $(gcloud auth print-access-token)" \
  -H "Content-Type: application/json" \
  -d '{
    "fields": {
      "enabled": {"booleanValue": true},
      "type": {"stringValue": "edible"},
      "form": {"stringValue": "beverage"},
      "heroAiPath": {"stringValue": "app_images/edibles/beverage/hero_ai.png"},
      "useAiImage": {"booleanValue": true}
    }
  }'

# CAPSULE
curl -X PATCH "$BASE_URL/crown-capsule" \
  -H "Authorization: Bearer $(gcloud auth print-access-token)" \
  -H "Content-Type: application/json" \
  -d '{
    "fields": {
      "enabled": {"booleanValue": true},
      "type": {"stringValue": "edible"},
      "form": {"stringValue": "capsule"},
      "heroAiPath": {"stringValue": "app_images/edibles/capsule/hero_ai.png"},
      "useAiImage": {"booleanValue": true}
    }
  }'

echo "✅ Firestore edible documents updated successfully!"

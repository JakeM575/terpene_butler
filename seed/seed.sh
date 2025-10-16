#!/usr/bin/env bash
set -euo pipefail
PROJECT_ID="terpene-butler"

for DOC in epic_beta rare_linalool rare_humulene rare_terpinolene \
           butler_myrcene butler_caryophyllene butler_pinene butler_ocimene
do
  echo "Seeding $DOC ..."
  curl -s -X PATCH \
    -H "Authorization: Bearer $(gcloud auth application-default print-access-token)" \
    -H "Content-Type: application/json" \
    "https://firestore.googleapis.com/v1/projects/${PROJECT_ID}/databases/(default)/documents/card_catalog/${DOC}?currentDocument.exists=false" \
    --data-binary @"${DOC}.json" | jq .name,.fields.meta
done

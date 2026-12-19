#!/usr/bin/env bash
# Loads the starter Knowledge articles from data/seed/articles.csv into an org and sets up Knowledge access:
#   1. Knowledge User licence for agent1 and lead, and the Knowledge permission sets
#        agent1: Knowledge_Reader
#        lead:   Knowledge_Reader, Knowledge_Author, Knowledge_Publisher
#   2. eight starter articles as Draft, each in its Support_Topics category
# Running it again does not create duplicates: an article that exists (Draft or Online) is skipped.
# The articles contain [CONFIRM: ...] placeholders. The team lead fills them in and publishes the articles.
#
# Usage: scripts/seed-articles.sh --target-org <alias> --user-suffix <suffix>
#   --user-suffix  the suffix used with scripts/seed-data.sh, e.g. adsd3
#
# Needs: sf CLI, jq, python3. Deploy the project first (field, permission sets, data category group).
# The Knowledge User licence is limited. When none is free the script warns, skips that user and carries on.
set -euo pipefail

ORG="" SUFFIX=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --target-org) ORG="$2"; shift 2 ;;
    --user-suffix) SUFFIX="$2"; shift 2 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done
if [[ -z "$ORG" || -z "$SUFFIX" ]]; then
  echo "Usage: $0 --target-org <alias> --user-suffix <suffix>" >&2
  exit 2
fi

SEED_DIR="$(cd "$(dirname "$0")/../data/seed" && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

fail() { echo "ERROR: $*" >&2; exit 1; }

# Runs a SOQL query and prints the records as a JSON array.
query() {
  local out
  out="$(sf data query --target-org "$ORG" --query "$1" --json 2>/dev/null)" || fail "Query failed: $1 - $(jq -r '.message' <<<"$out")"
  jq -c '.result.records' <<<"$out"
}

# Creates a record from a JSON body and prints its Id; prints the org's message and fails on error.
create_json() {
  local sobject="$1" body="$2" out
  out="$(sf api request rest "/services/data/v68.0/sobjects/$sobject" --target-org "$ORG" --method POST --body "$body" 2>&1)" || {
    echo "$out"
    return 1
  }
  jq -r '.id // empty' <<<"$out" || true
}

username_for() { echo "$1@northbay.example.com.$SUFFIX"; }

# --- Checks ------------------------------------------------------------------
[[ "$(query "SELECT Id FROM PermissionSet WHERE Name IN ('Knowledge_Reader', 'Knowledge_Author', 'Knowledge_Publisher')" | jq 'length')" == 3 ]] \
  || fail "Knowledge permission sets not found. Deploy the project first."
GROUPS_JSON="$(sf api request rest "/services/data/v68.0/support/dataCategoryGroups?sObjectName=KnowledgeArticleVersion" --target-org "$ORG" 2>/dev/null)" \
  || fail "Could not read the data category groups."
jq -e '.categoryGroups[] | select(.name == "Support_Topics")' <<<"$GROUPS_JSON" >/dev/null \
  || fail "Data category group Support_Topics not found. Deploy the project first."

# --- 1. Knowledge access -----------------------------------------------------
echo "Knowledge access"
skipped_users=()
grant() {
  local alias="$1"; shift
  local username user_id knowledge_user perm_name perm_id out
  username="$(username_for "$alias")"
  user_id="$(query "SELECT Id FROM User WHERE Username = '$username'" | jq -r '.[0].Id // empty')"
  [[ -n "$user_id" ]] || fail "User $username not found. Run scripts/seed-data.sh first."
  knowledge_user="$(query "SELECT UserPermissionsKnowledgeUser FROM User WHERE Id = '$user_id'" | jq -r '.[0].UserPermissionsKnowledgeUser')"
  if [[ "$knowledge_user" != "true" ]]; then
    if ! out="$(sf data update record --target-org "$ORG" --sobject User --record-id "$user_id" --values "UserPermissionsKnowledgeUser=true" 2>&1)"; then
      # No free licence is an org limit, not an error in the project. Do not take a licence from another user.
      echo "  WARNING: $username did not get the Knowledge User licence: $(echo "$out" | grep -m1 -i 'error' || echo "$out" | tail -1)"
      echo "           Free a Knowledge User licence or buy one, then run this script again."
      skipped_users+=("$username")
      return 0
    fi
    echo "  $username: Knowledge User licence added"
  fi
  for perm_name in "$@"; do
    perm_id="$(query "SELECT Id FROM PermissionSet WHERE Name = '$perm_name'" | jq -r '.[0].Id')"
    if [[ "$(query "SELECT Id FROM PermissionSetAssignment WHERE AssigneeId = '$user_id' AND PermissionSetId = '$perm_id'" | jq 'length')" == 0 ]]; then
      sf data create record --target-org "$ORG" --sobject PermissionSetAssignment \
        --values "AssigneeId='$user_id' PermissionSetId='$perm_id'" >/dev/null 2>&1 \
        || fail "Could not assign $perm_name to $username"
      echo "  $username: $perm_name assigned"
    fi
  done
}
grant agent1 Knowledge_Reader
grant lead Knowledge_Reader Knowledge_Author Knowledge_Publisher

# --- 2. Articles -------------------------------------------------------------
echo "Articles"
# One JSON line per article, built from the CSV so quotes and HTML are escaped correctly.
python3 -I - "$SEED_DIR/articles.csv" "$WORK/articles.jsonl" <<'PY'
import csv, json, sys

with open(sys.argv[1], newline="", encoding="utf-8") as f, open(sys.argv[2], "w", encoding="utf-8") as out:
    for row in csv.DictReader(f):
        out.write(json.dumps(row) + "\n")
PY

created=0 skipped=0
while IFS= read -r line; do
  url="$(jq -r '.UrlName' <<<"$line")"
  # Knowledge__kav queries must filter on PublishStatus.
  existing=0
  for status in Draft Online; do
    n="$(query "SELECT Id FROM Knowledge__kav WHERE PublishStatus = '$status' AND Language = 'en_US' AND UrlName = '$url'" | jq 'length')"
    existing=$((existing + n))
  done
  if [[ "$existing" -gt 0 ]]; then
    skipped=$((skipped + 1))
    continue
  fi
  body="$(jq -c '{Title, UrlName, Summary, Answer__c: .Answer, Language: "en_US"}' <<<"$line")"
  article_id="$(create_json Knowledge__kav "$body")" || fail "Could not create article $url: $article_id"
  [[ -n "$article_id" ]] || fail "No Id returned when creating article $url"
  category="$(jq -r '.Category' <<<"$line")"
  create_json Knowledge__DataCategorySelection \
    "$(jq -nc --arg parent "$article_id" --arg cat "$category" '{ParentId: $parent, DataCategoryGroupName: "Support_Topics", DataCategoryName: $cat}')" >/dev/null \
    || fail "Could not set the category $category on article $url"
  created=$((created + 1))
done < "$WORK/articles.jsonl"
echo "  $created created as Draft, $skipped already existed"

if [[ ${#skipped_users[@]} -gt 0 ]]; then
  echo "Manual step: no Knowledge access for ${skipped_users[*]} (no free Knowledge User licence)."
fi
echo "Done. The team lead replaces the [CONFIRM: ...] placeholders and publishes the articles."

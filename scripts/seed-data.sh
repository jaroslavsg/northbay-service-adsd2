#!/usr/bin/env bash
# Loads the seed data from data/seed into an org:
#   1. service users (agent1, lead) with the Service_Agent permission set and queue membership
#   2. person accounts, upserted on Customer_Number__c
#   3. closed cases, upserted on Legacy_Case_Number__c
# Running it again updates the same records instead of creating duplicates.
#
# Usage: scripts/seed-data.sh --target-org <alias> --user-suffix <suffix> --user-email <email>
#   --user-suffix  makes usernames unique across orgs, e.g. org1 -> agent1@northbay.example.com.org1
#   --user-email   inbox for the service users' login emails
#
# Needs: sf CLI, jq, python3. Person Accounts must be enabled. The loading user needs the
# "Set Audit Fields upon Record Creation" permission to keep the original case dates.
set -euo pipefail

ORG="" SUFFIX="" USER_EMAIL=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --target-org) ORG="$2"; shift 2 ;;
    --user-suffix) SUFFIX="$2"; shift 2 ;;
    --user-email) USER_EMAIL="$2"; shift 2 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done
if [[ -z "$ORG" || -z "$SUFFIX" || -z "$USER_EMAIL" ]]; then
  echo "Usage: $0 --target-org <alias> --user-suffix <suffix> --user-email <email>" >&2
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

# Creates a record and prints its Id; stops with the org's message on error.
create_record() {
  local sobject="$1" values="$2" out
  out="$(sf data create record --target-org "$ORG" --sobject "$sobject" --values "$values" --json 2>/dev/null)" || {
    echo "$(jq -r '.message' <<<"$out")"
    return 1
  }
  jq -r '.result.id' <<<"$out"
}

# Upserts a CSV file with Bulk API 2.0.
upsert() {
  local sobject="$1" file="$2" key="$3" out
  out="$(sf data upsert bulk --target-org "$ORG" --sobject "$sobject" --file "$file" --external-id "$key" \
    --line-ending LF --wait 10 --json 2>/dev/null)" || {
    echo "$out" | jq '{message, failures: (.data // .result)}' >&2
    fail "Upsert of $sobject failed. If the message mentions CreatedDate, grant 'Set Audit Fields upon Record Creation' to the loading user."
  }
  local ok created failed
  ok="$(jq '.result.records.successfulResults // [] | length' <<<"$out")"
  created="$(jq '[.result.records.successfulResults // [] | .[] | select(.sf__Created == "true")] | length' <<<"$out")"
  failed="$(jq '.result.records.failedResults // [] | length' <<<"$out")"
  echo "  $sobject: $created created, $((ok - created)) updated, $failed failed"
  if [[ "$failed" != 0 ]]; then
    jq -r '.result.records.failedResults[:5][] | "    \(.sf__Error)"' <<<"$out" >&2
    fail "$failed $sobject records failed to load."
  fi
}

username_for() { echo "$1@northbay.example.com.$SUFFIX"; }

# --- Checks ------------------------------------------------------------------
PERSON_RT="$(query "SELECT Id FROM RecordType WHERE SobjectType = 'Account' AND IsPersonType = true LIMIT 1" 2>/dev/null | jq -r '.[0].Id // empty')" \
  || true
[[ -n "$PERSON_RT" ]] || fail "Person Accounts are not enabled in $ORG. Enable them in Setup first."

# --- 1. Users ----------------------------------------------------------------
echo "Users"
PROFILE_ID="$(query "SELECT Id FROM Profile WHERE Name = 'Standard User'" | jq -r '.[0].Id')"
PERMSET_ID="$(query "SELECT Id FROM PermissionSet WHERE Name = 'Service_Agent'" | jq -r '.[0].Id // empty')"
[[ -n "$PERMSET_ID" ]] || fail "Permission set Service_Agent not found. Deploy the project first."
QUEUES="$(query "SELECT Id, DeveloperName FROM Group WHERE Type = 'Queue' AND DeveloperName IN ('General', 'Complaints')")"
[[ "$(jq 'length' <<<"$QUEUES")" == 2 ]] || fail "Queues General and Complaints not found. Deploy the project first."

while IFS=, read -r alias first last role knowledge service_cloud; do
  username="$(username_for "$alias")"
  user_id="$(query "SELECT Id FROM User WHERE Username = '$username'" | jq -r '.[0].Id // empty')"
  if [[ -z "$user_id" ]]; then
    free="$(query "SELECT TotalLicenses, UsedLicenses FROM UserLicense WHERE Name = 'Salesforce'" | jq -r '.[0].TotalLicenses - .[0].UsedLicenses')"
    [[ "$free" -gt 0 ]] || fail "No free Salesforce licence for $username."
    user_id="$(create_record User "Username='$username' Alias='$alias' FirstName='$first' LastName='$last' \
Email='$USER_EMAIL' ProfileId='$PROFILE_ID' TimeZoneSidKey='Europe/Riga' LocaleSidKey='en_US' \
EmailEncodingKey='UTF-8' LanguageLocaleKey='en_US' UserPermissionsKnowledgeUser=$knowledge \
UserPermissionsSupportUser=$service_cloud")" || {
      case "$user_id" in
        *DUPLICATE_USERNAME*|*[Dd]uplicate*[Uu]sername*) fail "Username $username is already used in another org. Run again with a different --user-suffix." ;;
        *LICENSE*|*[Ll]icen[cs]e*) fail "Could not create $username ($role): no free feature licence. $user_id" ;;
        *) fail "Could not create $username: $user_id" ;;
      esac
    }
    echo "  created $username"
  else
    echo "  $username already exists"
  fi
  if [[ "$(query "SELECT Id FROM PermissionSetAssignment WHERE AssigneeId = '$user_id' AND PermissionSetId = '$PERMSET_ID'" | jq 'length')" == 0 ]]; then
    create_record PermissionSetAssignment "AssigneeId='$user_id' PermissionSetId='$PERMSET_ID'" >/dev/null || fail "Could not assign Service_Agent to $username"
  fi
  for queue_id in $(jq -r '.[].Id' <<<"$QUEUES"); do
    if [[ "$(query "SELECT Id FROM GroupMember WHERE GroupId = '$queue_id' AND UserOrGroupId = '$user_id'" | jq 'length')" == 0 ]]; then
      create_record GroupMember "GroupId='$queue_id' UserOrGroupId='$user_id'" >/dev/null || fail "Could not add $username to queue $queue_id"
    fi
  done
done < <(tail -n +2 "$SEED_DIR/users.csv")

# --- 2. Person accounts ------------------------------------------------------
echo "Person accounts"
awk -v rt="$PERSON_RT" 'NR == 1 { print $0 ",RecordTypeId"; next } { print $0 "," rt }' \
  "$SEED_DIR/person-accounts.csv" > "$WORK/accounts.csv"
upsert Account "$WORK/accounts.csv" Customer_Number__c

# --- 3. Cases ----------------------------------------------------------------
echo "Cases"
query "SELECT Id, PersonContactId, Customer_Number__c FROM Account WHERE Customer_Number__c != null" > "$WORK/accounts.json"
query "SELECT Id, Username FROM User WHERE Username LIKE '%@northbay.example.com.$SUFFIX'" > "$WORK/users.json"
query "SELECT Legacy_Case_Number__c FROM Case WHERE Legacy_Case_Number__c != null" > "$WORK/existing.json"

# Existing cases are updated without CreatedDate, which can only be set when a record is created.
python3 -I - "$SEED_DIR/cases.csv" "$WORK" "$SUFFIX" <<'PY'
import csv, json, sys
from pathlib import Path

cases_csv, work, suffix = sys.argv[1], Path(sys.argv[2]), sys.argv[3]
accounts = {a["Customer_Number__c"]: a for a in json.loads((work / "accounts.json").read_text())}
users = {u["Username"].split("@")[0]: u["Id"] for u in json.loads((work / "users.json").read_text())}
existing = {c["Legacy_Case_Number__c"] for c in json.loads((work / "existing.json").read_text())}

fields = ["Legacy_Case_Number__c", "AccountId", "ContactId", "OwnerId", "Origin", "Priority", "Status",
          "Resolution_Code__c", "Subject", "Description"]
new_rows, update_rows = [], []
with open(cases_csv, newline="", encoding="utf-8") as f:
    for row in csv.DictReader(f):
        account = accounts[row["Customer_Number__c"]]
        out = {k: row[k] for k in fields if k in row}
        out.update(AccountId=account["Id"], ContactId=account["PersonContactId"], OwnerId=users[row["OwnerAlias"]])
        if row["Legacy_Case_Number__c"] in existing:
            update_rows.append(out)
        else:
            out["CreatedDate"] = row["CreatedDate"]
            new_rows.append(out)

for name, rows, header in [("cases-new.csv", new_rows, fields + ["CreatedDate"]), ("cases-update.csv", update_rows, fields)]:
    if rows:
        with open(work / name, "w", newline="", encoding="utf-8") as f:
            writer = csv.DictWriter(f, fieldnames=header, lineterminator="\n")
            writer.writeheader()
            writer.writerows(rows)
print(f"  {len(new_rows)} new, {len(update_rows)} existing")
PY
[[ -f "$WORK/cases-new.csv" ]] && upsert Case "$WORK/cases-new.csv" Legacy_Case_Number__c
[[ -f "$WORK/cases-update.csv" ]] && upsert Case "$WORK/cases-update.csv" Legacy_Case_Number__c

echo "Done."

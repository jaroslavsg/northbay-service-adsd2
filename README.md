# Northbay Customer Service

Salesforce org for Northbay's customer service desk: Service Cloud with Person Accounts, cases from email and the web form, two queues and a small service team.

- [docs/guideline.md](docs/guideline.md): company Salesforce guideline
- [docs/project-notes.md](docs/project-notes.md): naming, trigger framework, test rules and solution overview for this project

## Project structure

```
manifest/package.xml        everything this project deploys
force-app/main/default/     metadata source
data/seed/                  customers, closed cases and service users
scripts/seed-data.sh        loads data/seed into an org
```

## Prerequisites

- Salesforce CLI (`sf`), `jq` and `python3`
- An org with Person Accounts enabled, and the Business Account record type assigned to the profiles

Person Accounts need the Business Account record type and Contact sharing set to Controlled by Parent before Salesforce can enable them. On a new org, deploy those first, then enable Person Accounts in Setup:

```bash
sf project deploy start --target-org <alias> \
  --metadata RecordType:Account.Business_Account --metadata CustomObject:Contact \
  --metadata Settings:Case --metadata Settings:Knowledge
```

## Deploy

```bash
sf project deploy start --target-org <alias> --manifest manifest/package.xml --test-level RunLocalTests
```

## Load seed data

```bash
scripts/seed-data.sh --target-org <alias> --user-suffix <suffix> --user-email <email>
```

The script creates the two service users (`agent1`, `lead`), assigns the `Service_Agent` permission set and both queues, then upserts the person accounts on `Customer_Number__c` and the closed cases on `Legacy_Case_Number__c`. Running it again updates the same records. `--user-suffix` keeps usernames unique, as usernames must be unique across all Salesforce orgs.

To keep the original case dates, the user running the script needs the "Set Audit Fields upon Record Creation" permission.

## Tests

```bash
sf apex run test --target-org <alias> --test-level RunLocalTests --code-coverage --result-format human
```

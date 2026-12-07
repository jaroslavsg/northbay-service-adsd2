# Salesforce Project Best Practices Guideline

Version: 2026-12-04-v1

## 1. Purpose and scope

This guideline sets the default engineering and delivery standards for any Salesforce project, from the first user story to a tested, deployable feature. It is project-agnostic: a project adds its own specifics (org names, prefixes, integrations) in a short project addendum, and the addendum wins where the two differ.

**Audience.** Business analysts, consultants, developers, testers, and release managers.

**Normative language.**

| Keyword | Meaning |
| --- | --- |
| MUST / MUST NOT | Mandatory. A deviation needs a recorded decision (ADR) approved by the technical lead. |
| SHOULD / SHOULD NOT | Expected default. Deviate only with a stated reason in the story or pull request. |
| MAY | Optional; use judgement. |

**Out of scope.** Commercial licensing, org-wide governance boards, and cloud-specific features (Marketing Cloud, Data Cloud, Industries) beyond the general principles below.

## 2. Delivery lifecycle and roles

Every story follows the same path from refinement to production, with a quality gate at each hand-over; nothing skips a step because it is small.

```mermaid
flowchart LR
    A["Refine story<br/>BA, product owner"] --> B{"DoR met?"}
    B -- not ready --> A
    B -- ready --> C["Build in dev org<br/>Developer"]
    C --> D["Pull request + CI<br/>Automated pipeline"]
    D --> E["Peer review<br/>Peer reviewer"]
    E --> F["SIT testing<br/>QA"]
    F -- changes or defects --> C
    F --> G["UAT sign-off<br/>Business users"]
    G --> H["Release to prod<br/>Release manager"]
```

A story that fails the Definition of Ready goes back to refinement; a failed CI run, review comments or SIT defects send it back to the build step.

**Roles.**

| Role | Responsible for |
| --- | --- |
| Product owner | Prioritised backlog, business value, story acceptance |
| Business analyst / consultant | Story writing, acceptance criteria, process and data analysis, functional configuration |
| Solution / technical architect | Design decisions, ADRs, data and sharing model, integration patterns, code standards |
| Developer | Configuration, Flow, Apex, LWC, unit tests, peer review |
| QA / tester | Test cases from acceptance criteria, SIT, regression, defect reporting |
| Release manager | Branching, pipeline, environments, release runbook and deployment |
| Business users | UAT execution and sign-off |

## 3. Requirements and user stories

A story enters a sprint only when a developer could build and test it without asking a clarifying question.

**Story format.** Stories MUST use: *As a [persona/profile], I want [capability], so that [business value].* Each story MUST be small enough to finish, test and review within one sprint (guide: 1–5 days of effort).

**Acceptance criteria.** Every story MUST have numbered acceptance criteria in Given / When / Then form. Each criterion MUST be testable and SHOULD map to at least one automated or manual test case.

```
AC1  Given an Opportunity in stage "Negotiation"
     When a Sales User sets Amount above 100,000
     Then the Opportunity requires a Discount Approval before it can be Closed Won
```

**Story content checklist.** Each story SHOULD state:

- Affected objects, fields and record types (API names where known)
- Personas, profiles or permission sets that use the feature
- Data volumes and frequency (e.g. 50,000 records per nightly load)
- Non-functional needs: performance, security, audit, localisation
- Dependencies on other stories, integrations or data
- Out-of-scope items, stated explicitly

**Definition of Ready.**

- [ ] Business value and persona are clear
- [ ] Acceptance criteria are complete and testable
- [ ] Data model impact is identified
- [ ] Security and visibility impact is identified
- [ ] Dependencies are known and unblocked
- [ ] Estimated by the team and fits in one sprint
- [ ] UI mock-up or screen description attached where the story changes a page

## 4. Solution design principles

Use the simplest platform capability that meets the requirement and stays maintainable; custom code is the last resort, not the first.

**Decision order.** Evaluate options in this order and record why earlier options were rejected:

1. Standard feature or configuration (standard objects, page layouts, Dynamic Forms, validation rules, assignment rules)
2. Declarative automation (Record-Triggered, Screen, Scheduled or Autolaunched Flow)
3. AppExchange or managed package, if licensing and security review allow
4. Pro-code: Apex, Lightning Web Components, Platform Events

Choose Apex over Flow when logic needs complex collections or maps, high-volume processing (above roughly 2,000 records per transaction), fine-grained error handling, callouts with retry, or reuse across many entry points.

**Data model.**

- Standard objects MUST be used where they fit the business concept (Account, Contact, Case, Opportunity) before creating custom ones.
- Choose relationships deliberately: master-detail for ownership, roll-ups and cascade delete; lookup for loose coupling. Watch the 2 master-detail relationships per object limit.
- Every new object and field MUST have a description and help text.
- External IDs MUST exist on any object loaded or synced from another system.
- Avoid data skew: no more than 10,000 child records per parent or per owner where possible.
- Do not create fields "for later"; unused fields add clutter and count against limits.

**Architecture decisions.** Any significant choice (new integration pattern, package boundary, sharing model change, custom framework) MUST be recorded as an Architecture Decision Record: context, options, decision, consequences, date, owner.

**Well-Architected.** Designs SHOULD be reviewed against the Salesforce Well-Architected pillars: Trusted (secure, compliant, reliable), Easy (intentional, automated, engaging) and Adaptable (resilient, composable).

## 5. Environments and org strategy

Source control, not any org, is the source of truth; every environment is rebuilt or updated from the repository.

| Environment | Org type | Purpose | Data | Refreshed |
| --- | --- | --- | --- | --- |
| Development | Scratch org or Developer sandbox, one per developer | Build and unit-test a single story | Generated test data only | Per story / on demand |
| Integration (SIT) | Developer Pro or Partial Copy sandbox | Merge feature branches, run full test suite and integration tests | Representative sample, masked | Each sprint |
| UAT | Partial Copy or Full sandbox | Business acceptance testing | Production-like, masked | Each release |
| Staging / Pre-prod | Full sandbox | Final deployment rehearsal, performance and regression tests | Full copy, masked | Before each major release |
| Production | Production | Live business use | Live | — |

**Rules.**

- Team members MUST NOT make metadata changes directly in Integration, UAT, Staging or Production. Only the pipeline deploys there.
- Configuration done in a sandbox UI MUST be retrieved into source (`sf project retrieve start`) and committed the same day.
- Production data copied into a sandbox MUST be masked (e.g. Salesforce Data Mask) before testers use it.
- Sandbox refreshes MUST be announced and followed by a post-refresh script (user emails, integration endpoints, scheduled jobs off).
- Named Credentials and endpoints MUST point to the matching non-production system in each sandbox.
- Scratch org definitions (`config/project-scratch-def.json`) SHOULD be kept in the repo so any developer can spin up an identical org.

## 6. Source control, branching and CI/CD

Every change reaches production through a pull request and an automated pipeline; there are no manual change sets.

**Repository.**

- One Git repository per Salesforce project in Salesforce DX source format (`sfdx-project.json`, `force-app/`).
- Large or multi-team orgs SHOULD split metadata into unlocked packages or package directories with clear ownership.
- `.forceignore` MUST exclude org-specific and generated metadata (e.g. user-specific settings, `.sfdx/`, `.sf/`).
- Secrets, auth URLs and passwords MUST NOT be committed; store them in the CI secret store.

**Branching.**

| Branch | Purpose | Deploys to |
| --- | --- | --- |
| `feature/<story-id>-<short-name>` | One story | Developer org / scratch org |
| `develop` or `integration` | Merged, reviewed features | SIT |
| `release/<version>` | Release candidate, bug fixes only | UAT, Staging |
| `main` | What is in production | Production |
| `hotfix/<ticket-id>` | Urgent production fix, merged back to all branches | Staging, Production |

**Commits and pull requests.**

- Commit messages MUST start with the story or ticket ID: `ABC-123: Add discount approval flow`.
- A pull request MUST cover one story, link to it, describe what changed and how it was tested, and list any manual (pre/post-deployment) steps.
- At least one reviewer other than the author MUST approve.

**CI pipeline (per pull request).**

1. Validate the metadata deploys (`sf project deploy validate` or check-only deploy) to the target org.
2. Run static analysis (Salesforce Code Analyzer: PMD rules for Apex, ESLint for LWC, Flow scanner) and fail on high-severity issues.
3. Run Apex tests (`RunLocalTests` or the specified relevant tests) and Jest tests for LWC.
4. Enforce coverage gates (see section 13).
5. Report results on the pull request; a red pipeline blocks the merge.

**CD.** Merges to environment branches SHOULD deploy automatically to the matching org; Production deploys use a pre-validated quick deploy in an agreed window.

## 7. Declarative development standards

Flow is the only declarative automation tool for new work; Workflow Rules and Process Builder MUST NOT be created, and existing ones SHOULD be migrated to Flow when touched.

**Automation per object.**

- Each object SHOULD have a small, predictable set of record-triggered flows: one *before-save* flow for field updates on the same record, and one or a few *after-save* flows grouped by purpose.
- Use Flow Trigger Explorer and the trigger order setting to make execution order explicit. Do not rely on an implicit order.
- If an object has an Apex trigger, decide per object which tool owns which logic, and document it in the object's description or the design doc.
- Same-record field updates MUST use before-save flows (they are much faster than after-save updates).

**Flow design rules.**

- Entry criteria MUST be set so the flow runs only when needed (e.g. `ISCHANGED` on the relevant field), not on every save.
- No Get Records, Create, Update or Delete elements inside a Loop. Collect records in a collection variable and do one DML after the loop.
- Every flow that performs DML or callouts MUST have Fault paths that log the error (e.g. to a custom log object) and show a clear message to the user in screen flows.
- Never hard-code record IDs, user IDs or URLs. Use Custom Metadata Types, Custom Labels or Custom Settings.
- Break large flows into subflows with a single responsibility; a flow canvas that needs scrolling in every direction is too large.
- Each flow, element and variable MUST have a description. Variable names use camelCase with a type prefix: `varAccountId`, `colOpportunities`, `recCase`.
- Run asynchronous or long work on the *Run Asynchronously* path or a scheduled path, not in the synchronous transaction.
- Activate flows only through deployment; deactivate obsolete versions and delete old inactive versions periodically.

**Validation rules and formulas.**

- Validation rules MUST include a bypass (e.g. a Custom Permission or a hierarchy Custom Setting) for data loads and integrations.
- Error messages MUST say what to do, and be placed on the field where possible: "Enter a Close Reason when Stage is Closed Lost."
- Keep formulas readable: comments with `/* */`, line breaks, and no more than about 5 nested IFs (use `CASE` instead).

**UI configuration.** Prefer Lightning record pages with Dynamic Forms and component visibility rules over many page layouts and record types created only to change the layout.

## 8. Apex development standards

All Apex MUST be bulk-safe, secure by default and testable; code that works for one record but fails for 200 is a defect.

**Bulkification and governor limits.**

- No SOQL, SOSL or DML inside loops. Query once into a `Map<Id, SObject>` and perform DML on lists.
- Every trigger and service method MUST handle 200 records per call (the trigger batch size) and SHOULD be tested with at least 200.
- Select only the fields you need; filter with selective, indexed fields on large objects.
- Know the key synchronous limits: 100 SOQL queries, 150 DML statements, 50,000 rows retrieved, 10,000 DML rows, 10 s CPU time, 6 MB heap.
- Use `Limits` methods only for diagnostics, not as control flow.

**Triggers.**

- One trigger per object, with no logic in the trigger body. It delegates to a handler class (trigger framework).
- The framework MUST support bypassing per object or per user (e.g. via Custom Metadata or Custom Permission) for data loads.
- Guard against recursion with handler state, not static booleans that skip legitimate re-entry.

**Structure (separation of concerns).**

| Layer | Responsibility | Example |
| --- | --- | --- |
| Trigger handler | Routes trigger events | `AccountTriggerHandler` |
| Service | Business logic, transaction boundaries | `AccountService` |
| Selector | All SOQL for an object | `AccountSelector` |
| Domain | Record-level validation and defaults | `Accounts` |
| Controller | Thin entry point for LWC / Aura / REST | `AccountController` |

**Security in code.**

- Classes MUST declare sharing explicitly: `with sharing` by default; `without sharing` only with a comment explaining why; `inherited sharing` for utility classes.
- Enforce CRUD and field-level security: use `WITH USER_MODE` in SOQL and `Database.insert(records, AccessLevel.USER_MODE)` for DML, or `Security.stripInaccessible`.
- Use bind variables in dynamic SOQL; never concatenate user input (SOQL injection).
- `@AuraEnabled` and `@RestResource` methods are public API surface: validate every input.

**Asynchronous processing.**

| Need | Use |
| --- | --- |
| Simple fire-and-forget, callout after DML | Queueable (preferred over `@future`) |
| Process large data sets (more than ~10,000 records) | Batch Apex |
| Run on a schedule | Schedulable that starts a Batch or Queueable |
| Decouple systems, near-real-time events | Platform Events / Change Data Capture |

**Error handling and logging.**

- Catch only exceptions you can handle; never swallow exceptions with an empty catch.
- Use custom exception classes per domain (`DiscountApprovalException`).
- Log errors to a central logging framework (custom object or a library such as Nebula Logger), not just `System.debug`.
- Use `Database.SaveResult` with `allOrNone = false` when partial success is acceptable, and report failed rows.

**Code hygiene.**

- No hard-coded IDs, URLs, credentials or magic numbers; use Custom Metadata, Custom Labels and Named Credentials.
- Methods SHOULD be short (guide: under 50 lines) and classes cohesive.
- Public classes and methods MUST have ApexDoc comments (purpose, params, return, exceptions).
- Keep the API version current across classes (within the last 3 releases).

## 9. Lightning Web Components and UI standards

New custom UI MUST be built as Lightning Web Components; Aura and Visualforce are only maintained, not extended.

- Use base Lightning components (`lightning-record-form`, `lightning-datatable`, etc.) and Lightning Data Service (`@wire(getRecord)`, `lightning/uiRecordApi`) before writing Apex.
- When Apex is needed, use `@AuraEnabled(cacheable=true)` for read-only methods so results are cached.
- Follow the Salesforce Lightning Design System (SLDS); use styling hooks, not overrides of internal SLDS classes.
- Components SHOULD be small and composable: parent passes data down via `@api` properties; children communicate up via custom events. Use Lightning Message Service across the DOM.
- No hard-coded text shown to users: use Custom Labels for translation.
- Handle loading, empty and error states explicitly; show errors with `lightning-platform-show-toast-event` or inline messages.
- Meet accessibility basics: labels on every input, keyboard navigation, sufficient colour contrast (WCAG 2.1 AA).
- Every component with logic MUST have Jest tests (`@salesforce/sfdx-lwc-jest`).
- Names: folder and JS in camelCase (`discountApprovalPanel`); used in markup as kebab-case (`c-discount-approval-panel`).

## 10. Security and sharing model

Access follows least privilege: start from nothing and grant only what each persona needs, through permission sets.

**Object and field access.**

- Use the *Minimum Access – Salesforce* profile (or a minimal custom profile) and grant access through permission sets and permission set groups.
- Profiles SHOULD only hold settings that cannot live in permission sets (e.g. default record type, page layout assignment, login hours).
- Permission sets SHOULD be feature-based (`Discount_Approval_Manage`) and grouped per persona with permission set groups.
- Every new object or field MUST ship with its permission set changes in the same pull request.

**Record access.**

- Set Organization-Wide Defaults to the most restrictive level the business accepts (usually Private or Public Read Only), then open access with role hierarchy, sharing rules, teams and restriction rules.
- Prefer declarative sharing rules over Apex managed sharing.
- Document the sharing model per object in a table: OWD, who needs read/edit, mechanism used.

**Platform security.**

- MFA MUST be enabled for all users, including admins and integration users that log in to the UI.
- Integrations MUST use dedicated integration users (Salesforce Integration user licence where available) with API-only access and minimal permissions.
- Authentication to external systems MUST use Named Credentials and External Credentials. Never store secrets in fields, Custom Settings or code.
- Sensitive data (personal, financial, health) SHOULD be classified on fields (Data Classification metadata) and, where required, encrypted (Shield Platform Encryption) and audited (Field Audit Trail, Event Monitoring).
- Run Salesforce Health Check before each major release and resolve high-risk findings.
- Experience Cloud sites: guest user access MUST be reviewed; guest users get read-only access with explicit sharing rules only.

## 11. Data management

Data is designed, loaded and governed with the same discipline as metadata: every load is scripted, repeatable and rehearsed.

**Migration.**

- Each migration has a mapping document: source field, target object and field, transformation, owner.
- Load in dependency order (e.g. Users → Accounts → Contacts → Opportunities → activities) using External IDs and upsert.
- Rehearse every load at least twice in a full or partial sandbox and record durations and error rates.
- Disable or bypass automation, validation rules and sharing recalculation during bulk loads, then re-enable and verify.
- Use Bulk API 2.0 for large volumes; serial mode when lock contention appears.
- Reconcile after loading: record counts, sums of key amounts, and spot checks signed off by the business.

**Large data volumes (LDV).**

- Treat objects expected to exceed about 1 million records as LDV: design selective queries, request custom indexes or skinny tables if needed.
- Avoid ownership and parent skew (over 10,000 records under one owner or parent).
- Define archiving and retention rules up front (Big Objects, external archive, or deletion policy).

**Data quality.**

- Duplicate and matching rules MUST be active for Accounts, Contacts and Leads.
- Use picklists (with Global Value Sets where shared) instead of free text for categorised data.
- Required fields, validation rules and formats enforce quality at entry; reports or dashboards monitor it after.

**Test data.** Developers MUST NOT use real personal data in scratch orgs or developer sandboxes; use generated or masked data and repeatable seed scripts (e.g. `sf data import tree`).

## 12. Integration standards

Pick the integration pattern from the business need for timing and volume, then document it in an interface specification before building.

| Need | Pattern | Typical Salesforce mechanism |
| --- | --- | --- |
| Salesforce needs an answer now from another system | Request and reply (synchronous) | Apex callout via Named Credential, External Services |
| Salesforce notifies another system, no answer needed | Fire and forget | Platform Events, Change Data Capture, Outbound Message, Queueable callout |
| Large periodic data sync | Batch data synchronisation | Bulk API 2.0, ETL/middleware, Batch Apex |
| Another system calls Salesforce | Remote call-in | Standard REST/SOAP/Composite API, custom Apex REST |
| Show external data without storing it | Data virtualisation | Salesforce Connect / External Objects |

**Rules.**

- Every interface MUST have a specification: direction, trigger, frequency, volume, payload/field mapping, error codes, retry policy, owner on both sides.
- Endpoints and authentication MUST use Named Credentials with External Credentials (OAuth 2.0 preferred).
- Callouts MUST set timeouts, handle non-2xx responses, and retry transient failures with back-off (e.g. via Queueable chaining).
- Inbound integrations SHOULD use standard APIs and Composite requests before custom Apex REST.
- Design for idempotency: use External IDs and upsert so a repeated message does not create duplicates.
- Log every failed integration transaction with payload reference and correlation ID, and alert the support team.
- Monitor API usage against the org's 24-hour API request limit.
- Use middleware (e.g. MuleSoft) when more than a few systems integrate, or when transformation and orchestration are complex.

## 13. Testing and quality assurance

A feature is tested when every acceptance criterion has passing evidence; code coverage is a floor, not the goal.

**Test levels.**

| Level | Who | What | When | Tooling |
| --- | --- | --- | --- | --- |
| Unit (Apex) | Developer | Each class and trigger path, positive, negative and bulk | Every commit, in CI | Apex test framework |
| Unit (LWC) | Developer | Component logic and rendering | Every commit, in CI | Jest |
| Flow tests | Developer / admin | Record-triggered flow paths | Every commit, in CI | Flow Tests, or Apex tests that fire the flow |
| Functional / system | QA | Each acceptance criterion end to end in the UI | Per story in SIT | Manual scripts or UI automation (e.g. Provar, Playwright, UTAM) |
| Integration | QA + integration owner | Interfaces with real or mocked endpoints | Per release in SIT/UAT | Middleware test tools, Postman |
| Regression | QA | Critical business journeys | Each release, after each Salesforce seasonal release preview | Automated suite |
| UAT | Business users | Business scenarios and sign-off | Per release | UAT scripts |
| Performance | QA / architect | LDV queries, bulk loads, page load | Before major releases with volume risk | Staging, Bulk API runs |

**Apex test rules.**

- Coverage gates: at least 85% org-wide and 80% per class for new or changed code (platform minimum is 75%).
- Each test MUST assert outcomes with `Assert.areEqual`, `Assert.isTrue` etc.; a test without assertions is not a test.
- Create test data in the test (a `TestDataFactory` class); never use `@isTest(SeeAllData=true)` except where the platform requires it.
- Test bulk (200 records), negative paths (expected exceptions, validation failures) and permissions (`System.runAs` with a user who has only the intended permission sets).
- Wrap the action under test with `Test.startTest()` / `Test.stopTest()` to reset limits and run async work.
- Mock callouts with `HttpCalloutMock` and use `Test.setMock`; tests MUST NOT call real endpoints.

**Static analysis and review.** Salesforce Code Analyzer runs in CI and before every pull request. High-severity findings block the merge; medium findings need a fix or a justification in the pull request.

**Defects.** Each defect records steps to reproduce, expected vs actual result, environment, severity and the story it relates to. A fix MUST include a test that would have caught it.

**Seasonal releases.** Three times a year, run the regression suite in a preview sandbox before Salesforce upgrades production and review release updates that will be enforced.

## 14. Naming conventions and documentation

Names are in English, describe business meaning, and follow one pattern per metadata type so anyone can predict them.

| Metadata | Convention | Example |
| --- | --- | --- |
| Custom object | Singular, PascalCase words with underscores | `Discount_Approval__c` |
| Custom field | Business name, no object name repeated | `Approved_Amount__c` |
| Lookup / master-detail field | Name of the related object | `Primary_Contact__c` |
| Checkbox field | Starts with Is / Has | `Is_Key_Account__c` |
| Record type | Business name | `Partner_Account` |
| Permission set | Feature + access level | `Discount_Approval_Manage` |
| Flow | Object + type + purpose | `Opportunity_BeforeSave_SetDefaults`, `Case_Screen_Escalate` |
| Validation rule | Object abbreviation + rule | `OPP_Close_Reason_Required` |
| Apex class | PascalCase + role suffix | `OpportunityService`, `OpportunitySelector`, `OpportunityServiceTest` |
| Apex trigger | Object + `Trigger` | `OpportunityTrigger` |
| Apex method / variable | camelCase, verb for methods | `calculateDiscount()`, `approvedAmount` |
| Constant | UPPER_SNAKE_CASE | `MAX_DISCOUNT_PERCENT` |
| LWC | camelCase folder | `discountApprovalPanel` |
| Custom Metadata Type | Purpose + `__mdt` | `Discount_Threshold__mdt` |
| Custom Label | Area + purpose | `Discount_Error_Missing_Reason` |
| Named Credential | Target system + purpose | `SAP_Orders_API` |

A project MAY add a short namespace-style prefix (e.g. `ABC_`) when several teams or vendors share one org; the addendum states it.

**Documentation.**

- Every object, field, flow, Apex class, permission set and validation rule MUST have a description that says why it exists.
- Keep living documentation in the repo or wiki: data model diagram, sharing model table, integration catalogue, automation inventory per object, ADRs.
- Update the documentation in the same pull request as the change it describes.
- Release notes per release list stories, manual steps and known issues.

## 15. Release and deployment management

Every production release is planned, validated in advance, reversible, and communicated.

**Before release.**

- [ ] Release scope frozen and listed (stories, defects, version number)
- [ ] All stories accepted in UAT with recorded sign-off
- [ ] Full regression passed in Staging
- [ ] Production deployment validated (check-only) within the quick-deploy window
- [ ] Manual pre- and post-deployment steps written as a numbered runbook with owners
- [ ] Rollback plan agreed (previous version tag, destructive changes, data restore steps)
- [ ] Users and support informed of date, downtime and changes

**Deployment.**

- Deploy from the tagged commit on `main` via the pipeline only.
- Destructive changes (deleted fields, classes) go in a separate, reviewed `destructiveChanges.xml` and SHOULD follow at least one release after the code that stopped using them.
- Run post-deployment smoke tests on the critical journeys and record the result.

**After release.**

- Tag the release in Git and publish release notes.
- Monitor error logs, failed flows and integration errors for 48 hours (hypercare).
- Merge any hotfix back to `develop` and open `release` branches.

**Hotfixes.** A production hotfix follows the same pipeline with a shortened review, but MUST still pass validation and tests, and gets a follow-up story for root cause.

## 16. Guidelines for AI agent-assisted delivery

Not used on this project.

## 17. Definition of Done

A story is done only when every item below is true; a story that fails any item goes back to In Progress.

- [ ] All acceptance criteria met, each with test evidence
- [ ] Metadata and code committed in source format on a feature branch, linked to the story
- [ ] Pull request reviewed and approved by at least one other person
- [ ] CI green: validation deploy, static analysis (no high-severity findings), Apex and Jest tests
- [ ] Apex coverage at least 80% per changed class and 85% org-wide; tests include bulk, negative and permission cases
- [ ] Security applied: permission set updates included, sharing declared, CRUD/FLS enforced, no hard-coded IDs or secrets
- [ ] Automation checked for conflicts with existing flows and triggers on the same objects
- [ ] Descriptions and help text on all new metadata; documentation updated
- [ ] Manual deployment steps (if any) written in the pull request and release runbook
- [ ] Deployed and functionally tested in SIT
- [ ] Product owner has accepted the story

## 18. References

Official Salesforce documentation that underpins these standards. Limits and feature names change with each seasonal release, so check the current version before relying on a specific number.

- [Salesforce Well-Architected](https://architect.salesforce.com/well-architected/overview)
- [Apex Developer Guide](https://developer.salesforce.com/docs/atlas.en-us.apexcode.meta/apexcode/)
- [Salesforce Developer Limits and Allocations Quick Reference](https://developer.salesforce.com/docs/atlas.en-us.salesforce_app_limits_cheatsheet.meta/salesforce_app_limits_cheatsheet/)
- [Lightning Web Components Developer Guide](https://developer.salesforce.com/docs/platform/lwc/guide)
- [Salesforce DX Developer Guide](https://developer.salesforce.com/docs/atlas.en-us.sfdx_dev.meta/sfdx_dev/)
- [Salesforce Code Analyzer](https://developer.salesforce.com/docs/platform/salesforce-code-analyzer/overview)
- [Integration Patterns and Practices](https://developer.salesforce.com/docs/atlas.en-us.integration_patterns_and_practices.meta/integration_patterns_and_practices/)
- [Salesforce Security Guide](https://developer.salesforce.com/docs/atlas.en-us.securityImplGuide.meta/securityImplGuide/)
- [Lightning Design System](https://www.lightningdesignsystem.com/)

*Links were not opened while drafting this version; verify them when the guideline is first reviewed.*

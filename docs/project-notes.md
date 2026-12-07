# Project notes

Northbay customer service org. Customers are individuals and are stored as Person Accounts. Requests come in by email and through the web form and are worked as Cases by the service team. The company guideline in [guideline.md](guideline.md) applies; this page lists what is specific to this project.

## Naming

| What | Pattern | In this org |
| --- | --- | --- |
| Custom object | Business noun, singular, words joined with underscores | None yet: the org uses standard objects only |
| Custom field | Business name, words joined with underscores | `Case.Resolution_Code__c`, `Case.First_Response_Due__c` |
| Person account field | Created on Contact, used on the person account with `__pc` | `VIP__c` → `Account.VIP__pc` |
| Load key field | Name of the key in the old helpdesk, External ID + Unique | `Account.Customer_Number__c`, `Case.Legacy_Case_Number__c` |
| Validation rule | What it enforces | `Resolution_Code_Required` |
| Flow | `Object_Action_Detail`, label `Object - Action Detail` | `Case_Set_VIP_Priority` |
| Apex trigger / handler / test | `ObjectTrigger`, `ObjectTriggerHandler`, `ClassTest` | `CaseTrigger`, `CaseTriggerHandler`, `CaseTriggerHandlerTest` |
| Permission set | Role | `Service_Agent` |
| Queue | Team name | `General`, `Complaints` |
| Email template | Event, in the Northbay Service folder | `Case Closed` |

## Trigger framework

- One trigger per object. The trigger holds no logic: it calls the object's handler class.
- The handler has one public method per trigger event (`beforeInsert`, `afterUpdate`, ...) and private methods for each piece of logic.
- Add new logic to the existing handler. Simple field updates on the same record go into a before-save Flow instead of Apex.

## Test rules

- One test class per Apex class, named `<Class>Test`.
- Tests create their own data. No `SeeAllData=true`, no hard-coded record IDs.
- Assert on outcomes (field values, records created), not only that the code ran.
- Include a bulk test with more than 200 records for trigger logic.
- Coverage at least 85% for every class. Run all local tests before each deploy.

## Solution overview

- **Intake.** Cases are created by Email-to-Case and Web-to-Case. The active case assignment rule puts every new case into the Support queue. Complaints are moved to the Complaints queue by the team.
- **VIP customers.** Customers are flagged VIP on the person account. A Process Builder sets Priority to High when a case is created for a VIP customer.
- **First response.** `CaseTrigger` sets First Response Due when a case is created: High priority 4 hours, Medium 8 hours, Low 24 hours.
- **Closing.** A case can't be closed without a Resolution Code. The team sends the customer the Case Closed email.
- **Case screen.** The team works cases in Salesforce Classic, on the Case page layout, with Resolution Code and First Response Due added in the Case Information section.
- **Access.** Service users have the Standard User profile and get Case and Account access from the `Service_Agent` permission set. They are members of both queues.
- **History.** Customers and their closed cases were moved over from the old helpdesk; `Customer_Number__c` and `Legacy_Case_Number__c` keep the old keys. See the README for loading them into a new org.

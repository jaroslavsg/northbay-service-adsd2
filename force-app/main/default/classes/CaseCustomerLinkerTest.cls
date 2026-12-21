/**
 * Tests for linking email and web form cases to Person Accounts (NB2-12). The linking is done by the before-save
 * flow Case_BeforeSave_LinkCustomer, so every test inserts real cases and checks the saved result.
 */
@IsTest
private class CaseCustomerLinkerTest {

    private static final Integer BULK_SIZE = 251;

    // --- Matching -------------------------------------------------------------

    @IsTest
    static void shouldLinkEmailCase_WhenOneAccountHasTheEmail() {
        Account anna = insertPersonAccount('Anna', 'Berzina', 'anna.berzina@example.com', false);
        Case c = newCase('Email', 'anna.berzina@example.com');

        Test.startTest();
        insert c;
        Test.stopTest();

        Case saved = reload(c.Id);
        Assert.areEqual(anna.Id, saved.AccountId, 'The case should be linked to the Person Account');
        Assert.areEqual(anna.PersonContactId, saved.ContactId, 'The case should be linked to the person contact');
        Assert.areEqual('Matched', saved.Customer_Match_Status__c, 'Status should be Matched');
    }

    @IsTest
    static void shouldLinkWebCase_WhenOneAccountHasTheEmail() {
        Account anna = insertPersonAccount('Anna', 'Berzina', 'anna.berzina@example.com', false);
        Case c = newCase('Web', 'anna.berzina@example.com');

        Test.startTest();
        insert c;
        Test.stopTest();

        Case saved = reload(c.Id);
        Assert.areEqual(anna.Id, saved.AccountId, 'A web form case should be linked to the Person Account');
        Assert.areEqual('Matched', saved.Customer_Match_Status__c, 'Status should be Matched');
    }

    @IsTest
    static void shouldIgnoreLetterCaseAndSpaces_WhenMatchingEmail() {
        Account anna = insertPersonAccount('Anna', 'Berzina', 'anna.berzina@example.com', false);
        Case c = newCase('Email', '  Anna.BERZINA@Example.COM ');

        Test.startTest();
        insert c;
        Test.stopTest();

        Case saved = reload(c.Id);
        Assert.areEqual(anna.Id, saved.AccountId, 'Letter case and surrounding spaces should not matter');
        Assert.areEqual('Matched', saved.Customer_Match_Status__c, 'Status should be Matched');
    }

    @IsTest
    static void shouldMarkNotFound_WhenNoAccountHasTheEmail() {
        insertPersonAccount('Anna', 'Berzina', 'anna.berzina@example.com', false);
        Case c = newCase('Email', 'someone.else@example.com');

        Test.startTest();
        insert c;
        Test.stopTest();

        Case saved = reload(c.Id);
        Assert.isNull(saved.AccountId, 'No account should be linked');
        Assert.isNull(saved.ContactId, 'No contact should be linked');
        Assert.areEqual('Not found', saved.Customer_Match_Status__c, 'Status should be Not found');
        Assert.areEqual(0, [SELECT COUNT() FROM Account WHERE PersonEmail = 'someone.else@example.com'],
            'No Person Account should be created');
    }

    @IsTest
    static void shouldMarkNotFound_WhenEmailIsBlank() {
        insertPersonAccount('Anna', 'Berzina', 'anna.berzina@example.com', false);
        Case c = newCase('Web', null);

        Test.startTest();
        insert c;
        Test.stopTest();

        Case saved = reload(c.Id);
        Assert.isNull(saved.AccountId, 'A case without an email should not be linked');
        Assert.areEqual('Not found', saved.Customer_Match_Status__c, 'Status should be Not found');
    }

    @IsTest
    static void shouldMarkMultipleMatches_WhenSeveralAccountsHaveTheEmail() {
        insertPersonAccount('Ilze', 'Ozola', 'ozola.family@example.com', false);
        insertPersonAccount('Janis', 'Ozols', 'ozola.family@example.com', false);
        Case c = newCase('Email', 'ozola.family@example.com');

        Test.startTest();
        insert c;
        Test.stopTest();

        Case saved = reload(c.Id);
        Assert.isNull(saved.AccountId, 'No account should be linked when two customers share the email');
        Assert.areEqual('Multiple matches', saved.Customer_Match_Status__c, 'Status should be Multiple matches');
    }

    @IsTest
    static void shouldKeepAccount_WhenCaseAlreadyHasOne() {
        Account chosen = insertPersonAccount('Anna', 'Berzina', 'anna.berzina@example.com', false);
        insertPersonAccount('Peteris', 'Kalns', 'peteris.kalns@example.com', false);
        Case c = newCase('Email', 'peteris.kalns@example.com');
        c.AccountId = chosen.Id;

        Test.startTest();
        insert c;
        Test.stopTest();

        Case saved = reload(c.Id);
        Assert.areEqual(chosen.Id, saved.AccountId, 'An account that is already set should not be changed');
        Assert.areEqual('Matched', saved.Customer_Match_Status__c, 'A case with an account counts as Matched');
    }

    @IsTest
    static void shouldDoNothing_WhenOriginIsPhone() {
        insertPersonAccount('Anna', 'Berzina', 'anna.berzina@example.com', false);
        Case c = newCase('Phone', 'anna.berzina@example.com');

        Test.startTest();
        insert c;
        Test.stopTest();

        Case saved = reload(c.Id);
        Assert.isNull(saved.AccountId, 'Phone cases should not be linked automatically');
        Assert.isNull(saved.Customer_Match_Status__c, 'Phone cases should have no match status');
    }

    // --- Bulk -----------------------------------------------------------------

    @IsTest
    static void shouldProcessMoreThan200Cases_WithOneQuery() {
        Account single = insertPersonAccount('Anna', 'Berzina', 'anna.berzina@example.com', false);
        insertPersonAccount('Ilze', 'Ozola', 'ozola.family@example.com', false);
        insertPersonAccount('Janis', 'Ozols', 'ozola.family@example.com', false);
        List<String> emails = new List<String>{
            'anna.berzina@example.com', 'nobody@example.com', 'ozola.family@example.com'
        };
        List<String> expectedStatus = new List<String>{ 'Matched', 'Not found', 'Multiple matches' };

        List<Case> cases = new List<Case>();
        for (Integer i = 0; i < BULK_SIZE; i++) {
            Case c = newCase(Math.mod(i, 2) == 0 ? 'Email' : 'Web', emails[Math.mod(i, 3)]);
            c.Subject = 'Bulk case ' + i;
            cases.add(c);
        }

        Test.startTest();
        insert cases;
        Integer queries = Limits.getQueries();
        Test.stopTest();

        Assert.isTrue(queries < 10, 'The cases should be processed with few queries, but used ' + queries);
        Map<Id, Case> saved = new Map<Id, Case>([
            SELECT Subject, AccountId, Customer_Match_Status__c FROM Case WHERE Id IN :cases
        ]);
        Assert.areEqual(BULK_SIZE, saved.size(), 'All cases should be saved');
        for (Integer i = 0; i < BULK_SIZE; i++) {
            Case result = saved.get(cases[i].Id);
            Assert.areEqual(expectedStatus[Math.mod(i, 3)], result.Customer_Match_Status__c,
                'Wrong status for case ' + i);
            if (Math.mod(i, 3) == 0) {
                Assert.areEqual(single.Id, result.AccountId, 'Case ' + i + ' should be linked');
            } else {
                Assert.isNull(result.AccountId, 'Case ' + i + ' should not be linked');
            }
        }
    }

    // --- Existing phase 1 behaviour -------------------------------------------

    @IsTest
    static void shouldKeepVipBehaviour_WhenCaseIsLinked() {
        Account vip = insertPersonAccount('Vita', 'Liepa', 'vita.liepa@example.com', true);
        Case c = newCase('Email', 'vita.liepa@example.com');
        c.Priority = 'Medium';
        Database.DMLOptions options = new Database.DMLOptions();
        options.assignmentRuleHeader.useDefaultRule = true;
        Id generalQueueId = [SELECT Id FROM Group WHERE Type = 'Queue' AND DeveloperName = 'General'].Id;

        Test.startTest();
        Database.insert(c, options);
        Test.stopTest();

        Case saved = [SELECT AccountId, Priority, OwnerId, First_Response_Due__c FROM Case WHERE Id = :c.Id];
        Assert.areEqual(vip.Id, saved.AccountId, 'The case should be linked to the VIP customer');
        Assert.areEqual('High', saved.Priority, 'The VIP flow should still raise the priority to High');
        Assert.areEqual(generalQueueId, saved.OwnerId, 'The case should still go to the General queue');
        Assert.isNotNull(saved.First_Response_Due__c, 'First Response Due should still be set');
    }

    // --- Permissions ----------------------------------------------------------

    @IsTest
    static void shouldLetAgentWithDeskPermissionSetReadStatus() {
        Account anna = insertPersonAccount('Anna', 'Berzina', 'anna.berzina@example.com', false);
        User agent = createUser('agent', new List<String>{ 'Service_Agent', 'Service_Desk_Agent' });
        // SuppliedEmail is filled by the email and web channels, not by agents,
        // so the case is created in system context and the agent only reads it.
        Case c = newCase('Email', 'anna.berzina@example.com');
        insert c;

        Test.startTest();
        Boolean readable;
        Boolean editable;
        Case seenByAgent;
        System.runAs(agent) {
            seenByAgent = [SELECT AccountId, Customer_Match_Status__c FROM Case WHERE Id = :c.Id WITH USER_MODE];
            readable = Schema.SObjectType.Case.fields.Customer_Match_Status__c.isAccessible();
            editable = Schema.SObjectType.Case.fields.Customer_Match_Status__c.isUpdateable();
        }
        Test.stopTest();

        Assert.isTrue(readable, 'The agent should be able to read the match status');
        Assert.isFalse(editable, 'The agent should not be able to edit the match status');
        Assert.areEqual(anna.Id, seenByAgent.AccountId, 'The agent should see the linked customer');
        Assert.isNotNull(seenByAgent.Customer_Match_Status__c, 'The agent should see the match status');
    }

    @IsTest
    static void shouldNotShowStatusToAgentWithoutDeskPermissionSet() {
        User agent = createUser('plain', new List<String>{ 'Service_Agent' });

        Test.startTest();
        Boolean readable;
        System.runAs(agent) {
            readable = Schema.SObjectType.Case.fields.Customer_Match_Status__c.isAccessible();
        }
        Test.stopTest();

        Assert.isFalse(readable, 'Service_Agent alone should not give access to the match status');
    }

    // --- Helpers --------------------------------------------------------------

    private static Case newCase(String origin, String email) {
        return new Case(Subject = 'Test case', Status = 'New', Origin = origin, SuppliedEmail = email);
    }

    private static Case reload(Id caseId) {
        return [SELECT AccountId, ContactId, Customer_Match_Status__c FROM Case WHERE Id = :caseId];
    }

    /**
     * Creates a Person Account and returns it with its PersonContactId filled in.
     * @param firstName First name of the person
     * @param lastName Last name of the person
     * @param email Value for PersonEmail
     * @param isVip Value for the VIP flag on the person contact
     * @return The saved Person Account
     */
    private static Account insertPersonAccount(String firstName, String lastName, String email, Boolean isVip) {
        Id personRecordType = [SELECT Id FROM RecordType WHERE SObjectType = 'Account' AND IsPersonType = true LIMIT 1].Id;
        Account account = new Account(
            RecordTypeId = personRecordType,
            FirstName = firstName,
            LastName = lastName,
            PersonEmail = email,
            VIP__pc = isVip
        );
        insert account;
        return [SELECT Id, PersonEmail, PersonContactId FROM Account WHERE Id = :account.Id];
    }

    /**
     * Creates a Standard User with only the given permission sets.
     * @param alias Short name used in the alias, last name and username
     * @param permissionSetNames API names of the permission sets to assign
     * @return The inserted user
     */
    private static User createUser(String alias, List<String> permissionSetNames) {
        String unique = String.valueOf(System.currentTimeMillis()) + alias;
        User user = new User(
            Username = unique + '@northbay.example.com.test',
            Alias = alias.left(8),
            LastName = 'Intake ' + alias,
            Email = 'noreply@northbay.example.com',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User'].Id,
            TimeZoneSidKey = 'Europe/Riga',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        // Setup objects (users, permission set assignments) are created in their own context to avoid mixed DML.
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert user;
            List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
            for (PermissionSet ps : [SELECT Id FROM PermissionSet WHERE Name IN :permissionSetNames]) {
                assignments.add(new PermissionSetAssignment(AssigneeId = user.Id, PermissionSetId = ps.Id));
            }
            insert assignments;
        }
        return user;
    }
}

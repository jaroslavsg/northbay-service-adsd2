@IsTest
private class CaseTriggerHandlerTest {

    private static final Integer BULK_SIZE = 251;

    @IsTest
    static void shouldStampDueDate_WhenPriorityHigh() {
        assertDueDateStamped('High', 4);
    }

    @IsTest
    static void shouldStampDueDate_WhenPriorityMedium() {
        assertDueDateStamped('Medium', 8);
    }

    @IsTest
    static void shouldStampDueDate_WhenPriorityLow() {
        assertDueDateStamped('Low', 24);
    }

    @IsTest
    static void shouldLeaveDueDateBlank_WhenPriorityBlank() {
        Case c = new Case(Subject = 'No priority', Status = 'New', Origin = 'Email', Priority = null);

        Test.startTest();
        insert c;
        Test.stopTest();

        c = [SELECT First_Response_Due__c FROM Case WHERE Id = :c.Id];
        Assert.isNull(c.First_Response_Due__c, 'First Response Due should stay blank without a priority');
    }

    @IsTest
    static void shouldStampDueDate_WhenCasesInsertedInBulk() {
        Map<String, Integer> hoursByPriority = new Map<String, Integer>{ 'High' => 4, 'Medium' => 8, 'Low' => 24 };
        List<String> priorities = new List<String>(hoursByPriority.keySet());
        List<Case> cases = new List<Case>();
        for (Integer i = 0; i < BULK_SIZE; i++) {
            cases.add(new Case(Subject = 'Bulk case ' + i, Status = 'New', Origin = 'Web',
                Priority = priorities[Math.mod(i, priorities.size())]));
        }

        Datetime before = System.now();
        Test.startTest();
        insert cases;
        Test.stopTest();
        Datetime after = System.now();

        List<Case> saved = [SELECT Priority, First_Response_Due__c FROM Case WHERE Id IN :cases];
        Assert.areEqual(BULK_SIZE, saved.size(), 'All cases should be inserted');
        for (Case c : saved) {
            Integer hours = hoursByPriority.get(c.Priority);
            assertWithin(c.First_Response_Due__c, before.addHours(hours), after.addHours(hours), c.Priority);
        }
    }

    private static void assertDueDateStamped(String priority, Integer hours) {
        Case c = new Case(Subject = priority + ' priority', Status = 'New', Origin = 'Email', Priority = priority);

        Datetime before = System.now();
        Test.startTest();
        insert c;
        Test.stopTest();
        Datetime after = System.now();

        c = [SELECT First_Response_Due__c FROM Case WHERE Id = :c.Id];
        assertWithin(c.First_Response_Due__c, before.addHours(hours), after.addHours(hours), priority);
    }

    private static void assertWithin(Datetime actual, Datetime earliest, Datetime latest, String priority) {
        Assert.isNotNull(actual, 'First Response Due should be set for priority ' + priority);
        Long actualMs = actual.getTime();
        Assert.isTrue(actualMs >= earliest.addSeconds(-1).getTime() && actualMs <= latest.addSeconds(1).getTime(),
            'First Response Due for priority ' + priority + ' should be ' + earliest + ' to ' + latest + ', was ' + actual);
    }
}

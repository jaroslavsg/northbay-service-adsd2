/**
 * Trigger logic for Case.
 */
public with sharing class CaseTriggerHandler {

    private static final Map<String, Integer> RESPONSE_HOURS_BY_PRIORITY = new Map<String, Integer>{
        'High' => 4,
        'Medium' => 8,
        'Low' => 24
    };

    public void beforeInsert(List<Case> newCases) {
        setFirstResponseDue(newCases);
    }

    private void setFirstResponseDue(List<Case> cases) {
        Datetime now = System.now();
        for (Case c : cases) {
            Integer hours = RESPONSE_HOURS_BY_PRIORITY.get(c.Priority);
            if (hours != null) {
                c.First_Response_Due__c = now.addHours(hours);
            }
        }
    }
}

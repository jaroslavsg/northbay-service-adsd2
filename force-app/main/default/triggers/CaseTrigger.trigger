trigger CaseTrigger on Case (before insert) {
    new CaseTriggerHandler().beforeInsert(Trigger.new);
}

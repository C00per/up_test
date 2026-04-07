public with sharing class ProcessAccountProductsSchedulable implements Schedulable {
    public void execute(SchedulableContext sc) {
        Database.executeBatch(new ProcessAccountProductsBatchable(), 200);
    }
}
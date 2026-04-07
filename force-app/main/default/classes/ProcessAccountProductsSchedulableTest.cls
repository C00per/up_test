@isTest
private class ProcessAccountProductsSchedulableTest {

    private static String nextExternalAccountId() {
        return 'E' + String.valueOf(Math.abs(Crypto.getRandomInteger()));
    }

    @isTest
    static void execute_runsBatchAndProcessesUploadedExtracts() {
        String extId = nextExternalAccountId();
        Account acc = new Account(Name = 'Test Account', External_Account_Id__c = extId);
        insert acc;

        Account_Product_Extract__c extract = new Account_Product_Extract__c(
            External_Account_Id__c = extId,
            Product_Name__c = 'iPhone',
            Status__c = 'Uploaded'
        );
        insert extract;

        Test.startTest();
        new ProcessAccountProductsSchedulable().execute(null);
        Test.stopTest();

        extract = [SELECT Status__c FROM Account_Product_Extract__c WHERE Id = :extract.Id];
        System.assertEquals('Processed', extract.Status__c);

        acc = [SELECT Products__c FROM Account WHERE Id = :acc.Id];
        System.assertNotEquals(null, acc.Products__c);
        System.assert(acc.Products__c.contains('iPhone'));

        Id batchableClassId = [
            SELECT Id FROM ApexClass WHERE Name = 'ProcessAccountProductsBatchable' AND NamespacePrefix = null LIMIT 1
        ].Id;
        AsyncApexJob job = [
            SELECT Status, NumberOfErrors
            FROM AsyncApexJob
            WHERE ApexClassId = :batchableClassId
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        System.assertEquals('Completed', job.Status);
        System.assertEquals(0, job.NumberOfErrors);
    }

    @isTest
    static void execute_completesWhenNoUploadedExtracts() {
        Test.startTest();
        new ProcessAccountProductsSchedulable().execute(null);
        Test.stopTest();

        Id batchableClassId = [
            SELECT Id FROM ApexClass WHERE Name = 'ProcessAccountProductsBatchable' AND NamespacePrefix = null LIMIT 1
        ].Id;
        AsyncApexJob job = [
            SELECT Status, NumberOfErrors
            FROM AsyncApexJob
            WHERE ApexClassId = :batchableClassId
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        System.assertEquals('Completed', job.Status);
        System.assertEquals(0, job.NumberOfErrors);
    }
}

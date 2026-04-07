@isTest
private class ProcessAccountProductsBatchableTest {

    private static String nextExternalAccountId() {
        // External_Account_Id__c max length is 20 on Account and extract
        return 'E' + String.valueOf(Math.abs(Crypto.getRandomInteger()));
    }

    private static Set<String> productsAsSet(String productsField) {
        Set<String> result = new Set<String>();
        if (String.isNotBlank(productsField)) {
            result.addAll(productsField.split(';'));
        }
        return result;
    }

    @isTest
    static void start_returnsUploadedExtracts() {
        String extId = nextExternalAccountId();
        insert new Account(Name = 'Test Account', External_Account_Id__c = extId);
        Account_Product_Extract__c uploaded = new Account_Product_Extract__c(
            External_Account_Id__c = extId,
            Product_Name__c = 'iPhone',
            Status__c = 'Uploaded'
        );
        Account_Product_Extract__c skipped = new Account_Product_Extract__c(
            External_Account_Id__c = extId,
            Product_Name__c = 'iPad',
            Status__c = 'Processed'
        );
        insert new List<Account_Product_Extract__c>{ uploaded, skipped };

        ProcessAccountProductsBatchable batch = new ProcessAccountProductsBatchable();
        Database.QueryLocator locator = batch.start(null);

        List<Account_Product_Extract__c> rows = Database.query(locator.getQuery());
        System.assertEquals(1, rows.size(), 'Only Uploaded extracts are returned');
        System.assertEquals(uploaded.Id, rows[0].Id);
    }

    @isTest
    static void execute_validProduct_marksProcessedAndUpdatesAccount() {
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
        Database.executeBatch(new ProcessAccountProductsBatchable(), 50);
        Test.stopTest();

        extract = [
            SELECT Status__c
            FROM Account_Product_Extract__c
            WHERE Id = :extract.Id
        ];
        System.assertEquals('Processed', extract.Status__c);

        acc = [SELECT Products__c FROM Account WHERE Id = :acc.Id];
        System.assert(productsAsSet(acc.Products__c).contains('iPhone'));
    }

    @isTest
    static void execute_invalidProduct_marksFailed() {
        String extId = nextExternalAccountId();
        insert new Account(Name = 'Test Account', External_Account_Id__c = extId);

        Account_Product_Extract__c extract = new Account_Product_Extract__c(
            External_Account_Id__c = extId,
            Product_Name__c = 'Not A Real Product Value',
            Status__c = 'Uploaded'
        );
        insert extract;

        Test.startTest();
        Database.executeBatch(new ProcessAccountProductsBatchable(), 50);
        Test.stopTest();

        extract = [SELECT Status__c FROM Account_Product_Extract__c WHERE Id = :extract.Id];
        System.assertEquals('Failed', extract.Status__c);
    }

    @isTest
    static void execute_preservesExistingAccountProducts() {
        String extId = nextExternalAccountId();
        Account acc = new Account(
            Name = 'Test Account',
            External_Account_Id__c = extId,
            Products__c = 'iPad'
        );
        insert acc;

        Account_Product_Extract__c extract = new Account_Product_Extract__c(
            External_Account_Id__c = extId,
            Product_Name__c = 'iPhone',
            Status__c = 'Uploaded'
        );
        insert extract;

        Test.startTest();
        Database.executeBatch(new ProcessAccountProductsBatchable(), 50);
        Test.stopTest();

        acc = [SELECT Products__c FROM Account WHERE Id = :acc.Id];
        Set<String> products = productsAsSet(acc.Products__c);
        System.assert(products.contains('iPad'));
        System.assert(products.contains('iPhone'));
    }

    @isTest
    static void execute_multipleExtractsSameAccount() {
        String extId = nextExternalAccountId();
        insert new Account(Name = 'Test Account', External_Account_Id__c = extId);

        Account_Product_Extract__c first = new Account_Product_Extract__c(
            External_Account_Id__c = extId,
            Product_Name__c = 'iPhone',
            Status__c = 'Uploaded'
        );
        Account_Product_Extract__c second = new Account_Product_Extract__c(
            External_Account_Id__c = extId,
            Product_Name__c = 'Android Phone',
            Status__c = 'Uploaded'
        );
        insert new List<Account_Product_Extract__c>{ first, second };

        Test.startTest();
        Database.executeBatch(new ProcessAccountProductsBatchable(), 50);
        Test.stopTest();

        first = [SELECT Status__c FROM Account_Product_Extract__c WHERE Id = :first.Id];
        second = [SELECT Status__c FROM Account_Product_Extract__c WHERE Id = :second.Id];
        System.assertEquals('Processed', first.Status__c);
        System.assertEquals('Processed', second.Status__c);

        Account acc = [SELECT Products__c FROM Account WHERE External_Account_Id__c = :extId];
        Set<String> products = productsAsSet(acc.Products__c);
        System.assert(products.contains('iPhone'));
        System.assert(products.contains('Android Phone'));
    }

    @isTest
    static void finish_runsWithoutError() {
        String extId = nextExternalAccountId();
        insert new Account(Name = 'Test Account', External_Account_Id__c = extId);
        insert new Account_Product_Extract__c(
            External_Account_Id__c = extId,
            Product_Name__c = 'iPad',
            Status__c = 'Uploaded'
        );

        Test.startTest();
        Id jobId = Database.executeBatch(new ProcessAccountProductsBatchable(), 200);
        Test.stopTest();

        AsyncApexJob job = [
            SELECT Status, NumberOfErrors
            FROM AsyncApexJob
            WHERE Id = :jobId
        ];
        System.assertEquals('Completed', job.Status);
        System.assertEquals(0, job.NumberOfErrors);
    }
}

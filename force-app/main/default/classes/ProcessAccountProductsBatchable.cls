public with sharing class ProcessAccountProductsBatchable implements Database.Batchable<SObject> {

    private static List<String> products = new List<String>();
    static {
        List<Schema.PicklistEntry> picklistEntries = Account.Products__c.getDescribe().getPicklistValues();
        for (Schema.PicklistEntry product : picklistEntries) {
            products.add(product.getValue());
        }
    }

    public Database.QueryLocator start(Database.BatchableContext bc) {
        // get all extracts to process ordered by external account id to avoid accounts being updated and locked several times
        return Database.getQueryLocator([
            SELECT Id, Name, External_Account_Id__c, Product_Name__c, Status__c
            FROM Account_Product_Extract__c
            WHERE Status__c = 'Uploaded'
            ORDER BY External_Account_Id__c ASC
        ]);
    }

    public void execute(Database.BatchableContext bc, List<Account_Product_Extract__c> extractScope) {
        // get all accounts to update by unique external account id
        Set<String> externalAccountIds = new Set<String>();
        // get all extracts by external account id
        Map<String, List<Account_Product_Extract__c>> extractsByExtId = new Map<String, List<Account_Product_Extract__c>>();
        for (Account_Product_Extract__c extract : extractScope) {
            externalAccountIds.add(extract.External_Account_Id__c);
            if (!extractsByExtId.containsKey(extract.External_Account_Id__c)) {
                extractsByExtId.put(extract.External_Account_Id__c, new List<Account_Product_Extract__c>());
            }
            extractsByExtId.get(extract.External_Account_Id__c).add(extract);
        }

        // get all accounts to update by unique external account id
        List<Account> accounts = [SELECT Id, External_Account_Id__c, Products__c FROM Account WHERE External_Account_Id__c IN :externalAccountIds FOR UPDATE];
        
        // update accounts products and extracts status
        for (Account account : accounts) {
            List<Account_Product_Extract__c> extracts = extractsByExtId.get(account.External_Account_Id__c);
            Set<String> productSet = new Set<String>();
            if (String.isNotBlank(account.Products__c)) {
                // split existing products string by semicolons and add to set to avoid duplicates and keep existing products
                productSet.addAll(account.Products__c.split(';'));
            }
            // loop through extracts, collect products and update status
            for (Account_Product_Extract__c extract : extracts) {
                if (products.contains(extract.Product_Name__c)) {
                    productSet.add(extract.Product_Name__c);
                    extract.Status__c = 'Processed';
                } else {
                    extract.Status__c = 'Failed';
                }
            }
            // transform products set to string as SF stores multi-select picklist values as strings separated by semicolons
            account.Products__c = String.join(new List<String>(productSet), ';');
        }

        update accounts;
        update extractScope;
    }

    public void finish(Database.BatchableContext bc) {
        System.debug('ProcessAccountProductsBatchable finish');
    }
}
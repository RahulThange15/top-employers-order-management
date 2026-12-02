/**
 * Test data builders shared by the order management test classes.
 */
@IsTest
public class OrderTestDataFactory {
    /** Makes sure the standard pricebook is active (it may be inactive in some orgs). */
    public static Id activateStandardPricebook() {
        Id standardId = Test.getStandardPricebookId();
        update new Pricebook2(Id = standardId, IsActive = true);
        return standardId;
    }

    /**
     * Inserts products named "<prefix> 001", "<prefix> 002", ... each with an active entry
     * (UnitPrice 10 * index) in the standard pricebook.
     */
    public static List<Product2> createProducts(Integer count, String prefix, String family) {
        Id standardId = activateStandardPricebook();
        List<Product2> products = new List<Product2>();
        for (Integer i = 1; i <= count; i++) {
            products.add(
                new Product2(
                    Name = prefix + ' ' + String.valueOf(1000 + i).substring(1),
                    Family = family,
                    IsActive = true
                )
            );
        }
        insert products;

        List<PricebookEntry> entries = new List<PricebookEntry>();
        for (Integer i = 0; i < products.size(); i++) {
            entries.add(
                new PricebookEntry(
                    Pricebook2Id = standardId,
                    Product2Id = products[i].Id,
                    UnitPrice = 10 * (i + 1),
                    IsActive = true
                )
            );
        }
        insert entries;
        return products;
    }

    public static Order createOrder(Boolean withStandardPricebook) {
        Account acc = new Account(Name = 'Test Account');
        insert acc;
        Order orderRecord = new Order(
            AccountId = acc.Id,
            EffectiveDate = Date.today(),
            Status = 'Draft',
            Pricebook2Id = withStandardPricebook ? activateStandardPricebook() : null
        );
        insert orderRecord;
        return orderRecord;
    }

    private static Integer userCounter = 0;

    /**
     * Creates a user (same profile as the running user) that only gets the real
     * Order Management permission sets, so the tests prove the permission sets are sufficient.
     * @param canSend also assigns Order_Management_Sender (custom permission Send_Order_To_API)
     */
    public static User createUser(Boolean canSend) {
        User result;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            userCounter++;
            String unique = String.valueOf(Math.abs(Crypto.getRandomInteger())) + userCounter;
            result = new User(
                LastName = 'Tester',
                Alias = 'ordt' + userCounter,
                Email = 'ordertest' + unique + '@example.com',
                Username = 'ordertest' + unique + '@order-management.test',
                ProfileId = UserInfo.getProfileId(),
                TimeZoneSidKey = 'America/Los_Angeles',
                LocaleSidKey = 'en_US',
                EmailEncodingKey = 'UTF-8',
                LanguageLocaleKey = 'en_US'
            );
            insert result;

            Set<String> names = new Set<String>{ 'Order_Management_User' };
            if (canSend) {
                names.add('Order_Management_Sender');
            }
            List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
            for (PermissionSet ps : [SELECT Id FROM PermissionSet WHERE Name IN :names]) {
                assignments.add(
                    new PermissionSetAssignment(AssigneeId = result.Id, PermissionSetId = ps.Id)
                );
            }
            insert assignments;
        }
        return result;
    }
}

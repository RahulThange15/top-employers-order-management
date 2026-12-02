/**
 * Demo data for the Order Management page. CHANGES DATA IN THE ORG - run only after review:
 *   sf apex run --file scripts/apex/seed-data.apex -o agentforce-dev
 *
 * Creates (all with fake data):
 *  - 120 products "Demo Product 001..120" (more than one page, so infinite scroll can be tried)
 *    in the families Hardware / Software / Services, every 10th without a family
 *  - an active entry in the standard pricebook for each product, except every 25th (inactive entry,
 *    must NOT be listed)
 *  - 1 account and 1 Draft order without products (its Id is printed at the end)
 * Also ACTIVATES the standard pricebook (it is inactive in a fresh org; orders need it active).
 * Aborts when demo products already exist so it never creates duplicates.
 */
if ([SELECT COUNT() FROM Product2 WHERE Name LIKE 'Demo Product %'] > 0) {
    System.debug(LoggingLevel.ERROR, 'Demo data already exists - nothing was created.');
    return;
}

Pricebook2 standardPricebook = [SELECT Id, IsActive FROM Pricebook2 WHERE IsStandard = TRUE LIMIT 1];
if (!standardPricebook.IsActive) {
    standardPricebook.IsActive = true;
    update standardPricebook;
}

List<String> families = new List<String>{ 'Hardware', 'Software', 'Services' };
List<Product2> products = new List<Product2>();
for (Integer i = 1; i <= 120; i++) {
    products.add(
        new Product2(
            Name = 'Demo Product ' + String.valueOf(1000 + i).substring(1),
            ProductCode = 'DEMO-' + String.valueOf(1000 + i).substring(1),
            Family = Math.mod(i, 10) == 0 ? null : families[Math.mod(i, 3)],
            IsActive = true
        )
    );
}
insert products;

List<PricebookEntry> entries = new List<PricebookEntry>();
for (Integer i = 0; i < products.size(); i++) {
    entries.add(
        new PricebookEntry(
            Pricebook2Id = standardPricebook.Id,
            Product2Id = products[i].Id,
            UnitPrice = 9.99 + (i * 5),
            IsActive = Math.mod(i + 1, 25) != 0
        )
    );
}
insert entries;

Account account = new Account(Name = 'Demo Account');
insert account;
Order orderRecord = new Order(
    AccountId = account.Id,
    EffectiveDate = Date.today(),
    Status = 'Draft',
    Type = 'New',
    Pricebook2Id = standardPricebook.Id
);
insert orderRecord;

System.debug('Demo order Id: ' + orderRecord.Id);
System.debug('Open: /lightning/n/Order_Management?c__orderId=' + orderRecord.Id);

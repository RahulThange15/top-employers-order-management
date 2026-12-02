/**
 * Extra demo data to try infinite scroll with ~1000 products. CHANGES DATA IN THE ORG - dev org only:
 *   sf apex run --file scripts/apex/seed-bulk-data.apex -o agentforce-dev
 *
 * Run seed-data.apex first (activates the standard pricebook). Creates 880 products
 * "Demo Bulk 0001..0880" (about 1000 together with the 120 demo products) in the families
 * Hardware / Software / Services / Support, every 10th without a family, with an active standard
 * pricebook entry, except every 25th (inactive entry, must NOT be listed).
 * Aborts when bulk products already exist so it never creates duplicates.
 */
final Integer BULK_COUNT = 880;

if ([SELECT COUNT() FROM Product2 WHERE Name LIKE 'Demo Bulk %'] > 0) {
    System.debug(LoggingLevel.ERROR, 'Bulk demo data already exists - nothing was created.');
    return;
}

Pricebook2 standardPricebook = [SELECT Id FROM Pricebook2 WHERE IsStandard = TRUE AND IsActive = TRUE LIMIT 1];

List<String> families = new List<String>{ 'Hardware', 'Software', 'Services', 'Support' };
List<Product2> products = new List<Product2>();
for (Integer i = 1; i <= BULK_COUNT; i++) {
    String suffix = String.valueOf(10000 + i).substring(1);
    products.add(
        new Product2(
            Name = 'Demo Bulk ' + suffix,
            ProductCode = 'BULK-' + suffix,
            Family = Math.mod(i, 10) == 0 ? null : families[Math.mod(i, 4)],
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
            UnitPrice = 4.99 + Math.mod(i * 7, 500),
            IsActive = Math.mod(i + 1, 25) != 0
        )
    );
}
insert entries;

System.debug('Created ' + products.size() + ' bulk products and ' + entries.size() + ' pricebook entries.');

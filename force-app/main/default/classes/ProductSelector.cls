/**
 * Read access to the products that can be added to an order.
 * Only products with an active PricebookEntry in the standard pricebook are returned.
 */
public with sharing class ProductSelector {
    public static final Integer DEFAULT_PAGE_SIZE = 50;
    public static final Integer MAX_PAGE_SIZE = 200;

    /** One row of the available products list. */
    public class ProductRow {
        @AuraEnabled
        public Id product2Id;
        @AuraEnabled
        public String name;
        @AuraEnabled
        public Decimal listPrice;
    }

    /** One chunk of the (keyset paginated) product list. */
    public class ProductPage {
        @AuraEnabled
        public List<ProductRow> products = new List<ProductRow>();
        @AuraEnabled
        public Boolean hasMore = false;
    }

    /** Id of the standard pricebook (filtered on IsStandard, never on the name). */
    public static Id getStandardPricebookId() {
        List<Pricebook2> pricebooks = [
            SELECT Id
            FROM Pricebook2
            WHERE IsStandard = TRUE
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        return pricebooks.isEmpty() ? null : pricebooks[0].Id;
    }

    /**
     * Returns the next chunk of products ordered by name.
     * Keyset pagination (name + product id) is used because SOQL OFFSET is capped at 2000 rows.
     * @param lastName Name of the last product of the previous chunk (null for the first chunk)
     * @param lastId Product2 Id of the last product of the previous chunk
     * @param pageSize Number of products to return (1..MAX_PAGE_SIZE)
     */
    public static ProductPage getAvailableProducts(
        String lastName,
        Id lastId,
        Integer pageSize
    ) {
        Integer size = (pageSize == null || pageSize < 1)
            ? DEFAULT_PAGE_SIZE
            : Math.min(pageSize, MAX_PAGE_SIZE);
        ProductPage result = new ProductPage();
        Id standardPricebookId = getStandardPricebookId();
        if (standardPricebookId == null) {
            return result;
        }

        List<PricebookEntry> entries;
        // Fetch one extra row to know whether another chunk exists.
        Integer fetchSize = size + 1;
        if (String.isBlank(lastName) || lastId == null) {
            entries = [
                SELECT Product2Id, Product2.Name, UnitPrice
                FROM PricebookEntry
                WHERE
                    Pricebook2Id = :standardPricebookId
                    AND IsActive = TRUE
                    AND Product2.IsActive = TRUE
                WITH SECURITY_ENFORCED
                ORDER BY Product2.Name ASC, Product2Id ASC
                LIMIT :fetchSize
            ];
        } else {
            entries = [
                SELECT Product2Id, Product2.Name, UnitPrice
                FROM PricebookEntry
                WHERE
                    Pricebook2Id = :standardPricebookId
                    AND IsActive = TRUE
                    AND Product2.IsActive = TRUE
                    AND (Product2.Name > :lastName
                    OR (Product2.Name = :lastName
                    AND Product2Id > :lastId))
                WITH SECURITY_ENFORCED
                ORDER BY Product2.Name ASC, Product2Id ASC
                LIMIT :fetchSize
            ];
        }

        result.hasMore = entries.size() > size;
        Set<Id> seenProductIds = new Set<Id>();
        for (Integer i = 0; i < Math.min(entries.size(), size); i++) {
            PricebookEntry entry = entries[i];
            // Each product must appear once (e.g. multi-currency orgs hold one entry per currency).
            if (!seenProductIds.add(entry.Product2Id)) {
                continue;
            }
            ProductRow row = new ProductRow();
            row.product2Id = entry.Product2Id;
            row.name = entry.Product2.Name;
            row.listPrice = entry.UnitPrice;
            result.products.add(row);
        }
        return result;
    }

    /** Active standard pricebook entry of a product, or null. */
    public static PricebookEntry getActiveStandardEntry(Id product2Id) {
        List<PricebookEntry> entries = [
            SELECT Id, UnitPrice
            FROM PricebookEntry
            WHERE
                Product2Id = :product2Id
                AND Pricebook2.IsStandard = TRUE
                AND IsActive = TRUE
                AND Product2.IsActive = TRUE
            WITH SECURITY_ENFORCED
            LIMIT 1
        ];
        return entries.isEmpty() ? null : entries[0];
    }
}

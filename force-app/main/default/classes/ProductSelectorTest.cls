@IsTest
private class ProductSelectorTest {
    @IsTest
    static void standardPricebookIdIsReturned() {
        // Touching the standard pricebook makes it visible to SOQL in test context.
        Id expected = OrderTestDataFactory.activateStandardPricebook();
        System.assertEquals(expected, ProductSelector.getStandardPricebookId());
    }

    @IsTest
    static void firstPageIsOrderedAndFlagsMore() {
        OrderTestDataFactory.createProducts(5, 'Widget', null);

        ProductSelector.ProductPage page = ProductSelector.getAvailableProducts(null, null, 3);

        System.assertEquals(3, page.products.size());
        System.assertEquals(true, page.hasMore);
        System.assertEquals('Widget 001', page.products[0].name);
        System.assertEquals('Widget 003', page.products[2].name);
        System.assertEquals(10, page.products[0].listPrice);
    }

    @IsTest
    static void keysetPaginationWalksAllProductsOnceWithoutDuplicates() {
        OrderTestDataFactory.createProducts(5, 'Widget', null);
        Set<Id> seen = new Set<Id>();
        String lastName = null;
        Id lastId = null;
        Integer pages = 0;
        Boolean hasMore = true;

        while (hasMore) {
            ProductSelector.ProductPage page = ProductSelector.getAvailableProducts(
                lastName,
                lastId,
                2
            );
            for (ProductSelector.ProductRow row : page.products) {
                System.assert(seen.add(row.product2Id), 'Product returned twice: ' + row.name);
            }
            ProductSelector.ProductRow last = page.products[page.products.size() - 1];
            lastName = last.name;
            lastId = last.product2Id;
            hasMore = page.hasMore;
            pages++;
        }

        System.assertEquals(5, seen.size());
        System.assertEquals(3, pages);
    }

    @IsTest
    static void onlyActiveStandardPricebookEntriesAreReturned() {
        List<Product2> products = OrderTestDataFactory.createProducts(3, 'Widget', null);

        // inactive entry
        PricebookEntry inactiveEntry = [
            SELECT Id
            FROM PricebookEntry
            WHERE Product2Id = :products[0].Id
        ];
        inactiveEntry.IsActive = false;
        update inactiveEntry;
        // inactive product
        products[1].IsActive = false;
        update products[1];
        // product that only exists in a custom pricebook
        Pricebook2 custom = new Pricebook2(Name = 'Custom', IsActive = true);
        insert custom;
        Product2 customOnly = new Product2(Name = 'Custom only', IsActive = true);
        insert customOnly;
        insert new PricebookEntry(
            Pricebook2Id = Test.getStandardPricebookId(),
            Product2Id = customOnly.Id,
            UnitPrice = 1,
            IsActive = true
        );
        insert new PricebookEntry(
            Pricebook2Id = custom.Id,
            Product2Id = products[0].Id,
            UnitPrice = 5,
            IsActive = true
        );

        ProductSelector.ProductPage page = ProductSelector.getAvailableProducts(null, null, 50);

        Set<String> names = new Set<String>();
        for (ProductSelector.ProductRow row : page.products) {
            names.add(row.name);
        }
        System.assertEquals(2, page.products.size(), 'Only the active product with an active entry and the standard-only product remain');
        System.assert(names.contains('Widget 003'));
        System.assert(names.contains('Custom only'));
        System.assertEquals(false, page.hasMore);
    }

    @IsTest
    static void pageSizeIsCappedAndDefaulted() {
        OrderTestDataFactory.createProducts(250, 'Bulk', null);

        System.assertEquals(
            ProductSelector.MAX_PAGE_SIZE,
            ProductSelector.getAvailableProducts(null, null, 1000).products.size()
        );
        System.assertEquals(
            ProductSelector.DEFAULT_PAGE_SIZE,
            ProductSelector.getAvailableProducts(null, null, null).products.size()
        );
    }

    @IsTest
    static void emptyWhenNoProducts() {
        OrderTestDataFactory.activateStandardPricebook();
        ProductSelector.ProductPage page = ProductSelector.getAvailableProducts(null, null, 10);
        System.assertEquals(0, page.products.size());
        System.assertEquals(false, page.hasMore);
    }
}

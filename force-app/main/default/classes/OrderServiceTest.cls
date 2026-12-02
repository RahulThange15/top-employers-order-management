@IsTest
private class OrderServiceTest {
    private static List<OrderItem> itemsOf(Id orderId) {
        return [SELECT Id, Quantity, UnitPrice FROM OrderItem WHERE OrderId = :orderId];
    }

    private static void assertMessage(String expectedFragment, String actualMessage) {
        System.assert(
            actualMessage != null && actualMessage.containsIgnoreCase(expectedFragment),
            'Expected message containing "' + expectedFragment + '" but got: ' + actualMessage
        );
    }

    @IsTest
    static void addNewProductCreatesItemWithQuantityOne() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            List<Product2> products = OrderTestDataFactory.createProducts(2, 'Widget', 'Hardware');
            Order orderRecord = OrderTestDataFactory.createOrder(true);

            OrderService.addProduct(orderRecord.Id, products[1].Id);

            List<OrderItem> items = itemsOf(orderRecord.Id);
            System.assertEquals(1, items.size());
            System.assertEquals(1, items[0].Quantity);
            System.assertEquals(20, items[0].UnitPrice);
        }
    }

    @IsTest
    static void addExistingProductIncreasesQuantityByOne() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            List<Product2> products = OrderTestDataFactory.createProducts(1, 'Widget', null);
            Order orderRecord = OrderTestDataFactory.createOrder(true);

            OrderService.addProduct(orderRecord.Id, products[0].Id);
            OrderService.addProduct(orderRecord.Id, products[0].Id);
            OrderService.addProduct(orderRecord.Id, products[0].Id);

            List<OrderItem> items = itemsOf(orderRecord.Id);
            System.assertEquals(1, items.size(), 'The same product must stay a single order item');
            System.assertEquals(3, items[0].Quantity);
        }
    }

    @IsTest
    static void differentProductsCreateSeparateItems() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            List<Product2> products = OrderTestDataFactory.createProducts(3, 'Widget', null);
            Order orderRecord = OrderTestDataFactory.createOrder(true);

            for (Product2 product : products) {
                OrderService.addProduct(orderRecord.Id, product.Id);
            }

            System.assertEquals(3, itemsOf(orderRecord.Id).size());
        }
    }

    @IsTest
    static void orderWithoutPricebookGetsStandardPricebook() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            List<Product2> products = OrderTestDataFactory.createProducts(1, 'Widget', null);
            Order orderRecord = OrderTestDataFactory.createOrder(false);
            System.assertEquals(
                null,
                [SELECT Pricebook2Id FROM Order WHERE Id = :orderRecord.Id].Pricebook2Id
            );

            OrderService.addProduct(orderRecord.Id, products[0].Id);

            System.assertEquals(
                Test.getStandardPricebookId(),
                [SELECT Pricebook2Id FROM Order WHERE Id = :orderRecord.Id].Pricebook2Id
            );
            System.assertEquals(1, itemsOf(orderRecord.Id).size());
        }
    }

    @IsTest
    static void addFailsForProductWithoutActiveStandardEntry() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            List<Product2> products = OrderTestDataFactory.createProducts(1, 'Widget', null);
            Order orderRecord = OrderTestDataFactory.createOrder(true);
            PricebookEntry entry = [
                SELECT Id
                FROM PricebookEntry
                WHERE Product2Id = :products[0].Id
            ];
            entry.IsActive = false;
            update entry;

            try {
                OrderService.addProduct(orderRecord.Id, products[0].Id);
                System.assert(false, 'Expected OrderException');
            } catch (OrderService.OrderException e) {
                assertMessage('not available', e.getMessage());
            }
            System.assertEquals(0, itemsOf(orderRecord.Id).size());
        }
    }

    @IsTest
    static void addFailsForOrderWithOtherPricebook() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            List<Product2> products = OrderTestDataFactory.createProducts(1, 'Widget', null);
            Pricebook2 custom = new Pricebook2(Name = 'Custom', IsActive = true);
            insert custom;
            Order orderRecord = OrderTestDataFactory.createOrder(false);
            orderRecord.Pricebook2Id = custom.Id;
            update orderRecord;

            try {
                OrderService.addProduct(orderRecord.Id, products[0].Id);
                System.assert(false, 'Expected OrderException');
            } catch (OrderService.OrderException e) {
                assertMessage('standard pricebook', e.getMessage());
            }
        }
    }

    @IsTest
    static void addFailsForMissingArgumentsAndUnknownOrder() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            List<Product2> products = OrderTestDataFactory.createProducts(1, 'Widget', null);
            try {
                OrderService.addProduct(null, products[0].Id);
                System.assert(false, 'Expected OrderException');
            } catch (OrderService.OrderException e) {
                assertMessage('required', e.getMessage());
            }
            Order orderRecord = OrderTestDataFactory.createOrder(true);
            Id deletedId = orderRecord.Id;
            delete orderRecord;
            try {
                OrderService.addProduct(deletedId, products[0].Id);
                System.assert(false, 'Expected OrderException');
            } catch (OrderService.OrderException e) {
                assertMessage('not found', e.getMessage());
            }
        }
    }

    @IsTest
    static void removeDeletesTheItem() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            List<Product2> products = OrderTestDataFactory.createProducts(2, 'Widget', null);
            Order orderRecord = OrderTestDataFactory.createOrder(true);
            OrderService.addProduct(orderRecord.Id, products[0].Id);
            OrderService.addProduct(orderRecord.Id, products[1].Id);
            OrderItem toRemove = itemsOf(orderRecord.Id)[0];

            OrderService.removeOrderItem(orderRecord.Id, toRemove.Id);

            List<OrderItem> remaining = itemsOf(orderRecord.Id);
            System.assertEquals(1, remaining.size());
            System.assertNotEquals(toRemove.Id, remaining[0].Id);
        }
    }

    @IsTest
    static void decreaseReducesQuantityByOneButNotBelowOne() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            List<Product2> products = OrderTestDataFactory.createProducts(1, 'Widget', null);
            Order orderRecord = OrderTestDataFactory.createOrder(true);
            OrderService.addProduct(orderRecord.Id, products[0].Id);
            OrderService.addProduct(orderRecord.Id, products[0].Id);
            OrderItem item = itemsOf(orderRecord.Id)[0];

            OrderService.decreaseQuantity(orderRecord.Id, item.Id);
            System.assertEquals(1, itemsOf(orderRecord.Id)[0].Quantity);

            try {
                OrderService.decreaseQuantity(orderRecord.Id, item.Id);
                System.assert(false, 'Expected OrderException');
            } catch (OrderService.OrderException e) {
                assertMessage('already 1', e.getMessage());
            }
            System.assertEquals(1, itemsOf(orderRecord.Id)[0].Quantity);
        }
    }

    @IsTest
    static void removeOneUnitDecreasesThenDeletesAndReportsQuantities() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            List<Product2> products = OrderTestDataFactory.createProducts(2, 'Widget', null);
            Order orderRecord = OrderTestDataFactory.createOrder(true);
            OrderService.addProduct(orderRecord.Id, products[0].Id);
            OrderService.addProduct(orderRecord.Id, products[0].Id);
            OrderService.addProduct(orderRecord.Id, products[1].Id);

            Map<Id, Decimal> quantities = OrderService.getProductQuantities(orderRecord.Id);
            System.assertEquals(2, quantities.get(products[0].Id));
            System.assertEquals(1, quantities.get(products[1].Id));

            OrderService.removeOneUnitOfProduct(orderRecord.Id, products[0].Id);
            System.assertEquals(1, OrderService.getProductQuantities(orderRecord.Id).get(products[0].Id));

            OrderService.removeOneUnitOfProduct(orderRecord.Id, products[0].Id);
            System.assertEquals(
                false,
                OrderService.getProductQuantities(orderRecord.Id).containsKey(products[0].Id)
            );
            System.assertEquals(1, itemsOf(orderRecord.Id).size());

            try {
                OrderService.removeOneUnitOfProduct(orderRecord.Id, products[0].Id);
                System.assert(false, 'Expected OrderException');
            } catch (OrderService.OrderException e) {
                assertMessage('no longer on the order', e.getMessage());
            }
            try {
                OrderService.removeOneUnitOfProduct(orderRecord.Id, null);
                System.assert(false, 'Expected OrderException');
            } catch (OrderService.OrderException e) {
                assertMessage('required', e.getMessage());
            }

            orderRecord.Sent_To_External_API__c = true;
            update orderRecord;
            try {
                OrderService.removeOneUnitOfProduct(orderRecord.Id, products[1].Id);
                System.assert(false, 'Expected OrderException');
            } catch (OrderService.OrderException e) {
                assertMessage('No changes are allowed', e.getMessage());
            }
            System.assertEquals(1, itemsOf(orderRecord.Id).size());
        }
    }

    @IsTest
    static void decreaseFailsForGoneItemMissingArgumentsAndLockedOrder() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            List<Product2> products = OrderTestDataFactory.createProducts(1, 'Widget', null);
            Order orderRecord = OrderTestDataFactory.createOrder(true);
            OrderService.addProduct(orderRecord.Id, products[0].Id);
            OrderService.addProduct(orderRecord.Id, products[0].Id);
            OrderItem item = itemsOf(orderRecord.Id)[0];

            try {
                OrderService.decreaseQuantity(null, item.Id);
                System.assert(false, 'Expected OrderException');
            } catch (OrderService.OrderException e) {
                assertMessage('required', e.getMessage());
            }

            orderRecord.Sent_To_External_API__c = true;
            update orderRecord;
            try {
                OrderService.decreaseQuantity(orderRecord.Id, item.Id);
                System.assert(false, 'Expected OrderException');
            } catch (OrderService.OrderException e) {
                assertMessage('No changes are allowed', e.getMessage());
            }
            System.assertEquals(2, itemsOf(orderRecord.Id)[0].Quantity);

            orderRecord.Sent_To_External_API__c = false;
            update orderRecord;
            OrderService.removeOrderItem(orderRecord.Id, item.Id);
            try {
                OrderService.decreaseQuantity(orderRecord.Id, item.Id);
                System.assert(false, 'Expected OrderException');
            } catch (OrderService.OrderException e) {
                assertMessage('no longer on the order', e.getMessage());
            }
        }
    }

    @IsTest
    static void removeFailsFriendlyWhenItemAlreadyGoneOrForeign() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            List<Product2> products = OrderTestDataFactory.createProducts(1, 'Widget', null);
            Order orderA = OrderTestDataFactory.createOrder(true);
            Order orderB = OrderTestDataFactory.createOrder(true);
            OrderService.addProduct(orderA.Id, products[0].Id);
            OrderItem itemOfA = itemsOf(orderA.Id)[0];

            // item belongs to another order
            try {
                OrderService.removeOrderItem(orderB.Id, itemOfA.Id);
                System.assert(false, 'Expected OrderException');
            } catch (OrderService.OrderException e) {
                assertMessage('no longer on the order', e.getMessage());
            }
            System.assertEquals(1, itemsOf(orderA.Id).size());

            // removed twice (second user acting on a stale screen)
            OrderService.removeOrderItem(orderA.Id, itemOfA.Id);
            try {
                OrderService.removeOrderItem(orderA.Id, itemOfA.Id);
                System.assert(false, 'Expected OrderException');
            } catch (OrderService.OrderException e) {
                assertMessage('no longer on the order', e.getMessage());
            }
        }
    }

    @IsTest
    static void sentOrderIsLockedForAddAndRemove() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            List<Product2> products = OrderTestDataFactory.createProducts(1, 'Widget', null);
            Order orderRecord = OrderTestDataFactory.createOrder(true);
            OrderService.addProduct(orderRecord.Id, products[0].Id);
            OrderItem item = itemsOf(orderRecord.Id)[0];
            orderRecord.Sent_To_External_API__c = true;
            update orderRecord;

            try {
                OrderService.addProduct(orderRecord.Id, products[0].Id);
                System.assert(false, 'Expected OrderException');
            } catch (OrderService.OrderException e) {
                assertMessage('No changes are allowed', e.getMessage());
            }
            try {
                OrderService.removeOrderItem(orderRecord.Id, item.Id);
                System.assert(false, 'Expected OrderException');
            } catch (OrderService.OrderException e) {
                assertMessage('No changes are allowed', e.getMessage());
            }
            System.assertEquals(1, itemsOf(orderRecord.Id)[0].Quantity);
        }
    }

    @IsTest
    static void sendPostsJsonAndLocksOrder() {
        System.runAs(OrderTestDataFactory.createUser(true)) {
            List<Product2> products = OrderTestDataFactory.createProducts(2, 'Widget', 'Hardware');
            Order orderRecord = OrderTestDataFactory.createOrder(true);
            OrderService.addProduct(orderRecord.Id, products[0].Id);
            OrderService.addProduct(orderRecord.Id, products[0].Id);
            OrderService.addProduct(orderRecord.Id, products[1].Id);
            Test.setMock(HttpCalloutMock.class, new OrderApiMock(200));

            Test.startTest();
            OrderService.sendOrder(orderRecord.Id);
            Test.stopTest();

            Order sent = [
                SELECT Sent_To_External_API__c, Sent_At__c, OrderNumber
                FROM Order
                WHERE Id = :orderRecord.Id
            ];
            System.assertEquals(true, sent.Sent_To_External_API__c);
            System.assertNotEquals(null, sent.Sent_At__c);
            System.assertEquals('callout:RequestCatcher', OrderApiMock.lastEndpoint);

            Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(
                OrderApiMock.lastBody
            );
            System.assertEquals(
                new Set<String>{
                    'accountName',
                    'orderNumber',
                    'orderType',
                    'orderStatus',
                    'orderProducts'
                },
                body.keySet()
            );
            System.assertEquals('Test Account', body.get('accountName'));
            System.assertEquals(sent.OrderNumber, body.get('orderNumber'));
            System.assertEquals('Draft', body.get('orderStatus'));
            List<Object> orderProducts = (List<Object>) body.get('orderProducts');
            System.assertEquals(2, orderProducts.size());
            Map<String, Object> first = (Map<String, Object>) orderProducts[0];
            System.assertEquals(
                new Set<String>{ 'productName', 'listPrice', 'quantity' },
                first.keySet()
            );
            System.assertEquals('Widget 001', first.get('productName'));
            System.assertEquals(10, (Decimal) first.get('listPrice'));
            System.assertEquals(2, (Decimal) first.get('quantity'));

            try {
                OrderService.addProduct(orderRecord.Id, products[1].Id);
                System.assert(false, 'A sent order must be locked');
            } catch (OrderService.OrderException e) {
                assertMessage('No changes are allowed', e.getMessage());
            }
        }
    }

    @IsTest
    static void failedSendDoesNotLockOrder() {
        System.runAs(OrderTestDataFactory.createUser(true)) {
            List<Product2> products = OrderTestDataFactory.createProducts(1, 'Widget', null);
            Order orderRecord = OrderTestDataFactory.createOrder(true);
            OrderService.addProduct(orderRecord.Id, products[0].Id);
            Test.setMock(HttpCalloutMock.class, new OrderApiMock(500));

            Test.startTest();
            try {
                OrderService.sendOrder(orderRecord.Id);
                System.assert(false, 'Expected OrderException');
            } catch (OrderService.OrderException e) {
                assertMessage('HTTP 500', e.getMessage());
            }
            Test.stopTest();

            System.assertEquals(
                false,
                [SELECT Sent_To_External_API__c FROM Order WHERE Id = :orderRecord.Id]
                .Sent_To_External_API__c
            );
        }
    }

    @IsTest
    static void sendFailsForEmptyOrder() {
        System.runAs(OrderTestDataFactory.createUser(true)) {
            Order orderRecord = OrderTestDataFactory.createOrder(true);
            Test.setMock(HttpCalloutMock.class, new OrderApiMock(200));

            try {
                OrderService.sendOrder(orderRecord.Id);
                System.assert(false, 'Expected OrderException');
            } catch (OrderService.OrderException e) {
                assertMessage('at least one product', e.getMessage());
            }
        }
    }

    @IsTest
    static void sendFailsWithoutCustomPermission() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            List<Product2> products = OrderTestDataFactory.createProducts(1, 'Widget', null);
            Order orderRecord = OrderTestDataFactory.createOrder(true);
            OrderService.addProduct(orderRecord.Id, products[0].Id);
            Test.setMock(HttpCalloutMock.class, new OrderApiMock(200));

            System.assertEquals(false, OrderService.canSend());
            try {
                OrderService.sendOrder(orderRecord.Id);
                System.assert(false, 'Expected OrderException');
            } catch (OrderService.OrderException e) {
                assertMessage('permission', e.getMessage());
            }
            System.assertEquals(
                false,
                [SELECT Sent_To_External_API__c FROM Order WHERE Id = :orderRecord.Id]
                .Sent_To_External_API__c
            );
        }
    }

    @IsTest
    static void sentOrderReportsLockMessage() {
        Order sent = new Order(Sent_To_External_API__c = true);
        System.assertEquals(true, OrderService.isLocked(sent));
        assertMessage('sent to the external API', OrderService.getLockMessage(sent));
    }
}

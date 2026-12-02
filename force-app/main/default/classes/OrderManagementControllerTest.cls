@IsTest
private class OrderManagementControllerTest {
    @IsTest
    static void availableProductsAreReturned() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            OrderTestDataFactory.createProducts(3, 'Widget', null);

            ProductSelector.ProductPage page = OrderManagementController.getAvailableProducts(
                null,
                null,
                2
            );

            System.assertEquals(2, page.products.size());
            System.assertEquals(true, page.hasMore);
        }
    }

    @IsTest
    static void orderDetailsContainOrderAndItems() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            List<Product2> products = OrderTestDataFactory.createProducts(2, 'Widget', 'Hardware');
            Order orderRecord = OrderTestDataFactory.createOrder(true);
            OrderManagementController.addProduct(orderRecord.Id, products[0].Id);
            OrderManagementController.addProduct(orderRecord.Id, products[0].Id);
            OrderManagementController.addProduct(orderRecord.Id, products[1].Id);

            OrderManagementController.OrderDetails details = OrderManagementController.getOrderDetails(
                orderRecord.Id
            );

            System.assertEquals(orderRecord.Id, details.orderId);
            System.assertEquals('Test Account', details.accountName);
            System.assertEquals('Draft', details.status);
            System.assertEquals(false, details.isLocked);
            System.assertEquals(null, details.lockMessage);
            System.assertEquals(false, details.canSend, 'Needs the Sender permission set');
            System.assertEquals(2, details.items.size());
            System.assertEquals('Widget 001', details.items[0].name);
            System.assertEquals('Hardware', details.items[0].family);
            System.assertEquals(10, details.items[0].unitPrice);
            System.assertEquals(2, details.items[0].quantity);
            System.assertEquals(false, OrderManagementController.isOrderLocked(orderRecord.Id));
        }
    }

    @IsTest
    static void orderWith200ItemsIsReturned() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            List<Product2> products = OrderTestDataFactory.createProducts(200, 'Bulk', null);
            Order orderRecord = OrderTestDataFactory.createOrder(true);
            List<OrderItem> items = new List<OrderItem>();
            for (PricebookEntry entry : [
                SELECT Id
                FROM PricebookEntry
                WHERE Product2Id IN :products AND Pricebook2.IsStandard = TRUE
            ]) {
                items.add(
                    new OrderItem(
                        OrderId = orderRecord.Id,
                        PricebookEntryId = entry.Id,
                        Quantity = 1,
                        UnitPrice = 1
                    )
                );
            }
            insert items;

            OrderManagementController.OrderDetails details = OrderManagementController.getOrderDetails(
                orderRecord.Id
            );

            System.assertEquals(200, details.items.size());
        }
    }

    @IsTest
    static void lockedOrderIsReportedAsLocked() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            Order orderRecord = OrderTestDataFactory.createOrder(true);
            orderRecord.Sent_To_External_API__c = true;
            update orderRecord;

            OrderManagementController.OrderDetails details = OrderManagementController.getOrderDetails(
                orderRecord.Id
            );

            System.assertEquals(true, details.isLocked);
            System.assertEquals(true, OrderManagementController.isOrderLocked(orderRecord.Id));
            System.assertNotEquals(null, details.lockMessage);
        }
    }

    @IsTest
    static void errorsAreExposedAsAuraHandledExceptionWithMessage() {
        System.runAs(OrderTestDataFactory.createUser(false)) {
            Order orderRecord = OrderTestDataFactory.createOrder(true);
            Id orderId = orderRecord.Id;
            delete orderRecord;

            try {
                OrderManagementController.getOrderDetails(orderId);
                System.assert(false, 'Expected AuraHandledException');
            } catch (AuraHandledException e) {
                System.assert(e.getMessage().contains('not found'), e.getMessage());
            }
            try {
                OrderManagementController.isOrderLocked(orderId);
                System.assert(false, 'Expected AuraHandledException');
            } catch (AuraHandledException e) {
                System.assert(e.getMessage().contains('not found'), e.getMessage());
            }
            try {
                OrderManagementController.addProduct(orderId, null);
                System.assert(false, 'Expected AuraHandledException');
            } catch (AuraHandledException e) {
                System.assert(e.getMessage().contains('required'), e.getMessage());
            }
            try {
                OrderManagementController.decreaseQuantity(orderId, null);
                System.assert(false, 'Expected AuraHandledException');
            } catch (AuraHandledException e) {
                System.assert(e.getMessage().contains('required'), e.getMessage());
            }
            try {
                OrderManagementController.removeOrderItem(orderId, null);
                System.assert(false, 'Expected AuraHandledException');
            } catch (AuraHandledException e) {
                System.assert(e.getMessage().contains('required'), e.getMessage());
            }
            try {
                OrderManagementController.sendOrder(orderId);
                System.assert(false, 'Expected AuraHandledException');
            } catch (AuraHandledException e) {
                System.assert(e.getMessage().contains('permission'), e.getMessage());
            }
        }
    }

    @IsTest
    static void removeAndSendThroughController() {
        System.runAs(OrderTestDataFactory.createUser(true)) {
            List<Product2> products = OrderTestDataFactory.createProducts(2, 'Widget', null);
            Order orderRecord = OrderTestDataFactory.createOrder(true);
            OrderManagementController.addProduct(orderRecord.Id, products[0].Id);
            OrderManagementController.addProduct(orderRecord.Id, products[1].Id);
            OrderManagementController.addProduct(orderRecord.Id, products[0].Id);
            Id firstItemId = OrderManagementController.getOrderDetails(orderRecord.Id).items[0].id;

            System.assertEquals(
                2,
                OrderManagementController.getProductQuantities(orderRecord.Id).get(products[0].Id)
            );
            OrderManagementController.removeOneUnitOfProduct(orderRecord.Id, products[0].Id);
            OrderManagementController.addProduct(orderRecord.Id, products[0].Id);
            OrderManagementController.decreaseQuantity(orderRecord.Id, firstItemId);
            System.assertEquals(
                1,
                OrderManagementController.getOrderDetails(orderRecord.Id).items[0].quantity
            );

            OrderManagementController.removeOrderItem(orderRecord.Id, firstItemId);
            System.assertEquals(
                1,
                OrderManagementController.getOrderDetails(orderRecord.Id).items.size()
            );

            Test.setMock(HttpCalloutMock.class, new OrderApiMock(200));
            System.assertEquals(
                true,
                OrderManagementController.getOrderDetails(orderRecord.Id).canSend
            );
            Test.startTest();
            OrderManagementController.sendOrder(orderRecord.Id);
            Test.stopTest();
            System.assertEquals(true, OrderManagementController.isOrderLocked(orderRecord.Id));
        }
    }
}

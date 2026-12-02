/**
 * Read access to orders and their order items.
 */
public with sharing class OrderSelector {
    /**
     * Returns the order, optionally locking the row (FOR UPDATE) so concurrent users
     * cannot overwrite each other's quantity changes. Null if not found / not visible.
     */
    public static Order getOrder(Id orderId, Boolean forUpdate) {
        List<Order> orders;
        if (forUpdate == true) {
            orders = [
                SELECT
                    Id,
                    OrderNumber,
                    Status,
                    StatusCode,
                    Type,
                    Pricebook2Id,
                    Sent_To_External_API__c,
                    Sent_At__c,
                    Account.Name
                FROM Order
                WHERE Id = :orderId
                WITH SECURITY_ENFORCED
                FOR UPDATE
            ];
        } else {
            orders = [
                SELECT
                    Id,
                    OrderNumber,
                    Status,
                    StatusCode,
                    Type,
                    Pricebook2Id,
                    Sent_To_External_API__c,
                    Sent_At__c,
                    Account.Name
                FROM Order
                WHERE Id = :orderId
                WITH SECURITY_ENFORCED
            ];
        }
        return orders.isEmpty() ? null : orders[0];
    }

    /** All order items of an order, oldest first. */
    public static List<OrderItem> getOrderItems(Id orderId) {
        return [
            SELECT
                Id,
                PricebookEntryId,
                PricebookEntry.Product2Id,
                PricebookEntry.Product2.Name,
                PricebookEntry.Product2.Family,
                PricebookEntry.UnitPrice,
                UnitPrice,
                Quantity,
                TotalPrice
            FROM OrderItem
            WHERE OrderId = :orderId
            WITH SECURITY_ENFORCED
            ORDER BY CreatedDate ASC, Id ASC
        ];
    }

    /** Existing order item of the order for a pricebook entry, or null. */
    public static OrderItem getOrderItemByEntry(Id orderId, Id pricebookEntryId) {
        List<OrderItem> items = [
            SELECT Id, Quantity
            FROM OrderItem
            WHERE OrderId = :orderId AND PricebookEntryId = :pricebookEntryId
            WITH SECURITY_ENFORCED
            ORDER BY CreatedDate ASC, Id ASC
            LIMIT 1
        ];
        return items.isEmpty() ? null : items[0];
    }

    /** Order item of the order for a product, or null. */
    public static OrderItem getOrderItemByProduct(Id orderId, Id product2Id) {
        List<OrderItem> items = [
            SELECT Id, Quantity
            FROM OrderItem
            WHERE OrderId = :orderId AND PricebookEntry.Product2Id = :product2Id
            WITH SECURITY_ENFORCED
            ORDER BY CreatedDate ASC, Id ASC
            LIMIT 1
        ];
        return items.isEmpty() ? null : items[0];
    }

    /** One order item restricted to the given order, or null (already removed / foreign item). */
    public static OrderItem getOrderItem(Id orderId, Id orderItemId) {
        List<OrderItem> items = [
            SELECT Id, Quantity
            FROM OrderItem
            WHERE Id = :orderItemId AND OrderId = :orderId
            WITH SECURITY_ENFORCED
        ];
        return items.isEmpty() ? null : items[0];
    }
}

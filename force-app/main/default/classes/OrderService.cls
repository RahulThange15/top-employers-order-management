/**
 * Business logic to change an order: add a product, remove an order item, send the order.
 * Every change locks the order row first (FOR UPDATE) so simultaneous users cannot lose updates,
 * and re-validates the lock state on the server (the UI is never trusted).
 */
public with sharing class OrderService {
    public static final String SEND_PERMISSION = 'Send_Order_To_API';
    private static final String DRAFT_STATUS_CODE = 'Draft';

    public class OrderException extends Exception {
    }

    /** True when the order may not be changed any more. */
    public static Boolean isLocked(Order orderRecord) {
        return orderRecord.Sent_To_External_API__c == true ||
            orderRecord.StatusCode != DRAFT_STATUS_CODE;
    }

    /** User facing explanation why the order is locked, or null. */
    public static String getLockMessage(Order orderRecord) {
        if (orderRecord.Sent_To_External_API__c == true) {
            return 'This order was sent to the external API. No changes are allowed.';
        }
        if (orderRecord.StatusCode != DRAFT_STATUS_CODE) {
            return 'Only orders in Draft status can be changed.';
        }
        return null;
    }

    public static Boolean canSend() {
        return FeatureManagement.checkPermission(SEND_PERMISSION);
    }

    /**
     * Adds the product to the order with quantity 1, or increases the quantity of the
     * existing order item by 1.
     */
    public static void addProduct(Id orderId, Id product2Id) {
        if (orderId == null || product2Id == null) {
            throw new OrderException('Order and product are required.');
        }
        requireAccess(Schema.sObjectType.OrderItem.isCreateable(), 'add products to orders');
        requireAccess(Schema.sObjectType.OrderItem.isUpdateable(), 'change order quantities');

        Order orderRecord = getEditableOrder(orderId);

        Id standardPricebookId = ProductSelector.getStandardPricebookId();
        if (standardPricebookId == null) {
            throw new OrderException('The standard pricebook was not found.');
        }
        if (orderRecord.Pricebook2Id == null) {
            requireAccess(Schema.sObjectType.Order.isUpdateable(), 'update orders');
            try {
                update new Order(Id = orderRecord.Id, Pricebook2Id = standardPricebookId);
            } catch (DmlException e) {
                throw new OrderException(e.getDmlMessage(0));
            }
        } else if (orderRecord.Pricebook2Id != standardPricebookId) {
            throw new OrderException('This order uses a pricebook other than the standard pricebook.');
        }

        PricebookEntry entry = ProductSelector.getActiveStandardEntry(product2Id);
        if (entry == null) {
            throw new OrderException(
                'This product is not available: it has no active entry in the standard pricebook.'
            );
        }

        OrderItem existing = OrderSelector.getOrderItemByEntry(orderId, entry.Id);
        try {
            if (existing != null) {
                existing.Quantity = existing.Quantity + 1;
                update existing;
            } else {
                insert new OrderItem(
                    OrderId = orderId,
                    PricebookEntryId = entry.Id,
                    Quantity = 1,
                    UnitPrice = entry.UnitPrice
                );
            }
        } catch (DmlException e) {
            throw new OrderException(e.getDmlMessage(0));
        }
    }

    /** Quantity on the order per product (Product2 Id), used by the product list. */
    public static Map<Id, Decimal> getProductQuantities(Id orderId) {
        Map<Id, Decimal> quantities = new Map<Id, Decimal>();
        for (OrderItem item : OrderSelector.getOrderItems(orderId)) {
            Id product2Id = item.PricebookEntry.Product2Id;
            Decimal current = quantities.containsKey(product2Id) ? quantities.get(product2Id) : 0;
            quantities.put(product2Id, current + item.Quantity);
        }
        return quantities;
    }

    /**
     * Takes one unit of a product off the order: quantity - 1, or the order item is deleted
     * when the quantity is 1 (used by the product list, which has no separate remove button).
     */
    public static void removeOneUnitOfProduct(Id orderId, Id product2Id) {
        if (orderId == null || product2Id == null) {
            throw new OrderException('Order and product are required.');
        }
        requireAccess(Schema.sObjectType.OrderItem.isUpdateable(), 'change order quantities');
        requireAccess(Schema.sObjectType.OrderItem.isDeletable(), 'remove products from orders');
        getEditableOrder(orderId);

        OrderItem item = OrderSelector.getOrderItemByProduct(orderId, product2Id);
        if (item == null) {
            throw new OrderException(
                'This product is no longer on the order. The order was refreshed.'
            );
        }
        try {
            if (item.Quantity > 1) {
                item.Quantity = item.Quantity - 1;
                update item;
            } else {
                delete item;
            }
        } catch (DmlException e) {
            throw new OrderException(e.getDmlMessage(0));
        }
    }

    /** Decreases the quantity of an order item by 1. The last unit is removed with removeOrderItem. */
    public static void decreaseQuantity(Id orderId, Id orderItemId) {
        if (orderId == null || orderItemId == null) {
            throw new OrderException('Order and order item are required.');
        }
        requireAccess(Schema.sObjectType.OrderItem.isUpdateable(), 'change order quantities');
        getEditableOrder(orderId);

        OrderItem item = OrderSelector.getOrderItem(orderId, orderItemId);
        if (item == null) {
            throw new OrderException(
                'This product is no longer on the order. The order was refreshed.'
            );
        }
        if (item.Quantity <= 1) {
            throw new OrderException(
                'The quantity is already 1. Use Remove to take the product off the order.'
            );
        }
        try {
            item.Quantity = item.Quantity - 1;
            update item;
        } catch (DmlException e) {
            throw new OrderException(e.getDmlMessage(0));
        }
    }

    /** Removes an order item from the order. */
    public static void removeOrderItem(Id orderId, Id orderItemId) {
        if (orderId == null || orderItemId == null) {
            throw new OrderException('Order and order item are required.');
        }
        requireAccess(Schema.sObjectType.OrderItem.isDeletable(), 'remove products from orders');
        getEditableOrder(orderId);

        OrderItem item = OrderSelector.getOrderItem(orderId, orderItemId);
        if (item == null) {
            throw new OrderException(
                'This product is no longer on the order. The order was refreshed.'
            );
        }
        try {
            delete item;
        } catch (DmlException e) {
            throw new OrderException(e.getDmlMessage(0));
        }
    }

    /** Sends the order to the external API and locks it. Nothing is locked if the call fails. */
    public static void sendOrder(Id orderId) {
        if (!canSend()) {
            throw new OrderException('You do not have permission to send orders.');
        }
        requireAccess(Schema.sObjectType.Order.isUpdateable(), 'update orders');
        // The row stays locked during the callout so the same order cannot be sent twice.
        Order orderRecord = getEditableOrder(orderId);
        List<OrderItem> items = OrderSelector.getOrderItems(orderId);
        if (items.isEmpty()) {
            throw new OrderException('Add at least one product before sending the order.');
        }
        try {
            OrderApiService.send(OrderApiService.buildPayload(orderRecord, items));
        } catch (OrderApiService.ApiException e) {
            throw new OrderException(e.getMessage());
        }
        try {
            update new Order(
                Id = orderId,
                Sent_To_External_API__c = true,
                Sent_At__c = System.now()
            );
        } catch (DmlException e) {
            throw new OrderException(e.getDmlMessage(0));
        }
    }

    /** Loads (and locks) the order and fails if it is missing or locked. */
    private static Order getEditableOrder(Id orderId) {
        Order orderRecord = OrderSelector.getOrder(orderId, true);
        if (orderRecord == null) {
            throw new OrderException('The order was not found or you do not have access to it.');
        }
        String lockMessage = getLockMessage(orderRecord);
        if (lockMessage != null) {
            throw new OrderException(lockMessage);
        }
        return orderRecord;
    }

    private static void requireAccess(Boolean allowed, String action) {
        if (!allowed) {
            throw new OrderException('You do not have permission to ' + action + '.');
        }
    }
}

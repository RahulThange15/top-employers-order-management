/**
 * Thin @AuraEnabled facade used by the availableProducts and orderProducts LWCs.
 * All logic lives in the selector / service classes.
 */
public with sharing class OrderManagementController {
    public class OrderItemDto {
        @AuraEnabled
        public Id id;
        @AuraEnabled
        public Id product2Id;
        @AuraEnabled
        public String name;
        @AuraEnabled
        public String family;
        @AuraEnabled
        public Decimal unitPrice;
        @AuraEnabled
        public Decimal quantity;
    }

    public class OrderDetails {
        @AuraEnabled
        public Id orderId;
        @AuraEnabled
        public String orderNumber;
        @AuraEnabled
        public String accountName;
        @AuraEnabled
        public String status;
        @AuraEnabled
        public String orderType;
        @AuraEnabled
        public Boolean isLocked;
        @AuraEnabled
        public String lockMessage;
        @AuraEnabled
        public Boolean canSend;
        @AuraEnabled
        public List<OrderItemDto> items = new List<OrderItemDto>();
    }

    /** Same list for every user, so it can be cached by the platform. */
    @AuraEnabled(cacheable=true)
    public static ProductSelector.ProductPage getAvailableProducts(
        String lastName,
        Id lastId,
        Integer pageSize
    ) {
        try {
            return ProductSelector.getAvailableProducts(lastName, lastId, pageSize);
        } catch (Exception e) {
            throw toAuraException(e);
        }
    }

    /** Not cacheable: the order changes constantly and may be changed by other users. */
    @AuraEnabled
    public static OrderDetails getOrderDetails(Id orderId) {
        try {
            Order orderRecord = OrderSelector.getOrder(orderId, false);
            if (orderRecord == null) {
                throw new OrderService.OrderException(
                    'The order was not found or you do not have access to it.'
                );
            }
            OrderDetails details = new OrderDetails();
            details.orderId = orderRecord.Id;
            details.orderNumber = orderRecord.OrderNumber;
            details.accountName = orderRecord.Account?.Name;
            details.status = orderRecord.Status;
            details.orderType = orderRecord.Type;
            details.isLocked = OrderService.isLocked(orderRecord);
            details.lockMessage = OrderService.getLockMessage(orderRecord);
            details.canSend = OrderService.canSend();
            for (OrderItem item : OrderSelector.getOrderItems(orderId)) {
                OrderItemDto dto = new OrderItemDto();
                dto.id = item.Id;
                dto.product2Id = item.PricebookEntry.Product2Id;
                dto.name = item.PricebookEntry.Product2.Name;
                dto.family = item.PricebookEntry.Product2.Family;
                dto.unitPrice = item.UnitPrice;
                dto.quantity = item.Quantity;
                details.items.add(dto);
            }
            return details;
        } catch (Exception e) {
            throw toAuraException(e);
        }
    }

    /** Lightweight lock check used by the products component. */
    @AuraEnabled
    public static Boolean isOrderLocked(Id orderId) {
        try {
            Order orderRecord = OrderSelector.getOrder(orderId, false);
            if (orderRecord == null) {
                throw new OrderService.OrderException(
                    'The order was not found or you do not have access to it.'
                );
            }
            return OrderService.isLocked(orderRecord);
        } catch (Exception e) {
            throw toAuraException(e);
        }
    }

    /** Quantity on the order per product Id, shown in the product list. */
    @AuraEnabled
    public static Map<Id, Decimal> getProductQuantities(Id orderId) {
        try {
            return OrderService.getProductQuantities(orderId);
        } catch (Exception e) {
            throw toAuraException(e);
        }
    }

    @AuraEnabled
    public static void removeOneUnitOfProduct(Id orderId, Id product2Id) {
        try {
            OrderService.removeOneUnitOfProduct(orderId, product2Id);
        } catch (Exception e) {
            throw toAuraException(e);
        }
    }

    @AuraEnabled
    public static void addProduct(Id orderId, Id product2Id) {
        try {
            OrderService.addProduct(orderId, product2Id);
        } catch (Exception e) {
            throw toAuraException(e);
        }
    }

    @AuraEnabled
    public static void decreaseQuantity(Id orderId, Id orderItemId) {
        try {
            OrderService.decreaseQuantity(orderId, orderItemId);
        } catch (Exception e) {
            throw toAuraException(e);
        }
    }

    @AuraEnabled
    public static void removeOrderItem(Id orderId, Id orderItemId) {
        try {
            OrderService.removeOrderItem(orderId, orderItemId);
        } catch (Exception e) {
            throw toAuraException(e);
        }
    }

    @AuraEnabled
    public static void sendOrder(Id orderId) {
        try {
            OrderService.sendOrder(orderId);
        } catch (Exception e) {
            throw toAuraException(e);
        }
    }

    /** AuraHandledException hides its message unless setMessage is called. */
    private static AuraHandledException toAuraException(Exception e) {
        AuraHandledException auraException = new AuraHandledException(e.getMessage());
        auraException.setMessage(e.getMessage());
        return auraException;
    }
}

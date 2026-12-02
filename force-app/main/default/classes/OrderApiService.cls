/**
 * Builds the JSON message for, and sends an order to, the external API (requestcatcher.com).
 * The endpoint is configured in the Named Credential "RequestCatcher".
 */
public with sharing class OrderApiService {
    @TestVisible
    private static final String ENDPOINT = 'callout:RequestCatcher';
    private static final Integer TIMEOUT_MS = 20000;

    /** JSON structure required by the external API. Property names are part of the contract. */
    public class OrderPayload {
        public String accountName;
        public String orderNumber;
        public String orderType;
        public String orderStatus;
        public List<OrderProductPayload> orderProducts = new List<OrderProductPayload>();
    }

    public class OrderProductPayload {
        public String productName;
        public Decimal listPrice;
        public Decimal quantity;
    }

    public class ApiException extends Exception {
    }

    public static OrderPayload buildPayload(Order orderRecord, List<OrderItem> items) {
        OrderPayload payload = new OrderPayload();
        payload.accountName = orderRecord.Account?.Name;
        payload.orderNumber = orderRecord.OrderNumber;
        payload.orderType = orderRecord.Type;
        payload.orderStatus = orderRecord.Status;
        for (OrderItem item : items) {
            OrderProductPayload product = new OrderProductPayload();
            product.productName = item.PricebookEntry.Product2.Name;
            product.listPrice = item.PricebookEntry.UnitPrice;
            product.quantity = item.Quantity;
            payload.orderProducts.add(product);
        }
        return payload;
    }

    /** POSTs the payload; throws ApiException unless the API answers with a 2xx status. */
    public static void send(OrderPayload payload) {
        HttpRequest request = new HttpRequest();
        request.setEndpoint(ENDPOINT);
        request.setMethod('POST');
        request.setHeader('Content-Type', 'application/json');
        request.setTimeout(TIMEOUT_MS);
        request.setBody(JSON.serialize(payload));

        HttpResponse response;
        try {
            response = new Http().send(request);
        } catch (System.CalloutException e) {
            throw new ApiException('The external API could not be reached: ' + e.getMessage());
        }
        if (response.getStatusCode() < 200 || response.getStatusCode() >= 300) {
            throw new ApiException(
                'The external API rejected the order (HTTP ' + response.getStatusCode() + ').'
            );
        }
    }
}

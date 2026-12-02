/**
 * Callout mock for the external order API: answers with a fixed status code and
 * remembers the last request so tests can assert on the JSON that was sent.
 */
@IsTest
public class OrderApiMock implements HttpCalloutMock {
    public static String lastBody;
    public static String lastEndpoint;
    private final Integer statusCode;

    public OrderApiMock(Integer statusCode) {
        this.statusCode = statusCode;
    }

    public HttpResponse respond(HttpRequest request) {
        lastBody = request.getBody();
        lastEndpoint = request.getEndpoint();
        HttpResponse response = new HttpResponse();
        response.setStatusCode(statusCode);
        response.setBody('ok');
        return response;
    }
}

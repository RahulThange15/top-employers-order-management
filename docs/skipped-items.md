# Skipped items and known limits

Things that were deliberately **not** built, why, and how each could be added later.

## Skipped (deliberately)

| Skipped                                               | Why                                                                                                      | How it could be implemented                                                                                                           |
| ----------------------------------------------------- | -------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| Order activation / fulfilment / status change on send | Not requested; the lock is a separate custom flag, so `orderStatus` in the JSON payload stays unchanged  | Add an "Activate" action in `OrderService` that sets `Status = 'Activated'` after validating the items; optionally use it as the lock |
| Multiple pricebooks                                   | The requirement is the standard pricebook only; other pricebooks add pricing-conflict edge cases         | Add a pricebook picker; `ProductSelector` takes a pricebook Id; reject changing it once the order has items                           |
| Multi-currency                                        | Not requested; it would create several PricebookEntries per product (the code de-duplicates by Product2) | Filter entries by `CurrencyIsoCode` equal to the order's currency                                                                     |
| Typing a quantity directly in the table               | The spec defines quantity changes only as "add again = +1"; the - / + buttons were added on top          | Make Quantity an editable input and add an `updateQuantity` method in `OrderService`                                                  |
| Live push of changes to other users                   | Over-engineering for this scope; the Refresh button and server-side validation cover it                  | Platform Event (or Change Data Capture on OrderItem) plus a `lightning/empApi` subscription in `orderProducts`                        |
| Search / filter / sort of the product list            | Not requested; it keeps keyset paging simple                                                             | Add a search box and pass a `searchTerm` into the selector's `WHERE`; sorting needs a matching keyset key                             |
| Product images / descriptions                         | The spec asks for 2 columns: Name and List Price                                                         | Add columns or a detail popover using `Product2.Description` / `DisplayUrl`                                                           |
| Retry / queueing of failed API sends                  | The spec asks to send once and lock; on failure the order stays unlocked so the user can retry           | Queueable job with retry and a status field, or a Platform Event with a subscriber                                                    |
| OAuth / authentication on the external API            | requestcatcher needs none; the Named Credential uses no authentication                                   | Switch to an External Credential / Named Credential with OAuth or a token header                                                      |
| Custom pricebook / discounts / tax                    | Not requested                                                                                            | Use the `ListPrice` vs `UnitPrice` discount fields and a tax calculation in `orderCalculator`                                         |
| 100-product cap                                       | Replaced by infinite scroll (optional requirement 1)                                                     | Add a `MAX_PRODUCTS = 100` constant in `ProductSelector` and pass it as the limit                                                     |
| Custom Labels for UI text                             | Template text kept in the HTML for simplicity                                                            | Move labels and messages to Custom Labels and import them with `@salesforce/label`                                                    |

## Known limits

-   The order is locked with the custom checkbox `Sent_To_External_API__c` (or any status other than Draft), not by changing `Status`.
-   A failed send (non-2xx response) does not lock the order, so it can be sent again.
-   The product list reloads from the first chunk when **Refresh** is pressed, so the scroll position is lost.
-   The requestcatcher URL is public: use fake data only.

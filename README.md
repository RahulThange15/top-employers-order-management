# Order Management (Salesforce DX)

A Lightning page made of two LWCs that works on a standard **Order**:

| Component           | What it does                                                                                                                                                                                                                                                  |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `availableProducts` | Lists products (Name, List Price) that have an **active entry in the standard pricebook**, each product once. More products load in chunks of 50 when you scroll to the bottom (infinite scroll). **Add** puts a product on the order.                        |
| `orderProducts`     | Shows the order (Name, Unit Price, Quantity, Total Price), removes products, and shows the **subtotal per Product Family** and the **order total**, calculated in the component. **Send Order** posts the order as JSON to an external API and then locks it. |

The page takes the order from the URL: `/lightning/n/Order_Management?c__orderId=<Order Id>`.
The same two components are also on the **Order Management Record Page** (Order record page), where the id comes from the record.

The page is a 40 / 60 split on desktop (stacked on tablet and mobile); each table scrolls inside its card. Both tables have a **Quantity** column and an **Action** column with tinted buttons (+ green, - amber, trash red). Products already on the order are highlighted in grey, and only the row being changed shows a spinner. Send Order asks for confirmation in a modal.

Adding a product creates an OrderItem with quantity 1. Adding it again increases the quantity of that item by 1.

## Prerequisites

-   [Salesforce CLI](https://developer.salesforce.com/tools/salesforcecli) (`sf`) v2
-   A Developer Edition org or Trailhead Playground with **Orders enabled** (Setup > Order Settings > Enable Orders; enabled by default in new Developer Edition orgs)
-   Node.js 18+ (only for the Jest tests, linting and Prettier)
-   Code style: 4-space indent (Prettier `tabWidth: 4`); LWC JS has no hardcoded values — shared constants live in the `orderMgmtConstants` module
-   Source API version of the project: **53.0**

## Deploy

```bash
sf org login web --alias my-org           # log in to the org
sf project deploy start --source-dir force-app -o my-org
```

Then, in the org:

1. **Permission sets** - assign to every user who works with the page (including yourself as admin):
    ```bash
    sf org assign permset --name Order_Management_User -o my-org
    sf org assign permset --name Order_Management_Sender -o my-org   # only for users allowed to send orders
    ```
    `Order_Management_User` grants the Apex controller, the `Sent To External API` / `Sent At` field access, the _Order Management_ tab and the object permissions the page needs (Read Account/Product/Pricebook/PricebookEntry, Edit Order, CRUD OrderItem). Without it the page reports an _Insufficient permissions_ error. `Order_Management_Sender` adds the custom permission `Send_Order_To_API` (needed for the **Send Order** button). To check the page with a non-admin user, create a user with the Standard User profile and assign these permission sets to it.
2. **Standard pricebook** - it must be active (Setup > Price Books > Standard Price Book > Edit > Active). The seed script does this for you.
3. **External API (optional feature)** - open https://requestcatcher.com, choose a name and copy the URL (e.g. `https://my-name.requestcatcher.com`). Then set it in Setup > Named Credentials > **RequestCatcher** > Edit > URL (or edit `force-app/main/default/namedCredentials/RequestCatcher.namedCredential-meta.xml` before deploying). Keep Authentication = _No Authentication_.

## Try it with demo data

`scripts/apex/seed-data.apex` creates 120 demo products (`seed-bulk-data.apex` adds 880 more for about 1000 in total, to try infinite scroll) (several families, some without family, some with an inactive pricebook entry that must **not** show up), activates the standard pricebook, and creates an account and an empty Draft order. **It changes data - only run it in a dev org.**

```bash
sf apex run --file scripts/apex/seed-data.apex -o my-org
sf apex run --file scripts/apex/seed-bulk-data.apex -o my-org   # optional: +880 products (~1000) to try infinite scroll
```

The order id and the page URL are printed in the debug log (`sf apex run` shows the log). You can also copy the Id of any Draft order from its URL and use:

```
https://<your-domain>.lightning.force.com/lightning/n/Order_Management?c__orderId=<Order Id>
```

Or open an order record and, in Lightning App Builder, activate the **Order Management Record Page** for Order.

## Behaviour and rules

-   Only products with an **active** standard pricebook entry (and an active product) are listed. The standard pricebook is found with `IsStandard = true`, never by name.
-   An order without a pricebook gets the standard pricebook when the first product is added. Orders with another pricebook are rejected.
-   Orders that are not in _Draft_ status, or that were already sent, are **locked**: Add / Remove / Send are disabled in the UI **and** rejected by Apex.
-   **Send Order** (needs the `Send_Order_To_API` custom permission, order must have products) posts this JSON, then sets `Sent_To_External_API__c = true` and `Sent_At__c`. If the call fails the order is **not** locked, so it can be retried.
    ```json
    {
        "accountName": "Demo Account",
        "orderNumber": "00000100",
        "orderType": "New",
        "orderStatus": "Draft",
        "orderProducts": [
            {
                "productName": "Demo Product 001",
                "listPrice": 9.99,
                "quantity": 2
            }
        ]
    }
    ```
-   Several users can work on the same order: changes are saved immediately, the order row is locked while a change runs (no lost quantity updates), and the **Refresh** button reloads a stale screen. Rejected actions on a stale screen show a clear message and the page resyncs.
-   The requestcatcher URL is public. Use fake data only.

## Tests

```bash
# Apex (30 tests)
sf apex run test --test-level RunLocalTests --result-format human --code-coverage --wait 10 -o my-org
# Check a deployment without changing the org
sf project deploy validate --source-dir force-app -o my-org --test-level RunLocalTests

# LWC (Jest), lint, formatting
npm install
npm run test:unit
npm run lint
npm run prettier:verify
```

## Design notes

-   **Apex** (`force-app/main/default/classes`): `OrderManagementController` is a thin `@AuraEnabled` facade over `ProductSelector` / `OrderSelector` (queries, `WITH SECURITY_ENFORCED`), `OrderService` (add / remove / send) and `OrderApiService` (JSON + callout through the `RequestCatcher` Named Credential). All classes are `with sharing`. Because the project is on API 53.0, `WITH USER_MODE` and the `Assert` class are not used.
-   **Products paging** uses keyset pagination (product name + id) instead of `OFFSET`, which is capped at 2000 rows.
-   **Component communication**: both components share the `OrderUpdated` Lightning Message Service channel. The server stays the source of truth: after a change the order component reloads and recalculates the totals.
-   **Lock**: a custom checkbox on Order (not `Status = Activated`) so `orderStatus` in the JSON is unchanged.
-   **Not included** (out of scope): activation/fulfilment, other pricebooks, multi-currency, inline quantity editing, live push of changes to other users, search/sort, retry queue for failed sends and more. See [docs/skipped-items.md](docs/skipped-items.md) for why each was skipped and how it could be implemented.

## Project layout

```
force-app/main/default
  classes/            Apex + tests
  lwc/                orderManagement (shell), availableProducts, orderProducts, orderCalculator (totals),
                      errorUtils, orderMgmtConstants (shared constants)
  flexipages/         Order_Management (App page), Order_Management_Record_Page
  tabs/               Order_Management
  messageChannels/    OrderUpdated
  namedCredentials/   RequestCatcher
  customPermissions/  Send_Order_To_API
  permissionsets/     Order_Management_User, Order_Management_Sender
  objects/Order/fields/  Sent_To_External_API__c, Sent_At__c
scripts/apex/             seed-data.apex (120 products + demo order), seed-bulk-data.apex (+880 products)
docs/skipped-items.md      what was skipped, why and how to implement it
```

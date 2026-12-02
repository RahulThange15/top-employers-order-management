import { LightningElement, api } from "lwc";

/**
 * Layout shell for the order page: Available Products (40%) next to Order Products (60%).
 * All logic lives in the two child components. On an app page the order id comes from the URL
 * (?c__orderId=...); on an Order record page it comes from recordId.
 */
export default class OrderManagement extends LightningElement {
    @api recordId;
}

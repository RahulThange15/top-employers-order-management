/**
 * Values shared by the order management components (Available Products, Order Products)
 * and their helpers. Component specific values stay in the component as local constants.
 */

/** Name of the URL state parameter that carries the order id (?c__orderId=...). */
export const ORDER_ID_URL_PARAM = "c__orderId";

/** Sender names used in Lightning Message Service payloads, so a component ignores its own messages. */
export const MESSAGE_ORIGIN = Object.freeze({
    AVAILABLE_PRODUCTS: "availableProducts",
    ORDER_PRODUCTS: "orderProducts"
});

/** Toast variants of lightning/platformShowToastEvent. */
export const TOAST_VARIANT = Object.freeze({
    SUCCESS: "success",
    ERROR: "error"
});

/** Row actions of the Order Products table. */
export const ITEM_ACTION = Object.freeze({
    INCREASE: "increase",
    DECREASE: "decrease",
    REMOVE: "remove"
});

/** Product family label for products that have no family. */
export const NO_FAMILY = "No Family";

/** Fallback text when an error carries no message. */
export const UNKNOWN_ERROR = "Unknown error";

/** Money is summed in cents to avoid floating point errors. */
export const CENTS_PER_UNIT = 100;

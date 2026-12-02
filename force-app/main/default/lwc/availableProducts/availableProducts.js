import { LightningElement, api, wire } from "lwc";
import { CurrentPageReference } from "lightning/navigation";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import {
    MessageContext,
    publish,
    subscribe,
    unsubscribe
} from "lightning/messageService";
import ORDER_UPDATED from "@salesforce/messageChannel/OrderUpdated__c";
import getAvailableProducts from "@salesforce/apex/OrderManagementController.getAvailableProducts";
import addProduct from "@salesforce/apex/OrderManagementController.addProduct";
import isOrderLocked from "@salesforce/apex/OrderManagementController.isOrderLocked";
import getProductQuantities from "@salesforce/apex/OrderManagementController.getProductQuantities";
import removeOneUnitOfProduct from "@salesforce/apex/OrderManagementController.removeOneUnitOfProduct";
import { getErrorMessage } from "c/errorUtils";
import {
    MESSAGE_ORIGIN,
    ORDER_ID_URL_PARAM,
    TOAST_VARIANT
} from "c/orderMgmtConstants";

// Products loaded per request (infinite scroll chunk).
const PAGE_SIZE = 50;
// Distance (px) from the bottom of the list at which the next chunk is requested.
const SCROLL_LOAD_THRESHOLD_PX = 80;
const ORIGIN = MESSAGE_ORIGIN.AVAILABLE_PRODUCTS;
const ROW_CLASS = "grid-row products-grid";
const ROW_CLASS_ADDED = "grid-row products-grid row-added";
const COUNT_CLASS_ADDED = "count count-added";
const COUNT_CLASS_ZERO = "count count-zero";
const TABLE_SELECTOR = ".table-container";
const MSG = Object.freeze({
    ADDED_TITLE: "Product added",
    ADD_FAILED_TITLE: "Product could not be added",
    REMOVE_FAILED_TITLE: "Product could not be removed",
    FALLBACK_PRODUCT_NAME: "The product",
    addedMessage: (name) => `${name} was added to the order.`
});

/**
 * Lists the products that can be added to the order (active entry in the standard pricebook)
 * and loads further chunks while the user scrolls to the bottom.
 * The order id comes from the URL (?c__orderId=...) or, on a record page, from recordId.
 */
export default class AvailableProducts extends LightningElement {
    products = [];
    hasMore = false;
    isLoading = false;
    isAdding = false;
    busyProductId;
    isLocked = false;
    quantities = {};
    error;
    orderError;

    _recordId;
    _pageReferenceOrderId;
    _subscription;

    @wire(MessageContext) messageContext;

    @api
    get recordId() {
        return this._recordId;
    }
    set recordId(value) {
        this._recordId = value;
        this.loadOrderState();
    }

    @wire(CurrentPageReference)
    handlePageReference(pageReference) {
        const orderId =
            pageReference && pageReference.state
                ? pageReference.state[ORDER_ID_URL_PARAM]
                : undefined;
        if (orderId !== this._pageReferenceOrderId) {
            this._pageReferenceOrderId = orderId;
            this.loadOrderState();
        }
    }

    get orderId() {
        return this._recordId || this._pageReferenceOrderId;
    }

    connectedCallback() {
        this.subscribeToMessages();
        this.loadMoreProducts();
    }

    disconnectedCallback() {
        unsubscribe(this._subscription);
        this._subscription = null;
    }

    get rows() {
        const addDisabled =
            !this.orderId ||
            this.isLocked ||
            this.isAdding ||
            !!this.orderError;
        return this.products.map((product) => {
            const quantity = this.quantities[product.product2Id] || 0;
            return {
                ...product,
                quantity,
                isBusy: this.busyProductId === product.product2Id,
                // Products already on the order get a highlighted row.
                rowClass: quantity ? ROW_CLASS_ADDED : ROW_CLASS,
                countClass: quantity ? COUNT_CLASS_ADDED : COUNT_CLASS_ZERO,
                addDisabled,
                decreaseDisabled: addDisabled || !quantity
            };
        });
    }
    get hasOrder() {
        return !!this.orderId;
    }

    get isEmpty() {
        return !this.isLoading && !this.error && this.products.length === 0;
    }

    subscribeToMessages() {
        if (!this._subscription) {
            this._subscription = subscribe(
                this.messageContext,
                ORDER_UPDATED,
                (message) => this.handleMessage(message)
            );
        }
    }

    handleMessage(message) {
        if (
            !message ||
            message.origin === ORIGIN ||
            message.orderId !== this.orderId
        ) {
            return;
        }
        this.isLocked = message.isLocked === true;
        this.loadOrderState();
        if (message.isRefresh) {
            // Refresh button: start the product list again from the first chunk.
            this.products = [];
            this.hasMore = false;
            this.loadMoreProducts();
        }
    }

    /** Loads the lock state and the quantity of every product that is on the order. */
    async loadOrderState() {
        this.orderError = undefined;
        if (!this.orderId) {
            this.isLocked = false;
            this.quantities = {};
            return;
        }
        try {
            const [locked, quantities] = await Promise.all([
                isOrderLocked({ orderId: this.orderId }),
                getProductQuantities({ orderId: this.orderId })
            ]);
            this.isLocked = locked;
            this.quantities = quantities || {};
        } catch (error) {
            this.orderError = getErrorMessage(error);
        }
    }

    async loadMoreProducts() {
        if (this.isLoading) {
            return;
        }
        this.isLoading = true;
        const last = this.products[this.products.length - 1];
        try {
            const page = await getAvailableProducts({
                lastName: last ? last.name : null,
                lastId: last ? last.product2Id : null,
                pageSize: PAGE_SIZE
            });
            const known = new Set(
                this.products.map((product) => product.product2Id)
            );
            this.products = [
                ...this.products,
                ...page.products.filter((p) => !known.has(p.product2Id))
            ];
            this.hasMore = page.hasMore;
            this.error = undefined;
        } catch (error) {
            this.error = getErrorMessage(error);
            this.hasMore = false;
        } finally {
            this.isLoading = false;
        }
    }

    /** Infinite scroll: loads the next chunk when the list is scrolled close to the bottom. */
    handleScroll(event) {
        const list = event.currentTarget;
        if (
            list.scrollHeight - list.scrollTop - list.clientHeight <
            SCROLL_LOAD_THRESHOLD_PX
        ) {
            this.handleLoadMore();
        }
    }

    handleLoadMore() {
        if (this.hasMore && !this.isLoading) {
            this.loadMoreProducts();
        }
    }

    renderedCallback() {
        // A very tall screen may show the first chunk without a scrollbar: keep loading until it fills.
        const list = this.template.querySelector(TABLE_SELECTOR);
        if (
            list &&
            this.hasMore &&
            !this.isLoading &&
            list.clientHeight > 0 &&
            list.scrollHeight <= list.clientHeight
        ) {
            this.loadMoreProducts();
        }
    }

    handleAdd(event) {
        return this.changeQuantity(true, event.currentTarget.dataset.id);
    }

    handleDecrease(event) {
        return this.changeQuantity(false, event.currentTarget.dataset.id);
    }

    async changeQuantity(isAdd, product2Id) {
        if (this.isAdding || !this.orderId || !product2Id) {
            return;
        }
        const product = this.products.find((p) => p.product2Id === product2Id);
        this.isAdding = true;
        this.busyProductId = product2Id;
        try {
            const params = { orderId: this.orderId, product2Id };
            if (isAdd) {
                await addProduct(params);
                this.showToast(
                    MSG.ADDED_TITLE,
                    MSG.addedMessage(
                        product ? product.name : MSG.FALLBACK_PRODUCT_NAME
                    ),
                    TOAST_VARIANT.SUCCESS
                );
            } else {
                await removeOneUnitOfProduct(params);
            }
        } catch (error) {
            this.showToast(
                isAdd ? MSG.ADD_FAILED_TITLE : MSG.REMOVE_FAILED_TITLE,
                getErrorMessage(error),
                TOAST_VARIANT.ERROR
            );
        }
        // Success or failure: resync with the server (the order may have been changed or locked
        // by someone else), then tell the order component to reload.
        await this.loadOrderState();
        this.publishUpdate(this.isLocked);
        this.isAdding = false;
        this.busyProductId = undefined;
    }
    publishUpdate(isLocked) {
        publish(this.messageContext, ORDER_UPDATED, {
            orderId: this.orderId,
            isLocked,
            origin: ORIGIN
        });
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}

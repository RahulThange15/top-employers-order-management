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
import getOrderDetails from "@salesforce/apex/OrderManagementController.getOrderDetails";
import addProduct from "@salesforce/apex/OrderManagementController.addProduct";
import decreaseQuantity from "@salesforce/apex/OrderManagementController.decreaseQuantity";
import removeOrderItem from "@salesforce/apex/OrderManagementController.removeOrderItem";
import sendOrder from "@salesforce/apex/OrderManagementController.sendOrder";
import { getErrorMessage } from "c/errorUtils";
import {
    ITEM_ACTION,
    MESSAGE_ORIGIN,
    ORDER_ID_URL_PARAM,
    TOAST_VARIANT
} from "c/orderMgmtConstants";
import {
    calculateLineTotal,
    calculateFamilySubtotals,
    calculateOrderTotal
} from "c/orderCalculator";

const ORIGIN = MESSAGE_ORIGIN.ORDER_PRODUCTS;
const BADGE_CLASS_LOCKED = "slds-theme_success";
const BADGE_CLASS_OPEN = "slds-theme_warning";
const CARD_TITLE_DEFAULT = "Order";
const MODAL_CANCEL_SELECTOR = ".send-cancel";
const KEY_ESCAPE = "Escape";
const MSG = Object.freeze({
    REMOVED_TITLE: "Product removed",
    CHANGE_FAILED_TITLE: "The order could not be changed",
    SENT_TITLE: "Order sent",
    SENT_MESSAGE: "The order was sent to the external API and is now locked.",
    SEND_FAILED_TITLE: "Order could not be sent",
    removedMessage: (name) => `${name} was removed from the order.`
});

/**
 * Shows the products of the current order with subtotals per product family and the order total
 * (calculated here in the component), lets the user remove products and send the order
 * to the external API (which locks it).
 */
export default class OrderProducts extends LightningElement {
    details;
    error;
    isLoading = false;
    isBusy = false;
    busyItemId;
    showSendConfirmation = false;

    _recordId;
    _pageReferenceOrderId;
    _subscription;
    _lastKnownLocked;
    _focusModal = false;

    @wire(MessageContext) messageContext;

    @api
    get recordId() {
        return this._recordId;
    }
    set recordId(value) {
        this._recordId = value;
        this.loadOrder();
    }

    @wire(CurrentPageReference)
    handlePageReference(pageReference) {
        const orderId =
            pageReference && pageReference.state
                ? pageReference.state[ORDER_ID_URL_PARAM]
                : undefined;
        if (orderId !== this._pageReferenceOrderId) {
            this._pageReferenceOrderId = orderId;
            this.loadOrder();
        }
    }

    get orderId() {
        return this._recordId || this._pageReferenceOrderId;
    }

    connectedCallback() {
        this._subscription = subscribe(
            this.messageContext,
            ORDER_UPDATED,
            (message) => this.handleMessage(message)
        );
    }

    disconnectedCallback() {
        unsubscribe(this._subscription);
        this._subscription = null;
    }

    // ---- view model -------------------------------------------------------------------

    get hasOrder() {
        return !!this.orderId;
    }

    get hasDetails() {
        return !!this.details;
    }

    get items() {
        return this.details ? this.details.items : [];
    }

    get isLocked() {
        return !!this.details && this.details.isLocked;
    }

    get rows() {
        const removeDisabled = this.isLocked || this.isBusy;
        return this.items.map((item) => ({
            ...item,
            totalPrice: calculateLineTotal(item),
            isBusy: this.busyItemId === item.id,
            removeDisabled,
            decreaseDisabled: removeDisabled || item.quantity <= 1
        }));
    }
    get hasItems() {
        return this.items.length > 0;
    }

    get itemCount() {
        return this.items.length;
    }

    /** Amber while the order can still be changed, green once it is locked. */
    get statusBadgeClass() {
        return this.isLocked ? BADGE_CLASS_LOCKED : BADGE_CLASS_OPEN;
    }

    get cardTitle() {
        return this.details
            ? `${CARD_TITLE_DEFAULT} ${this.details.orderNumber}`
            : CARD_TITLE_DEFAULT;
    }

    /** Subtotal for every product family, calculated from the items currently shown. */
    get familySubtotals() {
        return calculateFamilySubtotals(this.items);
    }

    get orderTotal() {
        return calculateOrderTotal(this.items);
    }

    get showSendButton() {
        return !!this.details && this.details.canSend && !this.isLocked;
    }

    get disableSend() {
        return this.isBusy || !this.hasItems;
    }

    get disableRefresh() {
        return this.isLoading || this.isBusy;
    }

    // ---- data -------------------------------------------------------------------------

    async loadOrder(showSpinner = true) {
        if (!this.orderId) {
            this.details = undefined;
            this.error = undefined;
            return;
        }
        // Row actions pass false: only the changed row shows a spinner, not the whole card.
        this.isLoading = showSpinner;
        try {
            this.details = await getOrderDetails({ orderId: this.orderId });
            this.error = undefined;
            this.syncLockState();
        } catch (error) {
            this.details = undefined;
            this.error = getErrorMessage(error);
        } finally {
            this.isLoading = false;
        }
    }

    /** Tells the products component when the lock state changed (e.g. locked by another user). */
    syncLockState() {
        if (
            this._lastKnownLocked !== undefined &&
            this._lastKnownLocked !== this.isLocked
        ) {
            this.publishUpdate();
        }
        this._lastKnownLocked = this.isLocked;
    }

    handleMessage(message) {
        if (
            !message ||
            message.origin === ORIGIN ||
            message.orderId !== this.orderId
        ) {
            return;
        }
        this.loadOrder();
    }

    async handleRefresh() {
        await this.loadOrder();
        // Also reloads the product list (new/changed products, quantities, lock state).
        this.publishUpdate(true);
    }

    // ---- actions ----------------------------------------------------------------------

    handleIncrease(event) {
        return this.changeItem(
            ITEM_ACTION.INCREASE,
            event.currentTarget.dataset.id
        );
    }

    handleDecrease(event) {
        return this.changeItem(
            ITEM_ACTION.DECREASE,
            event.currentTarget.dataset.id
        );
    }

    handleRemove(event) {
        return this.changeItem(
            ITEM_ACTION.REMOVE,
            event.currentTarget.dataset.id
        );
    }

    async changeItem(actionName, itemId) {
        const item = this.items.find((entry) => entry.id === itemId);
        if (this.isBusy || !item) {
            return;
        }
        this.isBusy = true;
        this.busyItemId = item.id;
        try {
            if (actionName === ITEM_ACTION.INCREASE) {
                await addProduct({
                    orderId: this.orderId,
                    product2Id: item.product2Id
                });
            } else if (actionName === ITEM_ACTION.DECREASE) {
                await decreaseQuantity({
                    orderId: this.orderId,
                    orderItemId: item.id
                });
            } else {
                await removeOrderItem({
                    orderId: this.orderId,
                    orderItemId: item.id
                });
                this.showToast(
                    MSG.REMOVED_TITLE,
                    MSG.removedMessage(item.name),
                    TOAST_VARIANT.SUCCESS
                );
            }
        } catch (error) {
            this.showToast(
                MSG.CHANGE_FAILED_TITLE,
                getErrorMessage(error),
                TOAST_VARIANT.ERROR
            );
        }
        await this.loadOrder(false);
        // Lets the product list refresh its "In Order" quantities (and lock state).
        this.publishUpdate();
        this.isBusy = false;
        this.busyItemId = undefined;
    }
    handleSendClick() {
        this.showSendConfirmation = true;
        this._focusModal = true;
    }

    renderedCallback() {
        // Moves the keyboard focus into the modal when it opens.
        if (this._focusModal && this.showSendConfirmation) {
            this._focusModal = false;
            const cancel = this.template.querySelector(MODAL_CANCEL_SELECTOR);
            if (cancel) {
                cancel.focus();
            }
        }
    }

    handleModalKeydown(event) {
        if (event.key === KEY_ESCAPE) {
            this.handleSendCancel();
        }
    }

    handleSendCancel() {
        this.showSendConfirmation = false;
    }

    async handleSendConfirm() {
        this.showSendConfirmation = false;
        this.isBusy = true;
        try {
            await sendOrder({ orderId: this.orderId });
            this.showToast(
                MSG.SENT_TITLE,
                MSG.SENT_MESSAGE,
                TOAST_VARIANT.SUCCESS
            );
        } catch (error) {
            this.showToast(
                MSG.SEND_FAILED_TITLE,
                getErrorMessage(error),
                TOAST_VARIANT.ERROR
            );
        } finally {
            this.isBusy = false;
        }
        await this.loadOrder();
        this.publishUpdate();
    }

    publishUpdate(isRefresh = false) {
        publish(this.messageContext, ORDER_UPDATED, {
            orderId: this.orderId,
            isLocked: this.isLocked,
            isRefresh,
            origin: ORIGIN
        });
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}

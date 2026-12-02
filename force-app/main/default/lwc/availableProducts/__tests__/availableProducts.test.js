import { createElement } from "lwc";
import AvailableProducts from "c/availableProducts";
import getAvailableProducts from "@salesforce/apex/OrderManagementController.getAvailableProducts";
import addProduct from "@salesforce/apex/OrderManagementController.addProduct";
import getProductQuantities from "@salesforce/apex/OrderManagementController.getProductQuantities";
import removeOneUnitOfProduct from "@salesforce/apex/OrderManagementController.removeOneUnitOfProduct";
import isOrderLocked from "@salesforce/apex/OrderManagementController.isOrderLocked";
import { publish } from "lightning/messageService";

jest.mock(
    "@salesforce/apex/OrderManagementController.getAvailableProducts",
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock(
    "@salesforce/apex/OrderManagementController.addProduct",
    () => ({ default: jest.fn() }),
    {
        virtual: true
    }
);
jest.mock(
    "@salesforce/apex/OrderManagementController.isOrderLocked",
    () => ({ default: jest.fn() }),
    {
        virtual: true
    }
);

jest.mock(
    "@salesforce/apex/OrderManagementController.getProductQuantities",
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock(
    "@salesforce/apex/OrderManagementController.removeOneUnitOfProduct",
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock(
    "lightning/platformShowToastEvent",
    () => ({
        ShowToastEvent: class extends CustomEvent {
            constructor(detail) {
                super("lightning__showtoast", {
                    detail,
                    bubbles: true,
                    composed: true
                });
            }
        }
    }),
    { virtual: true }
);
const ShowToastEventName = "lightning__showtoast";
const ORDER_ID = "801000000000001AAA";
const PAGE_1 = {
    products: [
        { product2Id: "01t000000000001AAA", name: "Alpha", listPrice: 10 },
        { product2Id: "01t000000000002AAA", name: "Beta", listPrice: 20 }
    ],
    hasMore: true
};
const PAGE_2 = {
    products: [
        { product2Id: "01t000000000003AAA", name: "Gamma", listPrice: 30 }
    ],
    hasMore: false
};

const flushPromises = () => {
    let chain = Promise.resolve();
    for (let i = 0; i < 20; i++) {
        chain = chain.then(() => undefined);
    }
    return chain;
};

async function createComponent(recordId) {
    const element = createElement("c-available-products", {
        is: AvailableProducts
    });
    if (recordId) {
        element.recordId = recordId;
    }
    document.body.appendChild(element);
    await flushPromises();
    return element;
}

const rowsOf = (element) =>
    Array.from(
        element.shadowRoot.querySelectorAll(".grid-row:not(.grid-head)")
    );
const buttons = (element, action) =>
    Array.from(
        element.shadowRoot.querySelectorAll(`button[data-action="${action}"]`)
    );
const counts = (element) =>
    Array.from(element.shadowRoot.querySelectorAll(".count")).map(
        (node) => node.textContent
    );
describe("c-available-products", () => {
    beforeEach(() => {
        getAvailableProducts.mockResolvedValue(PAGE_1);
        isOrderLocked.mockResolvedValue(false);
        addProduct.mockResolvedValue();
        removeOneUnitOfProduct.mockResolvedValue();
        getProductQuantities.mockResolvedValue({});
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it("loads the first chunk and disables Add when no order is given", async () => {
        const element = await createComponent();

        expect(getAvailableProducts).toHaveBeenCalledWith({
            lastName: null,
            lastId: null,
            pageSize: 50
        });
        expect(rowsOf(element)).toHaveLength(2);
        expect(buttons(element, "add").every((b) => b.disabled)).toBe(true);
    });

    it("enables Add when an order is given and it is not locked", async () => {
        const element = await createComponent(ORDER_ID);

        expect(isOrderLocked).toHaveBeenCalledWith({ orderId: ORDER_ID });
        expect(buttons(element, "add").every((b) => !b.disabled)).toBe(true);
    });

    it("keeps Add disabled for a locked order", async () => {
        isOrderLocked.mockResolvedValue(true);
        const element = await createComponent(ORDER_ID);

        expect(buttons(element, "add").every((b) => b.disabled)).toBe(true);
    });

    it("loads the next chunk after the last product when scrolling to the bottom", async () => {
        const element = await createComponent(ORDER_ID);
        getAvailableProducts.mockResolvedValue(PAGE_2);
        const list = element.shadowRoot.querySelector(".table-container");
        Object.defineProperty(list, "scrollHeight", { value: 1000 });
        Object.defineProperty(list, "clientHeight", { value: 500 });
        Object.defineProperty(list, "scrollTop", { value: 450 });

        list.dispatchEvent(new CustomEvent("scroll"));
        await flushPromises();

        expect(getAvailableProducts).toHaveBeenLastCalledWith({
            lastName: "Beta",
            lastId: "01t000000000002AAA",
            pageSize: 50
        });
        expect(rowsOf(element)).toHaveLength(3);
    });

    it("does not load more while the list is not scrolled to the bottom", async () => {
        const element = await createComponent(ORDER_ID);
        const list = element.shadowRoot.querySelector(".table-container");
        Object.defineProperty(list, "scrollHeight", { value: 1000 });
        Object.defineProperty(list, "clientHeight", { value: 500 });
        Object.defineProperty(list, "scrollTop", { value: 0 });

        list.dispatchEvent(new CustomEvent("scroll"));
        await flushPromises();

        expect(getAvailableProducts).toHaveBeenCalledTimes(1);
    });

    it("adds the product to the order and notifies the order component", async () => {
        const element = await createComponent(ORDER_ID);
        const toastHandler = jest.fn();
        element.addEventListener(ShowToastEventName, toastHandler);

        buttons(element, "add")[0].click();
        await flushPromises();

        expect(addProduct).toHaveBeenCalledWith({
            orderId: ORDER_ID,
            product2Id: "01t000000000001AAA"
        });
        expect(publish).toHaveBeenCalledWith(
            undefined,
            "OrderUpdated__c",
            expect.objectContaining({ orderId: ORDER_ID, isLocked: false })
        );
        expect(toastHandler.mock.calls[0][0].detail.variant).toBe("success");
    });

    it("shows the quantity, highlights added products and takes one unit off with minus", async () => {
        getProductQuantities.mockResolvedValue({ "01t000000000001AAA": 2 });
        const element = await createComponent(ORDER_ID);

        expect(counts(element)).toEqual(["2", "0"]);
        expect(buttons(element, "decrease").map((b) => b.disabled)).toEqual([
            false,
            true
        ]);
        expect(
            element.shadowRoot.querySelectorAll(".grid-row.row-added")
        ).toHaveLength(1);

        getProductQuantities.mockResolvedValue({ "01t000000000001AAA": 1 });
        buttons(element, "decrease")[0].click();
        await flushPromises();

        expect(removeOneUnitOfProduct).toHaveBeenCalledWith({
            orderId: ORDER_ID,
            product2Id: "01t000000000001AAA"
        });
        expect(counts(element)).toEqual(["1", "0"]);
    });

    it("shows an error toast when adding fails", async () => {
        addProduct.mockRejectedValue({ body: { message: "Order is locked" } });
        const element = await createComponent(ORDER_ID);
        const toastHandler = jest.fn();
        element.addEventListener(ShowToastEventName, toastHandler);

        buttons(element, "add")[0].click();
        await flushPromises();

        expect(toastHandler.mock.calls[0][0].detail.variant).toBe("error");
        expect(toastHandler.mock.calls[0][0].detail.message).toBe(
            "Order is locked"
        );
    });
    it("shows an error when products cannot be loaded", async () => {
        getAvailableProducts.mockRejectedValue({
            body: { message: "No access" }
        });
        const element = await createComponent(ORDER_ID);

        expect(element.shadowRoot.textContent).toContain("No access");
    });
});

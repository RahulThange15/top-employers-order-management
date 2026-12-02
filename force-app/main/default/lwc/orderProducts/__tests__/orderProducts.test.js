import { createElement } from "lwc";
import OrderProducts from "c/orderProducts";
import getOrderDetails from "@salesforce/apex/OrderManagementController.getOrderDetails";
import addProduct from "@salesforce/apex/OrderManagementController.addProduct";
import decreaseQuantity from "@salesforce/apex/OrderManagementController.decreaseQuantity";
import removeOrderItem from "@salesforce/apex/OrderManagementController.removeOrderItem";
import sendOrder from "@salesforce/apex/OrderManagementController.sendOrder";

jest.mock(
    "@salesforce/apex/OrderManagementController.getOrderDetails",
    () => ({ default: jest.fn() }),
    {
        virtual: true
    }
);
jest.mock(
    "@salesforce/apex/OrderManagementController.addProduct",
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock(
    "@salesforce/apex/OrderManagementController.decreaseQuantity",
    () => ({ default: jest.fn() }),
    { virtual: true }
);
jest.mock(
    "@salesforce/apex/OrderManagementController.removeOrderItem",
    () => ({ default: jest.fn() }),
    {
        virtual: true
    }
);
jest.mock(
    "@salesforce/apex/OrderManagementController.sendOrder",
    () => ({ default: jest.fn() }),
    {
        virtual: true
    }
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

function buildDetails(overrides = {}) {
    return {
        orderId: ORDER_ID,
        orderNumber: "00000100",
        accountName: "Acme",
        status: "Draft",
        orderType: null,
        isLocked: false,
        lockMessage: null,
        canSend: true,
        items: [
            {
                id: "802000000000001AAA",
                product2Id: "01t1",
                name: "Alpha",
                family: "Hardware",
                unitPrice: 10,
                quantity: 2
            },
            {
                id: "802000000000002AAA",
                product2Id: "01t2",
                name: "Beta",
                family: null,
                unitPrice: 5.5,
                quantity: 1
            }
        ],
        ...overrides
    };
}

const flushPromises = () => {
    let chain = Promise.resolve();
    for (let i = 0; i < 20; i++) {
        chain = chain.then(() => undefined);
    }
    return chain;
};

async function createComponent() {
    const element = createElement("c-order-products", { is: OrderProducts });
    element.recordId = ORDER_ID;
    document.body.appendChild(element);
    await flushPromises();
    return element;
}

const buttons = (element, action) =>
    Array.from(
        element.shadowRoot.querySelectorAll(`button[data-action="${action}"]`)
    );
const lineTotals = (element) =>
    Array.from(
        element.shadowRoot.querySelectorAll(
            ".line-total lightning-formatted-number"
        )
    ).map((n) => n.value);
// family subtotals and the order total
const numbers = (element) =>
    Array.from(
        element.shadowRoot.querySelectorAll(
            ".summary lightning-formatted-number"
        )
    ).map((n) => n.value);
const buttonLabels = (element) =>
    Array.from(element.shadowRoot.querySelectorAll("lightning-button")).map(
        (b) => b.label
    );

describe("c-order-products", () => {
    beforeEach(() => {
        getOrderDetails.mockResolvedValue(buildDetails());
        removeOrderItem.mockResolvedValue();
        decreaseQuantity.mockResolvedValue();
        addProduct.mockResolvedValue();
        sendOrder.mockResolvedValue();
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it("shows the order items with calculated total prices", async () => {
        const element = await createComponent();

        expect(getOrderDetails).toHaveBeenCalledWith({ orderId: ORDER_ID });
        expect(lineTotals(element)).toEqual([20, 5.5]);
    });

    it("calculates the subtotal per family and the order total in the component", async () => {
        const element = await createComponent();

        // family subtotals (Hardware, No Family), then the order total
        expect(numbers(element)).toEqual([20, 5.5, 25.5]);
        expect(element.shadowRoot.textContent).toContain("Hardware");
        expect(element.shadowRoot.textContent).toContain("No Family");
    });

    it("recalculates the totals when the order changes", async () => {
        const element = await createComponent();
        getOrderDetails.mockResolvedValue(
            buildDetails({ items: [buildDetails().items[0]] })
        );

        const idx = 1;
        buttons(element, "remove")[idx].click();
        await flushPromises();

        expect(removeOrderItem).toHaveBeenCalledWith({
            orderId: ORDER_ID,
            orderItemId: "802000000000002AAA"
        });
        expect(numbers(element)).toEqual([20, 20]);
    });

    it("decreases the quantity by one and only enables it above quantity 1", async () => {
        const element = await createComponent();
        // Alpha has quantity 2 (can be decreased), Beta has quantity 1 (use Remove)
        expect(buttons(element, "decrease").map((b) => b.disabled)).toEqual([
            false,
            true
        ]);
        getOrderDetails.mockResolvedValue(
            buildDetails({
                items: [{ ...buildDetails().items[0], quantity: 1 }]
            })
        );

        const idx = 0;
        buttons(element, "decrease")[idx].click();
        await flushPromises();

        expect(decreaseQuantity).toHaveBeenCalledWith({
            orderId: ORDER_ID,
            orderItemId: "802000000000001AAA"
        });
        expect(removeOrderItem).not.toHaveBeenCalled();
        expect(numbers(element)).toEqual([10, 10]);
    });

    it("increases the quantity by one with the plus button", async () => {
        const element = await createComponent();
        getOrderDetails.mockResolvedValue(
            buildDetails({
                items: [{ ...buildDetails().items[0], quantity: 3 }]
            })
        );

        const idx = 0;
        buttons(element, "increase")[idx].click();
        await flushPromises();

        expect(addProduct).toHaveBeenCalledWith({
            orderId: ORDER_ID,
            product2Id: "01t1"
        });
        expect(numbers(element)).toEqual([30, 30]);
    });
    it("shows an error toast when removing fails", async () => {
        removeOrderItem.mockRejectedValue({
            body: { message: "Already removed" }
        });
        const element = await createComponent();
        const toastHandler = jest.fn();
        element.addEventListener(ShowToastEventName, toastHandler);

        const idx = 1;
        buttons(element, "remove")[idx].click();
        await flushPromises();

        expect(toastHandler.mock.calls[0][0].detail.variant).toBe("error");
        expect(toastHandler.mock.calls[0][0].detail.message).toBe(
            "Already removed"
        );
    });

    it("disables removing and hides Send for a locked order", async () => {
        getOrderDetails.mockResolvedValue(
            buildDetails({
                isLocked: true,
                lockMessage: "This order was sent to the external API."
            })
        );
        const element = await createComponent();

        expect(buttons(element, "remove").every((b) => b.disabled)).toBe(true);
        expect(buttonLabels(element)).not.toContain("Send Order");
        expect(element.shadowRoot.textContent).toContain(
            "This order was sent to the external API."
        );
    });

    it("hides Send without the send permission", async () => {
        getOrderDetails.mockResolvedValue(buildDetails({ canSend: false }));
        const element = await createComponent();

        expect(buttonLabels(element)).not.toContain("Send Order");
    });

    it("asks for confirmation before sending the order", async () => {
        const element = await createComponent();
        const sendButton = Array.from(
            element.shadowRoot.querySelectorAll("lightning-button")
        ).find((b) => b.label === "Send Order");

        sendButton.click();
        await flushPromises();
        expect(sendOrder).not.toHaveBeenCalled();

        const confirm = Array.from(
            element.shadowRoot.querySelectorAll("lightning-button")
        ).find((b) => b.label === "Send and lock order");
        confirm.click();
        await flushPromises();

        expect(sendOrder).toHaveBeenCalledWith({ orderId: ORDER_ID });
    });

    it("shows the error when the order cannot be loaded", async () => {
        getOrderDetails.mockRejectedValue({
            body: { message: "The order was not found" }
        });
        const element = await createComponent();

        expect(element.shadowRoot.textContent).toContain(
            "The order was not found"
        );
        expect(element.shadowRoot.querySelector(".grid-head")).toBeNull();
    });
});

import { getErrorMessage } from "c/errorUtils";

describe("c-error-utils", () => {
    it("reads the Apex error body message", () => {
        expect(getErrorMessage({ body: { message: "Order is locked" } })).toBe(
            "Order is locked"
        );
    });

    it("joins an array of errors", () => {
        expect(
            getErrorMessage({ body: [{ message: "A" }, { message: "B" }] })
        ).toBe("A, B");
    });

    it("supports strings and JS errors", () => {
        expect(getErrorMessage("plain")).toBe("plain");
        expect(getErrorMessage(new Error("boom"))).toBe("boom");
    });

    it("falls back to a generic message", () => {
        expect(getErrorMessage(undefined)).toBe("Unknown error");
        expect(getErrorMessage({})).toBe("Unknown error");
    });
});

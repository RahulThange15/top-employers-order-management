import {
    calculateLineTotal,
    calculateFamilySubtotals,
    calculateOrderTotal
} from "c/orderCalculator";
import { NO_FAMILY } from "c/orderMgmtConstants";

describe("c-order-calculator", () => {
    it("calculates the line total (unit price x quantity)", () => {
        expect(calculateLineTotal({ unitPrice: 19.99, quantity: 3 })).toBe(
            59.97
        );
    });

    it("avoids floating point errors", () => {
        expect(
            calculateOrderTotal([
                { unitPrice: 0.1, quantity: 1 },
                { unitPrice: 0.2, quantity: 1 }
            ])
        ).toBe(0.3);
    });

    it("returns 0 for an empty or missing item list", () => {
        expect(calculateOrderTotal([])).toBe(0);
        expect(calculateOrderTotal(undefined)).toBe(0);
        expect(calculateFamilySubtotals([])).toEqual([]);
    });

    it('sums the subtotal per product family and puts "No Family" last', () => {
        const items = [
            { family: "Software", unitPrice: 100, quantity: 1 },
            { family: null, unitPrice: 5.5, quantity: 2 },
            { family: "Hardware", unitPrice: 10, quantity: 2 },
            { family: "Hardware", unitPrice: 20, quantity: 1 }
        ];

        expect(calculateFamilySubtotals(items)).toEqual([
            { family: "Hardware", subtotal: 40 },
            { family: "Software", subtotal: 100 },
            { family: NO_FAMILY, subtotal: 11 }
        ]);
        expect(calculateOrderTotal(items)).toBe(151);
    });
});

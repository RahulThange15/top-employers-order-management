/**
 * Order price calculations. Done in the browser (requirement) and kept free of any
 * LWC / Apex dependency so they are easy to unit test.
 * Amounts are summed in cents to avoid floating point errors (e.g. 0.1 + 0.2).
 */
import { NO_FAMILY, CENTS_PER_UNIT } from "c/orderMgmtConstants";

function toCents(unitPrice, quantity) {
    return Math.round(
        (Number(unitPrice) || 0) * (Number(quantity) || 0) * CENTS_PER_UNIT
    );
}

/** Total price of one order item (unit price x quantity), rounded to cents. */
export function calculateLineTotal(item) {
    return toCents(item.unitPrice, item.quantity) / CENTS_PER_UNIT;
}

/**
 * Subtotal per product family, sorted by family name with "No Family" last.
 * @param {Array<{family?: string, unitPrice: number, quantity: number}>} items
 * @returns {Array<{family: string, subtotal: number}>}
 */
export function calculateFamilySubtotals(items) {
    const centsByFamily = new Map();
    (items || []).forEach((item) => {
        const family = item.family || NO_FAMILY;
        centsByFamily.set(
            family,
            (centsByFamily.get(family) || 0) +
                toCents(item.unitPrice, item.quantity)
        );
    });
    return Array.from(centsByFamily.entries())
        .map(([family, cents]) => ({
            family,
            subtotal: cents / CENTS_PER_UNIT
        }))
        .sort((a, b) => {
            if (a.family === NO_FAMILY) return 1;
            if (b.family === NO_FAMILY) return -1;
            return a.family.localeCompare(b.family);
        });
}

/** Total price of the whole order. */
export function calculateOrderTotal(items) {
    return (
        (items || []).reduce(
            (sum, item) => sum + toCents(item.unitPrice, item.quantity),
            0
        ) / CENTS_PER_UNIT
    );
}

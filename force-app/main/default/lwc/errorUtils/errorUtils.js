import { UNKNOWN_ERROR } from "c/orderMgmtConstants";

/**
 * Converts the different error shapes returned by Apex / LDS / JS into one readable string.
 * @param {*} error error thrown by an imperative Apex call or a JS error
 * @returns {string}
 */
export function getErrorMessage(error) {
    if (!error) {
        return UNKNOWN_ERROR;
    }
    if (typeof error === "string") {
        return error;
    }
    const body = error.body;
    if (body) {
        if (Array.isArray(body)) {
            return body.map((e) => e.message).join(", ");
        }
        if (typeof body.message === "string") {
            return body.message;
        }
    }
    if (typeof error.message === "string") {
        return error.message;
    }
    return UNKNOWN_ERROR;
}

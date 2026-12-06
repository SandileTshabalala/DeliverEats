import api from "./api";
import type { PickedOption } from "../utils/menu";

export interface AdminPerson { id: string; name: string; email: string; phone: string | null }

export interface AdminOrderSummary {
    id: string;
    ref: string;
    created_at: string;
    status: string;
    total: string;
    delivery_fee: string | null;
    payment_status: string;
    payment_method: string | null;
    refund_due: boolean;
    items: number;
    restaurant: { id: string; name: string; phone: string | null } | null;
    customer: AdminPerson | null;
    driver: AdminPerson | null;
}

export interface AdminOrderPayment {
    id: string;
    method: string | null;
    provider: string | null;
    status: string;
    amount: string;
    reference: string | null;
    created_at: string;
    needs_refund: boolean;
    refund_reason: string | null;
    sandbox: boolean;
}

export interface AdminOrderDetail extends AdminOrderSummary {
    delivery_address: string | null;
    discount: string;
    promotion_title: string | null;
    promo_code: string | null;
    lines: { name: string; quantity: number; price: string; options: PickedOption[] }[];
    payments: AdminOrderPayment[];
    review: { rating: number; comment: string | null; created_at: string } | null;
}

export interface AdminOrderFilters {
    q?: string;
    status?: string;
    refund_due?: boolean;
    limit?: number;
    offset?: number;
}

export const adminOrders = {
    list: async (filters: AdminOrderFilters): Promise<{ total: number; orders: AdminOrderSummary[] }> => {
        const params = Object.fromEntries(Object.entries(filters).filter(([, v]) => v !== undefined && v !== '' && v !== false));
        return (await api.get("/admin/orders", { params })).data;
    },
    get: async (id: string): Promise<AdminOrderDetail> => (await api.get(`/admin/orders/${id}`)).data,
    cancel: async (id: string, reason: string): Promise<AdminOrderDetail> =>
        (await api.post(`/admin/orders/${id}/cancel`, { reason })).data,
};

import api from "./api";

export type PromotionKind = 'percent' | 'amount' | 'free_delivery';

export interface Promotion {
    id: string;
    title: string;
    kind: PromotionKind;
    value: string;
    /** null = applies by itself; otherwise customers type it */
    code: string | null;
    min_order: string | null;
    starts_on: string | null;   // YYYY-MM-DD, local
    ends_on: string | null;
    max_uses: number | null;
    once_per_customer: boolean;
    is_active: boolean;
    is_running: boolean;
    summary: string;
    uses: number;
}

export interface PromotionInput {
    title: string;
    kind: PromotionKind;
    value: number;
    code: string | null;
    min_order: number | null;
    starts_on: string | null;
    ends_on: string | null;
    max_uses: number | null;
    once_per_customer: boolean;
    is_active: boolean;
}

export const promotionsApi = {
    list: async (): Promise<Promotion[]> => (await api.get("/manage/promotions")).data,
    create: async (data: PromotionInput): Promise<Promotion> => (await api.post("/manage/promotions", data)).data,
    update: async (id: string, data: PromotionInput): Promise<Promotion> => (await api.put(`/manage/promotions/${id}`, data)).data,
    remove: async (id: string): Promise<{ message: string; deleted: boolean }> => (await api.delete(`/manage/promotions/${id}`)).data,
};

export const toInput = (p: Promotion): PromotionInput => ({
    title: p.title, kind: p.kind, value: Number(p.value), code: p.code, min_order: p.min_order ? Number(p.min_order) : null,
    starts_on: p.starts_on, ends_on: p.ends_on, max_uses: p.max_uses, once_per_customer: p.once_per_customer, is_active: p.is_active,
});

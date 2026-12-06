import api from './api';

export type RestaurantApplicationStatus = 'new' | 'in_review' | 'need_info' | 'approved' | 'declined';
export type ApplicationMenuSize = 'under_10' | '10_30' | 'over_30';

export interface RestaurantApplicationInput {
    restaurant_name: string;
    owner_name: string;
    owner_email: string;
    owner_phone: string;
    address: string;
    cuisine_type: string;
    menu_size: ApplicationMenuSize;
    has_delivery_drivers: boolean;
    description: string | null;
}

export interface RestaurantApplication extends RestaurantApplicationInput {
    id: string;
    status: RestaurantApplicationStatus;
    internal_notes: string | null;
    submitted_at: string;
    updated_at: string;
    reviewed_at: string | null;
}

export const restaurantApplications = {
    submit: async (data: RestaurantApplicationInput): Promise<RestaurantApplication> =>
        (await api.post('/restaurant-applications', data)).data,
    list: async (): Promise<RestaurantApplication[]> =>
        (await api.get('/admin/restaurant-applications')).data,
    update: async (id: string, data: { status?: RestaurantApplicationStatus; internal_notes?: string | null }): Promise<RestaurantApplication> =>
        (await api.patch(`/admin/restaurant-applications/${id}`, data)).data,
};

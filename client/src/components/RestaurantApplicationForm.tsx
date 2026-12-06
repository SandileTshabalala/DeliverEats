import { useEffect, useState, type FormEvent } from 'react';
import { createPortal } from 'react-dom';
import { ArrowRight, CheckCircle2, LoaderCircle, X } from 'lucide-react';
import { toast } from 'react-hot-toast';
import { APP_NAME } from '../config/brand';
import { restaurantApplications, type RestaurantApplicationInput } from '../services/restaurantApplications';

const emptyForm: RestaurantApplicationInput = {
    restaurant_name: '', owner_name: '', owner_email: '', owner_phone: '', address: '',
    cuisine_type: '', menu_size: 'under_10', has_delivery_drivers: false, description: '',
};

const field = 'w-full rounded-xl border border-gray-800 bg-gray-950 px-4 py-3 text-white outline-none placeholder:text-gray-600 focus:border-brand-500';
const label = 'mb-1.5 block text-xs font-bold uppercase tracking-wider text-gray-400';

const RestaurantApplicationForm = ({ isOpen, onClose }: { isOpen: boolean; onClose: () => void }) => {
    const [form, setForm] = useState(emptyForm);
    const [submitting, setSubmitting] = useState(false);
    const [submitted, setSubmitted] = useState(false);

    useEffect(() => {
        if (!isOpen) return;
        const previousOverflow = document.body.style.overflow;
        document.body.style.overflow = 'hidden';
        const onKeyDown = (event: KeyboardEvent) => { if (event.key === 'Escape') onClose(); };
        window.addEventListener('keydown', onKeyDown);
        return () => {
            document.body.style.overflow = previousOverflow;
            window.removeEventListener('keydown', onKeyDown);
        };
    }, [isOpen, onClose]);

    const submit = async (event: FormEvent<HTMLFormElement>) => {
        event.preventDefault();
        setSubmitting(true);
        try {
            await restaurantApplications.submit({ ...form, description: form.description?.trim() || null });
            setSubmitted(true);
            toast.success('Application sent for review');
        } catch (error: any) {
            const detail = error.response?.data?.detail;
            toast.error(typeof detail === 'string' ? detail : 'Could not send your application. Please try again.');
        } finally {
            setSubmitting(false);
        }
    };

    if (!isOpen) return null;

    return createPortal(
        <div className="fixed inset-0 z-[100] flex items-center justify-center overflow-y-auto bg-black/75 p-4 backdrop-blur-sm" onMouseDown={event => { if (event.target === event.currentTarget) onClose(); }}>
            <section role="dialog" aria-modal="true" aria-labelledby="restaurant-application-title" className="my-auto max-h-[calc(100vh-2rem)] w-full max-w-3xl overflow-y-auto rounded-3xl border border-gray-700 bg-gray-900 p-6 shadow-2xl sm:p-8">
                <div className="mb-6 flex items-start justify-between gap-4">
                    <div className="max-w-2xl">
                        <h3 id="restaurant-application-title" className="text-2xl font-black text-white">{submitted ? 'Application sent' : `Apply to join ${APP_NAME}`}</h3>
                        {!submitted && <p className="mt-2 text-sm leading-relaxed text-gray-400">Tell us a little about your restaurant. We’ll review your details and contact you before any account is created.</p>}
                    </div>
                    <button type="button" onClick={onClose} aria-label="Close application form" className="shrink-0 rounded-xl p-2 text-gray-400 hover:bg-gray-800 hover:text-white"><X size={20} /></button>
                </div>
            {submitted ? (
                <div className="mx-auto max-w-xl py-8 text-center">
                    <CheckCircle2 size={44} className="mx-auto text-brand-400" />
                    <p className="mt-3 text-gray-400">Thanks for your interest. We’ll review your details and contact you. This request does not create an account or list your restaurant.</p>
                    <button type="button" onClick={() => { setForm(emptyForm); setSubmitted(false); }} className="mt-6 text-sm font-bold text-brand-400 hover:text-brand-300">Submit another application</button>
                </div>
            ) : (
                <>
                    <form onSubmit={submit} className="grid grid-cols-1 gap-5 md:grid-cols-2">
                        <div>
                            <label className={label} htmlFor="application-restaurant">Restaurant name</label>
                            <input id="application-restaurant" required minLength={2} maxLength={120} autoComplete="organization" className={field} value={form.restaurant_name} onChange={e => setForm({ ...form, restaurant_name: e.target.value })} />
                        </div>
                        <div>
                            <label className={label} htmlFor="application-owner">Your name</label>
                            <input id="application-owner" required minLength={2} maxLength={120} autoComplete="name" className={field} value={form.owner_name} onChange={e => setForm({ ...form, owner_name: e.target.value })} />
                        </div>
                        <div>
                            <label className={label} htmlFor="application-email">Email</label>
                            <input id="application-email" required type="email" maxLength={254} autoComplete="email" className={field} value={form.owner_email} onChange={e => setForm({ ...form, owner_email: e.target.value })} />
                        </div>
                        <div>
                            <label className={label} htmlFor="application-phone">Phone number</label>
                            <input id="application-phone" required type="tel" minLength={7} maxLength={30} autoComplete="tel" className={field} placeholder="072 123 4567" value={form.owner_phone} onChange={e => setForm({ ...form, owner_phone: e.target.value })} />
                        </div>
                        <div>
                            <label className={label} htmlFor="application-address">Restaurant address or area</label>
                            <input id="application-address" required minLength={5} maxLength={300} autoComplete="street-address" className={field} placeholder="Street, suburb, town" value={form.address} onChange={e => setForm({ ...form, address: e.target.value })} />
                        </div>
                        <div>
                            <label className={label} htmlFor="application-cuisine">What food do you serve?</label>
                            <input id="application-cuisine" required minLength={2} maxLength={80} className={field} placeholder="Kota, shisanyama, pizza..." value={form.cuisine_type} onChange={e => setForm({ ...form, cuisine_type: e.target.value })} />
                        </div>
                        <div>
                            <label className={label} htmlFor="application-menu-size">Approximate menu size</label>
                            <select id="application-menu-size" className={field} value={form.menu_size} onChange={e => setForm({ ...form, menu_size: e.target.value as RestaurantApplicationInput['menu_size'] })}>
                                <option value="under_10">Under 10 items</option>
                                <option value="10_30">10–30 items</option>
                                <option value="over_30">More than 30 items</option>
                            </select>
                        </div>
                        <fieldset>
                            <legend className={label}>Do you have your own delivery drivers?</legend>
                            <div className="flex gap-5 pt-2 text-sm text-gray-300">
                                <label className="flex items-center gap-2"><input type="radio" name="has_delivery_drivers" checked={form.has_delivery_drivers} onChange={() => setForm({ ...form, has_delivery_drivers: true })} className="accent-brand-500" /> Yes</label>
                                <label className="flex items-center gap-2"><input type="radio" name="has_delivery_drivers" checked={!form.has_delivery_drivers} onChange={() => setForm({ ...form, has_delivery_drivers: false })} className="accent-brand-500" /> No</label>
                            </div>
                        </fieldset>
                        <div className="md:col-span-2">
                            <label className={label} htmlFor="application-description">Anything else we should know? <span className="normal-case font-medium text-gray-600">(optional)</span></label>
                            <textarea id="application-description" maxLength={1000} rows={3} className={`${field} resize-y`} placeholder="A short introduction to your restaurant..." value={form.description ?? ''} onChange={e => setForm({ ...form, description: e.target.value })} />
                        </div>
                        <div className="md:col-span-2 flex flex-col gap-4 border-t border-gray-800 pt-5 sm:flex-row sm:items-center sm:justify-between">
                            <p className="max-w-xl text-xs leading-relaxed text-gray-500">We use these details to review your application and contact you about joining. Applying does not create a restaurant account.</p>
                            <button type="submit" disabled={submitting} className="inline-flex shrink-0 items-center justify-center gap-2 rounded-xl bg-brand-600 px-6 py-3 font-bold text-white transition-colors hover:bg-brand-500 disabled:cursor-not-allowed disabled:opacity-60">
                                {submitting ? <><LoaderCircle size={17} className="animate-spin" /> Sending...</> : <>Send application <ArrowRight size={17} /></>}
                            </button>
                        </div>
                    </form>
                </>
            )}
            </section>
        </div>,
        document.body,
    );
};

export default RestaurantApplicationForm;

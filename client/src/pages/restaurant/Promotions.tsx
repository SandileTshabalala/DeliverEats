import { useCallback, useEffect, useState } from 'react';
import { BadgePercent, Pencil, Plus, Ticket, Trash2, X } from 'lucide-react';
import { toast } from 'react-hot-toast';
import { clsx } from 'clsx';
import { errorMessage } from '../../services/billing';
import { promotionsApi, toInput, type Promotion, type PromotionInput, type PromotionKind } from '../../services/promotions';

const EMPTY: PromotionInput = {
    title: '', kind: 'percent', value: 10, code: null, min_order: null, starts_on: null, ends_on: null,
    max_uses: null, once_per_customer: false, is_active: true,
};

const KINDS: { id: PromotionKind; label: string }[] = [
    { id: 'percent', label: '% off' },
    { id: 'amount', label: 'Rands off' },
    { id: 'free_delivery', label: 'Free delivery' },
];

const field = 'w-full bg-gray-950 border border-gray-800 rounded-xl px-3 py-2.5 text-white outline-none focus:ring-1 focus:ring-brand-500 placeholder-gray-600';
const label = 'block text-xs font-bold text-gray-500 uppercase tracking-widest mb-1.5';
const day = (iso: string | null) => (iso ? new Date(`${iso}T00:00:00`).toLocaleDateString('en-ZA', { day: 'numeric', month: 'short' }) : '');

/** Where a deal stands right now, in words. */
const state = (p: Promotion) => {
    if (!p.is_active) return { text: 'Off', style: 'bg-gray-800 text-gray-400 border-gray-700' };
    if (p.is_running && !(p.max_uses != null && p.uses >= p.max_uses)) return { text: 'Running', style: 'bg-green-500/10 text-green-600 border-green-500/25' };
    if (p.max_uses != null && p.uses >= p.max_uses) return { text: 'Used up', style: 'bg-gray-800 text-gray-400 border-gray-700' };
    const today = new Date().toISOString().slice(0, 10);
    if (p.starts_on && p.starts_on > today) return { text: `Starts ${day(p.starts_on)}`, style: 'bg-blue-500/10 text-blue-500 border-blue-500/20' };
    return { text: 'Ended', style: 'bg-gray-800 text-gray-400 border-gray-700' };
};

const PromotionForm = ({ initial, onClose, onSaved }: { initial: Promotion | null; onClose: () => void; onSaved: () => void }) => {
    const [form, setForm] = useState<PromotionInput>(initial ? toInput(initial) : EMPTY);
    const [withCode, setWithCode] = useState(!!initial?.code);
    const [saving, setSaving] = useState(false);
    const set = (changes: Partial<PromotionInput>) => setForm(f => ({ ...f, ...changes }));

    const save = async (event: React.FormEvent) => {
        event.preventDefault();
        if (withCode && !form.code?.trim()) return toast.error('Type the code customers will enter, e.g. KASI20');
        setSaving(true);
        const data = { ...form, code: withCode ? form.code : null, value: form.kind === 'free_delivery' ? 0 : form.value };
        try {
            if (initial) await promotionsApi.update(initial.id, data);
            else await promotionsApi.create(data);
            toast.success(initial ? 'Promotion saved' : 'Promotion created');
            onSaved();
            onClose();
        } catch (error) {
            toast.error(errorMessage(error, 'Could not save the promotion'));
        } finally {
            setSaving(false);
        }
    };

    return (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-4 bg-black/60" onClick={onClose}>
            <form onSubmit={save} onClick={e => e.stopPropagation()} role="dialog" aria-modal="true" aria-label="Promotion"
                className="w-full max-w-lg max-h-[92vh] overflow-y-auto bg-gray-900 border border-gray-800 rounded-3xl p-6 space-y-5">
                <div className="flex items-center justify-between">
                    <h2 className="text-xl font-bold text-white">{initial ? 'Edit promotion' : 'New promotion'}</h2>
                    <button type="button" onClick={onClose} aria-label="Close" className="p-2 text-gray-400 hover:text-white"><X size={20} /></button>
                </div>

                <div>
                    <label htmlFor="promo-title" className={label}>Name customers see</label>
                    <input id="promo-title" required maxLength={80} className={field} value={form.title}
                        onChange={e => set({ title: e.target.value })} placeholder="e.g. Weekend special" />
                </div>

                <div>
                    <span className={label}>Discount</span>
                    <div className="grid grid-cols-3 gap-2">
                        {KINDS.map(kind => (
                            <button key={kind.id} type="button" onClick={() => set({ kind: kind.id, value: kind.id === 'percent' ? 10 : kind.id === 'amount' ? 20 : 0 })}
                                className={clsx('py-2.5 rounded-xl border text-sm font-bold',
                                    form.kind === kind.id ? 'bg-brand-600 border-brand-600 text-white' : 'border-gray-800 text-gray-400 hover:border-gray-600')}>
                                {kind.label}
                            </button>
                        ))}
                    </div>
                    {form.kind !== 'free_delivery' && (
                        <div className="relative mt-2">
                            <span className="absolute left-3 top-1/2 -translate-y-1/2 text-gray-500 text-sm">{form.kind === 'percent' ? '%' : 'R'}</span>
                            <input aria-label={form.kind === 'percent' ? 'Percent off' : 'Rands off'} type="number" required
                                min={form.kind === 'percent' ? 1 : 1} max={form.kind === 'percent' ? 90 : 10000} step={form.kind === 'percent' ? 1 : 0.5}
                                className={`${field} pl-8`} value={form.value} onChange={e => set({ value: Number(e.target.value) })} />
                        </div>
                    )}
                    <p className="text-xs text-gray-600 mt-1.5">
                        {form.kind === 'free_delivery' ? 'Customers pay no delivery fee.' : 'Taken off the food. The discount comes out of your takings.'}
                    </p>
                </div>

                <div>
                    <span className={label}>How customers get it</span>
                    <div className="grid grid-cols-2 gap-2">
                        <button type="button" onClick={() => setWithCode(false)}
                            className={clsx('py-2.5 rounded-xl border text-sm font-bold', !withCode ? 'bg-brand-600 border-brand-600 text-white' : 'border-gray-800 text-gray-400')}>
                            Automatically
                        </button>
                        <button type="button" onClick={() => setWithCode(true)}
                            className={clsx('py-2.5 rounded-xl border text-sm font-bold', withCode ? 'bg-brand-600 border-brand-600 text-white' : 'border-gray-800 text-gray-400')}>
                            With a code
                        </button>
                    </div>
                    {withCode ? (
                        <input aria-label="Promo code" maxLength={20} className={`${field} mt-2 uppercase font-mono`} value={form.code ?? ''}
                            onChange={e => set({ code: e.target.value.toUpperCase().replace(/[^A-Z0-9]/g, '') })} placeholder="e.g. KASI20" />
                    ) : (
                        <p className="text-xs text-gray-600 mt-1.5">Shown on your restaurant card and taken off every order that qualifies.</p>
                    )}
                </div>

                <div className="grid grid-cols-2 gap-3">
                    <div>
                        <label htmlFor="promo-start" className={label}>Starts</label>
                        <input id="promo-start" type="date" className={field} value={form.starts_on ?? ''} onChange={e => set({ starts_on: e.target.value || null })} />
                    </div>
                    <div>
                        <label htmlFor="promo-end" className={label}>Ends (last day)</label>
                        <input id="promo-end" type="date" className={field} value={form.ends_on ?? ''} min={form.starts_on ?? undefined} onChange={e => set({ ends_on: e.target.value || null })} />
                    </div>
                </div>
                <p className="text-xs text-gray-600 -mt-3">Leave empty to start now and keep running until you switch it off.</p>

                <div className="grid grid-cols-2 gap-3">
                    <div>
                        <label htmlFor="promo-min" className={label}>Minimum order (R)</label>
                        <input id="promo-min" type="number" min={0} step={1} className={field} value={form.min_order ?? ''} placeholder="None"
                            onChange={e => set({ min_order: e.target.value === '' ? null : Number(e.target.value) })} />
                    </div>
                    <div>
                        <label htmlFor="promo-max" className={label}>Limit (orders)</label>
                        <input id="promo-max" type="number" min={1} step={1} className={field} value={form.max_uses ?? ''} placeholder="No limit"
                            onChange={e => set({ max_uses: e.target.value === '' ? null : Number(e.target.value) })} />
                    </div>
                </div>

                <label className="flex items-center gap-3 text-sm text-gray-300 cursor-pointer">
                    <input type="checkbox" checked={form.once_per_customer} onChange={e => set({ once_per_customer: e.target.checked })} className="w-5 h-5 accent-brand-600" />
                    Once per customer
                </label>

                <div className="flex gap-3 pt-2">
                    <button type="button" onClick={onClose} className="flex-1 py-3 rounded-2xl bg-gray-800 hover:bg-gray-700 text-white font-bold">Cancel</button>
                    <button type="submit" disabled={saving} className="flex-1 py-3 rounded-2xl bg-brand-600 hover:bg-brand-500 disabled:opacity-50 text-white font-bold">
                        {saving ? 'Saving…' : initial ? 'Save' : 'Create promotion'}
                    </button>
                </div>
            </form>
        </div>
    );
};

const Promotions = () => {
    const [list, setList] = useState<Promotion[]>([]);
    const [loading, setLoading] = useState(true);
    const [editing, setEditing] = useState<Promotion | null | 'new'>(null);

    const load = useCallback(async () => {
        try {
            setList(await promotionsApi.list());
        } catch (error) {
            toast.error(errorMessage(error, 'Could not load your promotions'));
        } finally {
            setLoading(false);
        }
    }, []);
    useEffect(() => { load(); }, [load]);

    const toggle = async (p: Promotion) => {
        try {
            await promotionsApi.update(p.id, { ...toInput(p), is_active: !p.is_active });
            toast.success(p.is_active ? 'Promotion switched off' : 'Promotion switched on');
            load();
        } catch (error) {
            toast.error(errorMessage(error, 'Could not change the promotion'));
        }
    };

    const remove = async (p: Promotion) => {
        if (!window.confirm(`Delete "${p.title}"?`)) return;
        try {
            const result = await promotionsApi.remove(p.id);
            toast.success(result.message);
            load();
        } catch (error) {
            toast.error(errorMessage(error, 'Could not delete the promotion'));
        }
    };

    return (
        <div className="space-y-8 animate-in fade-in duration-500">
            <div className="flex flex-col md:flex-row md:items-center justify-between gap-4">
                <div>
                    <h1 className="text-3xl font-bold text-white tracking-tight">Promotions</h1>
                    <p className="text-gray-400 mt-1">Deals to bring customers in. Discounts come out of your takings.</p>
                </div>
                <button onClick={() => setEditing('new')}
                    className="flex items-center gap-2 px-6 py-3 bg-brand-600 hover:bg-brand-500 text-white font-bold rounded-2xl shadow-xl shadow-brand-600/20 self-start md:self-auto">
                    <Plus size={20} /> New promotion
                </button>
            </div>

            {loading ? (
                <div className="grid gap-4">{[1, 2].map(i => <div key={i} className="h-28 rounded-3xl bg-gray-900/40 border border-gray-800 animate-pulse" />)}</div>
            ) : list.length === 0 ? (
                <div className="p-14 text-center bg-gray-900/40 border border-gray-800 rounded-3xl border-dashed space-y-2">
                    <BadgePercent size={44} className="text-gray-700 mx-auto" />
                    <p className="text-gray-300 font-bold">No promotions yet</p>
                    <p className="text-sm text-gray-500 max-w-md mx-auto">
                        Try "10% off this weekend", "R20 off orders over R150", or free delivery for a code you share on WhatsApp.
                    </p>
                </div>
            ) : (
                <ul className="grid gap-4">
                    {list.map(p => {
                        const status = state(p);
                        return (
                            <li key={p.id} className={clsx('p-5 bg-gray-900/40 border rounded-3xl flex flex-col sm:flex-row sm:items-center gap-4',
                                p.is_active ? 'border-gray-800' : 'border-gray-800 opacity-70')}>
                                <div className="flex-1 min-w-0 space-y-1.5">
                                    <div className="flex flex-wrap items-center gap-2">
                                        <p className="text-lg font-bold text-white">{p.title}</p>
                                        <span className={clsx('px-2 py-0.5 rounded-md border text-[10px] font-bold uppercase tracking-widest', status.style)}>{status.text}</span>
                                    </div>
                                    <p className="text-brand-500 font-bold">{p.summary}</p>
                                    <div className="flex flex-wrap items-center gap-x-4 gap-y-1 text-xs text-gray-500">
                                        {p.code
                                            ? <span className="flex items-center gap-1"><Ticket size={13} /> Code <span className="font-mono font-bold text-gray-300 select-all">{p.code}</span></span>
                                            : <span>Automatic</span>}
                                        {(p.starts_on || p.ends_on) && <span>{p.starts_on ? day(p.starts_on) : 'Now'} – {p.ends_on ? day(p.ends_on) : 'until switched off'}</span>}
                                        <span>Used {p.uses}{p.max_uses != null ? ` of ${p.max_uses}` : ''} time{p.uses === 1 ? '' : 's'}</span>
                                        {p.once_per_customer && <span>Once per customer</span>}
                                    </div>
                                </div>
                                <div className="flex items-center gap-2 self-end sm:self-auto">
                                    <button type="button" role="switch" aria-checked={p.is_active} aria-label={`${p.title} on or off`} onClick={() => toggle(p)}
                                        className={clsx('relative w-12 h-7 rounded-full transition-colors', p.is_active ? 'bg-green-500' : 'bg-gray-700')}>
                                        <span style={{ background: '#ffffff' }} className={clsx('absolute top-1 left-1 w-5 h-5 rounded-full shadow transition-transform', p.is_active && 'translate-x-5')} />
                                    </button>
                                    <button onClick={() => setEditing(p)} aria-label={`Edit ${p.title}`} className="p-2.5 bg-gray-800 text-gray-400 hover:text-white rounded-xl"><Pencil size={17} /></button>
                                    <button onClick={() => remove(p)} aria-label={`Delete ${p.title}`} className="p-2.5 bg-gray-800 text-gray-400 hover:text-red-500 rounded-xl"><Trash2 size={17} /></button>
                                </div>
                            </li>
                        );
                    })}
                </ul>
            )}

            {editing && <PromotionForm initial={editing === 'new' ? null : editing} onClose={() => setEditing(null)} onSaved={load} />}
        </div>
    );
};

export default Promotions;

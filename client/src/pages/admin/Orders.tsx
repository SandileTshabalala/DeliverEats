import { useCallback, useEffect, useRef, useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import { AlertTriangle, Mail, Phone, Search, ShoppingBag, Star, X } from 'lucide-react';
import { toast } from 'react-hot-toast';
import { clsx } from 'clsx';
import { formatRand } from '../../context/CartContext';
import { InvoiceButton } from '../../components/ReportControls';
import { errorMessage } from '../../services/billing';
import { formatPhone } from '../../services/orders';
import { adminOrders, type AdminOrderDetail, type AdminOrderSummary, type AdminPerson } from '../../services/adminOrders';
import { ORDER_STATUS, orderStatus, when } from '../../utils/orderDisplay';
import { describePicks } from '../../utils/menu';

const PAGE = 50;
// Orders that can still be called off (on the way or finished cannot)
const CANCELLABLE = ['pending', 'accepted', 'preparing', 'waiting_for_driver', 'ready'];

const PAYMENT_LABEL: Record<string, string> = {
    completed: 'Paid', pay_on_delivery: 'Pay on delivery', pending: 'Awaiting payment', failed: 'Payment failed', unpaid: 'Not paid',
};
const REFUND_REASON: Record<string, string> = {
    order_cancelled: 'order cancelled after paying', no_driver: 'no driver came in time',
    paid_after_cancel: 'paid after the order was cancelled', paid_twice: 'paid twice',
};

const StatusPill = ({ status }: { status: string }) => (
    <span className={clsx('px-2 py-0.5 rounded-md border text-[10px] font-bold uppercase tracking-widest whitespace-nowrap', orderStatus(status).style)}>
        {orderStatus(status).label}
    </span>
);

const Contact = ({ title, person, extra }: { title: string; person: Pick<AdminPerson, 'name' | 'phone'> & { email?: string } | null; extra?: string }) => (
    <div className="p-4 rounded-2xl bg-gray-950 border border-gray-800 space-y-1 min-w-0">
        <p className="text-[10px] font-bold uppercase tracking-widest text-gray-500">{title}</p>
        {person ? (
            <>
                <p className="font-bold text-white truncate">{person.name || '-'}</p>
                {person.phone && (
                    <p className="text-sm text-gray-300 flex items-center gap-1.5 select-all"><Phone size={13} className="text-brand-500 shrink-0" />{formatPhone(person.phone)}</p>
                )}
                {person.email && (
                    <p className="text-sm text-gray-400 flex items-center gap-1.5 min-w-0"><Mail size={13} className="text-brand-500 shrink-0" /><span className="truncate select-all">{person.email}</span></p>
                )}
                {extra && <p className="text-xs text-gray-500">{extra}</p>}
            </>
        ) : <p className="text-sm text-gray-500">None yet</p>}
    </div>
);

/** Everything about one order, with cancel and invoice. */
const OrderPanel = ({ id, onClose, onChanged }: { id: string; onClose: () => void; onChanged: (order: AdminOrderDetail) => void }) => {
    const [order, setOrder] = useState<AdminOrderDetail | null>(null);
    const [reason, setReason] = useState('');
    const [cancelling, setCancelling] = useState(false);
    const [asking, setAsking] = useState(false);

    useEffect(() => {
        setOrder(null);
        adminOrders.get(id).then(setOrder).catch(error => toast.error(errorMessage(error, 'Could not load the order')));
        const onKey = (event: KeyboardEvent) => { if (event.key === 'Escape') onClose(); };
        window.addEventListener('keydown', onKey);
        return () => window.removeEventListener('keydown', onKey);
    }, [id, onClose]);

    const cancel = async () => {
        if (!order || reason.trim().length < 3) return;
        setCancelling(true);
        try {
            const updated = await adminOrders.cancel(order.id, reason.trim());
            setOrder(updated);
            onChanged(updated);
            setAsking(false);
            toast.success(updated.refund_due ? 'Order cancelled. The restaurant was asked to refund the customer.' : 'Order cancelled');
        } catch (error) {
            toast.error(errorMessage(error, 'Could not cancel the order'));
        } finally {
            setCancelling(false);
        }
    };

    return (
        <div className="fixed inset-0 z-50 flex justify-end bg-black/60" onClick={onClose}>
            <aside role="dialog" aria-modal="true" aria-label="Order details" onClick={event => event.stopPropagation()}
                className="w-full max-w-xl h-full bg-gray-900 border-l border-gray-800 overflow-y-auto animate-in slide-in-from-right duration-200">
                <div className="sticky top-0 z-10 bg-gray-900/95 backdrop-blur border-b border-gray-800 px-6 py-4 flex items-center justify-between gap-3">
                    <div className="min-w-0">
                        <p className="text-lg font-bold text-white">Order <span className="font-mono">#{order?.ref ?? '…'}</span></p>
                        {order && <p className="text-xs text-gray-500">{when(order.created_at)}</p>}
                    </div>
                    <div className="flex items-center gap-2">
                        {order && <StatusPill status={order.status} />}
                        <button onClick={onClose} aria-label="Close" className="p-2 text-gray-400 hover:text-white rounded-full"><X size={20} /></button>
                    </div>
                </div>

                {!order ? (
                    <div className="p-6 space-y-3">{[1, 2, 3].map(i => <div key={i} className="h-20 rounded-2xl bg-gray-800/50 animate-pulse" />)}</div>
                ) : (
                    <div className="p-6 space-y-6">
                        {order.refund_due && (
                            <p className="p-4 rounded-2xl bg-red-500/10 border border-red-500/20 text-sm text-red-500 flex gap-2">
                                <AlertTriangle size={16} className="shrink-0 mt-0.5" />
                                <span><strong>Refund due.</strong> The restaurant was asked to refund the customer from its own payment account (reference below).</span>
                            </p>
                        )}

                        <div className="grid sm:grid-cols-2 gap-3">
                            <Contact title="Customer" person={order.customer} />
                            <Contact title="Restaurant" person={order.restaurant ? { name: order.restaurant.name, phone: order.restaurant.phone } : null} />
                            <Contact title="Driver" person={order.driver} />
                            <div className="p-4 rounded-2xl bg-gray-950 border border-gray-800 space-y-1">
                                <p className="text-[10px] font-bold uppercase tracking-widest text-gray-500">Deliver to</p>
                                <p className="text-sm text-gray-300">{order.delivery_address || 'No address on this order'}</p>
                            </div>
                        </div>

                        <section className="space-y-2">
                            <h3 className="text-xs font-bold uppercase tracking-widest text-gray-500">Items</h3>
                            <ul className="divide-y divide-gray-800 rounded-2xl border border-gray-800 bg-gray-950">
                                {order.lines.map((line, index) => (
                                    <li key={index} className="flex justify-between gap-3 px-4 py-3 text-sm">
                                        <span className="text-gray-300">
                                            <span className="text-brand-500 font-bold mr-2">{line.quantity}x</span>{line.name}
                                            {line.options.length > 0 && <span className="block pl-7 text-xs text-gray-500">{describePicks(line.options)}</span>}
                                        </span>
                                        <span className="font-bold text-white whitespace-nowrap">{formatRand(Number(line.price) * line.quantity)}</span>
                                    </li>
                                ))}
                                {Number(order.discount) > 0 && (
                                    <li className="flex justify-between px-4 py-3 text-sm text-green-500 font-bold">
                                        <span>{order.promotion_title || 'Discount'}{order.promo_code ? ` (code ${order.promo_code})` : ''}</span>
                                        <span>-{formatRand(order.discount)}</span>
                                    </li>
                                )}
                                <li className="flex justify-between px-4 py-3 text-sm text-gray-400">
                                    <span>Delivery</span><span>{formatRand(order.delivery_fee ?? 0)}</span>
                                </li>
                                <li className="flex justify-between px-4 py-3 font-bold text-white">
                                    <span>Total</span><span>{formatRand(order.total)}</span>
                                </li>
                            </ul>
                        </section>

                        <section className="space-y-2">
                            <h3 className="text-xs font-bold uppercase tracking-widest text-gray-500">
                                Payment · {PAYMENT_LABEL[order.payment_status] ?? order.payment_status}
                            </h3>
                            {order.payments.length === 0 ? (
                                <p className="text-sm text-gray-500">No payment was started for this order.</p>
                            ) : (
                                <ul className="space-y-2">
                                    {order.payments.map(payment => (
                                        <li key={payment.id} className={clsx('p-4 rounded-2xl border text-sm space-y-1',
                                            payment.needs_refund ? 'border-red-500/30 bg-red-500/5' : 'border-gray-800 bg-gray-950')}>
                                            <div className="flex justify-between gap-3">
                                                <span className="font-bold text-white">{payment.method ?? payment.provider ?? 'Payment'}{payment.sandbox && <span className="ml-2 text-xs text-yellow-500">(test)</span>}</span>
                                                <span className="font-bold text-white">{formatRand(payment.amount)}</span>
                                            </div>
                                            <p className="text-gray-400">
                                                {payment.status} · {when(payment.created_at)}
                                                {payment.reference && <> · ref <span className="font-mono text-gray-300 select-all">{payment.reference}</span></>}
                                            </p>
                                            {payment.needs_refund && (
                                                <p className="text-red-500 font-bold">Refund needed{payment.refund_reason ? `: ${REFUND_REASON[payment.refund_reason] ?? payment.refund_reason}` : ''}</p>
                                            )}
                                        </li>
                                    ))}
                                </ul>
                            )}
                        </section>

                        {order.review && (
                            <section className="space-y-2">
                                <h3 className="text-xs font-bold uppercase tracking-widest text-gray-500">Customer's rating</h3>
                                <div className="p-4 rounded-2xl border border-gray-800 bg-gray-950 text-sm">
                                    <p className="flex items-center gap-1 text-yellow-500 font-bold"><Star size={14} className="fill-yellow-500" /> {order.review.rating} / 5</p>
                                    {order.review.comment && <p className="text-gray-300 mt-1">“{order.review.comment}”</p>}
                                </div>
                            </section>
                        )}

                        <section className="flex flex-wrap items-center gap-3 pt-2 border-t border-gray-800">
                            <InvoiceButton path={`/admin/orders/${order.id}/invoice.pdf`} fallbackName={`invoice-${order.ref}.pdf`} label="Invoice" />
                            {CANCELLABLE.includes(order.status) && !asking && (
                                <button onClick={() => setAsking(true)} className="px-4 py-2.5 rounded-xl text-sm font-bold text-red-500 hover:bg-red-500/10">
                                    Cancel order
                                </button>
                            )}
                        </section>
                        {asking && (
                            <div className="p-4 rounded-2xl border border-red-500/30 bg-red-500/5 space-y-3">
                                <label htmlFor="cancel-reason" className="text-sm font-bold text-white">Why are you cancelling it?</label>
                                <textarea id="cancel-reason" rows={2} maxLength={300} value={reason} onChange={e => setReason(e.target.value)}
                                    placeholder="e.g. Customer called: waited 2 hours, food never came"
                                    className="w-full bg-gray-950 border border-gray-800 rounded-xl px-3 py-2.5 text-sm text-white placeholder-gray-600 outline-none focus:ring-1 focus:ring-red-500" />
                                <p className="text-xs text-gray-400">
                                    The customer{order.driver ? ', the driver' : ''} and the restaurant are told.
                                    {order.payment_status === 'completed' && ' It was paid online, so the restaurant is asked to refund it.'}
                                </p>
                                <div className="flex gap-2">
                                    <button onClick={cancel} disabled={cancelling || reason.trim().length < 3}
                                        className="px-4 py-2.5 rounded-xl bg-red-600 hover:bg-red-500 disabled:opacity-50 text-white text-sm font-bold">
                                        {cancelling ? 'Cancelling...' : 'Cancel this order'}
                                    </button>
                                    <button onClick={() => setAsking(false)} className="px-4 py-2.5 rounded-xl text-sm font-bold text-gray-400 hover:text-white">Keep it</button>
                                </div>
                            </div>
                        )}
                    </div>
                )}
            </aside>
        </div>
    );
};

const AdminOrders = () => {
    const [params, setParams] = useSearchParams();
    const [search, setSearch] = useState(params.get('q') ?? '');
    const [status, setStatus] = useState(params.get('status') ?? '');
    const [refundDue, setRefundDue] = useState(params.get('refund') === '1');
    const [orders, setOrders] = useState<AdminOrderSummary[]>([]);
    const [total, setTotal] = useState(0);
    const [loading, setLoading] = useState(true);
    const [open, setOpen] = useState<string | null>(params.get('order'));
    const request = useRef(0);

    const load = useCallback(async (offset = 0) => {
        const mine = ++request.current;  // ignore answers to older searches
        setLoading(true);
        try {
            const page = await adminOrders.list({ q: search.trim(), status, refund_due: refundDue, limit: PAGE, offset });
            if (mine !== request.current) return;
            setTotal(page.total);
            setOrders(previous => (offset ? [...previous, ...page.orders] : page.orders));
        } catch (error) {
            if (mine === request.current) toast.error(errorMessage(error, 'Could not load orders'));
        } finally {
            if (mine === request.current) setLoading(false);
        }
    }, [search, status, refundDue]);

    // search as you type, a moment after the last key
    useEffect(() => {
        const timer = setTimeout(() => load(0), 350);
        return () => clearTimeout(timer);
    }, [load]);

    // keep the filters in the address, so a link opens the same view
    useEffect(() => {
        const next: Record<string, string> = {};
        if (search.trim()) next.q = search.trim();
        if (status) next.status = status;
        if (refundDue) next.refund = '1';
        if (open) next.order = open;
        setParams(next, { replace: true });
    }, [search, status, refundDue, open, setParams]);

    const closePanel = useCallback(() => setOpen(null), []);
    const changed = (updated: AdminOrderDetail) =>
        setOrders(list => list.map(o => (o.id === updated.id ? { ...o, ...updated } : o)));

    return (
        <div className="space-y-6 animate-in fade-in duration-500">
            <div>
                <h1 className="text-3xl font-bold text-white tracking-tight">Orders</h1>
                <p className="text-gray-400 mt-1">Find any order to help a customer or a restaurant.</p>
            </div>

            <div className="flex flex-col lg:flex-row gap-3">
                <div className="relative flex-1">
                    <Search size={18} className="absolute left-4 top-1/2 -translate-y-1/2 text-gray-500" />
                    <input
                        type="search"
                        aria-label="Search orders"
                        value={search}
                        onChange={e => setSearch(e.target.value)}
                        placeholder="Order number, customer name, phone or email, restaurant"
                        className="w-full bg-gray-900/50 border border-gray-800 rounded-2xl pl-11 pr-4 py-3 text-white placeholder-gray-600 outline-none focus:ring-1 focus:ring-brand-500"
                    />
                </div>
                <select aria-label="Status" value={status} onChange={e => setStatus(e.target.value)}
                    className="bg-gray-900/50 border border-gray-800 rounded-2xl px-4 py-3 text-white outline-none focus:ring-1 focus:ring-brand-500">
                    <option value="">Every status</option>
                    {Object.entries(ORDER_STATUS).map(([value, { label }]) => <option key={value} value={value}>{label}</option>)}
                </select>
                <button onClick={() => setRefundDue(v => !v)} aria-pressed={refundDue}
                    className={clsx('px-4 py-3 rounded-2xl border text-sm font-bold whitespace-nowrap',
                        refundDue ? 'bg-red-600 border-red-600 text-white' : 'border-gray-800 text-gray-400 hover:border-gray-600')}>
                    Refund due
                </button>
            </div>

            <p className="text-sm text-gray-500" aria-live="polite">
                {loading && orders.length === 0 ? 'Searching…' : `${total} order${total === 1 ? '' : 's'}`}
            </p>

            {loading && orders.length === 0 ? (
                <ul className="space-y-2" aria-hidden="true">
                    {[1, 2, 3, 4, 5].map(i => <li key={i} className="h-[74px] rounded-2xl bg-gray-900/40 border border-gray-800 animate-pulse" />)}
                </ul>
            ) : !loading && orders.length === 0 ? (
                <div className="p-16 text-center bg-gray-900/40 border border-gray-800 rounded-3xl border-dashed">
                    <ShoppingBag size={40} className="text-gray-700 mx-auto mb-3" />
                    <p className="text-gray-500 font-bold">No orders match.</p>
                </div>
            ) : (
                <ul className="space-y-2">
                    {orders.map(order => (
                        <li key={order.id}>
                            <button onClick={() => setOpen(order.id)}
                                className="w-full text-left p-4 bg-gray-900/40 hover:bg-gray-800/40 border border-gray-800 rounded-2xl grid grid-cols-[1fr_auto] md:grid-cols-[9rem_1fr_1fr_auto] gap-x-4 gap-y-1 items-center">
                                <div className="min-w-0">
                                    <p className="font-mono font-bold text-white">#{order.ref}</p>
                                    <p className="text-xs text-gray-500">{when(order.created_at)}</p>
                                </div>
                                <div className="min-w-0 hidden md:block">
                                    <p className="text-sm font-bold text-white truncate">{order.customer?.name || 'Customer'}</p>
                                    <p className="text-xs text-gray-500 truncate">{order.customer?.phone ? formatPhone(order.customer.phone) : order.customer?.email}</p>
                                </div>
                                <p className="text-sm text-gray-400 truncate hidden md:block">{order.restaurant?.name}</p>
                                <div className="text-right space-y-1 row-span-2 md:row-span-1">
                                    <p className="font-bold text-white whitespace-nowrap">{formatRand(order.total)}</p>
                                    <div className="flex flex-wrap justify-end gap-1">
                                        {order.refund_due && <span className="px-2 py-0.5 rounded-md bg-red-500/10 border border-red-500/20 text-[10px] font-bold uppercase tracking-widest text-red-500">Refund</span>}
                                        <StatusPill status={order.status} />
                                    </div>
                                </div>
                                <p className="text-xs text-gray-400 truncate md:hidden">{order.customer?.name} · {order.restaurant?.name}</p>
                            </button>
                        </li>
                    ))}
                </ul>
            )}

            {orders.length < total && (
                <div className="text-center">
                    <button onClick={() => load(orders.length)} disabled={loading}
                        className="px-5 py-2.5 rounded-xl border border-gray-800 text-sm font-bold text-gray-300 hover:border-gray-600 disabled:opacity-50">
                        {loading ? 'Loading…' : `Show more (${total - orders.length} left)`}
                    </button>
                </div>
            )}

            {open && <OrderPanel id={open} onClose={closePanel} onChanged={changed} />}
        </div>
    );
};

export default AdminOrders;

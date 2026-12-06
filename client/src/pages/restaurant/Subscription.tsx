import { useCallback, useEffect, useState } from 'react';
import { CheckCircle2, CreditCard, AlertTriangle } from 'lucide-react';
import { clsx } from 'clsx';
import { toast } from 'react-hot-toast';
import { formatRand } from '../../context/CartContext';
import { redirectToHostedCheckout } from '../../services/paymentFactory';
import {
    errorMessage, formatDate, intervalLabel, manage, STATUS_LABEL, STATUS_STYLE,
} from '../../services/billing';
import type { BillingOverview, SubscriptionPayment } from '../../services/billing';

const card = 'bg-gray-900 border border-gray-800 rounded-2xl p-6 md:p-8 space-y-6';

const Subscription = () => {
    const [billing, setBilling] = useState<BillingOverview | null>(null);
    const [history, setHistory] = useState<SubscriptionPayment[]>([]);
    const [loading, setLoading] = useState(true);
    const [subscribing, setSubscribing] = useState<string | null>(null);

    const load = useCallback(async () => {
        try {
            const [overview, payments] = await Promise.all([manage.billing(), manage.billingHistory()]);
            setBilling(overview);
            setHistory(payments);
        } catch (error) {
            toast.error(errorMessage(error, 'Could not load your subscription'));
        } finally {
            setLoading(false);
        }
    }, []);

    useEffect(() => { load(); }, [load]);

    const subscribe = async (planId: string) => {
        setSubscribing(planId);
        try {
            const periodEnd = billing?.subscription.current_period_end;
            if (billing && periodEnd && Date.parse(periodEnd) > Date.now() && billing.subscription.status !== 'none' && !billing.subscription.cancel_at_period_end) {
                const next = await manage.changePlan(planId);
                setBilling(next);
                toast.success(planId === billing.subscription.plan?.id
                    ? 'Your current plan will continue at renewal'
                    : 'Plan change scheduled for your next renewal');
                return;
            }
            const result = await manage.subscribe(planId);
            if (result.action === 'checkout' && result.checkout_url) {
                toast.loading('Taking you to PayFast...');
                redirectToHostedCheckout(result.checkout_url, result.checkout_fields);
                return;
            }
            toast.success(result.action === 'trial_started' ? 'Your free trial has started' : 'Plan activated');
            await load();
        } catch (error) {
            toast.error(errorMessage(error, 'Could not start the subscription'));
        } finally {
            setSubscribing(null);
        }
    };

    const cancelRenewal = async () => {
        if (!window.confirm('Cancel your renewal? Your restaurant will stay open until the paid-through date.')) return;
        setSubscribing('cancel');
        try {
            const next = await manage.cancelRenewal();
            setBilling(next);
            toast.success('Renewal cancelled. Your plan remains active through the paid period.');
        } catch (error) {
            toast.error(errorMessage(error, 'Could not cancel renewal'));
        } finally {
            setSubscribing(null);
        }
    };

    if (loading || !billing) return <div className="p-8 text-gray-500">Loading subscription...</div>;

    const { subscription } = billing;
    const closed = subscription.enforced && !subscription.is_live;
    const canCancel = ['trialing', 'active', 'past_due'].includes(subscription.status) && !subscription.cancel_at_period_end;

    return (
        <div className="space-y-8 max-w-4xl animate-in fade-in duration-500">
            <div>
                <h1 className="text-3xl font-bold text-white tracking-tight">Subscription</h1>
                <p className="text-gray-400 mt-1">Manage your restaurant plan, payments, and monthly order allowance.</p>
            </div>

            {closed && (
                <div className="flex items-start space-x-3 bg-red-500/10 border border-red-500/20 text-red-400 rounded-2xl px-5 py-4">
                    <AlertTriangle size={20} className="mt-0.5 flex-shrink-0" />
                    <p className="text-sm">Your restaurant is hidden from customers because there is no active plan. Choose a plan below to open again.</p>
                </div>
            )}
            {subscription.status === 'past_due' && (
                <div className="flex items-start space-x-3 bg-yellow-500/10 border border-yellow-500/20 text-yellow-500 rounded-2xl px-5 py-4">
                    <AlertTriangle size={20} className="mt-0.5 flex-shrink-0" />
                    <p className="text-sm">Your plan ran out on {formatDate(subscription.current_period_end)}. You stay open for {subscription.grace_days} days after that date; pay before then to avoid being hidden.</p>
                </div>
            )}
            {subscription.limit_reached && (
                <div className="flex items-start space-x-3 bg-yellow-500/10 border border-yellow-500/20 text-yellow-500 rounded-2xl px-5 py-4">
                    <AlertTriangle size={20} className="mt-0.5 flex-shrink-0" />
                    <p className="text-sm">You have used all {subscription.orders_limit} orders on your plan this month, so new orders are paused. Move to a bigger plan to keep taking orders.</p>
                </div>
            )}

            <section className={card}>
                <div className="flex flex-wrap items-start justify-between gap-4">
                    <div>
                        <h2 className="text-xl font-bold text-white">Current plan</h2>
                        <p className="text-sm text-gray-500 mt-1">
                            {subscription.plan
                                ? `${subscription.plan.name}, ${formatRand(subscription.plan.price)} per ${intervalLabel(subscription.plan.interval_months)}`
                                : 'You are not on a plan yet.'}
                        </p>
                    </div>
                    <span className={clsx('px-3 py-1 rounded-full text-[10px] font-black uppercase tracking-widest border', STATUS_STYLE[subscription.status])}>
                        {STATUS_LABEL[subscription.status]}
                    </span>
                </div>

                {subscription.plan && (
                    <dl className="grid grid-cols-2 md:grid-cols-3 gap-4 text-sm">
                        <div>
                            <dt className="text-gray-500">{subscription.status === 'trialing' ? 'Trial ends' : subscription.auto_renews ? 'Renews on' : 'Paid until'}</dt>
                            <dd className="text-white font-bold">{formatDate(subscription.current_period_end)}</dd>
                        </div>
                        <div>
                            <dt className="text-gray-500">Orders this month</dt>
                            <dd className="text-white font-bold">{subscription.orders_this_month}{subscription.orders_limit ? ` of ${subscription.orders_limit}` : ' (unlimited)'}</dd>
                        </div>
                    </dl>
                )}

                {subscription.cancel_at_period_end && (
                    <div className="rounded-xl border border-brand-500/40 px-4 py-3 text-sm font-semibold text-gray-500">
                        Renewal is cancelled. Your restaurant stays open through {formatDate(subscription.current_period_end)}.
                        <span className="block mt-1 font-medium text-gray-500">Choose a plan below to renew now. Your remaining paid time will carry forward.</span>
                    </div>
                )}
                {subscription.pending_plan && subscription.pending_plan_effective_at && (
                    <div className="rounded-xl border border-brand-500/20 bg-brand-500/5 px-4 py-3 text-sm text-brand-200">
                        {subscription.pending_plan.name} is scheduled from {formatDate(subscription.pending_plan_effective_at)}.
                        {subscription.recurring_active
                            ? ' PayFast will use the new plan amount and billing interval at renewal.'
                            : ' Pay for this plan when the current period ends to activate it.'}
                    </div>
                )}

                {billing.plans.length > 0 && (
                    <div className="grid grid-cols-1 md:grid-cols-2 gap-4 border-t border-gray-800 pt-6">
                        {billing.plans.map(plan => {
                            const current = subscription.plan?.id === plan.id;
                            const pending = subscription.pending_plan?.id === plan.id;
                            const offersTrial = subscription.status === 'none' && plan.trial_days > 0;
                            const periodEnded = Boolean(subscription.current_period_end && Date.parse(subscription.current_period_end) <= Date.now());
                            return (
                                <div key={plan.id} className={clsx('rounded-xl border p-5 space-y-3', current ? 'border-brand-500/50 bg-brand-500/5' : 'border-gray-800 bg-gray-950')}>
                                    <div className="flex items-center justify-between">
                                        <h3 className="font-bold text-white">{plan.name}</h3>
                                        {current && <span className="flex items-center space-x-1 text-brand-400 text-xs font-bold"><CheckCircle2 size={14} /><span>Current</span></span>}
                                    </div>
                                    <p className="text-xl font-black text-brand-500">{formatRand(plan.price)} <span className="text-sm font-bold text-gray-500">/ {intervalLabel(plan.interval_months)}</span></p>
                                    {plan.description && <p className="text-sm text-gray-400">{plan.description}</p>}
                                    <p className="text-sm text-gray-500">{plan.max_orders_per_month ? `Up to ${plan.max_orders_per_month} orders a month` : 'Unlimited orders'}</p>
                                    {!(current && !subscription.pending_plan && !periodEnded && !subscription.cancel_at_period_end) && !pending && (
                                        <button
                                            onClick={() => subscribe(plan.id)}
                                            disabled={subscribing !== null}
                                            className="w-full py-2.5 bg-brand-600 hover:bg-brand-500 disabled:opacity-60 text-white font-bold rounded-lg text-sm"
                                        >
                                            {subscribing === plan.id ? 'Please wait...'
                                                : subscription.cancel_at_period_end ? current ? 'Renew this plan' : 'Renew with this plan'
                                                : current ? periodEnded ? 'Renew this plan' : 'Keep current plan'
                                                    : offersTrial ? `Start ${plan.trial_days}-day free trial`
                                                        : subscription.current_period_end && Date.parse(subscription.current_period_end) > Date.now()
                                                            ? 'Change at renewal' : current ? 'Pay now' : 'Choose this plan'}
                                        </button>
                                    )}
                                    {pending && periodEnded && !subscription.recurring_active && (
                                        <button onClick={() => subscribe(plan.id)} disabled={subscribing !== null}
                                            className="w-full py-2.5 bg-brand-600 hover:bg-brand-500 disabled:opacity-60 text-white font-bold rounded-lg text-sm">
                                            {subscribing === plan.id ? 'Please wait...' : 'Pay for this plan'}
                                        </button>
                                    )}
                                    {pending && (!periodEnded || subscription.recurring_active) && <p className="text-sm font-bold text-brand-300">Scheduled for renewal</p>}
                                    {current && !subscription.pending_plan && !subscription.cancel_at_period_end && <p className="text-sm font-bold text-brand-300">Current plan</p>}
                                </div>
                            );
                        })}
                    </div>
                )}

                {subscription.recurring_active && (
                    <p className="text-sm text-gray-400 p-4 rounded-xl bg-gray-950 border border-gray-800">
                        Your plan is paid automatically by PayFast. To change plan, contact us first so we can stop the
                        current debit order and you are never charged twice.
                    </p>
                )}
                {!billing.online_payment_available && (
                    <p className="text-sm text-gray-500">Online payment for plans is not available yet. Contact us to pay by EFT and we will activate your plan.</p>
                )}

                {canCancel && (
                    <div className="border-t border-gray-800 pt-5 flex flex-wrap items-center justify-between gap-3">
                        <p className="text-sm text-gray-500">{subscription.status === 'past_due'
                            ? 'Stop PayFast renewal attempts. Your restaurant stays open during the remaining grace period.'
                            : 'Cancel renewal and keep access until the end of this paid period.'}</p>
                        <button onClick={cancelRenewal} disabled={subscribing !== null}
                            className="px-4 py-2 text-sm font-bold rounded-lg border border-gray-700 text-gray-300 hover:border-red-500/50 hover:text-red-300 disabled:opacity-60">
                            {subscribing === 'cancel' ? 'Cancelling...' : 'Cancel renewal'}
                        </button>
                    </div>
                )}

                {history.length > 0 && (
                    <div className="border-t border-gray-800 pt-6">
                        <h3 className="text-xs font-bold text-gray-500 uppercase tracking-widest mb-3">Payment history</h3>
                        <ul className="divide-y divide-gray-800 text-sm">
                            {history.map(payment => (
                                <li key={payment.id} className="flex justify-between py-2.5 text-gray-400">
                                    <span>{formatDate(payment.created_at)} <span className="text-gray-600">({payment.method === 'manual' ? 'EFT / cash' : 'PayFast'})</span></span>
                                    <span className="text-white font-bold">{formatRand(payment.amount)}</span>
                                </li>
                            ))}
                        </ul>
                    </div>
                )}
            </section>

            <div className="flex items-center gap-3 rounded-xl border border-gray-800 bg-gray-900 px-5 py-4 text-sm text-gray-400">
                <CreditCard size={18} className="text-brand-400 flex-shrink-0" />
                Subscription payments go to Deliver Eats. Customer order payments remain linked to your restaurant's own payment methods.
            </div>
        </div>
    );
};

export default Subscription;
